import 'package:flutter/foundation.dart';
import 'package:lamma/core/games.dart';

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

/// The ⚙️ house rules of one game. The host edits them in the lobby; a match keeps the rules it
/// started with.
@immutable
sealed class GameRules {
  const GameRules();

  /// The rules of [game] as the API sends them.
  factory GameRules.fromJson(GameType game, Object? json) => switch (game) {
    GameType.estimation => RoomRules.fromJson(json),
    GameType.tarneeb => TarneebRules.fromJson(json),
    GameType.trix => TrixRules.fromJson(json),
  };

  static GameRules standardFor(GameType game) => switch (game) {
    GameType.estimation => RoomRules.standard,
    GameType.tarneeb => TarneebRules.standard,
    GameType.trix => TrixRules.standard,
  };

  GameType get gameType;

  bool get isStandard;

  /// Seconds per turn before the seat's bot plays.
  int get turnSeconds;

  Map<String, Object?> toJson();
}

/// Estimation's house rules (LAM-68; `RoomRulesSchema` in `packages/shared`).
final class RoomRules extends GameRules {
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

  @override
  final int turnSeconds;
  final AllPass allPass;
  final bool riskRule;
  final ScoringRules scoring;

  @override
  GameType get gameType => GameType.estimation;

  @override
  bool get isStandard => this == standard;

  @override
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

/// Tarneeb's house rules (LAM-75; `TarneebRulesSchema` in `packages/shared`). The rules with one
/// confirmed option (TARNEEB_RULES §9: redeal, no Sans, any first lead) are sent, never chosen.
final class TarneebRules extends GameRules {
  const TarneebRules({
    this.targetScore = 31,
    this.minBid = 7,
    this.turnSeconds = 30,
    this.kabootMade = 26,
    this.kabootMissed = 26,
  });

  factory TarneebRules.fromJson(Object? json) {
    if (json is! Map) return standard;
    final scoring = json['scoring'] is Map ? json['scoring'] as Map : const <Object?, Object?>{};
    int read(Map<Object?, Object?> from, String key, int fallback) =>
        (from[key] as num?)?.toInt() ?? fallback;
    return TarneebRules(
      targetScore: read(json, 'targetScore', standard.targetScore),
      minBid: read(json, 'minBid', standard.minBid),
      turnSeconds: read(json, 'turnSeconds', standard.turnSeconds),
      kabootMade: read(scoring, 'kabootMade', standard.kabootMade),
      kabootMissed: read(scoring, 'kabootMissed', standard.kabootMissed),
    );
  }

  /// The rules as the match engine keeps them (a table's `config`).
  factory TarneebRules.fromEngineConfig(Object? json) {
    if (json is! Map) return standard;
    final timeout = json['turnTimeoutMs'] as num?;
    return TarneebRules.fromJson({
      ...json,
      'turnSeconds': timeout == null ? null : (timeout / 1000).round(),
    });
  }

  /// The rules confirmed in TARNEEB_RULES §9.
  static const standard = TarneebRules();

  static const minTargetScore = 10;
  static const maxTargetScore = 100;
  static const targetPresets = [31, 41, 61];
  static const minMinBid = 5;
  static const maxMinBid = 9;

  /// TARNEEB_RULES §7: the match ends once a team reaches this.
  final int targetScore;

  /// TARNEEB_RULES §3.1.
  final int minBid;

  @override
  final int turnSeconds;

  /// TARNEEB_RULES §6: a bid of 13 made (`+`) or missed (`−`).
  final int kabootMade;
  final int kabootMissed;

  @override
  GameType get gameType => GameType.tarneeb;

  @override
  bool get isStandard => this == standard;

  @override
  Map<String, Object?> toJson() => {
    'targetScore': targetScore,
    'minBid': minBid,
    'turnSeconds': turnSeconds,
    'allPass': 'redeal',
    'sansAllowed': false,
    'firstLead': 'anyCard',
    'scoring': {'kabootMade': kabootMade, 'kabootMissed': kabootMissed},
  };

  TarneebRules copyWith({
    int? targetScore,
    int? minBid,
    int? turnSeconds,
    int? kabootMade,
    int? kabootMissed,
  }) => TarneebRules(
    targetScore: targetScore ?? this.targetScore,
    minBid: minBid ?? this.minBid,
    turnSeconds: turnSeconds ?? this.turnSeconds,
    kabootMade: kabootMade ?? this.kabootMade,
    kabootMissed: kabootMissed ?? this.kabootMissed,
  );

  @override
  bool operator ==(Object other) =>
      other is TarneebRules &&
      other.targetScore == targetScore &&
      other.minBid == minBid &&
      other.turnSeconds == turnSeconds &&
      other.kabootMade == kabootMade &&
      other.kabootMissed == kabootMissed;

  @override
  int get hashCode => Object.hash(targetScore, minBid, turnSeconds, kabootMade, kabootMissed);
}

/// Trix's house rules (LAM-95; `TrixRulesSchema` in `packages/shared`).
final class TrixRules extends GameRules {
  const TrixRules({this.complex = false, this.doubling = true, this.turnSeconds = 30});

  factory TrixRules.fromJson(Object? json) {
    if (json is! Map) return standard;
    return TrixRules(
      complex: json['complex'] as bool? ?? standard.complex,
      doubling: json['doubling'] as bool? ?? standard.doubling,
      turnSeconds: (json['turnSeconds'] as num?)?.toInt() ?? standard.turnSeconds,
    );
  }

  /// The rules as the match engine keeps them (a table's `config`).
  factory TrixRules.fromEngineConfig(Object? json) {
    if (json is! Map) return standard;
    final timeout = json['turnTimeoutMs'] as num?;
    return TrixRules.fromJson({
      ...json,
      'turnSeconds': timeout == null ? null : (timeout / 1000).round(),
    });
  }

  /// Solo Trix with doubling, confirmed on 2027-01-01.
  static const standard = TrixRules();

  /// TRIX_RULES §7: Trix Complex, two games a kingdom (8 rounds) instead of five (20).
  final bool complex;

  /// TRIX_RULES §6: the K♥ and the queens may be doubled.
  final bool doubling;

  @override
  final int turnSeconds;

  /// Rounds in a match: four kingdoms of five games, or of two in Complex.
  int get rounds => complex ? 8 : 20;

  @override
  GameType get gameType => GameType.trix;

  @override
  bool get isStandard => this == standard;

  @override
  Map<String, Object?> toJson() => {
    'complex': complex,
    'doubling': doubling,
    'turnSeconds': turnSeconds,
  };

  TrixRules copyWith({bool? complex, bool? doubling, int? turnSeconds}) => TrixRules(
    complex: complex ?? this.complex,
    doubling: doubling ?? this.doubling,
    turnSeconds: turnSeconds ?? this.turnSeconds,
  );

  @override
  bool operator ==(Object other) =>
      other is TrixRules &&
      other.complex == complex &&
      other.doubling == doubling &&
      other.turnSeconds == turnSeconds;

  @override
  int get hashCode => Object.hash(complex, doubling, turnSeconds);
}

/// `GET` / `PUT` / `DELETE /me/default-rules`: the rules the player's new rooms start with, and
/// whether they are their own (false: the standard rules).
typedef DefaultRules = ({GameRules rules, bool custom});
