import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/home/presentation/home_screen.dart';
import 'package:lamma/features/looks/presentation/look_paint.dart';
import 'package:lamma/features/match/presentation/live/motion/match_end.dart';
import 'package:lamma/features/match/presentation/live/motion/paper_fall.dart';
import 'package:lamma/features/match/presentation/live/score_felt.dart';
import 'package:lamma/features/match/presentation/results_view.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fonts.dart';
import 'live_table.dart';
import 'match_fixtures.dart';
import 'motion_round.dart';

/// LAM-83: the end of a match. The results are all there from the first frame; the title pops, the
/// totals count, and paper falls for the winners, only when the player saw the match end.
void main() {
  setUpAll(loadAppFonts);

  const frame = Duration(milliseconds: 16);
  final paper = find.descendant(of: find.byType(PaperFall), matching: find.byType(CustomPaint));
  final title = find.byKey(const Key('results-title'));

  /// One finished match: the final totals (per team in Tarneeb) and the last round's points.
  Map<String, Object?> endOf(MotionRound round, {required bool won}) =>
      round.game == GameType.tarneeb
          ? round.endMatch(
            totals: won ? const [33, 18] : const [18, 33],
            lastRound: won ? const [9, 0] : const [0, 9],
          )
          : round.endMatch(
            totals: won ? const [49, 24, 10, -9] : const [24, 49, 10, -9],
            lastRound: won ? const [25, 3, -4, 11] : const [3, 25, -4, 11],
          );

  /// Every total on the screen now, by seat (Estimation) or team.
  Map<int, String> totals(WidgetTester tester, GameType game) {
    final prefix = game == GameType.tarneeb ? 'team-result' : 'standing';
    return {
      for (var i = 0; i < (game == GameType.tarneeb ? 2 : 4); i++)
        i: tester
            .widget<Text>(
              find
                  .descendant(
                    of: find.byKey(ValueKey('$prefix-$i')),
                    matching: find.descendant(
                      of: find.byType(FinalScore),
                      matching: find.byType(Text),
                    ),
                  )
                  .first,
            )
            .data!
            // The marks that keep a minus sign before its number.
            .replaceAll(RegExp('[\u2066\u2069]'), ''),
    };
  }

  double titleScale(WidgetTester tester) {
    final box = tester.renderObject<RenderBox>(title);
    final (left, right) = (
      box.localToGlobal(Offset.zero),
      box.localToGlobal(Offset(box.size.width, 0)),
    );
    return (right - left).distance / box.size.width;
  }

  Future<(LiveTable, MotionRound)> open(
    WidgetTester tester,
    GameType game, {
    Locale locale = const Locale('en'),
    Size size = const Size(360, 800),
  }) async {
    final round = MotionRound(game);
    return (await LiveTable.open(tester, round.view, locale: locale, size: size), round);
  }

  void expectStill(WidgetTester tester, GameType game, {required bool won, String? reason}) {
    expect(tester.takeException(), isNull, reason: reason);
    expect(titleScale(tester), 1, reason: reason);
    final shown = totals(tester, game);
    final expected = switch ((game, won)) {
      (GameType.tarneeb, true) => ['33', '18'],
      (GameType.tarneeb, false) => ['18', '33'],
      (_, true) => ['49', '24', '10', '\u22129'],
      (_, false) => ['24', '49', '10', '\u22129'],
    };
    for (final (i, total) in expected.indexed) {
      expect(shown[i], endsWith(total), reason: reason);
    }
    if (paper.evaluate().isNotEmpty) {
      expect(tester.renderObject(paper), paintsNothing, reason: reason);
    }
  }

  void reduceMotion(WidgetTester tester) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }

  for (final game in [GameType.estimation, GameType.tarneeb]) {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      for (final size in const [Size(360, 800), Size(2000, 1000)]) {
        final where = '${game.name} ${locale.languageCode} ${size.width.toInt()} px';
        for (final won in [true, false]) {
          testWidgets('$where: the ${won ? 'winners' : 'losers'} see the end', (tester) async {
            final (table, round) = await open(tester, game, locale: locale, size: size);
            await table.send(endOf(round, won: won));
            final l10n = lookupAppLocalizations(locale);
            final winner = l10n.resultsWon('Omar');
            expect(
              tester.widget<Text>(title).data,
              game == GameType.tarneeb
                  ? (won ? l10n.tarneebYourTeamWon : l10n.tarneebOtherTeamWon)
                  : (won ? l10n.resultsYouWon : winner),
            );
            // Before the last round.
            final before = totals(tester, game);
            expect(
              before[0],
              endsWith(switch ((game, won)) {
                (GameType.tarneeb, true) => '24',
                (GameType.tarneeb, false) => '18',
                (_, true) => '24',
                (_, false) => '21',
              }),
            );
            expect(titleScale(tester), lessThan(0.5));
            expect(paper, won ? findsOneWidget : findsNothing);

            var biggest = 0.0;
            var fell = 0;
            final screen = Offset.zero & size;
            for (var t = frame; t < MatchEndTimes.total(won: won) + frame * 2; t += frame) {
              await tester.pump(frame);
              expect(tester.takeException(), isNull, reason: 'at $t');
              biggest = math.max(biggest, titleScale(tester));
              final text = tester.renderObject<RenderParagraph>(
                find.descendant(of: title, matching: find.byType(RichText)),
              );
              final line = text.getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: text.text.toPlainText().length),
              );
              final drawn = MatrixUtils.transformRect(
                text.getTransformTo(null),
                line.map((box) => box.toRect()).reduce((a, b) => a.expandToInclude(b)),
              );
              expect(screen.contains(drawn.topLeft), isTrue, reason: 'the title at $t');
              expect(screen.contains(drawn.bottomRight), isTrue, reason: 'the title at $t');
              if (won) {
                final pieces = _pieces(tester, paper);
                if (pieces.isNotEmpty) fell++;
              }
            }
            expect(biggest, inInclusiveRange(1.05, 1.15));
            if (won) {
              // About two seconds of paper.
              expect(frame * fell, greaterThan(const Duration(milliseconds: 1800)));
              expect(frame * fell, lessThan(const Duration(milliseconds: 2200)));
            }
            expectStill(tester, game, won: won);
            expect(tester.binding.transientCallbackCount, 0, reason: 'nothing ticks any more');
          });
        }
      }
    }

    group('${game.name}:', () {
      testWidgets('no paper over a score or a button', (tester) async {
        final (table, round) = await open(tester, game);
        await table.send(endOf(round, won: true));
        // Behind the results, so whatever has a colour of its own covers it.
        final stack = tester.widget<Stack>(
          find.ancestor(of: find.byType(PaperFall), matching: find.byType(Stack)).first,
        );
        expect(stack.children.first, isA<PaperFall>());
        final bare = [
          for (final element in find.byType(PaperClear).evaluate())
            _rectOf(element.renderObject! as RenderBox),
        ];
        // The three names of the podium with their totals, and the way home.
        expect(bare, hasLength(game == GameType.tarneeb ? 1 : 4));
        var seen = 0;
        for (var t = Duration.zero; t < MatchEndTimes.total(won: true); t += frame) {
          await tester.pump(frame);
          for (final piece in _pieces(tester, paper)) {
            seen++;
            for (final rect in bare) {
              expect(rect.overlaps(piece), isFalse, reason: 'at $t');
            }
          }
        }
        expect(seen, greaterThan(1000));
      });

      testWidgets('the way on works from the first frame, and nothing goes on ticking', (
        tester,
      ) async {
        final (table, round) = await open(tester, game);
        await table.send(endOf(round, won: true));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(find.byKey(const Key('match-back-home')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.byType(ResultsView), findsNothing);
        await tester.pumpAndSettle();
        expect(tester.binding.transientCallbackCount, 0);
      });

      testWidgets('opened later, or caught up with, the end is not played', (tester) async {
        final (table, round) = await open(tester, game);
        final server = table.backend.match;
        // It ended while the connection was down.
        server.socket!.serverDisconnect();
        await tester.pump(frame);
        server.views[matchId] = endOf(round, won: true);
        await tester.pump(const Duration(seconds: 2));
        await tester.pump();
        await tester.pump();
        await tester.pump(frame);
        expect(find.byType(ResultsView), findsOneWidget);
        expect(paper, findsNothing);
        expectStill(tester, game, won: true, reason: 'reconnected');

        await tester.pumpAndSettle();
        table.container.read(routerProvider).go(AppRoutes.home);
        await tester.pumpAndSettle();
        table.container.read(routerProvider).go(AppRoutes.match(matchId));
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(paper, findsNothing);
        expectStill(tester, game, won: true, reason: 'opened later');
        await tester.pumpAndSettle();
      });

      testWidgets('several moves at once show the end as it is', (tester) async {
        final (table, round) = await open(tester, game);
        round.version++;
        await table.send(endOf(round, won: true));
        expect(paper, findsNothing);
        expectStill(tester, game, won: true);
      });

      testWidgets('ended while the app was hidden, it is not played', (tester) async {
        final (table, round) = await open(tester, game);
        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        await table.send(endOf(round, won: true));
        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        await tester.pump(frame);
        expect(paper, findsNothing);
        expectStill(tester, game, won: true);
      });

      for (final after in const [50, 200, 500, 900, 1700]) {
        testWidgets('hiding the app after $after ms ends it', (tester) async {
          final (table, round) = await open(tester, game);
          await table.send(endOf(round, won: true));
          await tester.pump(Duration(milliseconds: after));
          tester.binding
            ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
            ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
            ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
            ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          await tester.pump();
          expectStill(tester, game, won: true);
        });
      }

      testWidgets('a view that is only caught up with ends it', (tester) async {
        final (table, round) = await open(tester, game);
        final end = endOf(round, won: true);
        await table.send(end);
        await tester.pump(const Duration(milliseconds: 100));
        // The server says the same again after the connection was lost for a moment.
        table.backend.match.socket!.serverDisconnect();
        await table.send(end);
        expectStill(tester, game, won: true);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
      });

      testWidgets('reduced motion: the results at once', (tester) async {
        reduceMotion(tester);
        final (table, round) = await open(tester, game);
        await table.send(endOf(round, won: true));
        expectStill(tester, game, won: true);
        await tester.pump(const Duration(milliseconds: 500));
        expectStill(tester, game, won: true);
      });

      testWidgets('a screen reader hears the final totals and the title at once', (tester) async {
        final handle = tester.ensureSemantics();
        final (table, round) = await open(tester, game);
        await table.send(endOf(round, won: true));
        final l10n = lookupAppLocalizations(const Locale('en'));
        final you =
            game == GameType.tarneeb
                ? '33'
                : l10n.resultsNameTotal(l10n.tableYou, ltrIsolate('49'));
        expect(find.bySemanticsLabel(RegExp('(^|\n)$you(\$|\n)')), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            RegExp(game == GameType.tarneeb ? l10n.tarneebYourTeamWon : l10n.resultsYouWon),
          ),
          findsOneWidget,
        );
        await tester.pumpAndSettle();
        handle.dispose();
      });
    });
  }

  for (final game in [GameType.estimation, GameType.tarneeb]) {
    testWidgets('${game.name}: on a wide window the results are as wide as the table', (
      tester,
    ) async {
      const size = Size(2000, 1000);
      final (table, round) = await open(tester, game, size: size);
      await table.send(endOf(round, won: true));
      await tester.pumpAndSettle();
      final column = tester.getRect(find.byKey(const Key('match-back-home')));
      expect(column.width, ScoreFelt.maxWidth);
      expect(column.center.dx, size.width / 2);
      // The paper still falls over the whole window, and the wheel scrolls from anywhere in it.
      expect(tester.getSize(paper).width, size.width);
      final page = find.ancestor(
        of: find.byKey(const Key('match-back-home')),
        matching: find.byType(SingleChildScrollView),
      );
      expect(tester.getSize(page).width, size.width);
    });
  }

  testWidgets('Estimation: who shares the first place is a winner too', (tester) async {
    final (table, round) = await open(tester, GameType.estimation);
    await table.send(round.endMatch(totals: const [30, 12, 30, 5], lastRound: const [10, 0, 5, 5]));
    expect(paper, findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('Tarneeb: the partner of the best player wins with them', (tester) async {
    final (table, round) = await open(tester, GameType.tarneeb);
    await table.send(round.endMatch(totals: const [12, 31], lastRound: const [0, 8]));
    expect(paper, findsNothing, reason: 'the other team');
    await tester.pumpAndSettle();
  });

  testWidgets('the falling paper repaints neither the table nor the results', (tester) async {
    final (table, round) = await open(tester, GameType.tarneeb);
    await table.send(endOf(round, won: true));
    await tester.pump(MatchEndTimes.countFrom + MatchEndTimes.count + frame * 2);
    RenderRepaintBoundary above(Finder of) => tester.renderObject<RenderRepaintBoundary>(
      find.ancestor(of: of, matching: find.byType(RepaintBoundary)).first,
    );
    final background = tester.renderObject<RenderRepaintBoundary>(
      find
          .descendant(of: find.byType(LookBackground), matching: find.byType(RepaintBoundary))
          .first,
    );
    int paints(RenderRepaintBoundary box) =>
        box.debugSymmetricPaintCount + box.debugAsymmetricPaintCount;
    final results = above(find.byKey(const Key('results-title')));
    final (table0, results0) = (paints(background), paints(results));
    for (var i = 0; i < 20; i++) {
      await tester.pump(frame);
    }
    expect(_pieces(tester, paper), isNotEmpty);
    expect(paints(background), table0);
    expect(paints(results), results0);
    await tester.pumpAndSettle();
  });

  test('each movement takes at most 300 ms but the paper, about 2 s; it tumbles slowly', () {
    expect(MatchEndTimes.title, lessThanOrEqualTo(const Duration(milliseconds: 300)));
    expect(MatchEndTimes.count, lessThanOrEqualTo(const Duration(milliseconds: 300)));
    expect(MatchEndTimes.paper, const Duration(seconds: 2));
    for (final piece in PaperPiece.make(math.Random(1))) {
      // Turning one side after the other to the eye: |cos| twice a turn.
      expect(piece.flip / math.pi, lessThan(3));
    }
  });
}

Rect _rectOf(RenderBox box) =>
    MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);

/// Where the paper is painted now, on the screen.
List<Rect> _pieces(WidgetTester tester, Finder paper) {
  final box = tester.renderObject<RenderCustomPaint>(paper);
  final canvas = _PaperCanvas();
  box.painter!.paint(canvas, box.size);
  final origin = box.localToGlobal(Offset.zero);
  return [for (final rect in canvas.rects) rect.shift(origin)];
}

/// Notes the rectangles drawn, as they land after the canvas's moves.
class _PaperCanvas implements Canvas {
  final rects = <Rect>[];
  Matrix4 _now = Matrix4.identity();

  @override
  void save() => _now = Matrix4.identity();

  @override
  void restore() {}

  @override
  void translate(double dx, double dy) => _now.translate(dx, dy);

  @override
  void rotate(double radians) => _now.rotateZ(radians);

  @override
  void scale(double sx, [double? sy]) => _now.scale(sx, sy ?? sx);

  @override
  void drawRect(Rect rect, Paint paint) => rects.add(MatrixUtils.transformRect(_now, rect));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
