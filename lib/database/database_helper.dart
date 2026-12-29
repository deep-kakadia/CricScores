import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/player.dart';
import '../models/team.dart';
import '../models/ball.dart';
import '../models/match.dart';
import '../models/tournament.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('cricscores.db');
    return _database!;
  }

  Future<Database> _initDB(String fileName) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, fileName);
    return await openDatabase(
      path,
      version: 6,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Schema creation
  // ---------------------------------------------------------------------------

  Future<void> _createDB(Database db, int version) async {
    final batch = db.batch();

    // Players table - stores core identity and career stats
    batch.execute('''
      CREATE TABLE players (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        totalMatches INTEGER NOT NULL DEFAULT 0,
        totalRunsScored INTEGER NOT NULL DEFAULT 0,
        totalBallsFaced INTEGER NOT NULL DEFAULT 0,
        totalFours INTEGER NOT NULL DEFAULT 0,
        totalSixes INTEGER NOT NULL DEFAULT 0,
        totalWicketsTaken INTEGER NOT NULL DEFAULT 0,
        totalOversBowled INTEGER NOT NULL DEFAULT 0,
        totalRunsConceded INTEGER NOT NULL DEFAULT 0,
        totalCatches INTEGER NOT NULL DEFAULT 0,
        totalRunOuts INTEGER NOT NULL DEFAULT 0,
        highestScore INTEGER NOT NULL DEFAULT 0,
        bestBowlingWickets INTEGER NOT NULL DEFAULT 0,
        bestBowlingRuns INTEGER NOT NULL DEFAULT 0,
        fifties INTEGER NOT NULL DEFAULT 0,
        hundreds INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // Teams table - core team info and tournament stats
    batch.execute('''
      CREATE TABLE teams (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        matchesPlayed INTEGER NOT NULL DEFAULT 0,
        wins INTEGER NOT NULL DEFAULT 0,
        losses INTEGER NOT NULL DEFAULT 0,
        ties INTEGER NOT NULL DEFAULT 0,
        noResults INTEGER NOT NULL DEFAULT 0,
        points INTEGER NOT NULL DEFAULT 0,
        nrr REAL NOT NULL DEFAULT 0.0,
        totalRunsScored INTEGER NOT NULL DEFAULT 0,
        totalOversFaced INTEGER NOT NULL DEFAULT 0,
        totalRunsConceded INTEGER NOT NULL DEFAULT 0,
        totalOversBowled INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // Junction table linking players to teams with role info
    batch.execute('''
      CREATE TABLE team_players (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        teamId TEXT NOT NULL,
        playerId TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'squad',
        FOREIGN KEY (teamId) REFERENCES teams (id) ON DELETE CASCADE,
        FOREIGN KEY (playerId) REFERENCES players (id) ON DELETE CASCADE,
        UNIQUE (teamId, playerId)
      )
    ''');

    // Tournaments table
    batch.execute('''
      CREATE TABLE tournaments (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        defaultConfig TEXT NOT NULL,
        isComplete INTEGER NOT NULL DEFAULT 0,
        winnerId TEXT,
        createdAt TEXT NOT NULL,
        numberOfGroups INTEGER NOT NULL DEFAULT 1,
        groups TEXT NOT NULL DEFAULT '{}',
        qualifyPerGroup INTEGER NOT NULL DEFAULT 2,
        stage TEXT NOT NULL DEFAULT 'group',
        knockoutMatches TEXT NOT NULL DEFAULT '[]',
        FOREIGN KEY (winnerId) REFERENCES teams (id) ON DELETE SET NULL
      )
    ''');

    // Junction table linking teams to tournaments
    batch.execute('''
      CREATE TABLE tournament_teams (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        tournamentId TEXT NOT NULL,
        teamId TEXT NOT NULL,
        FOREIGN KEY (tournamentId) REFERENCES tournaments (id) ON DELETE CASCADE,
        FOREIGN KEY (teamId) REFERENCES teams (id) ON DELETE CASCADE,
        UNIQUE (tournamentId, teamId)
      )
    ''');

    // Matches table - core match state
    batch.execute('''
      CREATE TABLE matches (
        id TEXT PRIMARY KEY,
        tournamentId TEXT,
        matchType INTEGER NOT NULL DEFAULT 1,
        team1Id TEXT NOT NULL,
        team2Id TEXT NOT NULL,
        tossWonByTeamId TEXT,
        tossDecision TEXT,
        battingTeamId TEXT,
        bowlingTeamId TEXT,
        battedFirstTeamId TEXT,
        joinKey TEXT,
        isNoResult INTEGER NOT NULL DEFAULT 0,
        currentInnings INTEGER NOT NULL DEFAULT 1,
        innings1Status INTEGER NOT NULL DEFAULT 0,
        innings2Status INTEGER NOT NULL DEFAULT 0,
        innings1Runs INTEGER NOT NULL DEFAULT 0,
        innings1Wickets INTEGER NOT NULL DEFAULT 0,
        innings1Overs INTEGER NOT NULL DEFAULT 0,
        innings2Runs INTEGER NOT NULL DEFAULT 0,
        innings2Wickets INTEGER NOT NULL DEFAULT 0,
        innings2Overs INTEGER NOT NULL DEFAULT 0,
        currentBatsmanStrikeId TEXT,
        currentBatsmanNonStrikeId TEXT,
        currentBowlerId TEXT,
        currentOverBalls INTEGER NOT NULL DEFAULT 0,
        isMatchComplete INTEGER NOT NULL DEFAULT 0,
        winnerTeamId TEXT,
        result TEXT,
        createdAt TEXT NOT NULL,
        team1PowerOversUsed TEXT NOT NULL DEFAULT '[]',
        team2PowerOversUsed TEXT NOT NULL DEFAULT '[]',
        currentOverIsPowerOver INTEGER NOT NULL DEFAULT 0,
        isSuperOver INTEGER NOT NULL DEFAULT 0,
        superOverCount INTEGER NOT NULL DEFAULT 0,
        careerStatsApplied INTEGER NOT NULL DEFAULT 0,
        regularInnings1Runs INTEGER NOT NULL DEFAULT 0,
        regularInnings1Wickets INTEGER NOT NULL DEFAULT 0,
        regularInnings1Overs INTEGER NOT NULL DEFAULT 0,
        regularInnings2Runs INTEGER NOT NULL DEFAULT 0,
        regularInnings2Wickets INTEGER NOT NULL DEFAULT 0,
        regularInnings2Overs INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (tournamentId) REFERENCES tournaments (id) ON DELETE SET NULL,
        FOREIGN KEY (team1Id) REFERENCES teams (id) ON DELETE CASCADE,
        FOREIGN KEY (team2Id) REFERENCES teams (id) ON DELETE CASCADE
      )
    ''');

    // Match config table - one-to-one with matches
    batch.execute('''
      CREATE TABLE match_config (
        matchId TEXT PRIMARY KEY,
        totalOvers INTEGER NOT NULL DEFAULT 20,
        playersPerTeam INTEGER NOT NULL DEFAULT 11,
        groundType INTEGER NOT NULL DEFAULT 0,
        extrasEnabled INTEGER NOT NULL DEFAULT 1,
        hitBoxEnabled INTEGER NOT NULL DEFAULT 0,
        powerOverEnabled INTEGER NOT NULL DEFAULT 0,
        powerOverCount INTEGER NOT NULL DEFAULT 1,
        bowlerLimitEnabled INTEGER NOT NULL DEFAULT 1,
        maxOversPerBowler INTEGER NOT NULL DEFAULT 4,
        lastManStandingEnabled INTEGER NOT NULL DEFAULT 0,
        superOverEnabled INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (matchId) REFERENCES matches (id) ON DELETE CASCADE
      )
    ''');

    // Match players - tracks which players are in each match and their role
    batch.execute('''
      CREATE TABLE match_players (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        matchId TEXT NOT NULL,
        teamId TEXT NOT NULL,
        playerId TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'playingXI',
        status INTEGER NOT NULL DEFAULT 0,
        runsScored INTEGER NOT NULL DEFAULT 0,
        ballsFaced INTEGER NOT NULL DEFAULT 0,
        fours INTEGER NOT NULL DEFAULT 0,
        sixes INTEGER NOT NULL DEFAULT 0,
        isOnStrike INTEGER NOT NULL DEFAULT 0,
        oversBowled REAL NOT NULL DEFAULT 0.0,
        runsConceded INTEGER NOT NULL DEFAULT 0,
        wicketsTaken INTEGER NOT NULL DEFAULT 0,
        maidens INTEGER NOT NULL DEFAULT 0,
        widesBowled INTEGER NOT NULL DEFAULT 0,
        noBallsBowled INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (matchId) REFERENCES matches (id) ON DELETE CASCADE,
        FOREIGN KEY (teamId) REFERENCES teams (id) ON DELETE CASCADE,
        FOREIGN KEY (playerId) REFERENCES players (id) ON DELETE CASCADE,
        UNIQUE (matchId, playerId)
      )
    ''');

    // Balls table - ball-by-ball data
    batch.execute('''
      CREATE TABLE balls (
        id TEXT PRIMARY KEY,
        matchId TEXT NOT NULL,
        innings INTEGER NOT NULL,
        overNumber INTEGER NOT NULL,
        ballNumber INTEGER NOT NULL,
        batsmanId TEXT NOT NULL,
        nonStrikerId TEXT NOT NULL DEFAULT '',
        bowlerId TEXT NOT NULL,
        runsScored INTEGER NOT NULL DEFAULT 0,
        baseRuns INTEGER NOT NULL DEFAULT 0,
        isWide INTEGER NOT NULL DEFAULT 0,
        isNoBall INTEGER NOT NULL DEFAULT 0,
        isLegBye INTEGER NOT NULL DEFAULT 0,
        isBye INTEGER NOT NULL DEFAULT 0,
        isWicket INTEGER NOT NULL DEFAULT 0,
        wicketType INTEGER,
        outBatsmanId TEXT,
        caughtById TEXT,
        runOutById TEXT,
        newBatsmanId TEXT,
        isPowerOver INTEGER NOT NULL DEFAULT 0,
        isHitBox INTEGER NOT NULL DEFAULT 0,
        isFreeHit INTEGER NOT NULL DEFAULT 0,
        superOverNumber INTEGER NOT NULL DEFAULT 0,
        shotZone TEXT,
        commentary TEXT,
        timestamp TEXT NOT NULL,
        FOREIGN KEY (matchId) REFERENCES matches (id) ON DELETE CASCADE,
        FOREIGN KEY (batsmanId) REFERENCES players (id),
        FOREIGN KEY (bowlerId) REFERENCES players (id)
      )
    ''');

    // Indexes for common queries
    batch.execute(
        'CREATE INDEX idx_balls_match ON balls (matchId, innings, overNumber, ballNumber)');
    batch.execute(
        'CREATE INDEX idx_balls_batsman ON balls (batsmanId)');
    batch.execute(
        'CREATE INDEX idx_balls_bowler ON balls (bowlerId)');
    batch.execute(
        'CREATE INDEX idx_balls_timestamp ON balls (matchId, timestamp)');
    batch.execute(
        'CREATE INDEX idx_matches_tournament ON matches (tournamentId)');
    batch.execute(
        'CREATE INDEX idx_matches_created ON matches (createdAt DESC)');
    // Partial index: two matches must never share a key, but any number may
    // have none yet.
    batch.execute(
        'CREATE UNIQUE INDEX idx_matches_join_key ON matches (joinKey) '
        'WHERE joinKey IS NOT NULL');
    batch.execute(
        'CREATE INDEX idx_team_players_team ON team_players (teamId)');
    batch.execute(
        'CREATE INDEX idx_team_players_player ON team_players (playerId)');
    batch.execute(
        'CREATE INDEX idx_match_players_match ON match_players (matchId)');
    batch.execute(
        'CREATE INDEX idx_match_players_player ON match_players (playerId)');
    batch.execute(
        'CREATE INDEX idx_tournament_teams ON tournament_teams (tournamentId)');

    await batch.commit(noResult: true);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Migrations MUST run in ascending version order. They used to be written
    // v3-then-v2, which happened to work only because they touched different
    // tables.
    if (oldVersion < 2) {
      // Add new columns to tournaments table for group/knockout support
      await _addColumn(db, 'tournaments',
          'numberOfGroups INTEGER NOT NULL DEFAULT 1');
      await _addColumn(db, 'tournaments', "groups TEXT NOT NULL DEFAULT '{}'");
      await _addColumn(db, 'tournaments',
          'qualifyPerGroup INTEGER NOT NULL DEFAULT 2');
      await _addColumn(db, 'tournaments',
          "stage TEXT NOT NULL DEFAULT 'group'");
      await _addColumn(db, 'tournaments',
          "knockoutMatches TEXT NOT NULL DEFAULT '[]'");
    }
    if (oldVersion < 3) {
      // Add nonStrikerId column to balls table
      await _addColumn(
          db, 'balls', "nonStrikerId TEXT NOT NULL DEFAULT ''");
    }
    if (oldVersion < 6) {
      // Abandoned matches (rain, bad light): one point each, excluded from NRR.
      await _addColumn(
          db, 'matches', 'isNoResult INTEGER NOT NULL DEFAULT 0');
    }
    if (oldVersion < 5) {
      // Live-match join key, generated when a match is created.
      await _addColumn(db, 'matches', 'joinKey TEXT');
      await db.execute(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_matches_join_key '
          'ON matches (joinKey) WHERE joinKey IS NOT NULL');
    }
    if (oldVersion < 4) {
      // battedFirstTeamId: fixes result strings and tournament NRR, which
      // previously inferred the first-batting side from battingTeamId (that
      // column holds whoever is batting NOW, so it is wrong after the innings
      // break).
      await _addColumn(db, 'matches', 'battedFirstTeamId TEXT');

      // Super-over support: the regular match is no longer destroyed when a
      // super over starts.
      for (final n in ['1', '2']) {
        await _addColumn(db, 'matches',
            'regularInnings${n}Runs INTEGER NOT NULL DEFAULT 0');
        await _addColumn(db, 'matches',
            'regularInnings${n}Wickets INTEGER NOT NULL DEFAULT 0');
        await _addColumn(db, 'matches',
            'regularInnings${n}Overs INTEGER NOT NULL DEFAULT 0');
      }
      await _addColumn(
          db, 'balls', 'superOverNumber INTEGER NOT NULL DEFAULT 0');
      await _addColumn(db, 'matches',
          'careerStatsApplied INTEGER NOT NULL DEFAULT 0');
      // Matches already finished before this flag existed have had their
      // career stats applied, so mark them to prevent a re-apply.
      await db.execute(
          'UPDATE matches SET careerStatsApplied = 1 WHERE isMatchComplete = 1');

      // Back-fill battedFirstTeamId for existing matches. For a match still in
      // its first innings the current batting side IS the first-batting side.
      // For one already past the break the sides were swapped, so the team
      // bowling now batted first.
      await db.execute('''
        UPDATE matches
           SET battedFirstTeamId = CASE
                 WHEN currentInnings = 1 THEN battingTeamId
                 ELSE bowlingTeamId
               END
         WHERE battedFirstTeamId IS NULL
      ''');
    }
  }

  /// ALTER TABLE ADD COLUMN that tolerates the column already being present
  /// (e.g. after a partially applied upgrade).
  Future<void> _addColumn(
      Database db, String table, String definition) async {
    try {
      await db.execute('ALTER TABLE $table ADD COLUMN $definition');
    } catch (_) {
      // Column already exists — nothing to do.
    }
  }

  // ---------------------------------------------------------------------------
  // Player CRUD
  // ---------------------------------------------------------------------------

  Future<void> insertPlayer(Player player) async {
    final db = await database;
    await db.insert('players', _playerToRow(player),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> insertPlayers(List<Player> players) async {
    final db = await database;
    final batch = db.batch();
    for (final player in players) {
      batch.insert('players', _playerToRow(player),
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<Player?> getPlayer(String id) async {
    final db = await database;
    final maps = await db.query('players', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return _playerFromRow(maps.first);
  }

  Future<List<Player>> getAllPlayers() async {
    final db = await database;
    final maps = await db.query('players', orderBy: 'name ASC');
    return maps.map(_playerFromRow).toList();
  }

  Future<void> updatePlayer(Player player) async {
    final db = await database;
    await db.update('players', _playerToRow(player),
        where: 'id = ?', whereArgs: [player.id]);
  }

  Future<void> deletePlayer(String id) async {
    final db = await database;
    await db.delete('players', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Player>> getPlayersByTeam(String teamId) async {
    final db = await database;
    final maps = await db.rawQuery('''
      SELECT p.* FROM players p
      INNER JOIN team_players tp ON p.id = tp.playerId
      WHERE tp.teamId = ?
      ORDER BY p.name ASC
    ''', [teamId]);
    return maps.map(_playerFromRow).toList();
  }

  Future<List<Player>> getPlayersByTeamAndRole(
      String teamId, String role) async {
    final db = await database;
    final maps = await db.rawQuery('''
      SELECT p.* FROM players p
      INNER JOIN team_players tp ON p.id = tp.playerId
      WHERE tp.teamId = ? AND tp.role = ?
      ORDER BY p.name ASC
    ''', [teamId, role]);
    return maps.map(_playerFromRow).toList();
  }

  /// Converts a Player to a flat row for the players table (career stats only).
  Map<String, dynamic> _playerToRow(Player player) {
    return {
      'id': player.id,
      'name': player.name,
      'totalMatches': player.totalMatches,
      'totalRunsScored': player.totalRunsScored,
      'totalBallsFaced': player.totalBallsFaced,
      'totalFours': player.totalFours,
      'totalSixes': player.totalSixes,
      'totalWicketsTaken': player.totalWicketsTaken,
      'totalOversBowled': player.totalOversBowled,
      'totalRunsConceded': player.totalRunsConceded,
      'totalCatches': player.totalCatches,
      'totalRunOuts': player.totalRunOuts,
      'highestScore': player.highestScore,
      'bestBowlingWickets': player.bestBowlingWickets,
      'bestBowlingRuns': player.bestBowlingRuns,
      'fifties': player.fifties,
      'hundreds': player.hundreds,
    };
  }

  /// Converts a players table row to a Player with career stats populated.
  Player _playerFromRow(Map<String, dynamic> map) {
    return Player(
      id: map['id'] as String,
      name: map['name'] as String,
      totalMatches: map['totalMatches'] as int? ?? 0,
      totalRunsScored: map['totalRunsScored'] as int? ?? 0,
      totalBallsFaced: map['totalBallsFaced'] as int? ?? 0,
      totalFours: map['totalFours'] as int? ?? 0,
      totalSixes: map['totalSixes'] as int? ?? 0,
      totalWicketsTaken: map['totalWicketsTaken'] as int? ?? 0,
      totalOversBowled: map['totalOversBowled'] as int? ?? 0,
      totalRunsConceded: map['totalRunsConceded'] as int? ?? 0,
      totalCatches: map['totalCatches'] as int? ?? 0,
      totalRunOuts: map['totalRunOuts'] as int? ?? 0,
      highestScore: map['highestScore'] as int? ?? 0,
      bestBowlingWickets: map['bestBowlingWickets'] as int? ?? 0,
      bestBowlingRuns: map['bestBowlingRuns'] as int? ?? 0,
      fifties: map['fifties'] as int? ?? 0,
      hundreds: map['hundreds'] as int? ?? 0,
    );
  }

  // ---------------------------------------------------------------------------
  // Team CRUD
  // ---------------------------------------------------------------------------

  Future<void> insertTeam(Team team) async {
    final db = await database;
    await db.transaction((txn) async {
      // Insert the team row
      await txn.insert('teams', _teamToRow(team),
          conflictAlgorithm: ConflictAlgorithm.replace);

      // Insert all squad players and link them
      for (final player in team.squad) {
        await txn.insert('players', _playerToRow(player),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.insert(
          'team_players',
          {'teamId': team.id, 'playerId': player.id, 'role': 'squad'},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      // Mark playing XI members
      for (final player in team.playingXI) {
        await txn.insert('players', _playerToRow(player),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.insert(
          'team_players',
          {'teamId': team.id, 'playerId': player.id, 'role': 'playingXI'},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      // Twelfth man
      if (team.twelfthMan != null) {
        await txn.insert('players', _playerToRow(team.twelfthMan!),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.insert(
          'team_players',
          {
            'teamId': team.id,
            'playerId': team.twelfthMan!.id,
            'role': 'twelfthMan'
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      // Bench players
      if (team.bench != null) {
        for (final player in team.bench!) {
          await txn.insert('players', _playerToRow(player),
              conflictAlgorithm: ConflictAlgorithm.ignore);
          await txn.insert(
            'team_players',
            {'teamId': team.id, 'playerId': player.id, 'role': 'bench'},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });
  }

  Future<Team?> getTeam(String id) async {
    final db = await database;
    final maps = await db.query('teams', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return _assembleTeam(db, maps.first);
  }

  Future<List<Team>> getAllTeams() async {
    final db = await database;
    final maps = await db.query('teams', orderBy: 'name ASC');
    final teams = <Team>[];
    for (final map in maps) {
      teams.add(await _assembleTeam(db, map));
    }
    return teams;
  }

  Future<void> updateTeam(Team team) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update('teams', _teamToRow(team),
          where: 'id = ?', whereArgs: [team.id]);

      // Clear existing team_players links and re-insert
      await txn.delete('team_players',
          where: 'teamId = ?', whereArgs: [team.id]);

      for (final player in team.squad) {
        await txn.insert('players', _playerToRow(player),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.update('players', {'name': player.name},
            where: 'id = ?', whereArgs: [player.id]);
        await txn.insert(
          'team_players',
          {'teamId': team.id, 'playerId': player.id, 'role': 'squad'},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final player in team.playingXI) {
        await txn.insert('players', _playerToRow(player),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.insert(
          'team_players',
          {'teamId': team.id, 'playerId': player.id, 'role': 'playingXI'},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      if (team.twelfthMan != null) {
        await txn.insert('players', _playerToRow(team.twelfthMan!),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.insert(
          'team_players',
          {
            'teamId': team.id,
            'playerId': team.twelfthMan!.id,
            'role': 'twelfthMan'
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      if (team.bench != null) {
        for (final player in team.bench!) {
          await txn.insert('players', _playerToRow(player),
              conflictAlgorithm: ConflictAlgorithm.ignore);
          await txn.insert(
            'team_players',
            {'teamId': team.id, 'playerId': player.id, 'role': 'bench'},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });
  }

  Future<void> deleteTeam(String id) async {
    final db = await database;
    await db.delete('teams', where: 'id = ?', whereArgs: [id]);
  }

  /// Assembles a full Team object from a teams row, loading related players.
  Future<Team> _assembleTeam(Database db, Map<String, dynamic> teamRow) async {
    final teamId = teamRow['id'] as String;

    // Load all team_players rows for this team
    final tpRows = await db.rawQuery('''
      SELECT tp.role, p.* FROM team_players tp
      INNER JOIN players p ON tp.playerId = p.id
      WHERE tp.teamId = ?
    ''', [teamId]);

    // The squad is EVERY player linked to the team; playingXI, bench and
    // twelfthMan are subsets of it.
    //
    // team_players has UNIQUE (teamId, playerId), so a player holds exactly one
    // role, and saving a match rewrites each participant's role to 'playingXI'.
    // Treating 'squad' as its own exclusive bucket therefore dropped every
    // player who had ever played a match out of the squad — so re-selecting a
    // saved team showed only the players who had never been picked.
    final squad = <Player>[];
    final playingXI = <Player>[];
    final bench = <Player>[];
    Player? twelfthMan;

    for (final row in tpRows) {
      final player = _playerFromRow(row);
      final role = row['role'] as String? ?? 'squad';

      squad.add(player);

      switch (role) {
        case 'playingXI':
          playingXI.add(player);
          break;
        case 'twelfthMan':
          twelfthMan = player;
          break;
        case 'bench':
          bench.add(player);
          break;
        case 'squad':
        default:
          // Squad-only: already added above.
          break;
      }
    }

    squad.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return Team(
      id: teamId,
      name: teamRow['name'] as String,
      squad: squad,
      playingXI: playingXI,
      twelfthMan: twelfthMan,
      bench: bench.isNotEmpty ? bench : null,
      matchesPlayed: teamRow['matchesPlayed'] as int? ?? 0,
      wins: teamRow['wins'] as int? ?? 0,
      losses: teamRow['losses'] as int? ?? 0,
      ties: teamRow['ties'] as int? ?? 0,
      noResults: teamRow['noResults'] as int? ?? 0,
      points: teamRow['points'] as int? ?? 0,
      nrr: (teamRow['nrr'] as num?)?.toDouble() ?? 0.0,
      totalRunsScored: teamRow['totalRunsScored'] as int? ?? 0,
      totalOversFaced: teamRow['totalOversFaced'] as int? ?? 0,
      totalRunsConceded: teamRow['totalRunsConceded'] as int? ?? 0,
      totalOversBowled: teamRow['totalOversBowled'] as int? ?? 0,
    );
  }

  Map<String, dynamic> _teamToRow(Team team) {
    return {
      'id': team.id,
      'name': team.name,
      'matchesPlayed': team.matchesPlayed,
      'wins': team.wins,
      'losses': team.losses,
      'ties': team.ties,
      'noResults': team.noResults,
      'points': team.points,
      'nrr': team.nrr,
      'totalRunsScored': team.totalRunsScored,
      'totalOversFaced': team.totalOversFaced,
      'totalRunsConceded': team.totalRunsConceded,
      'totalOversBowled': team.totalOversBowled,
    };
  }

  // ---------------------------------------------------------------------------
  // Match CRUD
  // ---------------------------------------------------------------------------

  Future<void> insertMatch(CricketMatch match) async {
    final db = await database;
    await db.transaction((txn) async {
      // Ensure both teams exist
      await txn.insert('teams', _teamToRow(match.team1),
          conflictAlgorithm: ConflictAlgorithm.ignore);
      await txn.insert('teams', _teamToRow(match.team2),
          conflictAlgorithm: ConflictAlgorithm.ignore);

      // Insert match row
      await txn.insert('matches', _matchToRow(match),
          conflictAlgorithm: ConflictAlgorithm.replace);

      // Insert match config
      final configRow = match.config.toMap();
      configRow['matchId'] = match.id;
      await txn.insert('match_config', configRow,
          conflictAlgorithm: ConflictAlgorithm.replace);

      // Insert match players + team_players for team1
      for (final player in match.team1.playingXI) {
        await txn.insert('players', _playerToRow(player),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        final mpMap = _matchPlayerToRow(match.id, match.team1.id, player);
        await txn.insert('match_players', mpMap,
            conflictAlgorithm: ConflictAlgorithm.replace);
        // Also ensure team_players has playingXI role
        await txn.insert('team_players', {
          'teamId': match.team1.id,
          'playerId': player.id,
          'role': 'playingXI',
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final player in match.team1.squad) {
        await txn.insert('players', _playerToRow(player),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.insert('team_players', {
          'teamId': match.team1.id,
          'playerId': player.id,
          'role': 'squad',
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }

      // Insert match players + team_players for team2
      for (final player in match.team2.playingXI) {
        await txn.insert('players', _playerToRow(player),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        final mpMap = _matchPlayerToRow(match.id, match.team2.id, player);
        await txn.insert('match_players', mpMap,
            conflictAlgorithm: ConflictAlgorithm.replace);
        await txn.insert('team_players', {
          'teamId': match.team2.id,
          'playerId': player.id,
          'role': 'playingXI',
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final player in match.team2.squad) {
        await txn.insert('players', _playerToRow(player),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.insert('team_players', {
          'teamId': match.team2.id,
          'playerId': player.id,
          'role': 'squad',
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }

      // Insert all balls from both innings using batch within the transaction
      for (final ball in match.innings1Balls) {
        await txn.insert('balls', ball.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final ball in match.innings2Balls) {
        await txn.insert('balls', ball.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<CricketMatch?> getMatch(String id) async {
    final db = await database;
    final maps = await db.query('matches', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return _assembleMatch(db, maps.first);
  }

  Future<List<CricketMatch>> getAllMatches() async {
    final db = await database;
    final maps = await db.query('matches', orderBy: 'createdAt DESC');
    final matches = <CricketMatch>[];
    for (final map in maps) {
      matches.add(await _assembleMatch(db, map));
    }
    return matches;
  }

  Future<List<CricketMatch>> getMatchesByTournament(
      String tournamentId) async {
    final db = await database;
    final maps = await db.query('matches',
        where: 'tournamentId = ?',
        whereArgs: [tournamentId],
        orderBy: 'createdAt ASC');
    final matches = <CricketMatch>[];
    for (final map in maps) {
      matches.add(await _assembleMatch(db, map));
    }
    return matches;
  }

  Future<List<CricketMatch>> getRecentMatches({int limit = 20}) async {
    final db = await database;
    final maps =
        await db.query('matches', orderBy: 'createdAt DESC', limit: limit);
    final matches = <CricketMatch>[];
    for (final map in maps) {
      matches.add(await _assembleMatch(db, map));
    }
    return matches;
  }

  Future<List<CricketMatch>> getIncompleteMatches() async {
    final db = await database;
    final maps = await db.query('matches',
        where: 'isMatchComplete = 0', orderBy: 'createdAt DESC');
    final matches = <CricketMatch>[];
    for (final map in maps) {
      matches.add(await _assembleMatch(db, map));
    }
    return matches;
  }

  Future<void> updateMatch(CricketMatch match) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update('matches', _matchToRow(match),
          where: 'id = ?', whereArgs: [match.id]);

      // Update config
      final configRow = match.config.toMap();
      configRow['matchId'] = match.id;
      await txn.update('match_config', configRow,
          where: 'matchId = ?', whereArgs: [match.id]);

      // Update match players for team1
      for (final player in match.team1.playingXI) {
        final mpMap = _matchPlayerToRow(match.id, match.team1.id, player);
        await txn.insert('match_players', mpMap,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }

      // Update match players for team2
      for (final player in match.team2.playingXI) {
        final mpMap = _matchPlayerToRow(match.id, match.team2.id, player);
        await txn.insert('match_players', mpMap,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }

      // Save ALL balls (upsert — insert or replace)
      for (final ball in match.innings1Balls) {
        await txn.insert('balls', ball.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final ball in match.innings2Balls) {
        await txn.insert('balls', ball.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }

      // Also ensure team_players are saved
      for (final player in match.team1.playingXI) {
        await txn.insert('players', _playerToRow(player),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.insert('team_players', {
          'teamId': match.team1.id,
          'playerId': player.id,
          'role': 'playingXI',
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final player in match.team2.playingXI) {
        await txn.insert('players', _playerToRow(player),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.insert('team_players', {
          'teamId': match.team2.id,
          'playerId': player.id,
          'role': 'playingXI',
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  /// Every join key already in use, so a newly generated one can avoid them.
  Future<Set<String>> getUsedJoinKeys() async {
    final db = await database;
    final rows = await db.query('matches',
        columns: ['joinKey'], where: 'joinKey IS NOT NULL');
    return rows
        .map((r) => r['joinKey'] as String?)
        .whereType<String>()
        .toSet();
  }

  /// Finds a match by its join key. Returns null when no match has that key.
  Future<CricketMatch?> getMatchByJoinKey(String joinKey) async {
    final db = await database;
    final maps = await db.query('matches',
        where: 'joinKey = ?', whereArgs: [joinKey], limit: 1);
    if (maps.isEmpty) return null;
    return _assembleMatch(db, maps.first);
  }

  /// Saves the match AND removes any ball rows that are no longer part of it.
  ///
  /// [updateMatch] only upserts, so a ball removed by undo used to survive in
  /// the `balls` table and reappear on the next load. Use this after any
  /// operation that can shorten an innings.
  Future<void> updateMatchAndPruneBalls(CricketMatch match) async {
    await updateMatch(match);

    final keepIds = <String>{
      ...match.innings1Balls.map((b) => b.id),
      ...match.innings2Balls.map((b) => b.id),
      ...match.regularInnings1Balls.map((b) => b.id),
      ...match.regularInnings2Balls.map((b) => b.id),
    };

    final db = await database;
    if (keepIds.isEmpty) {
      await db.delete('balls', where: 'matchId = ?', whereArgs: [match.id]);
      return;
    }
    final placeholders = List.filled(keepIds.length, '?').join(',');
    await db.delete(
      'balls',
      where: 'matchId = ? AND id NOT IN ($placeholders)',
      whereArgs: [match.id, ...keepIds],
    );
  }

  Future<void> deleteMatch(String id) async {
    final db = await database;
    // Foreign key cascades will clean up match_config, match_players, balls
    await db.delete('matches', where: 'id = ?', whereArgs: [id]);
  }

  Map<String, dynamic> _matchToRow(CricketMatch match) {
    return {
      'id': match.id,
      'tournamentId': match.tournamentId,
      'matchType': match.matchType.index,
      'team1Id': match.team1.id,
      'team2Id': match.team2.id,
      'tossWonByTeamId': match.tossWonByTeamId,
      'tossDecision': match.tossDecision,
      'battingTeamId': match.battingTeam?.id,
      'bowlingTeamId': match.bowlingTeam?.id,
      'battedFirstTeamId': match.battedFirstTeamId,
      'joinKey': match.joinKey,
      'isNoResult': match.isNoResult ? 1 : 0,
      'currentInnings': match.currentInnings,
      'innings1Status': match.innings1Status.index,
      'innings2Status': match.innings2Status.index,
      'innings1Runs': match.innings1Runs,
      'innings1Wickets': match.innings1Wickets,
      'innings1Overs': match.innings1Overs,
      'innings2Runs': match.innings2Runs,
      'innings2Wickets': match.innings2Wickets,
      'innings2Overs': match.innings2Overs,
      'currentBatsmanStrikeId': match.currentBatsmanStrikeId,
      'currentBatsmanNonStrikeId': match.currentBatsmanNonStrikeId,
      'currentBowlerId': match.currentBowlerId,
      'currentOverBalls': match.currentOverBalls,
      'isMatchComplete': match.isMatchComplete ? 1 : 0,
      'winnerTeamId': match.winnerTeamId,
      'result': match.result,
      'createdAt': match.createdAt.toIso8601String(),
      'team1PowerOversUsed': json.encode(match.team1PowerOversUsed),
      'team2PowerOversUsed': json.encode(match.team2PowerOversUsed),
      'currentOverIsPowerOver': match.currentOverIsPowerOver ? 1 : 0,
      'isSuperOver': match.isSuperOver ? 1 : 0,
      'superOverCount': match.superOverCount,
      'careerStatsApplied': match.careerStatsApplied ? 1 : 0,
      'regularInnings1Runs': match.regularInnings1Runs,
      'regularInnings1Wickets': match.regularInnings1Wickets,
      'regularInnings1Overs': match.regularInnings1Overs,
      'regularInnings2Runs': match.regularInnings2Runs,
      'regularInnings2Wickets': match.regularInnings2Wickets,
      'regularInnings2Overs': match.regularInnings2Overs,
    };
  }

  Map<String, dynamic> _matchPlayerToRow(
      String matchId, String teamId, Player player) {
    return {
      'matchId': matchId,
      'teamId': teamId,
      'playerId': player.id,
      'role': 'playingXI',
      'status': player.status.index,
      'runsScored': player.runsScored,
      'ballsFaced': player.ballsFaced,
      'fours': player.fours,
      'sixes': player.sixes,
      'isOnStrike': player.isOnStrike ? 1 : 0,
      'oversBowled': player.oversBowled,
      'runsConceded': player.runsConceded,
      'wicketsTaken': player.wicketsTaken,
      'maidens': player.maidens,
      'widesBowled': player.widesBowled,
      'noBallsBowled': player.noBallsBowled,
    };
  }

  /// Assembles a full CricketMatch from a matches row, loading related data.
  Future<CricketMatch> _assembleMatch(
      Database db, Map<String, dynamic> row) async {
    final matchId = row['id'] as String;
    final team1Id = row['team1Id'] as String;
    final team2Id = row['team2Id'] as String;

    // Load teams
    final team1Rows =
        await db.query('teams', where: 'id = ?', whereArgs: [team1Id]);
    final team2Rows =
        await db.query('teams', where: 'id = ?', whereArgs: [team2Id]);

    Team team1;
    Team team2;

    if (team1Rows.isNotEmpty) {
      team1 = await _assembleTeam(db, team1Rows.first);
    } else {
      team1 = Team(id: team1Id, name: 'Unknown');
    }

    if (team2Rows.isNotEmpty) {
      team2 = await _assembleTeam(db, team2Rows.first);
    } else {
      team2 = Team(id: team2Id, name: 'Unknown');
    }

    // Load match players and overlay their match-specific stats onto team playingXI
    final mpRows = await db.query('match_players',
        where: 'matchId = ?', whereArgs: [matchId]);

    final team1PlayingXI = <Player>[];
    final team2PlayingXI = <Player>[];

    for (final mp in mpRows) {
      final playerId = mp['playerId'] as String;
      final teamId = mp['teamId'] as String;

      // Find the base player - search playingXI, squad, and all lists
      final basePlayer =
          team1.playingXI.cast<Player?>().firstWhere((p) => p?.id == playerId,
                  orElse: () => null) ??
              team2.playingXI.cast<Player?>().firstWhere((p) => p?.id == playerId,
                  orElse: () => null) ??
              team1.squad.cast<Player?>().firstWhere((p) => p?.id == playerId,
                  orElse: () => null) ??
              team2.squad.cast<Player?>().firstWhere((p) => p?.id == playerId,
                  orElse: () => null);

      final player = Player(
        id: playerId,
        name: basePlayer?.name ?? 'Unknown',
        teamId: teamId,
        status: PlayerStatus.values[mp['status'] as int? ?? 0],
        runsScored: mp['runsScored'] as int? ?? 0,
        ballsFaced: mp['ballsFaced'] as int? ?? 0,
        fours: mp['fours'] as int? ?? 0,
        sixes: mp['sixes'] as int? ?? 0,
        isOnStrike: (mp['isOnStrike'] as int? ?? 0) == 1,
        oversBowled: (mp['oversBowled'] as num?)?.toDouble() ?? 0.0,
        runsConceded: mp['runsConceded'] as int? ?? 0,
        wicketsTaken: mp['wicketsTaken'] as int? ?? 0,
        maidens: mp['maidens'] as int? ?? 0,
        widesBowled: mp['widesBowled'] as int? ?? 0,
        noBallsBowled: mp['noBallsBowled'] as int? ?? 0,
        // Career stats from base player
        totalMatches: basePlayer?.totalMatches ?? 0,
        totalRunsScored: basePlayer?.totalRunsScored ?? 0,
        totalBallsFaced: basePlayer?.totalBallsFaced ?? 0,
        totalFours: basePlayer?.totalFours ?? 0,
        totalSixes: basePlayer?.totalSixes ?? 0,
        totalWicketsTaken: basePlayer?.totalWicketsTaken ?? 0,
        totalOversBowled: basePlayer?.totalOversBowled ?? 0,
        totalRunsConceded: basePlayer?.totalRunsConceded ?? 0,
        totalCatches: basePlayer?.totalCatches ?? 0,
        totalRunOuts: basePlayer?.totalRunOuts ?? 0,
        highestScore: basePlayer?.highestScore ?? 0,
        bestBowlingWickets: basePlayer?.bestBowlingWickets ?? 0,
        bestBowlingRuns: basePlayer?.bestBowlingRuns ?? 0,
        fifties: basePlayer?.fifties ?? 0,
        hundreds: basePlayer?.hundreds ?? 0,
      );

      if (teamId == team1Id) {
        team1PlayingXI.add(player);
      } else {
        team2PlayingXI.add(player);
      }
    }

    // Overlay playing XI onto teams
    if (team1PlayingXI.isNotEmpty) {
      team1 = team1.copyWith(playingXI: team1PlayingXI);
    }
    if (team2PlayingXI.isNotEmpty) {
      team2 = team2.copyWith(playingXI: team2PlayingXI);
    }

    // Load config
    final configRows = await db.query('match_config',
        where: 'matchId = ?', whereArgs: [matchId]);
    final config = configRows.isNotEmpty
        ? MatchConfig.fromMap(configRows.first)
        : MatchConfig();

    // Load balls
    final ballRows = await db.query('balls',
        where: 'matchId = ?',
        whereArgs: [matchId],
        orderBy: 'superOverNumber ASC, innings ASC, timestamp ASC');

    final superOverCount = row['superOverCount'] as int? ?? 0;

    // Regular-match deliveries carry superOverNumber 0; each super over has its
    // own number. Without this split the super over and the regular innings
    // both claim innings 1/2 and overwrite each other on load.
    final regularInnings1Balls = <Ball>[];
    final regularInnings2Balls = <Ball>[];
    final innings1Balls = <Ball>[];
    final innings2Balls = <Ball>[];

    for (final ballRow in ballRows) {
      final ball = Ball.fromMap(ballRow);

      if (superOverCount > 0 && ball.superOverNumber == 0) {
        // Regular match data, preserved behind the active super over.
        if (ball.innings == 1) {
          regularInnings1Balls.add(ball);
        } else {
          regularInnings2Balls.add(ball);
        }
        continue;
      }
      if (ball.superOverNumber != superOverCount) {
        // A delivery from an earlier super over — not the live one.
        continue;
      }

      if (ball.innings == 1) {
        innings1Balls.add(ball);
      } else {
        innings2Balls.add(ball);
      }
    }

    // Resolve batting/bowling team references
    final battingTeamId = row['battingTeamId'] as String?;
    final bowlingTeamId = row['bowlingTeamId'] as String?;

    return CricketMatch(
      id: matchId,
      tournamentId: row['tournamentId'] as String?,
      matchType: MatchType.values[row['matchType'] as int? ?? 1],
      config: config,
      team1: team1,
      team2: team2,
      tossWonByTeamId: row['tossWonByTeamId'] as String?,
      tossDecision: row['tossDecision'] as String?,
      battingTeam: battingTeamId == team1.id
          ? team1
          : battingTeamId == team2.id
              ? team2
              : null,
      bowlingTeam: bowlingTeamId == team1.id
          ? team1
          : bowlingTeamId == team2.id
              ? team2
              : null,
      // Falls back the same way CricketMatch.fromMap does, for rows written
      // before this column existed.
      battedFirstTeamId: row['battedFirstTeamId'] as String? ??
          ((row['currentInnings'] as int? ?? 1) == 1
              ? battingTeamId
              : bowlingTeamId),
      joinKey: row['joinKey'] as String?,
      isNoResult: (row['isNoResult'] as int? ?? 0) == 1,
      currentInnings: row['currentInnings'] as int? ?? 1,
      innings1Status: InningsStatus.values[row['innings1Status'] as int? ?? 0],
      innings2Status: InningsStatus.values[row['innings2Status'] as int? ?? 0],
      innings1Runs: row['innings1Runs'] as int? ?? 0,
      innings1Wickets: row['innings1Wickets'] as int? ?? 0,
      innings1Overs: row['innings1Overs'] as int? ?? 0,
      innings1Balls: innings1Balls,
      innings2Runs: row['innings2Runs'] as int? ?? 0,
      innings2Wickets: row['innings2Wickets'] as int? ?? 0,
      innings2Overs: row['innings2Overs'] as int? ?? 0,
      innings2Balls: innings2Balls,
      currentBatsmanStrikeId: row['currentBatsmanStrikeId'] as String?,
      currentBatsmanNonStrikeId: row['currentBatsmanNonStrikeId'] as String?,
      currentBowlerId: row['currentBowlerId'] as String?,
      currentOverBalls: row['currentOverBalls'] as int? ?? 0,
      isMatchComplete: (row['isMatchComplete'] as int? ?? 0) == 1,
      winnerTeamId: row['winnerTeamId'] as String?,
      result: row['result'] as String?,
      createdAt: row['createdAt'] != null
          ? DateTime.parse(row['createdAt'] as String)
          : DateTime.now(),
      team1PowerOversUsed:
          (json.decode(row['team1PowerOversUsed'] as String? ?? '[]')
                  as List<dynamic>)
              .cast<int>(),
      team2PowerOversUsed:
          (json.decode(row['team2PowerOversUsed'] as String? ?? '[]')
                  as List<dynamic>)
              .cast<int>(),
      currentOverIsPowerOver:
          (row['currentOverIsPowerOver'] as int? ?? 0) == 1,
      isSuperOver: (row['isSuperOver'] as int? ?? 0) == 1,
      superOverCount: superOverCount,
      careerStatsApplied:
          (row['careerStatsApplied'] as int? ?? 0) == 1,
      regularInnings1Balls: regularInnings1Balls,
      regularInnings2Balls: regularInnings2Balls,
      regularInnings1Runs: row['regularInnings1Runs'] as int? ?? 0,
      regularInnings1Wickets: row['regularInnings1Wickets'] as int? ?? 0,
      regularInnings1Overs: row['regularInnings1Overs'] as int? ?? 0,
      regularInnings2Runs: row['regularInnings2Runs'] as int? ?? 0,
      regularInnings2Wickets: row['regularInnings2Wickets'] as int? ?? 0,
      regularInnings2Overs: row['regularInnings2Overs'] as int? ?? 0,
    );
  }

  // ---------------------------------------------------------------------------
  // Ball CRUD (auto-save on every delivery)
  // ---------------------------------------------------------------------------

  /// Inserts a ball immediately when scored. This is the core auto-save method.
  Future<void> insertBall(Ball ball) async {
    final db = await database;
    await db.insert('balls', ball.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Batch insert multiple balls (for restoring or importing match data).
  Future<void> insertBalls(List<Ball> balls) async {
    final db = await database;
    final batch = db.batch();
    for (final ball in balls) {
      batch.insert('balls', ball.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<List<Ball>> getBallsByMatch(String matchId) async {
    final db = await database;
    final maps = await db.query('balls',
        where: 'matchId = ?',
        whereArgs: [matchId],
        orderBy: 'superOverNumber ASC, innings ASC, timestamp ASC');
    return maps.map((m) => Ball.fromMap(m)).toList();
  }

  Future<List<Ball>> getBallsByInnings(String matchId, int innings) async {
    final db = await database;
    final maps = await db.query('balls',
        where: 'matchId = ? AND innings = ?',
        whereArgs: [matchId, innings],
        orderBy: 'overNumber ASC, ballNumber ASC');
    return maps.map((m) => Ball.fromMap(m)).toList();
  }

  Future<List<Ball>> getBallsByOver(
      String matchId, int innings, int overNumber) async {
    final db = await database;
    final maps = await db.query('balls',
        where: 'matchId = ? AND innings = ? AND overNumber = ?',
        whereArgs: [matchId, innings, overNumber],
        orderBy: 'ballNumber ASC');
    return maps.map((m) => Ball.fromMap(m)).toList();
  }

  /// Gets the last ball bowled in a match (for undo operations).
  Future<Ball?> getLastBall(String matchId) async {
    final db = await database;
    final maps = await db.query('balls',
        where: 'matchId = ?',
        whereArgs: [matchId],
        orderBy: 'timestamp DESC',
        limit: 1);
    if (maps.isEmpty) return null;
    return Ball.fromMap(maps.first);
  }

  /// Gets the last N balls for a match (for recent ball display).
  Future<List<Ball>> getLastNBalls(String matchId, int n) async {
    final db = await database;
    final maps = await db.query('balls',
        where: 'matchId = ?',
        whereArgs: [matchId],
        orderBy: 'timestamp DESC',
        limit: n);
    return maps.reversed.map((m) => Ball.fromMap(m)).toList();
  }

  /// Deletes a specific ball (for undo). Returns the deleted ball or null.
  Future<Ball?> deleteBall(String ballId) async {
    final db = await database;
    final maps =
        await db.query('balls', where: 'id = ?', whereArgs: [ballId]);
    if (maps.isEmpty) return null;
    final ball = Ball.fromMap(maps.first);
    await db.delete('balls', where: 'id = ?', whereArgs: [ballId]);
    return ball;
  }

  /// Deletes the last ball of a match (convenience method for undo).
  Future<Ball?> undoLastBall(String matchId) async {
    final lastBall = await getLastBall(matchId);
    if (lastBall == null) return null;
    await deleteBall(lastBall.id);
    return lastBall;
  }

  // ---------------------------------------------------------------------------
  // Tournament CRUD
  // ---------------------------------------------------------------------------

  Future<void> insertTournament(Tournament tournament) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        'tournaments',
        {
          'id': tournament.id,
          'name': tournament.name,
          'defaultConfig': json.encode(tournament.defaultConfig.toMap()),
          'isComplete': tournament.isComplete ? 1 : 0,
          'winnerId': tournament.winnerId,
          'createdAt': tournament.createdAt.toIso8601String(),
          'numberOfGroups': tournament.numberOfGroups,
          'groups': json.encode(tournament.groups),
          'qualifyPerGroup': tournament.qualifyPerGroup,
          'stage': tournament.stage,
          'knockoutMatches': json.encode(
              tournament.knockoutMatches.map((m) => m.toMap()).toList()),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      // Link teams
      for (final team in tournament.teams) {
        await txn.insert('teams', _teamToRow(team),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.insert(
          'tournament_teams',
          {'tournamentId': tournament.id, 'teamId': team.id},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      // Insert matches that belong to this tournament
      for (final match in tournament.matches) {
        final matchWithTournament =
            match.copyWith(tournamentId: tournament.id);
        await txn.insert('teams', _teamToRow(matchWithTournament.team1),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.insert('teams', _teamToRow(matchWithTournament.team2),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.insert('matches', _matchToRow(matchWithTournament),
            conflictAlgorithm: ConflictAlgorithm.replace);

        final configRow = matchWithTournament.config.toMap();
        configRow['matchId'] = matchWithTournament.id;
        await txn.insert('match_config', configRow,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<Tournament?> getTournament(String id) async {
    final db = await database;
    final maps =
        await db.query('tournaments', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return _assembleTournament(db, maps.first);
  }

  Future<List<Tournament>> getAllTournaments() async {
    final db = await database;
    final maps = await db.query('tournaments', orderBy: 'createdAt DESC');
    final tournaments = <Tournament>[];
    for (final map in maps) {
      tournaments.add(await _assembleTournament(db, map));
    }
    return tournaments;
  }

  Future<void> updateTournament(Tournament tournament) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update(
        'tournaments',
        {
          'name': tournament.name,
          'defaultConfig': json.encode(tournament.defaultConfig.toMap()),
          'isComplete': tournament.isComplete ? 1 : 0,
          'winnerId': tournament.winnerId,
          'numberOfGroups': tournament.numberOfGroups,
          'groups': json.encode(tournament.groups),
          'qualifyPerGroup': tournament.qualifyPerGroup,
          'stage': tournament.stage,
          'knockoutMatches': json.encode(
              tournament.knockoutMatches.map((m) => m.toMap()).toList()),
        },
        where: 'id = ?',
        whereArgs: [tournament.id],
      );

      // Re-link teams
      await txn.delete('tournament_teams',
          where: 'tournamentId = ?', whereArgs: [tournament.id]);
      for (final team in tournament.teams) {
        await txn.insert('teams', _teamToRow(team),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.insert(
          'tournament_teams',
          {'tournamentId': tournament.id, 'teamId': team.id},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> deleteTournament(String id) async {
    final db = await database;
    await db.delete('tournaments', where: 'id = ?', whereArgs: [id]);
  }

  Future<Tournament> _assembleTournament(
      Database db, Map<String, dynamic> row) async {
    final tournamentId = row['id'] as String;

    // Load teams via junction table
    final ttRows = await db.rawQuery('''
      SELECT t.* FROM teams t
      INNER JOIN tournament_teams tt ON t.id = tt.teamId
      WHERE tt.tournamentId = ?
    ''', [tournamentId]);

    final teams = <Team>[];
    for (final ttRow in ttRows) {
      teams.add(await _assembleTeam(db, ttRow));
    }

    // Parse knockoutMatches JSON to get knockout match IDs
    final knockoutStr = row['knockoutMatches'] as String? ?? '[]';
    final decodedKnockout = json.decode(knockoutStr);
    final knockoutMatchIds = <String>{};
    if (decodedKnockout is List) {
      for (final km in decodedKnockout) {
        if (km is Map<String, dynamic> && km['id'] != null) {
          knockoutMatchIds.add(km['id'] as String);
        }
      }
    }

    // Load all matches from DB
    final matchRows = await db.query('matches',
        where: 'tournamentId = ?',
        whereArgs: [tournamentId],
        orderBy: 'createdAt ASC');

    final allDbMatches = <CricketMatch>[];
    for (final matchRow in matchRows) {
      allDbMatches.add(await _assembleMatch(db, matchRow));
    }

    // Split into group and knockout matches
    final groupMatches = <CricketMatch>[];
    final knockoutMatches = <CricketMatch>[];
    for (final match in allDbMatches) {
      if (knockoutMatchIds.contains(match.id)) {
        knockoutMatches.add(match);
      } else {
        groupMatches.add(match);
      }
    }

    // Parse defaultConfig
    final configStr = row['defaultConfig'] as String? ?? '{}';
    final configMap = json.decode(configStr) as Map<String, dynamic>;

    // Parse groups
    Map<String, List<String>> parsedGroups = {};
    final groupsStr = row['groups'] as String? ?? '{}';
    final decodedGroups = json.decode(groupsStr);
    if (decodedGroups is Map) {
      parsedGroups = decodedGroups.map((k, v) =>
          MapEntry(k as String, (v as List).cast<String>()));
    }

    return Tournament(
      id: tournamentId,
      name: row['name'] as String,
      teams: teams,
      matches: groupMatches,
      knockoutMatches: knockoutMatches,
      defaultConfig: MatchConfig.fromMap(configMap),
      isComplete: (row['isComplete'] as int? ?? 0) == 1,
      winnerId: row['winnerId'] as String?,
      createdAt: row['createdAt'] != null
          ? DateTime.parse(row['createdAt'] as String)
          : DateTime.now(),
      numberOfGroups: row['numberOfGroups'] as int? ?? 1,
      groups: parsedGroups,
      qualifyPerGroup: row['qualifyPerGroup'] as int? ?? 2,
      stage: row['stage'] as String? ?? 'group',
    );
  }

  // ---------------------------------------------------------------------------
  // Career stats (aggregated from ball-by-ball data)
  // ---------------------------------------------------------------------------

  // The same rules as Ball.batterRuns / bowlerRuns / isBowlerWicket, for
  // totals worked out in the database. Super overs do not count towards
  // career figures, as in international records.
  static const batterRunsSql =
      'CASE WHEN isWide = 1 OR isBye = 1 OR isLegBye = 1 THEN 0 '
      'WHEN isNoBall = 1 AND runsScored > 0 THEN runsScored - 1 '
      'ELSE runsScored END';
  static const bowlerRunsSql =
      'CASE WHEN isBye = 1 OR isLegBye = 1 THEN '
      '(CASE WHEN isNoBall = 1 AND runsScored > 0 THEN 1 ELSE 0 END) '
      'ELSE runsScored END';
  static final _bowlerWicketSql = 'isWicket = 1 AND wicketType NOT IN '
      '(${WicketType.runOut.index}, ${WicketType.retiredHurt.index}, '
      '${WicketType.retiredOut.index})';

  /// Aggregates batting stats for a player across all matches from ball data.
  Future<Map<String, dynamic>> getPlayerBattingStats(String playerId) async {
    final db = await database;

    // Total runs, balls faced, fours, sixes from ball data
    final battingRows = await db.rawQuery('''
      SELECT
        COUNT(DISTINCT matchId) as matchesBatted,
        SUM(CASE WHEN isWide = 0 THEN 1 ELSE 0 END) as ballsFaced,
        SUM($batterRunsSql) as totalRuns,
        SUM(CASE WHEN baseRuns = 4 AND isLegBye = 0 AND isBye = 0 THEN 1 ELSE 0 END) as fours,
        SUM(CASE WHEN baseRuns = 6 AND isLegBye = 0 AND isBye = 0 THEN 1 ELSE 0 END) as sixes
      FROM balls
      WHERE batsmanId = ? AND isWide = 0 AND superOverNumber = 0
    ''', [playerId]);

    // Dismissals count
    final dismissalRows = await db.rawQuery('''
      SELECT COUNT(*) as timesOut
      FROM balls
      WHERE outBatsmanId = ? AND isWicket = 1 AND superOverNumber = 0
        AND wicketType != ${WicketType.retiredHurt.index}
    ''', [playerId]);

    // Per-innings scores for highest score, 50s, 100s
    final inningsScores = await db.rawQuery('''
      SELECT matchId, innings,
        SUM($batterRunsSql) as inningsRuns
      FROM balls
      WHERE batsmanId = ? AND isWide = 0 AND superOverNumber = 0
      GROUP BY matchId, innings
      ORDER BY inningsRuns DESC
    ''', [playerId]);

    int highestScore = 0;
    int fifties = 0;
    int hundreds = 0;
    for (final row in inningsScores) {
      final runs = row['inningsRuns'] as int? ?? 0;
      if (runs > highestScore) highestScore = runs;
      if (runs >= 100) {
        hundreds++;
      } else if (runs >= 50) {
        fifties++;
      }
    }

    final totalRuns =
        (battingRows.first['totalRuns'] as int?) ?? 0;
    final ballsFaced =
        (battingRows.first['ballsFaced'] as int?) ?? 0;
    final timesOut =
        (dismissalRows.first['timesOut'] as int?) ?? 0;

    return {
      'playerId': playerId,
      'matchesBatted': battingRows.first['matchesBatted'] ?? 0,
      'totalRuns': totalRuns,
      'ballsFaced': ballsFaced,
      'fours': battingRows.first['fours'] ?? 0,
      'sixes': battingRows.first['sixes'] ?? 0,
      'highestScore': highestScore,
      'fifties': fifties,
      'hundreds': hundreds,
      'timesOut': timesOut,
      'average': timesOut > 0 ? (totalRuns / timesOut) : totalRuns.toDouble(),
      'strikeRate':
          ballsFaced > 0 ? (totalRuns / ballsFaced * 100) : 0.0,
    };
  }

  /// Aggregates bowling stats for a player across all matches from ball data.
  Future<Map<String, dynamic>> getPlayerBowlingStats(String playerId) async {
    final db = await database;

    final bowlingRows = await db.rawQuery('''
      SELECT
        COUNT(DISTINCT matchId) as matchesBowled,
        SUM($bowlerRunsSql) as totalRunsConceded,
        SUM(CASE WHEN isWide = 0 AND isNoBall = 0 THEN 1 ELSE 0 END) as legalBalls,
        SUM(CASE WHEN isWide = 1 THEN 1 ELSE 0 END) as wides,
        SUM(CASE WHEN isNoBall = 1 THEN 1 ELSE 0 END) as noBalls,
        SUM(CASE WHEN $_bowlerWicketSql THEN 1 ELSE 0 END) as totalWickets
      FROM balls
      WHERE bowlerId = ? AND superOverNumber = 0
    ''', [playerId]);

    // Per-innings bowling figures for best bowling
    final bowlingFigures = await db.rawQuery('''
      SELECT matchId, innings,
        SUM(CASE WHEN $_bowlerWicketSql THEN 1 ELSE 0 END) as wickets,
        SUM($bowlerRunsSql) as runsConceded
      FROM balls
      WHERE bowlerId = ? AND superOverNumber = 0
      GROUP BY matchId, innings
      ORDER BY wickets DESC, runsConceded ASC
    ''', [playerId]);

    int bestWickets = 0;
    int bestRuns = 0;
    if (bowlingFigures.isNotEmpty) {
      bestWickets = bowlingFigures.first['wickets'] as int? ?? 0;
      bestRuns = bowlingFigures.first['runsConceded'] as int? ?? 0;
    }

    // Maidens: count overs where bowler conceded 0 runs on legal balls
    final maidenRows = await db.rawQuery('''
      SELECT COUNT(*) as maidens FROM (
        SELECT matchId, innings, overNumber,
          SUM($bowlerRunsSql) as overRuns,
          SUM(CASE WHEN isWide = 0 AND isNoBall = 0 THEN 1 ELSE 0 END) as legalBalls
        FROM balls
        WHERE bowlerId = ? AND superOverNumber = 0
        GROUP BY matchId, innings, overNumber
        HAVING overRuns = 0 AND legalBalls = 6
      )
    ''', [playerId]);

    final legalBalls =
        (bowlingRows.first['legalBalls'] as int?) ?? 0;
    final totalRuns =
        (bowlingRows.first['totalRunsConceded'] as int?) ?? 0;
    final totalWickets =
        (bowlingRows.first['totalWickets'] as int?) ?? 0;
    final overs = legalBalls ~/ 6;
    final remainingBalls = legalBalls % 6;

    return {
      'playerId': playerId,
      'matchesBowled': bowlingRows.first['matchesBowled'] ?? 0,
      'totalRunsConceded': totalRuns,
      'totalWickets': totalWickets,
      'legalBalls': legalBalls,
      'overs': '$overs.$remainingBalls',
      'wides': bowlingRows.first['wides'] ?? 0,
      'noBalls': bowlingRows.first['noBalls'] ?? 0,
      'maidens': maidenRows.first['maidens'] ?? 0,
      'bestBowlingWickets': bestWickets,
      'bestBowlingRuns': bestRuns,
      'economy': legalBalls > 0
          ? (totalRuns / (legalBalls / 6))
          : 0.0,
      'average': totalWickets > 0
          ? (totalRuns / totalWickets)
          : totalRuns.toDouble(),
      'strikeRate': totalWickets > 0
          ? (legalBalls / totalWickets)
          : 0.0,
      'threeWicketHauls': bowlingFigures.where((f) => (f['wickets'] as int? ?? 0) >= 3).length,
      'fiveWicketHauls': bowlingFigures.where((f) => (f['wickets'] as int? ?? 0) >= 5).length,
      'totalBallsDelivered': legalBalls + (bowlingRows.first['wides'] as int? ?? 0) + (bowlingRows.first['noBalls'] as int? ?? 0),
    };
  }

  /// Aggregates fielding stats for a player across all matches from ball data.
  Future<Map<String, dynamic>> getPlayerFieldingStats(String playerId) async {
    final db = await database;

    final catchRows = await db.rawQuery('''
      SELECT COUNT(*) as catches
      FROM balls
      WHERE caughtById = ? AND isWicket = 1 AND wicketType = ?
    ''', [playerId, WicketType.caught.index]);

    final runOutRows = await db.rawQuery('''
      SELECT COUNT(*) as runOuts
      FROM balls
      WHERE runOutById = ? AND isWicket = 1 AND wicketType = ?
    ''', [playerId, WicketType.runOut.index]);

    final stumpingRows = await db.rawQuery('''
      SELECT COUNT(*) as stumpings
      FROM balls
      WHERE caughtById = ? AND isWicket = 1 AND wicketType = ?
    ''', [playerId, WicketType.stumped.index]);

    return {
      'playerId': playerId,
      'catches': catchRows.first['catches'] ?? 0,
      'runOuts': runOutRows.first['runOuts'] ?? 0,
      'stumpings': stumpingRows.first['stumpings'] ?? 0,
      'totalDismissals': ((catchRows.first['catches'] as int?) ?? 0) +
          ((runOutRows.first['runOuts'] as int?) ?? 0) +
          ((stumpingRows.first['stumpings'] as int?) ?? 0),
    };
  }

  /// Returns combined career stats for a player, aggregated from ball data.
  Future<Map<String, dynamic>> getPlayerCareerStats(String playerId) async {
    final batting = await getPlayerBattingStats(playerId);
    final bowling = await getPlayerBowlingStats(playerId);
    final fielding = await getPlayerFieldingStats(playerId);

    // Total unique matches
    final db = await database;
    final matchCountRows = await db.rawQuery('''
      SELECT COUNT(DISTINCT matchId) as totalMatches
      FROM balls
      WHERE batsmanId = ? OR bowlerId = ?
    ''', [playerId, playerId]);

    return {
      'playerId': playerId,
      'totalMatches': matchCountRows.first['totalMatches'] ?? 0,
      'batting': batting,
      'bowling': bowling,
      'fielding': fielding,
    };
  }

  // ---------------------------------------------------------------------------
  // Match player state persistence (for saving in-progress match state)
  // ---------------------------------------------------------------------------

  /// Saves a single player's match-specific stats (called during scoring).
  Future<void> updateMatchPlayer(
      String matchId, String teamId, Player player) async {
    final db = await database;
    final mpMap = _matchPlayerToRow(matchId, teamId, player);
    await db.insert('match_players', mpMap,
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Batch update all playing XI stats for a team in a match.
  Future<void> updateMatchPlayers(
      String matchId, String teamId, List<Player> players) async {
    final db = await database;
    final batch = db.batch();
    for (final player in players) {
      batch.insert('match_players', _matchPlayerToRow(matchId, teamId, player),
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  // ---------------------------------------------------------------------------
  // Utility
  // ---------------------------------------------------------------------------

  /// Returns the total ball count for a match (useful for progress tracking).
  Future<int> getBallCount(String matchId) async {
    final db = await database;
    final result = await db.rawQuery(
        'SELECT COUNT(*) as count FROM balls WHERE matchId = ?', [matchId]);
    return (result.first['count'] as int?) ?? 0;
  }

  /// Returns the count of legal balls for a specific innings.
  Future<int> getLegalBallCount(String matchId, int innings) async {
    final db = await database;
    final result = await db.rawQuery('''
      SELECT COUNT(*) as count FROM balls
      WHERE matchId = ? AND innings = ? AND isWide = 0 AND isNoBall = 0
    ''', [matchId, innings]);
    return (result.first['count'] as int?) ?? 0;
  }

  /// Closes the database connection.
  Future<void> close() async {
    final db = await database;
    await db.close();
    _database = null;
  }

  /// Deletes the entire database (use with caution - for testing or reset).
  Future<void> deleteDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'cricscores.db');
    await databaseFactory.deleteDatabase(path);
    _database = null;
  }
}
