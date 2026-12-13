/// Strongly-typed representation of `EventConfig/current` in Firestore.
///
/// Centralizes all round-status and voting-availability rules so UI screens
/// and database streams share a single source of truth.
class EventConfig {
  final String eventType; // 'one_round' | 'two_round'
  final int round1TopN;
  final String round1Status; // 'open' | 'closed' | 'finished'
  final String round2Status; // 'pending' | 'open' | 'finished'
  final String round2ScoringMode; // 'judges_only' | 'both'
  final int round2JudgeCount;
  final bool round2FinalistsLocked;
  final String eventStatus; // 'active' | 'finished'

  const EventConfig({
    this.eventType = 'one_round',
    this.round1TopN = 5,
    this.round1Status = 'open',
    this.round2Status = 'pending',
    this.round2ScoringMode = 'judges_only',
    this.round2JudgeCount = 3,
    this.round2FinalistsLocked = false,
    this.eventStatus = 'active',
  });

  factory EventConfig.fromMap(Map<String, dynamic>? data) {
    final map = data ?? const <String, dynamic>{};
    return EventConfig(
      eventType: (map['eventType'] as String?) ?? 'one_round',
      round1TopN: (map['round1TopN'] as num?)?.toInt() ?? 5,
      round1Status: (map['round1Status'] as String?) ?? 'open',
      round2Status: (map['round2Status'] as String?) ?? 'pending',
      round2ScoringMode: (map['round2ScoringMode'] as String?) ?? 'judges_only',
      round2JudgeCount: (map['round2JudgeCount'] as num?)?.toInt() ?? 3,
      round2FinalistsLocked: (map['round2FinalistsLocked'] as bool?) ?? false,
      eventStatus: (map['eventStatus'] as String?) ?? 'active',
    );
  }

  Map<String, dynamic> toMap() => {
        'eventType': eventType,
        'round1TopN': round1TopN,
        'round1Status': round1Status,
        'round2Status': round2Status,
        'round2ScoringMode': round2ScoringMode,
        'round2JudgeCount': round2JudgeCount,
        'round2FinalistsLocked': round2FinalistsLocked,
        'eventStatus': eventStatus,
      };

  bool get isTwoRound => eventType == 'two_round';

  int get maxVotesPerCategory => isTwoRound ? 2 : 1;

  bool get isRound2PublicVoting =>
      round2Status == 'open' && round2ScoringMode == 'both';

  /// Returns `true` when voters are NOT allowed to cast a vote.
  bool get isVotingClosed {
    if (eventStatus == 'finished' || round2Status == 'finished') return true;
    if (round1Status == 'open') return false;
    if (isRound2PublicVoting) return false;
    return true;
  }
}
