import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';
import 'package:lamma/features/rules/presentation/rules_sheet.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../friends/friends_test_helpers.dart';

void main() {
  group('models', () {
    test('rules read the API, older rules fill in the standard values', () {
      expect(RoomRules.fromJson(null), RoomRules.standard);
      final old = RoomRules.fromJson(const {
        'rounds': 13,
        'minCall': 5,
        'dashCall': false,
        'maxDashCallsPerRound': 1,
        'turnSeconds': 45,
      });
      expect(old.rounds, 13);
      expect(old.allPass, AllPass.redeal);
      expect(old.riskRule, isTrue);
      expect(old.scoring, ScoringRules.standard);
      final custom = old.copyWith(
        allPass: AllPass.dealerMustCall,
        riskRule: false,
        scoring: ScoringRules.standard.withValue('dashCall', 70),
      );
      expect(RoomRules.fromJson(custom.toJson()), custom);
      expect(custom.hashCode, RoomRules.fromJson(custom.toJson()).hashCode);
      expect(custom.isStandard, isFalse);
      expect(RoomRules.standard.isStandard, isTrue);
      expect(AllPass.parse('nope'), AllPass.redeal);
      expect(ScoringRules.fromJson('x'), ScoringRules.standard);
    });

    test('the table reads the rules from the engine config', () {
      final rules = RoomRules.fromEngineConfig(const {
        'rounds': 9,
        'minCall': 3,
        'dashCallEnabled': false,
        'maxDashCallsPerRound': 1,
        'allPass': 'dealerMustCall',
        'riskRule': false,
        'turnTimeoutMs': 15000,
      });
      expect(rules.dashCall, isFalse);
      expect(rules.turnSeconds, 15);
      expect(rules.allPass, AllPass.dealerMustCall);
      expect(RoomRules.fromEngineConfig(null), RoomRules.standard);
    });

    test('summary and failures', () {
      final l10n = lookupAppLocalizations(const Locale('en'));
      expect(
        rulesSummary(l10n, RoomRules.standard),
        '${l10n.rulesSummaryRounds(18)} · ${l10n.rulesSummaryMinCall(4)} · ${l10n.rulesSummaryDashOn}',
      );
      expect(
        rulesSummary(l10n, const RoomRules(dashCall: false)),
        endsWith(l10n.rulesSummaryDashOff),
      );
      expect(
        rulesFailureText(l10n, const AppFailure(code: AppErrorCode.network)),
        l10n.errorNetwork,
      );
      expect(rulesFailureText(l10n, 'boom'), l10n.errorGeneric);
    });
  });

  for (final locale in const [Locale('en'), Locale('ar')]) {
    final l10n = lookupAppLocalizations(locale);

    group('House rules (${locale.languageCode})', () {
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
      });

      Future<void> openLobby(WidgetTester tester, String email) async {
        tester.view.physicalSize = const Size(412, 915) * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final container = await pumpSignedIn(
          tester,
          backend: backend,
          email: email,
          locale: locale,
        );
        container.read(routerProvider).go(AppRoutes.room(roomId));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('lobby-rules')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
      }

      Future<void> openRules(WidgetTester tester) async {
        await tester.tap(find.byKey(const Key('lobby-rules')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('rules-sheet')), findsOneWidget);
      }

      Future<void> tapRule(WidgetTester tester, String key) async {
        final rule = find.byKey(Key(key));
        await tester.ensureVisible(rule);
        await tester.pumpAndSettle();
        await tester.tap(rule);
        await tester.pumpAndSettle();
      }

      String value(WidgetTester tester, String field) =>
          tester.widget<Text>(find.byKey(Key('rules-$field-value'))).data!;

      testWidgets('the host changes the rules: everyone sees them, Ready is cleared', (
        tester,
      ) async {
        roomId = backend.rooms.openRoomAs(sara);
        backend.rooms
          ..joinAs(nour, roomId)
          ..readyAs(nour);
        await openLobby(tester, 'sara@lamma.example');
        expect(find.text(rulesSummary(l10n, RoomRules.standard)), findsOneWidget);
        await openRules(tester);
        expect(find.text(l10n.rulesClearsReady), findsOneWidget);
        expect(tester.widget<TextButton>(find.byKey(const Key('rules-reset'))).onPressed, isNull);

        await tapRule(tester, 'rules-rounds-preset-9');
        await tapRule(tester, 'rules-minCall-minus');
        await tapRule(tester, 'rules-turn-45');
        await tapRule(tester, 'rules-allPass-${AllPass.dealerMustCall}');
        await tapRule(tester, 'rules-dashCall');
        expect(find.byKey(const Key('rules-maxDash-value')), findsNothing);
        await tapRule(tester, 'rules-riskRule');
        await tapRule(tester, 'rules-dashCall-plus');
        await tapRule(tester, 'rules-bigCallMultiplier-plus');
        expect(value(tester, 'rounds'), '9');
        expect(value(tester, 'minCall'), '3');
        expect(value(tester, 'dashCall'), '51');
        expect(find.text(l10n.rulesHouse), findsOneWidget);

        await tester.tap(find.byKey(const Key('rules-save')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('rules-sheet')), findsNothing);

        final saved = backend.rooms.lobby(roomId).rules as RoomRules;
        expect(saved.rounds, 9);
        expect(saved.minCall, 3);
        expect(saved.turnSeconds, 45);
        expect(saved.allPass, AllPass.dealerMustCall);
        expect(saved.dashCall, isFalse);
        expect(saved.riskRule, isFalse);
        expect(saved.scoring.dashCall, 51);
        expect(saved.scoring.bigCallMultiplier, 3);
        expect(backend.rules.defaults, isEmpty);
        expect(find.text(rulesSummary(l10n, saved)), findsOneWidget);
        expect(
          backend.rooms.lobby(roomId).players.firstWhere((p) => p.user.id == nour.id).ready,
          isFalse,
        );

        // Back to the standard rules, kept as the host's default this time.
        await openRules(tester);
        await tester.tap(find.byKey(const Key('rules-reset')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.rulesStandard), findsWidgets);
        await tester.tap(find.byKey(const Key('rules-save-default')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('rules-save')));
        await tester.pumpAndSettle();
        expect(backend.rooms.lobby(roomId).rules, RoomRules.standard);
        expect(backend.rules.defaults[sara.id], RoomRules.standard);
      });

      testWidgets('a refused save says so and keeps the sheet', (tester) async {
        roomId = backend.rooms.openRoomAs(sara);
        await openLobby(tester, 'sara@lamma.example');
        await openRules(tester);
        await tapRule(tester, 'rules-rounds-plus');
        backend.rooms.failNext = AppErrorCode.network;
        await tester.tap(find.byKey(const Key('rules-save')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('rules-error')), findsOneWidget);
        expect(find.byKey(const Key('rules-sheet')), findsOneWidget);
      });

      testWidgets('a guest reads the rules and can change nothing', (tester) async {
        roomId = backend.rooms.openRoomAs(sara);
        backend.rooms.joinAs(nour, roomId);
        backend.rooms.rooms[roomId]!.rules = const RoomRules(rounds: 13, turnSeconds: 60);
        await openLobby(tester, 'nour@lamma.example');
        await openRules(tester);
        expect(find.text(l10n.rulesHostOnly), findsOneWidget);
        expect(find.byKey(const Key('rules-save')), findsNothing);
        expect(find.byKey(const Key('rules-rounds-plus')), findsNothing);
        expect(value(tester, 'rounds'), '13');
        expect(value(tester, 'turn'), l10n.rulesSeconds(60));
        expect(
          tester.widget<SwitchListTile>(find.byKey(const Key('rules-dashCall'))).onChanged,
          isNull,
        );
      });

      testWidgets('a new room starts with the host’s default', (tester) async {
        backend.rules.defaults[sara.id] = const RoomRules(rounds: 9);
        roomId = backend.rooms.openRoomAs(sara);
        await openLobby(tester, 'sara@lamma.example');
        expect(find.text(rulesSummary(l10n, const RoomRules(rounds: 9))), findsOneWidget);
        expect(find.text(l10n.rulesHouse), findsOneWidget);
      });

      testWidgets('my group’s rules, from the profile', (tester) async {
        tester.view.physicalSize = const Size(412, 915) * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final container = await pumpSignedIn(
          tester,
          backend: backend,
          email: 'sara@lamma.example',
          locale: locale,
        );
        container.read(routerProvider).go(AppRoutes.profile);
        await tester.pumpAndSettle();

        backend.rules.failNext = const AppFailure(code: AppErrorCode.network);
        await tester.tap(find.byKey(const Key('profile-house-rules')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('game-ESTIMATION')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('rules-load-failed')), findsOneWidget);
        await tester.tap(find.byKey(const Key('rules-retry')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.profileHouseRulesHint), findsOneWidget);
        expect(find.byKey(const Key('rules-save-default')), findsNothing);

        await tapRule(tester, 'rules-rounds-preset-13');
        await tester.tap(find.byKey(const Key('rules-save')));
        await tester.pumpAndSettle();
        expect(backend.rules.defaults[sara.id]?.rounds, 13);

        await tester.tap(find.byKey(const Key('profile-house-rules')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('game-ESTIMATION')));
        await tester.pumpAndSettle();
        expect(value(tester, 'rounds'), '13');
        await tester.tap(find.byKey(const Key('rules-reset')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('rules-save')));
        await tester.pumpAndSettle();
        expect(backend.rules.defaults, isEmpty);
      });
    });
  }
}
