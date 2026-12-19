import 'package:flutter/foundation.dart';

/// What happens when all four players pass (GAME_RULES §3.6).
enum AllPass {
  redeal('redeal'),
  dealerMustCall('dealerMustCall');

  const AllPass(this.wireValue);

  final String wireValue;

  static AllPass parse(Object? value) =>
      values.where((v) => v.wireValue == value).firstOrNull ?? AllPass.redeal;
}

/// GAME_RULES §6: every scoring number (`ScoringRulesSchema` in `packages/shared`).
@immutable
class ScoringRules {
  const ScoringRules({
    this.exactBase = 10,
    this.callerBonus = 10,
    this.withBonus = 10,
    this.dashMadeUnder = 33,
    this.dashMadeOver = 23,
    this.dashMissedUnder = 33,
    this.dashMissedOver = 23,
    this.dashCall = 50,
    this.onlyWinnerBonus = 10,
    this.onlyLoserPenalty = 10,
    this.bigCallThreshold = 8,
    this.bigCallMultiplier = 2,
  });

  factory ScoringRules.fromJson(Object? json) {
    if (json is! Map) return standard;
    int read(String key, int fallback) => (json[key] as num?)?.toInt() ?? fallback;
    return ScoringRules(
      exactBase: read('exactBase', standard.exactBase),
      callerBonus: read('callerBonus', standard.callerBonus),
      withBonus: read('withBonus', standard.withBonus),
      dashMadeUnder: read('dashMadeUnder', standard.dashMadeUnder),
      dashMadeOver: read('dashMadeOver', standard.dashMadeOver),
      dashMissedUnder: read('dashMissedUnder', standard.dashMissedUnder),
      dashMissedOver: read('dashMissedOver', standard.dashMissedOver),
      dashCall: read('dashCall', standard.dashCall),
      onlyWinnerBonus: read('onlyWinnerBonus', standard.onlyWinnerBonus),
      onlyLoserPenalty: read('onlyLoserPenalty', standard.onlyLoserPenalty),
      bigCallThreshold: read('bigCallThreshold', standard.bigCallThreshold),
      bigCallMultiplier: read('bigCallMultiplier', standard.bigCallMultiplier),
    );
  }

  /// The confirmed scoring table (LAM-53).
  static const standard = ScoringRules();

  /// Bounds of a scoring number.
  static const maxPoints = 1000;

  final int exactBase;
  final int callerBonus;
  final int withBonus;
  final int dashMadeUnder;
  final int dashMadeOver;
  final int dashMissedUnder;
  final int dashMissedOver;
  final int dashCall;
  final int onlyWinnerBonus;
  final int onlyLoserPenalty;
  final int bigCallThreshold;
  final int bigCallMultiplier;

  Map<String, int> toJson() => {
    'exactBase': exactBase,
    'callerBonus': callerBonus,
    'withBonus': withBonus,
    'dashMadeUnder': dashMadeUnder,
    'dashMadeOver': dashMadeOver,
    'dashMissedUnder': dashMissedUnder,
    'dashMissedOver': dashMissedOver,
    'dashCall': dashCall,
    'onlyWinnerBonus': onlyWinnerBonus,
    'onlyLoserPenalty': onlyLoserPenalty,
    'bigCallThreshold': bigCallThreshold,
    'bigCallMultiplier': bigCallMultiplier,
  };

  /// A copy with one number changed, by its JSON name.
  ScoringRules withValue(String key, int value) => ScoringRules.fromJson({...toJson(), key: value});

  @override
  bool operator ==(Object other) => other is ScoringRules && mapEquals(other.toJson(), toJson());

  @override
  int get hashCode => Object.hashAll(toJson().values);
}

/// The ⚙️ house rules a room plays with (LAM-68; `RoomRulesSchema` in `packages/shared`). The
/// host edits them in the lobby; a match keeps the rules it started with.
@immutable
class RoomRules {
  const RoomRules({
    this.rounds = 18,
    this.minCall = 4,
    this.dashCall = true,
    this.maxDashCallsPerRound = 2,
    this.turnSeconds = 30,
    this.allPass = AllPass.redeal,
    this.riskRule = true,
    this.scoring = ScoringRules.standard,
  });

  /// A room's rules as the API sends them. Fields missing from older rules are standard.
  factory RoomRules.fromJson(Object? json) {
    if (json is! Map) return standard;
    return RoomRules(
      rounds: (json['rounds'] as num?)?.toInt() ?? standard.rounds,
      minCall: (json['minCall'] as num?)?.toInt() ?? standard.minCall,
      dashCall: json['dashCall'] as bool? ?? standard.dashCall,
      maxDashCallsPerRound:
          (json['maxDashCallsPerRound'] as num?)?.toInt() ?? standard.maxDashCallsPerRound,
      turnSeconds: (json['turnSeconds'] as num?)?.toInt() ?? standard.turnSeconds,
      allPass: AllPass.parse(json['allPass']),
      riskRule: json['riskRule'] as bool? ?? standard.riskRule,
      scoring: ScoringRules.fromJson(json['scoring']),
    );
  }

  /// The rules as the match engine keeps them (a table's `config`).
  factory RoomRules.fromEngineConfig(Object? json) {
    if (json is! Map) return standard;
    final timeout = json['turnTimeoutMs'] as num?;
    return RoomRules.fromJson({
      ...json,
      'dashCall': json['dashCallEnabled'],
      'turnSeconds': timeout == null ? null : (timeout / 1000).round(),
    });
  }

  /// The standard rules confirmed in LAM-53.
  static const standard = RoomRules();

  static const minRounds = 1;
  static const maxRounds = 30;
  static const roundPresets = [9, 13, 18];
  static const minMinCall = 3;
  static const maxMinCall = 6;
  static const maxDashCalls = 3;
  static const turnSecondsOptions = [15, 30, 45, 60];

  final int rounds;
  final int minCall;
  final bool dashCall;
  final int maxDashCallsPerRound;
  final int turnSeconds;
  final AllPass allPass;
  final bool riskRule;
  final ScoringRules scoring;

  bool get isStandard => this == standard;

  Map<String, Object?> toJson() => {
    'rounds': rounds,
    'minCall': minCall,
    'dashCall': dashCall,
    'maxDashCallsPerRound': maxDashCallsPerRound,
    'turnSeconds': turnSeconds,
    'allPass': allPass.wireValue,
    'riskRule': riskRule,
    'scoring': scoring.toJson(),
  };

  RoomRules copyWith({
    int? rounds,
    int? minCall,
    bool? dashCall,
    int? maxDashCallsPerRound,
    int? turnSeconds,
    AllPass? allPass,
    bool? riskRule,
    ScoringRules? scoring,
  }) => RoomRules(
    rounds: rounds ?? this.rounds,
    minCall: minCall ?? this.minCall,
    dashCall: dashCall ?? this.dashCall,
    maxDashCallsPerRound: maxDashCallsPerRound ?? this.maxDashCallsPerRound,
    turnSeconds: turnSeconds ?? this.turnSeconds,
    allPass: allPass ?? this.allPass,
    riskRule: riskRule ?? this.riskRule,
    scoring: scoring ?? this.scoring,
  );

  @override
  bool operator ==(Object other) =>
      other is RoomRules &&
      other.rounds == rounds &&
      other.minCall == minCall &&
      other.dashCall == dashCall &&
      other.maxDashCallsPerRound == maxDashCallsPerRound &&
      other.turnSeconds == turnSeconds &&
      other.allPass == allPass &&
      other.riskRule == riskRule &&
      other.scoring == scoring;

  @override
  int get hashCode => Object.hash(
    rounds,
    minCall,
    dashCall,
    maxDashCallsPerRound,
    turnSeconds,
    allPass,
    riskRule,
    scoring,
  );
}

/// `GET` / `PUT` / `DELETE /me/default-rules`: the rules the player's new rooms start with, and
/// whether they are their own (false: the standard rules).
typedef DefaultRules = ({RoomRules rules, bool custom});
