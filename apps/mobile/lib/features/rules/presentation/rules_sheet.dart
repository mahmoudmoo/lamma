import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/rules/data/rules_api.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';

/// Saves edited rules; [asDefault] when the player also keeps them as their own default.
typedef RulesSaver = Future<void> Function(GameRules rules, {required bool asDefault});

/// "18 rounds · min call 4 · Dash Call ✓", "to 31 · min bid 7": the rules at a glance.
String rulesSummary(AppLocalizations l10n, GameRules rules) => switch (rules) {
  RoomRules() => [
    l10n.rulesSummaryRounds(rules.rounds),
    l10n.rulesSummaryMinCall(rules.minCall),
    if (rules.dashCall) l10n.rulesSummaryDashOn else l10n.rulesSummaryDashOff,
  ],
  TarneebRules() => [
    l10n.rulesSummaryTarget(rules.targetScore),
    l10n.rulesSummaryMinBid(rules.minBid),
  ],
  TrixRules() => [
    if (rules.complex) l10n.rulesSummaryComplex else l10n.rulesSummarySolo,
    if (rules.doubling) l10n.rulesSummaryDoubling,
  ],
}.join(' · ');

/// The message for a failed save. Branches on the code, never on the message.
String rulesFailureText(AppLocalizations l10n, Object? error) {
  final code = error is AppFailure ? error.code : AppErrorCode.unknown;
  return switch (code) {
    AppErrorCode.network => l10n.errorNetwork,
    _ => l10n.errorGeneric,
  };
}

/// Shows [rules] in a sheet: to edit when [onSave] is given, else to read. [offerDefault] adds
/// "Save as my default"; [note] says who may change them.
Future<void> showRulesSheet(
  BuildContext context, {
  required GameRules rules,
  RulesSaver? onSave,
  bool offerDefault = false,
  String? note,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: LammaColors.ground,
  builder: (_) => RulesSheet(rules: rules, onSave: onSave, offerDefault: offerDefault, note: note),
);

/// The player's own default rules of [game] (Profile → "My group's rules"), loaded and saved over
/// REST.
Future<void> showDefaultRulesSheet(BuildContext context, {GameType game = GameType.estimation}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: LammaColors.ground,
      builder: (_) => _DefaultRulesSheet(game: game),
    );

class _DefaultRulesSheet extends ConsumerStatefulWidget {
  const _DefaultRulesSheet({required this.game});

  final GameType game;

  @override
  ConsumerState<_DefaultRulesSheet> createState() => _DefaultRulesSheetState();
}

class _DefaultRulesSheetState extends ConsumerState<_DefaultRulesSheet> {
  late Future<DefaultRules> _loading = _load();

  Future<DefaultRules> _load() => ref.read(rulesApiProvider).myDefault(widget.game);

  @override
  Widget build(BuildContext context) => FutureBuilder<DefaultRules>(
    future: _loading,
    builder: (context, snapshot) {
      final loaded = snapshot.data;
      if (loaded != null) {
        return RulesSheet(
          rules: loaded.rules,
          note: context.l10n.profileHouseRulesHint,
          onSave: (rules, {required asDefault}) async {
            final api = ref.read(rulesApiProvider);
            await (rules.isStandard ? api.resetDefault(rules.gameType) : api.saveDefault(rules));
          },
        );
      }
      return SizedBox(
        height: 200,
        child: Center(
          child:
              snapshot.hasError
                  ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(context.l10n.rulesLoadFailed, key: const Key('rules-load-failed')),
                      TextButton(
                        key: const Key('rules-retry'),
                        onPressed: () {
                          setState(() {
                            _loading = _load();
                          });
                        },
                        child: Text(context.l10n.rulesRetry),
                      ),
                    ],
                  )
                  : const CircularProgressIndicator(),
        ),
      );
    },
  );
}

class RulesSheet extends StatefulWidget {
  const RulesSheet({
    required this.rules,
    this.onSave,
    this.offerDefault = false,
    this.note,
    super.key,
  });

  final GameRules rules;
  final RulesSaver? onSave;
  final bool offerDefault;
  final String? note;

  @override
  State<RulesSheet> createState() => _RulesSheetState();
}

class _RulesSheetState extends State<RulesSheet> {
  late GameRules _rules = widget.rules;
  bool _asDefault = false;
  bool _saving = false;
  String? _error;

  bool get _editable => widget.onSave != null;

  Future<void> _save() async {
    final onSave = widget.onSave;
    if (onSave == null || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await onSave(_rules, asDefault: _asDefault);
      if (mounted) Navigator.of(context).pop();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = rulesFailureText(context.l10n, error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final note = widget.note;
    return SizedBox(
      key: const Key('rules-sheet'),
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.rulesTitle,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                RulesBadge(rules: _rules),
              ],
            ),
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 4),
              child: Text(
                note,
                key: const Key('rules-note'),
                style: const TextStyle(fontSize: 13, color: LammaColors.muted),
              ),
            ),
          Expanded(
            child: switch (_rules) {
              final RoomRules rules => RulesEditor(
                rules: rules,
                onChanged: _editable ? (next) => setState(() => _rules = next) : null,
              ),
              final TarneebRules rules => TarneebRulesEditor(
                rules: rules,
                onChanged: _editable ? (next) => setState(() => _rules = next) : null,
              ),
              final TrixRules rules => TrixRulesEditor(
                rules: rules,
                onChanged: _editable ? (next) => setState(() => _rules = next) : null,
              ),
            },
          ),
          if (_editable)
            DecoratedBox(
              decoration: const BoxDecoration(
                color: LammaColors.surface,
                border: Border(top: BorderSide(color: LammaColors.line)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            _error!,
                            key: const Key('rules-error'),
                            style: const TextStyle(fontSize: 13, color: LammaColors.redSuit),
                          ),
                        ),
                      if (widget.offerDefault)
                        SwitchListTile(
                          key: const Key('rules-save-default'),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(l10n.rulesSaveDefault),
                          value: _asDefault,
                          onChanged: (value) => setState(() => _asDefault = value),
                        ),
                      Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: TextButton(
                                key: const Key('rules-reset'),
                                onPressed:
                                    _rules.isStandard
                                        ? null
                                        : () => setState(
                                          () => _rules = GameRules.standardFor(_rules.gameType),
                                        ),
                                child: Text(l10n.rulesReset),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            key: const Key('rules-save'),
                            onPressed: _saving ? null : () => unawaited(_save()),
                            style: FilledButton.styleFrom(
                              backgroundColor: LammaColors.felt,
                              minimumSize: const Size(0, 48),
                            ),
                            child:
                                _saving
                                    ? const SizedBox.square(
                                      dimension: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                    : Text(l10n.rulesSave),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Standard rules" or "House rules".
class RulesBadge extends StatelessWidget {
  const RulesBadge({required this.rules, super.key});

  final GameRules rules;

  @override
  Widget build(BuildContext context) {
    final standard = rules.isStandard;
    return Container(
      key: const Key('rules-badge'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: standard ? LammaColors.surface : LammaColors.gold,
        border: standard ? Border.all(color: LammaColors.line) : null,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        standard ? context.l10n.rulesStandard : context.l10n.rulesHouse,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: LammaColors.ink),
      ),
    );
  }
}

/// Every rule, grouped as GAME_RULES groups them. Read-only when [onChanged] is null.
class RulesEditor extends StatelessWidget {
  const RulesEditor({required this.rules, this.onChanged, super.key});

  final RoomRules rules;
  final ValueChanged<RoomRules>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final change = onChanged;
    final scoring = rules.scoring;
    ValueChanged<int>? points(String key) =>
        change == null
            ? null
            : (value) => change(rules.copyWith(scoring: scoring.withValue(key, value)));
    _Stepper score(
      String key,
      String label,
      int value, {
      int min = 0,
      int max = ScoringRules.maxPoints,
    }) => _Stepper(
      field: key,
      label: label,
      value: value,
      min: min,
      max: max,
      onChanged: points(key),
    );
    // Every row is built (a short list), so any of them can be scrolled to.
    return SingleChildScrollView(
      key: const Key('rules-list'),
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Section(l10n.rulesSectionMatch),
          _Stepper(
            field: 'rounds',
            label: l10n.rulesRounds,
            value: rules.rounds,
            min: RoomRules.minRounds,
            max: RoomRules.maxRounds,
            onChanged: change == null ? null : (v) => change(rules.copyWith(rounds: v)),
          ),
          if (change != null)
            Wrap(
              spacing: 8,
              children: [
                for (final preset in RoomRules.roundPresets)
                  ChoiceChip(
                    key: ValueKey('rules-rounds-preset-$preset'),
                    label: Text('$preset'),
                    selected: rules.rounds == preset,
                    onSelected: (_) => change(rules.copyWith(rounds: preset)),
                  ),
              ],
            ),
          _Choice<int>(
            field: 'turn',
            label: l10n.rulesTurnTimer,
            value: rules.turnSeconds,
            options: {for (final s in RoomRules.turnSecondsOptions) s: l10n.rulesSeconds(s)},
            onChanged: change == null ? null : (v) => change(rules.copyWith(turnSeconds: v)),
          ),
          _Section(l10n.rulesSectionCall),
          _Stepper(
            field: 'minCall',
            label: l10n.rulesMinCall,
            value: rules.minCall,
            min: RoomRules.minMinCall,
            max: RoomRules.maxMinCall,
            onChanged: change == null ? null : (v) => change(rules.copyWith(minCall: v)),
          ),
          _Toggle(
            field: 'dashCall',
            label: l10n.rulesDashCall,
            value: rules.dashCall,
            onChanged: change == null ? null : (v) => change(rules.copyWith(dashCall: v)),
          ),
          if (rules.dashCall)
            _Stepper(
              field: 'maxDash',
              label: l10n.rulesMaxDash,
              value: rules.maxDashCallsPerRound,
              min: 1,
              max: RoomRules.maxDashCalls,
              onChanged:
                  change == null ? null : (v) => change(rules.copyWith(maxDashCallsPerRound: v)),
            ),
          _Choice<AllPass>(
            field: 'allPass',
            label: l10n.rulesAllPass,
            value: rules.allPass,
            options: {
              AllPass.redeal: l10n.rulesAllPassRedeal,
              AllPass.dealerMustCall: l10n.rulesAllPassDealer,
            },
            onChanged: change == null ? null : (v) => change(rules.copyWith(allPass: v)),
          ),
          _Section(l10n.rulesSectionEstimation),
          _Toggle(
            field: 'riskRule',
            label: l10n.rulesRiskRule,
            value: rules.riskRule,
            onChanged: change == null ? null : (v) => change(rules.copyWith(riskRule: v)),
          ),
          _Section(l10n.rulesSectionScoring),
          score('exactBase', l10n.rulesExactBase, scoring.exactBase),
          score('callerBonus', l10n.rulesCallerBonus, scoring.callerBonus),
          score('withBonus', l10n.rulesWithBonus, scoring.withBonus),
          score('dashMadeUnder', l10n.rulesDashMadeUnder, scoring.dashMadeUnder),
          score('dashMadeOver', l10n.rulesDashMadeOver, scoring.dashMadeOver),
          score('dashMissedUnder', l10n.rulesDashMissedUnder, scoring.dashMissedUnder),
          score('dashMissedOver', l10n.rulesDashMissedOver, scoring.dashMissedOver),
          score('dashCall', l10n.rulesDashCallPoints, scoring.dashCall),
          score('onlyWinnerBonus', l10n.rulesOnlyWinner, scoring.onlyWinnerBonus),
          score('onlyLoserPenalty', l10n.rulesOnlyLoser, scoring.onlyLoserPenalty),
          score(
            'bigCallThreshold',
            l10n.rulesBigCallFrom,
            scoring.bigCallThreshold,
            min: 1,
            max: 13,
          ),
          score(
            'bigCallMultiplier',
            l10n.rulesBigCallTimes,
            scoring.bigCallMultiplier,
            min: 1,
            max: 4,
          ),
        ],
      ),
    );
  }
}

/// Every Tarneeb rule (TARNEEB_RULES): the numbers a host can change, then the confirmed ones
/// everyone plays by. Read-only when [onChanged] is null.
class TarneebRulesEditor extends StatelessWidget {
  const TarneebRulesEditor({required this.rules, this.onChanged, super.key});

  final TarneebRules rules;
  final ValueChanged<TarneebRules>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final change = onChanged;
    _Stepper stepper(
      String field,
      String label,
      int value,
      TarneebRules Function(int value) apply, {
      required int min,
      required int max,
    }) => _Stepper(
      field: field,
      label: label,
      value: value,
      min: min,
      max: max,
      onChanged: change == null ? null : (v) => change(apply(v)),
    );
    return SingleChildScrollView(
      key: const Key('rules-list'),
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Section(l10n.rulesSectionMatch),
          stepper(
            'targetScore',
            l10n.rulesTargetScore,
            rules.targetScore,
            (v) => rules.copyWith(targetScore: v),
            min: TarneebRules.minTargetScore,
            max: TarneebRules.maxTargetScore,
          ),
          if (change != null)
            Wrap(
              spacing: 8,
              children: [
                for (final preset in TarneebRules.targetPresets)
                  ChoiceChip(
                    key: ValueKey('rules-target-preset-$preset'),
                    label: Text('$preset'),
                    selected: rules.targetScore == preset,
                    onSelected: (_) => change(rules.copyWith(targetScore: preset)),
                  ),
              ],
            ),
          _Choice<int>(
            field: 'turn',
            label: l10n.rulesTurnTimer,
            value: rules.turnSeconds,
            options: {for (final s in RoomRules.turnSecondsOptions) s: l10n.rulesSeconds(s)},
            onChanged: change == null ? null : (v) => change(rules.copyWith(turnSeconds: v)),
          ),
          _Section(l10n.rulesSectionBidding),
          stepper(
            'minBid',
            l10n.rulesMinBid,
            rules.minBid,
            (v) => rules.copyWith(minBid: v),
            min: TarneebRules.minMinBid,
            max: TarneebRules.maxMinBid,
          ),
          _Section(l10n.rulesSectionScoring),
          stepper(
            'kabootMade',
            l10n.rulesKabootMade,
            rules.kabootMade,
            (v) => rules.copyWith(kabootMade: v),
            min: 1,
            max: ScoringRules.maxPoints,
          ),
          stepper(
            'kabootMissed',
            l10n.rulesKabootMissed,
            rules.kabootMissed,
            (v) => rules.copyWith(kabootMissed: v),
            min: 0,
            max: ScoringRules.maxPoints,
          ),
          _Section(l10n.rulesSectionFixed),
          for (final fixed in [
            l10n.rulesTarneebRedeal,
            l10n.rulesTarneebNoSans,
            l10n.rulesTarneebFirstLead,
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(fixed, style: const TextStyle(fontSize: 14)),
            ),
        ],
      ),
    );
  }
}

/// Every Trix rule (TRIX_RULES): solo or Complex, doubling, and the timer. Read-only when
/// [onChanged] is null.
class TrixRulesEditor extends StatelessWidget {
  const TrixRulesEditor({required this.rules, this.onChanged, super.key});

  final TrixRules rules;
  final ValueChanged<TrixRules>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final change = onChanged;
    return SingleChildScrollView(
      key: const Key('rules-list'),
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Section(l10n.rulesSectionMatch),
          _Toggle(
            field: 'complex',
            label: l10n.rulesTrixComplex,
            value: rules.complex,
            onChanged: change == null ? null : (v) => change(rules.copyWith(complex: v)),
          ),
          Text(
            rules.complex ? l10n.rulesTrixComplexOn : l10n.rulesTrixComplexOff,
            key: const Key('rules-complex-hint'),
            style: const TextStyle(fontSize: 13, color: LammaColors.muted),
          ),
          _Choice<int>(
            field: 'turn',
            label: l10n.rulesTurnTimer,
            value: rules.turnSeconds,
            options: {for (final s in RoomRules.turnSecondsOptions) s: l10n.rulesSeconds(s)},
            onChanged: change == null ? null : (v) => change(rules.copyWith(turnSeconds: v)),
          ),
          _Section(l10n.rulesSectionScoring),
          _Toggle(
            field: 'doubling',
            label: l10n.rulesTrixDoubling,
            value: rules.doubling,
            onChanged: change == null ? null : (v) => change(rules.copyWith(doubling: v)),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 4),
    child: Semantics(
      header: true,
      child: Text(
        title,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: LammaColors.felt),
      ),
    ),
  );
}

/// A whole number with − and + (or just the number, read-only).
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.field,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String field;
  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final change = onChanged;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
          if (change != null)
            IconButton(
              key: ValueKey('rules-$field-minus'),
              tooltip: l10n.rulesDecrease(label),
              onPressed: value > min ? () => change(value - 1) : null,
              icon: const Icon(Icons.remove_circle_outline),
            ),
          SizedBox(
            width: 44,
            child: Text(
              '$value',
              key: ValueKey('rules-$field-value'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          if (change != null)
            IconButton(
              key: ValueKey('rules-$field-plus'),
              tooltip: l10n.rulesIncrease(label),
              onPressed: value < max ? () => change(value + 1) : null,
              icon: const Icon(Icons.add_circle_outline),
            ),
        ],
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.field,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String field;
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    key: ValueKey('rules-$field'),
    contentPadding: EdgeInsets.zero,
    title: Text(label, style: const TextStyle(fontSize: 14)),
    value: value,
    onChanged: onChanged,
  );
}

/// One of a few options: chips to pick from, or the chosen one's name when read-only.
class _Choice<T> extends StatelessWidget {
  const _Choice({
    required this.field,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String field;
  final String label;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
              if (change == null)
                Text(
                  options[value] ?? '',
                  key: ValueKey('rules-$field-value'),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
            ],
          ),
          if (change != null) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final MapEntry(key: option, value: name) in options.entries)
                  ChoiceChip(
                    key: ValueKey('rules-$field-$option'),
                    label: Text(name),
                    selected: option == value,
                    onSelected: (_) => change(option),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// "Rules": opens the rules a match was played by, to read.
class RulesLink extends StatelessWidget {
  const RulesLink({required this.rules, this.onDark = false, super.key});

  /// Null when they can't be read.
  final GameRules? rules;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rules = this.rules;
    return TextButton.icon(
      key: const Key('rules-link'),
      onPressed:
          () =>
              rules == null
                  ? ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(l10n.rulesUnknown)))
                  : unawaited(showRulesSheet(context, rules: rules)),
      style: TextButton.styleFrom(foregroundColor: onDark ? Colors.white : LammaColors.felt),
      icon: const Icon(Icons.rule_rounded, size: 18),
      label: Text(l10n.rulesLink),
    );
  }
}
