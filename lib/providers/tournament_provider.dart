import 'package:flutter/material.dart';
import '../models/match.dart';
import '../models/team.dart';
import '../models/tournament.dart';
import '../engines/rule_engine.dart';
import '../database/database_helper.dart';
import '../utils/join_key.dart';

class TournamentProvider extends ChangeNotifier {
  final DatabaseHelper _db = DatabaseHelper.instance;

  List<Tournament> _tournaments = [];
  Tournament? _currentTournament;

  // ---------------------------------------------------------------------------
  // Getters
  // ---------------------------------------------------------------------------
  List<Tournament> get tournaments => List.unmodifiable(_tournaments);
  Tournament? get currentTournament => _currentTournament;

  // ---------------------------------------------------------------------------
  // CRUD
  // ---------------------------------------------------------------------------

  Future<void> createTournament(Tournament tournament) async {
    _currentTournament = tournament;
    await _db.insertTournament(tournament);
    if (!_tournaments.any((t) => t.id == tournament.id)) {
      _tournaments.insert(0, tournament);
    }
    notifyListeners();
  }

  Future<void> loadTournament(String tournamentId) async {
    final tournament = await _db.getTournament(tournamentId);
    if (tournament != null) {
      _currentTournament = tournament;
      notifyListeners();
    }
  }

  Future<void> loadAllTournaments() async {
    _tournaments = await _db.getAllTournaments();
    notifyListeners();
  }

  Future<void> updateTournament(Tournament tournament) async {
    _currentTournament = tournament;
    await _db.updateTournament(tournament);

    final idx = _tournaments.indexWhere((t) => t.id == tournament.id);
    if (idx != -1) {
      _tournaments[idx] = tournament;
    }
    notifyListeners();
  }

  Future<void> deleteTournament(String tournamentId) async {
    await _db.deleteTournament(tournamentId);
    _tournaments.removeWhere((t) => t.id == tournamentId);
    if (_currentTournament?.id == tournamentId) {
      _currentTournament = null;
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Add / Remove Teams
  // ---------------------------------------------------------------------------

  Future<void> addTeamToTournament(Team team) async {
    if (_currentTournament == null) return;
    if (_currentTournament!.teams.any((t) => t.id == team.id)) return;

    _currentTournament!.teams.add(team);
    await _db.updateTournament(_currentTournament!);
    notifyListeners();
  }

  Future<void> removeTeamFromTournament(String teamId) async {
    if (_currentTournament == null) return;
    _currentTournament!.teams.removeWhere((t) => t.id == teamId);
    await _db.updateTournament(_currentTournament!);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Group Setup
  // ---------------------------------------------------------------------------

  /// Auto-divide teams equally into groups.
  Map<String, List<String>> autoAssignGroups(
      List<Team> teams, int numberOfGroups) {
    final groupNames = _generateGroupNames(numberOfGroups);
    final groups = <String, List<String>>{};
    for (final name in groupNames) {
      groups[name] = [];
    }

    for (int i = 0; i < teams.length; i++) {
      final groupIdx = i % numberOfGroups;
      groups[groupNames[groupIdx]]!.add(teams[i].id);
    }

    return groups;
  }

  List<String> _generateGroupNames(int count) {
    const letters = 'ABCDEFGH';
    return List.generate(
        count, (i) => 'Group ${letters[i < letters.length ? i : 0]}');
  }

  // ---------------------------------------------------------------------------
  // Fixture Generation (Group Stage - Round Robin within each group)
  // ---------------------------------------------------------------------------

  /// Creates all round-robin matches for each group.
  List<CricketMatch> generateGroupFixtures(Tournament tournament) {
    final matches = <CricketMatch>[];

    for (final entry in tournament.groups.entries) {
      final groupTeamIds = entry.value;
      final groupTeams = groupTeamIds
          .map((id) => tournament.teams
              .cast<Team?>()
              .firstWhere((t) => t?.id == id, orElse: () => null))
          .whereType<Team>()
          .toList();

      for (int i = 0; i < groupTeams.length; i++) {
        for (int j = i + 1; j < groupTeams.length; j++) {
          final match = CricketMatch(
            team1: groupTeams[i],
            team2: groupTeams[j],
            matchType: MatchType.tournament,
            tournamentId: tournament.id,
            config: tournament.defaultConfig.copyWith(),
          );
          matches.add(match);
        }
      }
    }

    return matches;
  }

  /// Generates fixtures and stores them in the tournament.
  Future<void> generateAndStoreGroupFixtures() async {
    if (_currentTournament == null) return;

    final fixtures = generateGroupFixtures(_currentTournament!);
    _currentTournament!.matches = fixtures;
    await _db.updateTournament(_currentTournament!);

    // Also insert each match individually so scoring screen can find them
    await _insertMatchesWithJoinKeys(fixtures);

    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Add / Update Matches
  // ---------------------------------------------------------------------------

  Future<void> addMatchToTournament(CricketMatch match) async {
    if (_currentTournament == null) return;
    _currentTournament!.matches.add(match);
    await _db.updateTournament(_currentTournament!);
    notifyListeners();
  }

  Future<void> updateMatchInTournament(CricketMatch match) async {
    if (_currentTournament == null) return;

    // Check group matches
    final idx =
        _currentTournament!.matches.indexWhere((m) => m.id == match.id);
    if (idx != -1) {
      _currentTournament!.matches[idx] = match;
    }

    // Check knockout matches
    final kIdx =
        _currentTournament!.knockoutMatches.indexWhere((m) => m.id == match.id);
    if (kIdx != -1) {
      _currentTournament!.knockoutMatches[kIdx] = match;
    }

    await _db.updateTournament(_currentTournament!);

    // Recalculate standings after a match update.
    _recalculatePointsTable();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Points Table (Per Group)
  // ---------------------------------------------------------------------------

  /// Returns the points table for a specific group, sorted by points then NRR.
  List<Team> getGroupPointsTable(String groupName) {
    if (_currentTournament == null) return [];
    _recalculatePointsTable();

    final teamIds = _currentTournament!.groups[groupName] ?? [];
    final groupTeams = _currentTournament!.teams
        .where((t) => teamIds.contains(t.id))
        .toList();

    groupTeams.sort((a, b) {
      final pointsCmp = b.points.compareTo(a.points);
      if (pointsCmp != 0) return pointsCmp;
      return b.nrr.compareTo(a.nrr);
    });

    return groupTeams;
  }

  /// Returns the overall points table (all teams sorted by points, NRR).
  List<Team> getPointsTable() {
    if (_currentTournament == null) return [];
    _recalculatePointsTable();
    final sorted = List<Team>.from(_currentTournament!.teams);
    sorted.sort((a, b) {
      final pointsCmp = b.points.compareTo(a.points);
      if (pointsCmp != 0) return pointsCmp;
      return b.nrr.compareTo(a.nrr);
    });
    return sorted;
  }

  /// Gives every match in [matches] a unique join key, then saves it.
  ///
  /// Fixtures get their key at creation like any other match, so a tournament
  /// organiser can hand out the code for a game that has not started yet.
  /// Keys are reserved as we go so two fixtures in the same batch cannot
  /// collide.
  Future<void> _insertMatchesWithJoinKeys(
      Iterable<CricketMatch> matches) async {
    final used = await _db.getUsedJoinKeys();
    for (final match in matches) {
      if (match.joinKey == null) {
        final key = JoinKey.generateUnique(used);
        used.add(key);
        match.joinKey = key;
      }
      try {
        await _db.insertMatch(match);
      } catch (_) {
        // Match already exists — its key is already stored.
      }
    }
  }

  /// Recalculates wins, losses, ties, points, and NRR for every team
  /// based on completed GROUP STAGE matches only (knockouts don't count).
  void _recalculatePointsTable() {
    if (_currentTournament == null) return;
    final tournament = _currentTournament!;

    // Reset all team stats.
    for (final team in tournament.teams) {
      team.matchesPlayed = 0;
      team.wins = 0;
      team.losses = 0;
      team.ties = 0;
      team.noResults = 0;
      team.points = 0;
      team.totalRunsScored = 0;
      team.totalOversFaced = 0;
      team.totalRunsConceded = 0;
      team.totalOversBowled = 0;
    }

    // Only iterate through completed GROUP STAGE matches (not knockouts).
    for (final match in tournament.matches) {
      if (!match.isMatchComplete) continue;

      final team1 = tournament.teams
          .cast<Team?>()
          .firstWhere((t) => t?.id == match.team1.id, orElse: () => null);
      final team2 = tournament.teams
          .cast<Team?>()
          .firstWhere((t) => t?.id == match.team2.id, orElse: () => null);

      if (team1 == null || team2 == null) continue;

      team1.matchesPlayed += 1;
      team2.matchesPlayed += 1;

      // Determine which team batted first.
      //
      // Must use battedFirstTeamId: battingTeam is swapped at the innings
      // break, so reading it here credited every team with its OPPONENT's runs
      // and overs, which inverted NRR across the whole table.
      final bool team1BattedFirst =
          RuleEngine.teamThatBattedFirst(match)?.id == team1.id;

      // Net run rate uses the match itself, never the super over.
      final so = match.isSuperOver;
      final first = (
        runs: so ? match.regularInnings1Runs : match.innings1Runs,
        balls: RuleEngine.ballsForNRR(
          ballsFaced: so ? match.regularInnings1Overs : match.innings1Overs,
          wickets: so ? match.regularInnings1Wickets : match.innings1Wickets,
          config: match.config,
        ),
      );
      final second = (
        runs: so ? match.regularInnings2Runs : match.innings2Runs,
        balls: RuleEngine.ballsForNRR(
          ballsFaced: so ? match.regularInnings2Overs : match.innings2Overs,
          wickets: so ? match.regularInnings2Wickets : match.innings2Wickets,
          config: match.config,
        ),
      );
      final team1Runs = team1BattedFirst ? first.runs : second.runs;
      final team1BallsFaced = team1BattedFirst ? first.balls : second.balls;
      final team2Runs = team1BattedFirst ? second.runs : first.runs;
      final team2BallsFaced = team1BattedFirst ? second.balls : first.balls;

      // An abandoned match: a point each, and no NRR contribution at all.
      if (match.isNoResult) {
        team1.noResults += 1;
        team2.noResults += 1;
        team1.points += 1;
        team2.points += 1;
        continue;
      }

      // Win/Loss/Tie — points.
      if (match.winnerTeamId == team1.id) {
        team1.wins += 1;
        team1.points += 2;
        team2.losses += 1;
      } else if (match.winnerTeamId == team2.id) {
        team2.wins += 1;
        team2.points += 2;
        team1.losses += 1;
      } else {
        // Tie: a point each.
        team1.ties += 1;
        team2.ties += 1;
        team1.points += 1;
        team2.points += 1;
      }

      team1.totalRunsScored += team1Runs;
      team1.totalOversFaced += team1BallsFaced;
      team1.totalRunsConceded += team2Runs;
      team1.totalOversBowled += team2BallsFaced;

      team2.totalRunsScored += team2Runs;
      team2.totalOversFaced += team2BallsFaced;
      team2.totalRunsConceded += team1Runs;
      team2.totalOversBowled += team1BallsFaced;
    }

    // Calculate NRR for each team.
    for (final team in tournament.teams) {
      team.nrr = RuleEngine.calculateNRR(
        totalRunsScored: team.totalRunsScored,
        totalBallsFaced: team.totalOversFaced,
        totalRunsConceded: team.totalRunsConceded,
        totalBallsBowled: team.totalOversBowled,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // NRR for a specific team
  // ---------------------------------------------------------------------------

  double calculateTeamNRR(String teamId) {
    if (_currentTournament == null) return 0.0;
    final team = _currentTournament!.teams
        .cast<Team?>()
        .firstWhere((t) => t?.id == teamId, orElse: () => null);
    if (team == null) return 0.0;

    return RuleEngine.calculateNRR(
      totalRunsScored: team.totalRunsScored,
      totalBallsFaced: team.totalOversFaced,
      totalRunsConceded: team.totalRunsConceded,
      totalBallsBowled: team.totalOversBowled,
    );
  }

  // ---------------------------------------------------------------------------
  // Group Stage Completion Check
  // ---------------------------------------------------------------------------

  /// Returns true if all group stage matches are complete.
  bool areAllGroupMatchesComplete() {
    if (_currentTournament == null) return false;
    if (_currentTournament!.matches.isEmpty) return false;
    return _currentTournament!.matches.every((m) => m.isMatchComplete);
  }

  // ---------------------------------------------------------------------------
  // Knockout Bracket Generation
  // ---------------------------------------------------------------------------

  /// Get the qualified teams from all groups (top N from each group).
  List<Team> getQualifiedTeams() {
    if (_currentTournament == null) return [];
    _recalculatePointsTable();

    final qualifiedTeams = <Team>[];
    final tournament = _currentTournament!;

    // Get qualifiers from each group in order
    final sortedGroupNames = tournament.groups.keys.toList()..sort();
    for (final groupName in sortedGroupNames) {
      final table = getGroupPointsTable(groupName);
      final qualCount =
          tournament.qualifyPerGroup.clamp(1, table.length);
      qualifiedTeams.addAll(table.take(qualCount));
    }

    return qualifiedTeams;
  }

  /// Determine the knockout stage name based on number of qualified teams.
  String _determineFirstKnockoutStage(int teamCount) {
    if (teamCount >= 8) return 'quarterfinal';
    if (teamCount >= 4) return 'semifinal';
    if (teamCount >= 2) return 'final';
    return 'completed';
  }

  /// Generate knockout bracket from qualified teams.
  Future<void> proceedToKnockouts() async {
    if (_currentTournament == null) return;
    if (!areAllGroupMatchesComplete()) return;

    final qualifiedTeams = getQualifiedTeams();
    if (qualifiedTeams.length < 2) return;

    final firstStage = _determineFirstKnockoutStage(qualifiedTeams.length);
    _currentTournament!.stage = firstStage;

    // Generate knockout matches for the first knockout round
    _currentTournament!.knockoutMatches =
        _generateKnockoutRoundMatches(qualifiedTeams, firstStage);

    // Also insert knockout matches into the matches DB table so scoring can find them
    await _insertMatchesWithJoinKeys(_currentTournament!.knockoutMatches);

    await _db.updateTournament(_currentTournament!);
    notifyListeners();
  }

  /// Generate matches for a knockout round.
  /// Teams are paired: 1st vs last, 2nd vs 2nd-last, etc.
  List<CricketMatch> _generateKnockoutRoundMatches(
      List<Team> teams, String stage) {
    final matches = <CricketMatch>[];
    final config = _currentTournament!.defaultConfig;

    // If we have groups, pair Group A #1 vs Group B #2, etc.
    // For simplicity with varying group counts, just pair sequentially.
    // teams are already in order: G1#1, G1#2, G2#1, G2#2, ...
    // We want cross-group: G1#1 vs G2#2, G2#1 vs G1#2 for 2 groups
    final pairedTeams = _crossGroupPairing(teams);

    for (int i = 0; i < pairedTeams.length; i += 2) {
      if (i + 1 < pairedTeams.length) {
        final match = CricketMatch(
          team1: pairedTeams[i],
          team2: pairedTeams[i + 1],
          matchType: MatchType.tournament,
          tournamentId: _currentTournament!.id,
          config: config.copyWith(),
        );
        matches.add(match);
      }
    }

    return matches;
  }

  /// Cross-group pairing: top of one group vs bottom of another.
  List<Team> _crossGroupPairing(List<Team> qualifiedTeams) {
    if (_currentTournament == null) return qualifiedTeams;
    final tournament = _currentTournament!;
    final groupCount = tournament.numberOfGroups;
    final qualPerGroup = tournament.qualifyPerGroup;

    if (groupCount <= 1 || qualPerGroup < 2) {
      // Simple pairing: 1st vs last, etc.
      final result = <Team>[];
      final half = qualifiedTeams.length ~/ 2;
      for (int i = 0; i < half; i++) {
        result.add(qualifiedTeams[i]);
        result.add(qualifiedTeams[qualifiedTeams.length - 1 - i]);
      }
      // If odd number, add the remaining
      if (qualifiedTeams.length % 2 != 0) {
        result.add(qualifiedTeams[half]);
      }
      return result;
    }

    // With multiple groups, get tables per group
    final sortedGroupNames = tournament.groups.keys.toList()..sort();
    final groupTables = <String, List<Team>>{};
    for (final gn in sortedGroupNames) {
      groupTables[gn] = getGroupPointsTable(gn);
    }

    // Cross-pair: Group A #1 vs Group B #2, Group B #1 vs Group A #2, etc.
    final result = <Team>[];
    if (groupCount == 2 && qualPerGroup == 2) {
      final gA = sortedGroupNames[0];
      final gB = sortedGroupNames[1];
      // Match 1: A#1 vs B#2
      result.add(groupTables[gA]![0]);
      result.add(groupTables[gB]![1]);
      // Match 2: B#1 vs A#2
      result.add(groupTables[gB]![0]);
      result.add(groupTables[gA]![1]);
    } else if (groupCount == 4 && qualPerGroup == 2) {
      final gA = sortedGroupNames[0];
      final gB = sortedGroupNames[1];
      final gC = sortedGroupNames[2];
      final gD = sortedGroupNames[3];
      // QF1: A#1 vs B#2
      result.add(groupTables[gA]![0]);
      result.add(groupTables[gB]![1]);
      // QF2: C#1 vs D#2
      result.add(groupTables[gC]![0]);
      result.add(groupTables[gD]![1]);
      // QF3: B#1 vs A#2
      result.add(groupTables[gB]![0]);
      result.add(groupTables[gA]![1]);
      // QF4: D#1 vs C#2
      result.add(groupTables[gD]![0]);
      result.add(groupTables[gC]![1]);
    } else {
      // Fallback: simple 1st vs last pairing
      final half = qualifiedTeams.length ~/ 2;
      for (int i = 0; i < half; i++) {
        result.add(qualifiedTeams[i]);
        result.add(qualifiedTeams[qualifiedTeams.length - 1 - i]);
      }
      if (qualifiedTeams.length % 2 != 0) {
        result.add(qualifiedTeams[half]);
      }
    }

    return result;
  }

  /// Advance to the next knockout round after current round is complete.
  Future<void> advanceKnockoutRound() async {
    if (_currentTournament == null) return;
    final tournament = _currentTournament!;

    // Check if all current knockout matches are complete.
    final currentKnockouts = tournament.knockoutMatches;
    if (currentKnockouts.isEmpty) return;
    if (!currentKnockouts.every((m) => m.isMatchComplete)) return;

    final currentStage = tournament.stage;
    String nextStage;
    if (currentStage == 'quarterfinal') {
      nextStage = 'semifinal';
    } else if (currentStage == 'semifinal') {
      nextStage = 'final';
    } else if (currentStage == 'final') {
      // Tournament complete
      final finalMatch = currentKnockouts.last;
      tournament.isComplete = true;
      tournament.stage = 'completed';
      tournament.winnerId = finalMatch.winnerTeamId;
      await _db.updateTournament(tournament);
      notifyListeners();
      return;
    } else {
      return;
    }

    // Get winners from current round
    final winners = <Team>[];
    for (final match in currentKnockouts) {
      if (match.winnerTeamId != null) {
        final winner = tournament.getTeamById(match.winnerTeamId!);
        if (winner != null) {
          winners.add(winner);
        }
      }
    }

    if (winners.length < 2) return;

    // Generate next round matches
    final nextMatches = <CricketMatch>[];
    for (int i = 0; i < winners.length; i += 2) {
      if (i + 1 < winners.length) {
        final match = CricketMatch(
          team1: winners[i],
          team2: winners[i + 1],
          matchType: MatchType.tournament,
          tournamentId: tournament.id,
          config: tournament.defaultConfig.copyWith(),
        );
        nextMatches.add(match);
      }
    }

    // Keep old knockout matches and add new ones
    tournament.knockoutMatches.addAll(nextMatches);
    tournament.stage = nextStage;

    // Insert new knockout matches into the matches DB table
    await _insertMatchesWithJoinKeys(nextMatches);

    await _db.updateTournament(tournament);
    notifyListeners();
  }

  /// Get knockout matches for the current stage.
  List<CricketMatch> getCurrentKnockoutMatches() {
    if (_currentTournament == null) return [];
    final stage = _currentTournament!.stage;
    return _getKnockoutMatchesForStage(stage);
  }

  /// Get knockout matches grouped by stage.
  Map<String, List<CricketMatch>> getAllKnockoutMatchesByStage() {
    if (_currentTournament == null) return {};
    final result = <String, List<CricketMatch>>{};
    final allKnockouts = _currentTournament!.knockoutMatches;

    // We need to figure out which matches belong to which stage.
    // Since we add them in order, we can determine by count.
    // QF = first 4 (or first N/2 matches from 8 teams)
    // SF = next 2
    // Final = last 1

    final totalTeams = getQualifiedTeams().length;
    int idx = 0;

    if (totalTeams >= 8) {
      // Quarter finals: 4 matches
      final qfCount = (totalTeams ~/ 2).clamp(0, allKnockouts.length - idx);
      if (qfCount > 0 && idx + qfCount <= allKnockouts.length) {
        result['Quarter Finals'] =
            allKnockouts.sublist(idx, idx + qfCount);
        idx += qfCount;
      }
    }

    if (totalTeams >= 4) {
      // Semi finals: 2 matches (or fewer if fewer qualifiers)
      final sfCount = totalTeams >= 8
          ? 2.clamp(0, allKnockouts.length - idx)
          : (totalTeams ~/ 2).clamp(0, allKnockouts.length - idx);
      if (sfCount > 0 && idx + sfCount <= allKnockouts.length) {
        result['Semi Finals'] = allKnockouts.sublist(idx, idx + sfCount);
        idx += sfCount;
      }
    }

    // Final: 1 match
    if (idx < allKnockouts.length) {
      result['Final'] = allKnockouts.sublist(idx);
    }

    return result;
  }

  List<CricketMatch> _getKnockoutMatchesForStage(String stage) {
    final byStage = getAllKnockoutMatchesByStage();
    switch (stage) {
      case 'quarterfinal':
        return byStage['Quarter Finals'] ?? [];
      case 'semifinal':
        return byStage['Semi Finals'] ?? [];
      case 'final':
        return byStage['Final'] ?? [];
      default:
        return [];
    }
  }

  // ---------------------------------------------------------------------------
  // Qualification Scenarios
  // ---------------------------------------------------------------------------

  Map<String, dynamic>? getQualificationScenario(String teamId) {
    if (_currentTournament == null) return null;
    final team = _currentTournament!.teams
        .cast<Team?>()
        .firstWhere((t) => t?.id == teamId, orElse: () => null);
    if (team == null) return null;

    final remainingMatches = _currentTournament!.matches
        .where((m) => !m.isMatchComplete)
        .toList();

    final pointsTable = getPointsTable();

    return RuleEngine.calculateQualificationScenario(
      team: team,
      remainingMatches: remainingMatches,
      pointsTable: pointsTable,
    );
  }

  // ---------------------------------------------------------------------------
  // Mark Tournament Complete
  // ---------------------------------------------------------------------------

  Future<void> completeTournament() async {
    if (_currentTournament == null) return;
    _currentTournament!.isComplete = true;
    _currentTournament!.stage = 'completed';

    // Determine winner: if knockout matches exist, use final winner.
    // Otherwise, team at top of the points table.
    if (_currentTournament!.knockoutMatches.isNotEmpty) {
      final finalMatches = _currentTournament!.knockoutMatches
          .where((m) => m.isMatchComplete)
          .toList();
      if (finalMatches.isNotEmpty) {
        _currentTournament!.winnerId = finalMatches.last.winnerTeamId;
      }
    } else {
      final table = getPointsTable();
      if (table.isNotEmpty) {
        _currentTournament!.winnerId = table.first.id;
      }
    }

    await _db.updateTournament(_currentTournament!);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Generate Round-Robin Fixtures (legacy, kept for compatibility)
  // ---------------------------------------------------------------------------

  Future<void> generateRoundRobinFixtures() async {
    if (_currentTournament == null) return;
    final teams = _currentTournament!.teams;
    final config = _currentTournament!.defaultConfig;

    // If groups are set up, use group-based generation
    if (_currentTournament!.groups.isNotEmpty) {
      await generateAndStoreGroupFixtures();
      return;
    }

    // Legacy: all teams play each other
    final matches = <CricketMatch>[];
    for (int i = 0; i < teams.length; i++) {
      for (int j = i + 1; j < teams.length; j++) {
        final match = CricketMatch(
          team1: teams[i],
          team2: teams[j],
          matchType: MatchType.tournament,
          tournamentId: _currentTournament!.id,
          config: config.copyWith(),
        );
        matches.add(match);
      }
    }

    _currentTournament!.matches = matches;
    await _db.updateTournament(_currentTournament!);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Tournament Stats Helpers
  // ---------------------------------------------------------------------------

  /// Get stage display name.
  String getStageDisplayName() {
    if (_currentTournament == null) return '';
    switch (_currentTournament!.stage) {
      case 'group':
        return 'Group Stage';
      case 'quarterfinal':
        return 'Quarter Finals';
      case 'semifinal':
        return 'Semi Finals';
      case 'final':
        return 'Final';
      case 'completed':
        return 'Completed';
      default:
        return _currentTournament!.stage;
    }
  }
}
