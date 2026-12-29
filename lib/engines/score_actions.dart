import '../models/ball.dart';
import '../models/player.dart';
import '../providers/match_provider.dart';

/// Everything a scorer can do to a match, as plain data.
///
/// The same action is applied directly on the scorer's own phone, or sent over
/// Wi-Fi when somebody else has taken over scoring. One path means a second
/// phone can do everything the first can, with the same rules.
typedef ScoreAction = Map<String, dynamic>;

class ScoreActions {
  ScoreActions._();

  static ScoreAction ball(Ball b) => {'kind': 'ball', 'ball': b.toMap()};
  static ScoreAction undo() => {'kind': 'undo'};
  static ScoreAction edit(Ball b) =>
      {'kind': 'edit', 'id': b.id, 'ball': b.toMap()};
  static ScoreAction delete(String ballId) => {'kind': 'delete', 'id': ballId};
  static ScoreAction batter(String id) => {'kind': 'batter', 'id': id};
  static ScoreAction bowler(String id) => {'kind': 'bowler', 'id': id};
  static ScoreAction crease(String striker, String? nonStriker) =>
      {'kind': 'crease', 'striker': striker, 'nonStriker': nonStriker};
  static ScoreAction retire(String id) => {'kind': 'retire', 'id': id};
  static ScoreAction penalty(int runs) => {'kind': 'penalty', 'delta': runs};
  static ScoreAction powerOver(bool on) => {'kind': 'powerOver', 'on': on};
  static ScoreAction endInnings() => {'kind': 'endInnings'};
  static ScoreAction secondInnings() => {'kind': 'secondInnings'};
  static ScoreAction superOver() => {'kind': 'superOver'};
  static ScoreAction tied() => {'kind': 'tied'};
  static ScoreAction noResult(String reason) =>
      {'kind': 'noResult', 'reason': reason};

  static Future<void> apply(MatchProvider p, ScoreAction a) async {
    final match = p.currentMatch;
    if (match == null) return;

    Player? find(String? id) {
      for (final t in [match.team1, match.team2]) {
        for (final x in t.playingXI) {
          if (x.id == id) return x;
        }
      }
      return null;
    }

    final id = a['id'] as String?;
    final player = find(id);
    switch (a['kind']) {
      case 'ball':
        await p.recordBall(Ball.fromMap(a['ball'] as Map<String, dynamic>));
      case 'undo':
        await p.undoLastBall();
      case 'edit':
        await p.editBall(
            id!, Ball.fromMap(a['ball'] as Map<String, dynamic>));
      case 'delete':
        await p.deleteBall(id!);
      case 'batter':
        if (player != null) p.selectBatsman(player);
      case 'bowler':
        if (player != null) p.selectBowler(player);
      case 'crease':
        p.setCrease(
          striker: a['striker'] as String,
          nonStriker: a['nonStriker'] as String?,
        );
      case 'retire':
        if (player != null) p.retireHurt(player);
      case 'penalty':
        await p.addPenalty((a['delta'] as num).toInt());
      case 'powerOver':
        a['on'] == true ? p.activatePowerOver() : p.deactivatePowerOver();
      case 'endInnings':
        await p.endInnings();
      case 'secondInnings':
        // Ignored if it already started, so a repeated tap cannot swap twice.
        if (match.currentInnings == 1) await p.startSecondInnings();
      case 'superOver':
        if (match.isMatchComplete) await p.startSuperOver();
      case 'tied':
        await p.declareMatchTied();
      case 'noResult':
        await p.declareNoResult(reason: a['reason'] as String? ?? '');
    }
  }
}
