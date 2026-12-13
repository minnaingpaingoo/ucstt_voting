import 'package:flutter_test/flutter_test.dart';
import 'package:ucstt_voting/models/event_config.dart';
import 'package:ucstt_voting/models/voting_models.dart';
import 'package:ucstt_voting/services/database.dart';

void main() {
  group('DatabaseMethods.generateUniqueCodes', () {
    test('generates exact count of unique 8-char alphanumeric codes', () {
      final codes = DatabaseMethods.generateUniqueCodes(500);
      expect(codes.length, 500);
      expect(codes.toSet().length, 500);
      final pattern = RegExp(r'^[A-Z0-9]{8}$');
      for (final code in codes) {
        expect(pattern.hasMatch(code), isTrue, reason: 'Invalid code: $code');
      }
    });

    test('returns empty list for non-positive counts', () {
      expect(DatabaseMethods.generateUniqueCodes(0), isEmpty);
      expect(DatabaseMethods.generateUniqueCodes(-5), isEmpty);
    });

    test('produces distinct batches on consecutive calls', () {
      final batchA = DatabaseMethods.generateUniqueCodes(20).toSet();
      final batchB = DatabaseMethods.generateUniqueCodes(20).toSet();
      expect(batchA.intersection(batchB), isEmpty);
    });
  });

  group('EventConfig voting state rules', () {
    test('default config is one_round and open', () {
      final cfg = EventConfig.fromMap(null);
      expect(cfg.isTwoRound, isFalse);
      expect(cfg.maxVotesPerCategory, 1);
      expect(cfg.isRound2PublicVoting, isFalse);
      expect(cfg.isVotingClosed, isFalse);
    });

    test('two_round allows 2 votes per category in Round 1', () {
      final cfg = EventConfig.fromMap({
        'eventType': 'two_round',
        'round1Status': 'open',
      });
      expect(cfg.isTwoRound, isTrue);
      expect(cfg.maxVotesPerCategory, 2);
      expect(cfg.isVotingClosed, isFalse);
    });

    test('voting is closed when Round 1 is closed and Round 2 is judges_only', () {
      final cfg = EventConfig.fromMap({
        'eventType': 'two_round',
        'round1Status': 'closed',
        'round2Status': 'open',
        'round2ScoringMode': 'judges_only',
      });
      expect(cfg.isRound2PublicVoting, isFalse);
      expect(cfg.isVotingClosed, isTrue);
    });

    test('voting is open for public Round 2 when mode is both', () {
      final cfg = EventConfig.fromMap({
        'eventType': 'two_round',
        'round1Status': 'finished',
        'round2Status': 'open',
        'round2ScoringMode': 'both',
      });
      expect(cfg.isRound2PublicVoting, isTrue);
      expect(cfg.isVotingClosed, isFalse);
    });

    test('voting is closed when event or Round 2 is finished', () {
      final finishedEvent = EventConfig.fromMap({
        'round1Status': 'open',
        'eventStatus': 'finished',
      });
      expect(finishedEvent.isVotingClosed, isTrue);

      final finishedR2 = EventConfig.fromMap({
        'round1Status': 'open',
        'round2Status': 'finished',
        'round2ScoringMode': 'both',
      });
      expect(finishedR2.isVotingClosed, isTrue);
    });
  });

  group('Voting models & sorting', () {
    test('naturalCodeSortKey orders numeric suffixes naturally', () {
      final codes = ['CO10', 'CO2', 'CO1', 'CO20'];
      codes.sort(
        (a, b) => naturalCodeSortKey(a).compareTo(naturalCodeSortKey(b)),
      );
      expect(codes, ['CO1', 'CO2', 'CO10', 'CO20']);
    });

    test('JudgeModel.fromMap handles both email and legacy Email keys', () {
      final lower = JudgeModel.fromMap('u1', {
        'name': 'Judge A',
        'email': 'a@ucstt.edu',
      });
      final upper = JudgeModel.fromMap('u2', {
        'Name': 'Judge B',
        'Email': 'b@ucstt.edu',
      });
      expect(lower.email, 'a@ucstt.edu');
      expect(lower.name, 'Judge A');
      expect(upper.email, 'b@ucstt.edu');
      expect(upper.name, 'Judge B');
    });

    test('VoteException formats message via toString', () {
      const ex = VoteException('code-already-voted', 'Already voted.');
      expect(ex.toString(), 'Already voted.');
    });
  });
}
