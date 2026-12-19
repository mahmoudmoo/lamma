import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/chat/domain/chat_models.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';
import 'package:lamma/features/stickers/application/stickers_controller.dart';
import 'package:lamma/features/stickers/data/sticker_cropper.dart';
import 'package:lamma/features/stickers/domain/sticker_models.dart';
import 'package:lamma/features/stickers/presentation/sticker_crop_screen.dart';
import 'package:lamma/features/stickers/presentation/sticker_image.dart';
import 'package:lamma/features/stickers/presentation/sticker_sheet.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../../helpers/fake_stickers.dart';
import '../friends/friends_test_helpers.dart';
import '../match/match_fixtures.dart';

/// A real 300 × 200 PNG, drawn on the device.
Future<Uint8List> _png() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(
    recorder,
  ).drawRect(const Rect.fromLTWH(0, 0, 300, 200), ui.Paint()..color = const Color(0xFF0F5A43));
  final image = await recorder.endRecording().toImage(300, 200);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  group('models', () {
    test('a sticker and a list read the API', () {
      final list = StickerList.fromJson(const {
        'builtIn': [
          {'id': 'b1', 'key': 'maalesh', 'url': null, 'animated': false, 'ownerId': null},
        ],
        'mine': [
          {
            'id': 'm1',
            'key': null,
            'url': 'https://x.invalid/a.webp',
            'animated': true,
            'ownerId': 'u1',
          },
        ],
        'friends': <Object?>[],
      });
      expect(list.builtIn.single.asset, 'assets/stickers/maalesh.webp');
      expect(list.builtIn.single.builtIn, isTrue);
      expect(list.mine.single.animated, isTrue);
      expect(list.mine.single.asset, isNull);
      expect(list.byId.keys, ['b1', 'm1']);
      expect(list.mine.single, Sticker.fromJson(list.mine.single.toJsonForTest()));
      expect(list.mine.single.hashCode, isNot(list.builtIn.single.hashCode));
    });

    test('a chat message may carry a sticker, or say one was sent and deleted since', () {
      final base = {
        'id': 'msg-1',
        'roomId': 'r',
        'userId': 'u',
        'body': '',
        'createdAt': '2026-12-19T10:00:00.000Z',
      };
      final withSticker = ChatMessage.fromJson({
        ...base,
        'sticker': const {'id': 's', 'key': 'with', 'url': null, 'animated': false},
        'stickerSent': true,
      });
      expect(withSticker.sticker?.key, 'with');
      final gone = ChatMessage.fromJson({...base, 'sticker': null, 'stickerSent': true});
      expect(gone.sticker, isNull);
      expect(gone.stickerSent, isTrue);
      expect(gone == withSticker, isFalse);
      expect(ChatMessage.fromJson(base).stickerSent, isFalse);
    });

    test('recently used stickers come first, newest first', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final recent = container.read(recentStickersProvider.notifier);
      final stickers = [
        for (final id in ['a', 'b', 'c', 'd']) Sticker(id: id, key: id),
      ];
      recent
        ..used('c')
        ..used('a')
        ..used('c');
      expect(recent.order(stickers).map((s) => s.id), ['c', 'a', 'b', 'd']);
      for (var i = 0; i < 20; i++) {
        recent.used('x$i');
      }
      expect(container.read(recentStickersProvider), hasLength(RecentStickers.size));
    });

    test('failures name what to do', () {
      final l10n = lookupAppLocalizations(const Locale('en'));
      String text(AppErrorCode code) => stickerFailureText(l10n, AppFailure(code: code));
      expect(text(AppErrorCode.rateLimited), l10n.stickersRateLimited);
      expect(text(AppErrorCode.stickerQuotaExceeded), l10n.stickersQuota(stickerQuota));
      expect(text(AppErrorCode.payloadTooLarge), l10n.stickersTooLarge);
      expect(text(AppErrorCode.unsupportedMediaType), l10n.stickersUnsupported);
      expect(text(AppErrorCode.network), l10n.errorNetwork);
      expect(stickerFailureText(l10n, 'boom'), l10n.errorGeneric);
    });

    test('every built-in sticker has a spoken name', () {
      final l10n = lookupAppLocalizations(const Locale('ar'));
      final names = {
        for (final key in builtInStickerKeys) stickerLabel(l10n, Sticker(id: key, key: key)),
      };
      expect(names, hasLength(builtInStickerKeys.length));
      expect(names, isNot(contains(l10n.stickerCustom)));
      expect(stickerLabel(l10n, const Sticker(id: 'x', url: 'u')), l10n.stickerCustom);
    });

    test('GIFs are told apart by their first bytes', () {
      expect(isGif(Uint8List.fromList('GIF89a...'.codeUnits)), isTrue);
      expect(isGif(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47])), isFalse);
      expect(isGif(Uint8List(2)), isFalse);
    });

    test('the framed square, in the picture’s pixels', () {
      const image = Size(800, 600);
      // Covering a 300 px frame scales the picture by 0.5, then it is centred.
      final centred = Matrix4.identity()..translate(-50.0);
      expect(
        visibleSquare(image: image, viewport: 300, transform: centred),
        const Rect.fromLTWH(100, 0, 600, 600),
      );
      // Zoomed in 2× at the top left: a 300 px square.
      final zoomed = Matrix4.identity()..scale(2.0);
      expect(
        visibleSquare(image: image, viewport: 300, transform: zoomed),
        const Rect.fromLTWH(0, 0, 300, 300),
      );
      // Dragged past the edge: kept inside the picture.
      final far = Matrix4.identity()..translate(-5000.0, -5000);
      expect(visibleSquare(image: image, viewport: 300, transform: far).right, 800);
    });

    testWidgets('the real cropper measures and crops on the device', (tester) async {
      await tester.runAsync(() async {
        const cropper = StickerCropper();
        final png = await _png();
        expect(await cropper.measure(png), const Size(300, 200));
        final out = await cropper.crop(png, const Rect.fromLTWH(50, 0, 200, 200));
        expect(await cropper.measure(out), const Size(200, 200));
      });
    });
  });

  for (final locale in const [Locale('en'), Locale('ar')]) {
    final l10n = lookupAppLocalizations(locale);

    group('Stickers (${locale.languageCode})', () {
      late FakeBackend backend;
      late Me sara;
      late Me nour;
      late String roomId;

      setUp(() {
        backend = FakeBackend();
        sara = backend.seed(
          email: 'sara@lamma.example',
          password: 'pw',
          username: 'sara',
          displayName: 'Sara',
        );
        nour = backend.seed(
          email: 'nour@lamma.example',
          password: 'pw',
          username: 'nour',
          displayName: 'Nour',
        );
        roomId = backend.rooms.openRoomAs(sara);
        backend.rooms.joinAs(nour, roomId);
      });

      Future<ProviderContainer> openTable(WidgetTester tester) async {
        tester.view.physicalSize = const Size(412, 915) * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final players = [
          MatchPlayer(seat: 0, userId: nour.id, username: 'nour', displayName: 'Nour'),
          const MatchPlayer(seat: 1, botLevel: 'NORMAL'),
          const MatchPlayer(seat: 2, userId: 'u-ahmed', username: 'ahmed', displayName: 'Ahmed'),
          MatchPlayer(seat: 3, userId: sara.id, username: 'sara', displayName: 'Sara'),
        ];
        backend.match.open(matchId, players, viewJson(), roomId: roomId);
        final container = await pumpSignedIn(
          tester,
          backend: backend,
          email: 'nour@lamma.example',
          locale: locale,
        );
        container.read(routerProvider).go(AppRoutes.match(matchId));
        await tester.pumpAndSettle();
        expect(find.byType(TableScreen), findsOneWidget);
        return container;
      }

      Future<void> openStickers(WidgetTester tester) async {
        await tester.tap(find.byKey(const Key('sticker-open')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('sticker-sheet')), findsOneWidget);
      }

      Future<void> openTab(WidgetTester tester, String tab) async {
        // The test font is wide, so a tab can sit past the edge of its scrolling row.
        await tester.ensureVisible(find.byKey(Key('stickers-tab-$tab')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key('stickers-tab-$tab')));
        await tester.pumpAndSettle();
      }

      Finder sticker(String id) => find.byKey(ValueKey('sticker-$id'));

      testWidgets('send a built-in sticker: it pops over my seat, then over others’', (
        tester,
      ) async {
        await openTable(tester);
        await openStickers(tester);
        expect(sticker(backend.stickers.builtIn.first.id), findsOneWidget);
        final dash = backend.stickers.builtIn[2];

        await tester.tap(sticker(dash.id));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('sticker-sheet')), findsNothing);
        expect(find.byKey(const ValueKey('seat-sticker-0')), findsOneWidget);
        expect(find.bySemanticsLabel(l10n.stickerDashYaMoallem), findsOneWidget);
        await tester.pump(TableScreenBubbles.time);
        expect(find.byKey(const ValueKey('seat-sticker-0')), findsNothing);

        backend.rooms.stickerAs(sara, roomId, backend.stickers.builtIn[0].id);
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const ValueKey('seat-sticker-3')), findsOneWidget);
        await tester.pump(TableScreenBubbles.time);

        // The sticker I sent last comes first now.
        await openStickers(tester);
        final first = tester.getTopLeft(sticker(dash.id));
        final other = tester.getTopLeft(sticker(backend.stickers.builtIn[0].id));
        expect(first.dy, other.dy);
        expect(locale.languageCode == 'ar' ? first.dx > other.dx : first.dx < other.dx, isTrue);
      });

      testWidgets('too many stickers: the sheet says to wait', (tester) async {
        await openTable(tester);
        for (var i = 0; i < 5; i++) {
          await openStickers(tester);
          await tester.tap(sticker(backend.stickers.builtIn[i].id));
          await tester.pumpAndSettle();
        }
        await openStickers(tester);
        await tester.tap(sticker(backend.stickers.builtIn[6].id));
        await tester.pumpAndSettle();
        expect(find.text(l10n.stickersRateLimited), findsOneWidget);
        expect(find.byKey(const Key('sticker-sheet')), findsOneWidget);
      });

      testWidgets('my stickers: empty, add one framed in a square, then delete it', (tester) async {
        await openTable(tester);
        await openStickers(tester);
        await openTab(tester, 'mine');
        expect(find.byKey(const Key('stickers-mine-empty')), findsOneWidget);
        expect(find.text(l10n.stickersMineEmpty), findsOneWidget);

        // Backing out of the picker changes nothing.
        await tester.tap(find.byKey(const Key('stickers-add')));
        await tester.pumpAndSettle();
        expect(find.byType(StickerCropScreen), findsNothing);

        backend.stickers.picked = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]);
        await tester.tap(find.byKey(const Key('stickers-add')));
        await tester.pumpAndSettle();
        expect(find.byType(StickerCropScreen), findsOneWidget);
        expect(find.text(l10n.stickersCropTitle), findsOneWidget);
        await tester.tap(find.byKey(const Key('sticker-crop-use')));
        await tester.pumpAndSettle();

        expect(backend.stickers.crops.single.width, 600);
        expect(backend.stickers.uploads, hasLength(1));
        final mine = backend.stickers.custom.single;
        expect(sticker(mine.id), findsOneWidget);
        expect(find.byKey(const Key('stickers-mine-empty')), findsNothing);

        await tester.longPress(sticker(mine.id));
        await tester.pumpAndSettle();
        expect(find.text(l10n.stickersDeleteConfirm), findsOneWidget);
        await tester.tap(find.text(l10n.actionCancel));
        await tester.pumpAndSettle();
        expect(sticker(mine.id), findsOneWidget);
        await tester.longPress(sticker(mine.id));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('sticker-delete-confirm')));
        await tester.pumpAndSettle();
        expect(sticker(mine.id), findsNothing);
        expect(backend.stickers.custom, isEmpty);
      });

      testWidgets('a GIF goes up as it is; a refused upload says why', (tester) async {
        await openTable(tester);
        await openStickers(tester);
        await openTab(tester, 'mine');

        backend.stickers.picked = Uint8List.fromList('GIF89a-moving'.codeUnits);
        await tester.tap(find.byKey(const Key('stickers-add')));
        await tester.pumpAndSettle();
        expect(find.byType(StickerCropScreen), findsNothing);
        expect(backend.stickers.uploads.single, backend.stickers.picked);

        backend.stickers.picked = Uint8List(stickerMaxBytes + 10)..setAll(0, 'GIF8'.codeUnits);
        await tester.tap(find.byKey(const Key('stickers-add')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.stickersTooLarge), findsOneWidget);

        backend.stickers.picked = Uint8List.fromList('GIF89a'.codeUnits);
        backend.stickers.failNext = const AppFailure(code: AppErrorCode.unsupportedMediaType);
        await tester.tap(find.byKey(const Key('stickers-add')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.stickersUnsupported), findsOneWidget);
        expect(backend.stickers.uploads, hasLength(1));
      });

      testWidgets('at 50 stickers the add tile goes away', (tester) async {
        for (var i = 0; i < stickerQuota; i++) {
          backend.stickers.addFor(nour.id);
        }
        await openTable(tester);
        await openStickers(tester);
        await openTab(tester, 'mine');
        expect(find.byKey(const Key('stickers-add')), findsNothing);
      });

      testWidgets('a crop that can’t read the picture says so', (tester) async {
        await openTable(tester);
        await openStickers(tester);
        await openTab(tester, 'mine');
        backend.stickers.picked = Uint8List(0);
        await tester.tap(find.byKey(const Key('stickers-add')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('sticker-crop-failed')), findsOneWidget);
        await tester.tap(find.byType(CloseButton));
        await tester.pumpAndSettle();
        expect(backend.stickers.uploads, isEmpty);
      });

      testWidgets('friends’ stickers: listed, sent, and saved from the chat', (tester) async {
        final friendsApi = backend.friendsApi..befriend(nour, sara);
        expect(friendsApi.areFriendIds(nour.id, sara.id), isTrue);
        final saras = backend.stickers.addFor(sara.id);
        await openTable(tester);
        await openStickers(tester);
        await openTab(tester, 'friends');
        expect(find.byKey(const Key('stickers-friends-empty')), findsNothing);
        expect(sticker(saras.id), findsOneWidget);

        backend.rooms.stickerAs(sara, roomId, saras.id);
        await tester.tapAt(const Offset(200, 40));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('chat-open')));
        await tester.pumpAndSettle();
        final message = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('chat-sticker-msg'),
        );
        expect(message, findsOneWidget);
        await tester.longPress(message);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('chat-sticker-save')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.stickersSaved), findsOneWidget);
        expect(backend.stickers.custom.where((s) => s.ownerId == nour.id), hasLength(1));

        // The chat has its own sticker button.
        await tester.tap(find.byKey(const Key('chat-stickers')));
        await tester.pumpAndSettle();
        await openTab(tester, 'mine');
        expect(find.byType(StickerImage), findsWidgets);
      });

      testWidgets('a deleted sticker shows as removed; a stranger’s can’t be saved', (
        tester,
      ) async {
        final stranger = backend.stickers.addFor('u-stranger');
        await openTable(tester);
        backend.rooms.stickerAs(sara, roomId, stranger.id);
        await tester.pump();
        await tester.pump();
        backend.stickers.custom.clear();
        backend.rooms.stickerAs(sara, roomId, 'gone');
        await tester.pump();
        await tester.pump();
        await tester.tap(find.byKey(const Key('chat-open')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.stickerRemoved), findsOneWidget);

        await tester.longPress(
          find.byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith('chat-sticker-msg'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('chat-sticker-save')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('chat-error')), findsOneWidget);
      });

      testWidgets('the list failing to load offers to try again', (tester) async {
        await openTable(tester);
        backend.stickers.failNext = const AppFailure(code: AppErrorCode.network);
        await openStickers(tester);
        expect(find.byKey(const Key('stickers-failed')), findsOneWidget);
        await tester.tap(find.byKey(const Key('stickers-retry')));
        await tester.pumpAndSettle();
        expect(sticker(backend.stickers.builtIn.first.id), findsOneWidget);
      });
    });
  }
}

extension on Sticker {
  Map<String, Object?> toJsonForTest() => {
    'id': id,
    'key': key,
    'url': url,
    'animated': animated,
    'ownerId': ownerId,
  };
}
