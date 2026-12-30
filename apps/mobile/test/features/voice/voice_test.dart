import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';
import 'package:lamma/features/voice/application/voice_controller.dart';
import 'package:lamma/features/voice/data/voice_transport.dart';
import 'package:lamma/features/voice/domain/voice_models.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../../helpers/fake_voice.dart';
import '../friends/friends_test_helpers.dart';
import '../match/match_fixtures.dart';

void main() {
  for (final locale in const [Locale('en'), Locale('ar')]) {
    final l10n = lookupAppLocalizations(locale);

    group('Voice (${locale.languageCode})', () {
      late FakeBackend backend;
      late FakeVoiceServer voice;
      late ProviderContainer container;

      setUp(() {
        backend =
            FakeBackend()..seed(
              email: 'mahmoud@lamma.example',
              password: 'pw',
              username: 'mahmoud',
              displayName: 'Mahmoud',
            );
        voice = backend.voice;
      });

      Future<void> openTable(WidgetTester tester, {String id = matchId}) async {
        tester.view.physicalSize = const Size(412, 915) * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        backend.match.open(id, samplePlayers(), viewJson());
        container = await pumpSignedIn(
          tester,
          backend: backend,
          email: 'mahmoud@lamma.example',
          locale: locale,
        );
        container.read(routerProvider).go(AppRoutes.match(id));
        await tester.pumpAndSettle();
        expect(find.byType(TableScreen), findsOneWidget);
      }

      /// Lets the call's async steps finish (some wait on a microtask after a frame).
      Future<void> settle(WidgetTester tester) async {
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        await tester.pumpAndSettle();
      }

      Future<void> join(WidgetTester tester) async {
        await tester.tap(find.byKey(const Key('voice-join')));
        await settle(tester);
      }

      Finder labelled(String label) =>
          find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label);

      String tooltipOf(WidgetTester tester, Key key) =>
          tester
              .widget<IconButton>(
                find.descendant(of: find.byKey(key), matching: find.byType(IconButton)),
              )
              .tooltip!;

      testWidgets('asks first; "Not now" keeps the table without a call', (tester) async {
        await openTable(tester);
        expect(find.byKey(const Key('voice-consent')), findsOneWidget);
        expect(find.text(l10n.voiceAskBody), findsOneWidget);
        expect(voice.transports, isEmpty);
        await tester.tap(find.byKey(const Key('voice-later')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('voice-consent')), findsNothing);
        expect(voice.transports, isEmpty);
        expect(find.byKey(const Key('voice-mic')), findsNothing);

        // The way back in stays on the table.
        await tester.tap(find.byKey(const Key('voice-join-call')));
        await tester.pumpAndSettle();
        expect(voice.last.mic, isTrue);
        expect(find.byKey(const Key('voice-mic')), findsOneWidget);
      });

      testWidgets('joins the call; seats show who talks, who is muted, who is not there', (
        tester,
      ) async {
        await openTable(tester);
        await join(tester);
        expect(voice.tokensAsked, ['room-1']);
        expect(voice.last.url, 'wss://voice.example');
        expect(voice.last.token, 'token-room-1');
        expect(voice.last.mic, isTrue);
        expect(voice.last.callMuted, isFalse);
        expect(voice.keepAlive.showing, isTrue);
        expect(voice.keepAlive.shown.last.title, l10n.voiceNotificationTitle);

        voice.last.peers({'u-me': const PeerVoice(), 'u-sara': const PeerVoice(speaking: true)});
        await tester.pump();
        await tester.pump();
        expect(labelled(l10n.voiceSpeaking('Sara')), findsOneWidget);
        expect(find.byKey(const ValueKey('seat-voice-notInCall-2')), findsOneWidget);
        expect(find.byKey(const ValueKey('seat-voice-notInCall-1')), findsNothing);

        voice.last.peers({
          'u-me': const PeerVoice(),
          'u-sara': const PeerVoice(),
          'u-ahmed': const PeerVoice(micMuted: true),
        });
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const ValueKey('seat-voice-micMuted-2')), findsOneWidget);
        expect(labelled(l10n.voiceMicOff('Ahmed')), findsOneWidget);
        expect(labelled(l10n.voiceSpeaking('Sara')), findsNothing);

        expect(tooltipOf(tester, const Key('voice-mic')), l10n.voiceMuteMic);
        await tester.tap(find.byKey(const Key('voice-mic')));
        await tester.pump();
        expect(voice.last.mic, isFalse);
        expect(tooltipOf(tester, const Key('voice-mic')), l10n.voiceUnmuteMic);

        expect(tooltipOf(tester, const Key('voice-call')), l10n.voiceMuteCall);
        await tester.tap(find.byKey(const Key('voice-call')));
        await tester.pump();
        expect(voice.last.callMuted, isTrue);
        expect(tooltipOf(tester, const Key('voice-call')), l10n.voiceUnmuteCall);

        // Leaving the table leaves the call.
        await tester.tap(find.byKey(const Key('table-leave')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('table-leave-confirm')));
        await tester.pumpAndSettle();
        expect(voice.last.disconnected, isTrue);
        expect(voice.keepAlive.showing, isFalse);
      });

      testWidgets('the next table joins by itself, with the buttons as they were left', (
        tester,
      ) async {
        await openTable(tester);
        await join(tester);
        await tester.tap(find.byKey(const Key('voice-mic')));
        await tester.tap(find.byKey(const Key('voice-call')));
        await tester.pump();
        container.read(routerProvider).go(AppRoutes.home);
        await tester.pumpAndSettle();
        expect(voice.transports.single.disconnected, isTrue);

        backend.match.open('match-2', samplePlayers(), {...viewJson(), 'matchId': 'match-2'});
        container.read(routerProvider).go(AppRoutes.match('match-2'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('voice-consent')), findsNothing);
        expect(voice.transports, hasLength(2));
        expect(voice.last.mic, isFalse);
        expect(voice.last.callMuted, isTrue);
        expect(container.read(voicePrefsProvider).micOn, isFalse);
      });

      testWidgets('a blocked microphone: chat only, with a way to try again', (tester) async {
        voice.micBlocked = true;
        await openTable(tester);
        await join(tester);
        expect(find.text(l10n.voiceDenied), findsOneWidget);
        expect(voice.last.disconnected, isTrue);
        expect(find.byKey(const Key('voice-mic')), findsNothing);
        voice.micBlocked = false;
        await tester.tap(find.byKey(const Key('voice-retry')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('voice-banner')), findsNothing);
        expect(voice.last.mic, isTrue);
      });

      testWidgets('an unreachable call tries again, then says so', (tester) async {
        voice.failConnects = 4;
        await openTable(tester);
        await join(tester);
        expect(find.text(l10n.voiceReconnecting), findsOneWidget);
        for (final delay in VoiceController.retryDelays) {
          await tester.pump(delay);
          await tester.pump();
        }
        expect(voice.transports, hasLength(4));
        expect(find.text(l10n.voiceFailed), findsOneWidget);
        await tester.tap(find.byKey(const Key('voice-retry')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('voice-mic')), findsOneWidget);
      });

      // Dec 30: the live server had no LiveKit, and the call kept trying a server that isn't there.
      testWidgets('a server with no voice set up says so once, with nothing to retry', (
        tester,
      ) async {
        voice.failNext = const AppFailure(code: AppErrorCode.voiceNotConfigured, statusCode: 503);
        await openTable(tester);
        await join(tester);
        expect(find.text(l10n.voiceNotSetUp), findsOneWidget);
        expect(find.byKey(const Key('voice-retry')), findsNothing);
        await tester.pump(VoiceController.retryDelays.first);
        await tester.pumpAndSettle();
        expect(find.text(l10n.voiceNotSetUp), findsOneWidget);
        expect(voice.transports, hasLength(1));
      });

      testWidgets('a pass that is refused counts as unreachable', (tester) async {
        voice.failNext = const AppFailure(code: AppErrorCode.notFound);
        await openTable(tester);
        await join(tester);
        expect(find.text(l10n.voiceReconnecting), findsOneWidget);
        await tester.pump(VoiceController.retryDelays.first);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('voice-mic')), findsOneWidget);
      });

      testWidgets('a dropped call reconnects by itself', (tester) async {
        await openTable(tester);
        await join(tester);
        voice.last.send(const CallReconnecting());
        await tester.pump();
        await tester.pump();
        expect(find.text(l10n.voiceReconnecting), findsOneWidget);
        voice.last.send(const CallReconnected());
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const Key('voice-banner')), findsNothing);

        final first = voice.last..send(const CallLost());
        await tester.pump();
        await tester.pump();
        expect(first.disconnected, isTrue);
        expect(find.text(l10n.voiceReconnecting), findsOneWidget);
        await tester.pump(VoiceController.retryDelays.first);
        await tester.pumpAndSettle();
        expect(voice.transports, hasLength(2));
        expect(find.byKey(const Key('voice-banner')), findsNothing);
      });
    });
  }
}
