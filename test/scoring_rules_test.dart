import 'package:flutter_test/flutter_test.dart';
import 'package:cric_scores/database/database_helper.dart';
import 'package:cric_scores/engines/rule_engine.dart';
import 'package:cric_scores/models/ball.dart';
import 'package:cric_scores/models/match.dart';
import 'package:cric_scores/models/player.dart';
import 'package:cric_scores/providers/match_provider.dart';

import 'support/app_harness.dart';

/// Plays real deliveries through the provider and checks them against the Laws
/// of Cricket and the ICC playing conditions.
void main() {
  setUpAll(setUpHarness);

  Future<MatchProvider> fresh({int overs = 8}) async {
    final p = MatchProvider();
    await startMatch(p, overs: overs);
    return p;
  }

  Ball ball(MatchProvider p,
      {int r = 0, bool wd = false, bool nb = false, bool b = false,
      bool lb = false, WicketType? w, String? out}) {
    final m = p.currentMatch!;
    return Ball(
      matchId: m.id, innings: m.currentInnings, overNumber: 0, ballNumber: 0,
      batsmanId: m.currentBatsmanStrikeId!, bowlerId: m.currentBowlerId!,
      baseRuns: r, isWide: wd, isNoBall: nb, isBye: b, isLegBye: lb,
      isWicket: w != null, wicketType: w,
      outBatsmanId: w == null ? null : (out ?? m.currentBatsmanStrikeId),
    );
  }

  Future<void> runs(MatchProvider p, List<int> list) async {
    for (final r in list) {
      await p.recordBall(ball(p, r: r));
    }
  }

  Player next(MatchProvider p) => p.currentMatch!.battingTeam!.playingXI
      .firstWhere((x) => x.status == PlayerStatus.yetToBat);

  group('Who gets which runs', () {
    // [team, batter, faced, bowler, legal balls, strike changes]
    final cases = <String, (Ball Function(MatchProvider), List<Object>)>{
      'single': ((p) => ball(p, r: 1), [1, 1, 1, 1, 1, true]),
      'four': ((p) => ball(p, r: 4), [4, 4, 1, 4, 1, false]),
      'wide': ((p) => ball(p, wd: true), [1, 0, 0, 1, 0, false]),
      'wide, ran 1': ((p) => ball(p, wd: true, r: 1), [2, 0, 0, 2, 0, true]),
      'wide to the rope': ((p) => ball(p, wd: true, r: 4), [5, 0, 0, 5, 0, false]),
      'no ball': ((p) => ball(p, nb: true), [1, 0, 1, 1, 0, false]),
      'no ball hit for 4': ((p) => ball(p, nb: true, r: 4), [5, 4, 1, 5, 0, false]),
      'no ball, 1 bye': ((p) => ball(p, nb: true, b: true, r: 1), [2, 0, 1, 1, 0, true]),
      'no ball, 4 leg byes': ((p) => ball(p, nb: true, lb: true, r: 4), [5, 0, 1, 1, 0, false]),
      'bye': ((p) => ball(p, b: true, r: 1), [1, 0, 1, 0, 1, true]),
      'four byes': ((p) => ball(p, b: true, r: 4), [4, 0, 1, 0, 1, false]),
      'leg bye': ((p) => ball(p, lb: true, r: 1), [1, 0, 1, 0, 1, true]),
      'two leg byes': ((p) => ball(p, lb: true, r: 2), [2, 0, 1, 0, 1, false]),
    };
    cases.forEach((name, c) {
      test(name, () async {
        final p = await fresh();
        final batter = p.striker!, bowler = p.currentBowler!;
        await p.recordBall(c.$1(p));
        expect([
          p.currentRuns, batter.runsScored, batter.ballsFaced,
          bowler.runsConceded, p.currentOvers, p.striker!.id != batter.id,
        ], c.$2);
        final b = p.currentBalls.single;
        expect(b.batterRuns + b.wideRuns + b.noBallPenalty + b.byeRuns + b.legByeRuns,
            b.runsScored, reason: 'every run belongs to exactly one column');
      });
    });
  });

  group('Overs', () {
    test('six dots end the over, change ends and make a maiden', () async {
      final p = await fresh();
      final s = p.striker!.id;
      await runs(p, [0, 0, 0, 0, 0, 0]);
      expect(p.currentOversFormatted, '1.0');
      expect(p.striker!.id, isNot(s));
      expect(p.currentBowler!.maidens, 1);
    });
    test('a single off the last ball keeps the strike', () async {
      final p = await fresh();
      final s = p.striker!.id;
      await runs(p, [0, 0, 0, 0, 0, 1]);
      expect(p.striker!.id, s);
    });
    test('byes and leg byes do not spoil a maiden, a wide does', () async {
      var p = await fresh();
      await runs(p, [0, 0, 0, 0]);
      await p.recordBall(ball(p, b: true, r: 4));
      await p.recordBall(ball(p, lb: true, r: 1));
      expect(p.currentBowler!.maidens, 1);
      p = await fresh();
      await p.recordBall(ball(p, wd: true));
      await runs(p, [0, 0, 0, 0, 0, 0]);
      expect(p.currentBowler!.maidens, 0);
    });
    test('nothing can be scored once the innings is over', () async {
      final p = await fresh(overs: 1);
      await runs(p, [2, 2, 2, 2, 2, 2]);
      await p.recordBall(ball(p, r: 6));
      expect([p.currentRuns, p.currentOvers], [12, 6]);
    });
  });

  group('Free hit and dismissals', () {
    test('follows a no ball and survives a wide', () async {
      final p = await fresh();
      await p.recordBall(ball(p, nb: true));
      expect(p.isFreeHit, isTrue);
      await p.recordBall(ball(p, wd: true));
      expect(p.isFreeHit, isTrue);
      await runs(p, [0]);
      expect(p.isFreeHit, isFalse);
    });
    test('only a run out counts on a free hit or no ball', () async {
      for (final w in [WicketType.bowled, WicketType.caught, WicketType.lbw,
          WicketType.stumped, WicketType.hitWicket]) {
        final p = await fresh();
        await p.recordBall(ball(p, nb: true, w: w));
        expect(p.currentWickets, 0, reason: '$w off a no ball');
        await p.recordBall(ball(p, w: w));
        expect(p.currentWickets, 0, reason: '$w off a free hit');
        expect(p.currentBalls.last.wicketType, isNull);
      }
      final p = await fresh();
      await p.recordBall(ball(p, nb: true, w: WicketType.runOut));
      expect([p.currentWickets, p.currentRuns, p.currentOvers], [1, 1, 0]);
    });
    test('stumped off a wide counts, with the extra run', () async {
      final p = await fresh();
      final bowler = p.currentBowler!;
      await p.recordBall(ball(p, wd: true, w: WicketType.stumped));
      expect([p.currentRuns, p.currentWickets, p.currentOvers, bowler.wicketsTaken],
          [1, 1, 0, 1]);
      expect(RuleEngine.allowedWickets(isWide: true),
          isNot(contains(WicketType.caught)));
    });
    test('run out keeps the completed runs and is not the bowler\'s', () async {
      final p = await fresh();
      final batter = p.striker!, partner = p.nonStriker!, bowler = p.currentBowler!;
      await p.recordBall(ball(p, r: 1, w: WicketType.runOut, out: partner.id));
      final n = next(p);
      p.changeBatsman(partner.id, n);
      expect([p.currentRuns, batter.runsScored, bowler.wicketsTaken, p.currentWickets],
          [1, 1, 0, 1]);
      p.setCrease(striker: n.id, nonStriker: batter.id);
      expect([p.striker!.id, p.nonStriker!.id], [n.id, batter.id]);
    });
  });

  group('Undo', () {
    test('the first single puts the striker back', () async {
      final p = await fresh();
      final s = p.striker!.id, n = p.nonStriker!.id;
      await runs(p, [1]);
      await p.undoLastBall();
      expect([p.striker!.id, p.nonStriker!.id, p.currentRuns], [s, n, 0]);
    });
    test('the ball after a wicket keeps the new batter', () async {
      final p = await fresh();
      final out = p.striker!;
      await p.recordBall(ball(p, w: WicketType.bowled));
      final n = next(p);
      p.changeBatsman(out.id, n);
      await runs(p, [1]);
      await p.undoLastBall();
      expect(p.striker!.id, n.id);
      expect(out.status, PlayerStatus.out);
    });
    test('a wicket brings the batter back and frees the replacement', () async {
      final p = await fresh();
      final out = p.striker!, fielder = p.currentMatch!.bowlingTeam!.playingXI[2];
      await p.recordBall(ball(p, w: WicketType.caught).copyWith(caughtById: fielder.id));
      expect(fielder.totalCatches, 1);
      final n = next(p);
      p.changeBatsman(out.id, n);
      await p.undoLastBall();
      expect([p.striker!.id, n.status, fielder.totalCatches, p.currentWickets],
          [out.id, PlayerStatus.yetToBat, 0, 0]);
    });
    test('penalty runs, free hits and the previous bowler survive', () async {
      final p = await fresh();
      final first = p.currentBowler!;
      await runs(p, [0, 0, 0, 0, 0, 0]);
      p.selectBowler(p.currentMatch!.bowlingTeam!.playingXI[7]);
      await p.addPenalty(5);
      await p.recordBall(ball(p, nb: true));
      await runs(p, [1]);
      await p.undoLastBall();
      expect([p.currentRuns, p.isFreeHit, p.lastOverBowlerId], [6, true, first.id]);
    });
    test('the winning run reopens the match', () async {
      final p = await fresh(overs: 1);
      await runs(p, [1, 1, 1, 1, 1, 1]);
      await p.startSecondInnings();
      await openInnings(p);
      await runs(p, [4, 4]);
      expect(p.currentMatch!.result, 'Kings XI won by 10 wickets');
      await p.undoLastBall();
      expect([p.currentMatch!.isMatchComplete, p.currentRuns, p.runsNeeded], [false, 4, 3]);
    });
    test('is still undone after the app is closed and reopened', () async {
      final p = await fresh();
      final id = p.currentMatch!.id;
      await runs(p, [4, 1, 6]);
      await p.undoLastBall();
      final q = MatchProvider();
      await q.loadMatch(id);
      expect([q.currentRuns, q.currentBalls.length, q.striker!.id],
          [5, 2, p.striker!.id]);
    });
  });

  group('Correcting an earlier ball', () {
    test('a four that was really byes', () async {
      final p = await fresh();
      final batter = p.striker!, bowler = p.currentBowler!;
      await runs(p, [4, 0, 2]);
      final four = p.currentBalls.first;
      await p.editBall(four.id, four.copyWith(isBye: true));
      expect([p.currentRuns, batter.runsScored, bowler.runsConceded, p.striker!.id],
          [6, 2, 2, batter.id]);
    });
    test('a wide that was fair moves later balls along', () async {
      final p = await fresh();
      await p.recordBall(ball(p, wd: true));
      await runs(p, [0, 0, 0, 0, 0]);
      final wide = p.currentBalls.first;
      await p.editBall(wide.id, wide.copyWith(isWide: false));
      expect([p.currentOversFormatted, p.currentRuns], ['1.0', 0]);
      expect(p.currentBalls.map((b) => b.ballNumber), [1, 2, 3, 4, 5, 6]);
    });
    test('the last ball changing from 2 to 1 changes the strike', () async {
      final p = await fresh();
      final s = p.striker!.id;
      await runs(p, [2]);
      final b = p.currentBalls.last;
      await p.editBall(b.id, b.copyWith(baseRuns: 1));
      expect(p.striker!.id, isNot(s));
    });
  });

  group('Results', () {
    Future<MatchProvider> tied() async {
      final p = await fresh(overs: 1);
      await runs(p, [1, 1, 1, 1, 1, 1]);
      await p.startSecondInnings();
      await openInnings(p);
      await runs(p, [1, 1, 1, 1, 1, 1]);
      return p;
    }

    test('defending side wins by runs', () async {
      final p = await fresh(overs: 1);
      await runs(p, [2, 2, 2, 2, 2, 2]);
      await p.startSecondInnings();
      await openInnings(p);
      await runs(p, [1, 1, 1, 1, 1, 1]);
      final m = p.currentMatch!;
      expect([m.result, m.winnerTeamId], ['Riverside CC won by 6 runs', m.team1.id]);
    });
    test('super over: chasers bat first and the right side wins', () async {
      for (final kingsWin in [true, false]) {
        final p = await tied();
        final m = p.currentMatch!;
        expect([m.result, m.winnerTeamId], ['Match tied', null]);
        await p.startSuperOver();
        expect(m.battingTeam!.name, 'Kings XI');
        await openInnings(p);
        await runs(p, kingsWin ? [6, 6, 6, 6, 6, 6] : [0, 0, 0, 0, 0, 1]);
        await p.startSecondInnings();
        await openInnings(p);
        await runs(p, kingsWin ? [0, 0, 0, 0, 0, 0] : [4]);
        final name = kingsWin ? 'Kings XI' : 'Riverside CC';
        expect(m.result, '$name won the Super Over');
        expect(m.winnerTeamId, kingsWin ? m.team2.id : m.team1.id);
        expect(m.regularInnings1Runs, 6);
      }
    });
    test('penalty runs can win a chase', () async {
      final p = await fresh(overs: 1);
      await runs(p, [1, 1, 1, 0, 0, 0]);
      await p.startSecondInnings();
      await openInnings(p);
      await p.addPenalty(5);
      expect(p.currentMatch!.winnerTeamId, p.currentMatch!.team2.id);
    });
    test('Last Man Standing: the survivor bats alone until out', () async {
      final p = await fresh();
      final m = p.currentMatch!..config.lastManStandingEnabled = true;
      for (var i = 0; i < 9; i++) {
        final out = p.striker!;
        await p.recordBall(ball(p, w: WicketType.bowled));
        p.changeBatsman(out.id, next(p));
        if (p.currentOvers % 6 == 0) p.selectBowler(m.bowlingTeam!.playingXI[i % 5]);
      }
      final survivor = p.nonStriker!;
      await p.recordBall(ball(p, w: WicketType.bowled));
      expect([p.currentWickets, p.striker!.id, p.nonStriker], [10, survivor.id, null]);
      expect(m.innings1Status, InningsStatus.inProgress);
      await runs(p, [1]);
      expect(p.striker!.id, survivor.id);
      await p.recordBall(ball(p, w: WicketType.bowled));
      expect([p.currentWickets, m.innings1Status], [11, InningsStatus.completed]);
    });
    test('net run rate counts a full quota when bowled out', () {
      final c = MatchConfig(totalOvers: 20, playersPerTeam: 11);
      expect(RuleEngine.ballsForNRR(ballsFaced: 90, wickets: 10, config: c), 120);
      expect(RuleEngine.ballsForNRR(ballsFaced: 90, wickets: 9, config: c), 90);
    });
  });

  test('career figures leave byes and run outs off the bowler', () async {
    final p = await fresh();
    final batter = p.striker!, bowler = p.currentBowler!;
    await p.recordBall(ball(p, nb: true, r: 4));
    await p.recordBall(ball(p, b: true, r: 4));
    await p.recordBall(ball(p, w: WicketType.runOut));
    final bat = await DatabaseHelper.instance.getPlayerBattingStats(batter.id);
    final bowl = await DatabaseHelper.instance.getPlayerBowlingStats(bowler.id);
    expect([bat['totalRuns'], bat['ballsFaced'], bat['fours']], [4, 3, 1]);
    expect([bowl['totalRunsConceded'], bowl['totalWickets']], [5, 0]);
  });
}
