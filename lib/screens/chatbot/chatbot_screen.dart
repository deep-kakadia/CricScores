import 'dart:math';

import 'package:flutter/material.dart';
import '../../database/database_helper.dart';
import '../../models/player.dart';
import '../../theme/app_colors.dart';

// ---------------------------------------------------------------------------
// Chat message model
// ---------------------------------------------------------------------------

enum MessageSender { user, bot }
enum MessageType { text, statsCard, comparisonCard, rankingList, matchSummary }

class ChatMessage {
  final String text;
  final MessageSender sender;
  final MessageType type;
  final Map<String, dynamic>? data;
  final DateTime timestamp;

  ChatMessage({
    required this.text,
    required this.sender,
    this.type = MessageType.text,
    this.data,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

// ---------------------------------------------------------------------------
// Chatbot Screen
// ---------------------------------------------------------------------------

class ChatbotScreen extends StatefulWidget {
  const ChatbotScreen({super.key});

  @override
  State<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends State<ChatbotScreen>
    with TickerProviderStateMixin {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  final List<ChatMessage> _messages = [];
  final DatabaseHelper _db = DatabaseHelper.instance;
  bool _isTyping = false;

  late final AnimationController _typingAnimController;

  @override
  void initState() {
    super.initState();
    _typingAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();

    // Welcome message
    _messages.add(ChatMessage(
      text:
          "Hi! I'm your CricScores Assistant. Ask me about player stats, rankings, or match comparisons!",
      sender: MessageSender.bot,
    ));
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    _typingAnimController.dispose();
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // Scroll to bottom
  // -------------------------------------------------------------------------

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // -------------------------------------------------------------------------
  // Send message
  // -------------------------------------------------------------------------

  Future<void> _handleSend(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    _textController.clear();

    setState(() {
      _messages.add(ChatMessage(text: trimmed, sender: MessageSender.user));
      _isTyping = true;
    });
    _scrollToBottom();

    // Simulate brief thinking delay
    await Future.delayed(const Duration(milliseconds: 600));

    final response = await _processQuery(trimmed);

    setState(() {
      _isTyping = false;
      _messages.addAll(response);
    });
    _scrollToBottom();
  }

  // -------------------------------------------------------------------------
  // Query processing
  // -------------------------------------------------------------------------

  Future<List<ChatMessage>> _processQuery(String query) async {
    final q = query.toLowerCase().trim();

    // 10. Help / what can you do
    if (q == 'help' || q == 'help me' || q == '?' ||
        _matches(q, ['how to use chatbot', 'what can you do', 'what do you do', 'chatbot help'])) {
      return [_helpMessage()];
    }

    // ---- CRICKET RULES Q&A (pre-built, no DB needed) ----

    if (_matches(q, ['what is lbw', 'lbw rule', 'lbw explain', 'explain lbw'])) {
      return [_textReply(_cricketRules['lbw']!)];
    }
    if (_matches(q, ['what is powerplay', 'powerplay rule', 'power play'])) {
      return [_textReply(_cricketRules['powerplay']!)];
    }
    if (_matches(q, ['what is dls', 'duckworth lewis', 'duckworth-lewis', 'dls method'])) {
      return [_textReply(_cricketRules['dls']!)];
    }
    if (_matches(q, ['what is nrr', 'net run rate', 'how nrr works', 'nrr calculation', 'calculate nrr'])) {
      return [_textReply(_cricketRules['nrr']!)];
    }
    if (_matches(q, ['what is free hit', 'free hit rule', 'free hit explain'])) {
      return [_textReply(_cricketRules['freehit']!)];
    }
    if (_matches(q, ['what is wide ball', 'wide rule', 'wide ball rule'])) {
      return [_textReply(_cricketRules['wide']!)];
    }
    if (_matches(q, ['what is no ball', 'no ball rule', 'noball rule'])) {
      return [_textReply(_cricketRules['noball']!)];
    }
    if (_matches(q, ['what is run out', 'run out rule', 'runout rule'])) {
      return [_textReply(_cricketRules['runout']!)];
    }
    if (_matches(q, ['what is hit wicket', 'hit wicket rule'])) {
      return [_textReply(_cricketRules['hitwicket']!)];
    }
    if (_matches(q, ['what is leg bye', 'what is bye', 'leg bye rule', 'bye rule'])) {
      return [_textReply(_cricketRules['legbye']!)];
    }
    if (_matches(q, ['what is stumping', 'stumped rule', 'what is stumped'])) {
      return [_textReply(_cricketRules['stumping']!)];
    }
    if (_matches(q, ['what is maiden over', 'maiden over rule'])) {
      return [_textReply(_cricketRules['maiden']!)];
    }
    if (_matches(q, ['what is super over', 'super over rule', 'superover'])) {
      return [_textReply(_cricketRules['superover']!)];
    }
    if (_matches(q, ['what is follow on', 'follow on rule', 'follow-on'])) {
      return [_textReply(_cricketRules['followon']!)];
    }
    if (_matches(q, ['cricket scoring', 'how to score', 'scoring rules', 'how scoring works'])) {
      return [_textReply(_cricketRules['scoring']!)];
    }
    if (_matches(q, ['how many players', 'players in cricket', 'team size', 'players per team'])) {
      return [_textReply(_cricketRules['teamsize']!)];
    }
    if (_matches(q, ['what is strike rate', 'how to calculate strike rate', 'strike rate formula', 'calculate strike rate'])) {
      return [_textReply(_cricketRules['strikerate']!)];
    }
    if (_matches(q, ['what is economy rate', 'economy rate formula', 'calculate economy'])) {
      return [_textReply(_cricketRules['economyrate']!)];
    }
    if (_matches(q, ['what is batting average', 'batting average formula', 'calculate batting average'])) {
      return [_textReply(_cricketRules['battingavg']!)];
    }
    if (_matches(q, ['what is bowling average', 'bowling average formula', 'calculate bowling average'])) {
      return [_textReply(_cricketRules['bowlingavg']!)];
    }
    // General "cricket rules" catch-all
    if (q == 'cricket rules' || q == 'rules of cricket' || q == 'rules') {
      return [_textReply(_cricketRules['general']!)];
    }

    // ---- TURF / BOX CRICKET ----

    if (_matches(q, ['what is hit box', 'hit box rule', 'hit the box'])) {
      return [_textReply(_cricketRules['hitbox']!)];
    }
    if (_matches(q, ['what is power over', 'power over rule'])) {
      return [_textReply(_cricketRules['powerover']!)];
    }
    if (_matches(q, ['turf cricket rule', 'box cricket rule', 'turf rules', 'box rules'])) {
      return [_textReply(_cricketRules['turfcricket']!)];
    }
    if (_matches(q, ['what is last man standing', 'last man standing rule', 'lms rule'])) {
      return [_textReply(_cricketRules['lastmanstanding']!)];
    }

    // ---- APP-RELATED ----

    if (_matches(q, ['how to create match', 'how to start match', 'create match', 'start match', 'new match'])) {
      return [_textReply(_appHelp['creatematch']!)];
    }
    if (_matches(q, ['how to create tournament', 'create tournament', 'new tournament', 'start tournament'])) {
      return [_textReply(_appHelp['createtournament']!)];
    }
    if (_matches(q, ['how to share live', 'live sharing', 'lan sharing', 'share match live', 'share live'])) {
      return [_textReply(_appHelp['livesharing']!)];
    }
    if (_matches(q, ['app features', 'what features', 'all features', 'feature list'])) {
      return [_textReply(_appHelp['features']!)];
    }
    if (_matches(q, ['how undo works', 'undo last ball', 'undo ball', 'undo feature'])) {
      return [_textReply(_appHelp['undo']!)];
    }

    // ---- FUN / ENGAGEMENT ----

    if (_matches(q, ['cricket fact', 'random fact', 'tell me a fact', 'fun fact'])) {
      return [_textReply(_randomCricketFact())];
    }
    if (_matches(q, ['cricket quiz', 'quiz me', 'quiz question', 'ask me a question'])) {
      return [_textReply(_randomQuizQuestion())];
    }
    if (_matches(q, ['motivational quote', 'cricket quote', 'inspire me', 'motivation'])) {
      return [_textReply(_randomCricketQuote())];
    }

    // ---- ADVANCED DB QUERIES ----

    // Most sixes
    if (_matches(q, ['most sixes', 'top sixes', 'maximum sixes'])) {
      return await _mostBoundaries(isSixes: true);
    }
    // Most fours
    if (_matches(q, ['most fours', 'top fours', 'maximum fours'])) {
      return await _mostBoundaries(isSixes: false);
    }
    // Best batting average
    if (_matches(q, ['who has best average', 'best batting average', 'highest average', 'best average'])) {
      return await _bestBattingAverage();
    }
    // Best bowling economy
    if (_matches(q, ['who has best economy', 'best economy', 'best bowling economy', 'lowest economy'])) {
      return await _bestBowlingEconomy();
    }
    // Today matches
    if (_matches(q, ['today matches', 'matches today', 'today\'s matches', 'todays matches'])) {
      return await _todayMatches();
    }
    // All teams / show teams
    if (_matches(q, ['all teams', 'show teams', 'list teams', 'my teams'])) {
      return await _allTeams();
    }
    // Win percentage
    final winPctMatch = RegExp(r'win percentage\s+(.+)', caseSensitive: false).firstMatch(q) ??
        RegExp(r'win rate\s+(.+)', caseSensitive: false).firstMatch(q) ??
        RegExp(r'(.+?)\s+win percentage', caseSensitive: false).firstMatch(q);
    if (winPctMatch != null) {
      return await _teamWinPercentage(winPctMatch.group(1)!.trim());
    }
    // Head to head
    final h2hMatch = RegExp(r'head to head\s+(.+?)\s+vs\s+(.+)', caseSensitive: false).firstMatch(q);
    if (h2hMatch != null) {
      return await _headToHead(h2hMatch.group(1)!.trim(), h2hMatch.group(2)!.trim());
    }
    // Predict winner
    if (_matches(q, ['predict winner', 'who will win', 'predict match'])) {
      return await _predictWinner();
    }

    // 2. Top batsmen
    if (_matches(q, ['top batsmen', 'best batsmen', 'batting rankings', 'top batsman'])) {
      return await _topBatsmen();
    }

    // 3. Top bowlers
    if (_matches(q, ['top bowlers', 'best bowlers', 'bowling rankings', 'top bowler'])) {
      return await _topBowlers();
    }

    // 7. Highest score
    if (_matches(q, ['highest score', 'best innings', 'highest innings'])) {
      return await _highestScore();
    }

    // 8. Best bowling
    if (_matches(q, ['best bowling', 'best spell', 'best figures'])) {
      return await _bestBowling();
    }

    // 9. Most catches / best fielder
    if (_matches(q, ['most catches', 'best fielder', 'fielding stats', 'top fielders'])) {
      return await _bestFielders();
    }

    // 5. Last match / recent match
    if (_matches(q, ['last match', 'recent match', 'latest match'])) {
      return await _lastMatch();
    }

    // 4. Compare player1 vs player2
    final compareMatch = RegExp(r'compare\s+(.+?)\s+vs\s+(.+)', caseSensitive: false).firstMatch(q);
    if (compareMatch != null) {
      return await _comparePlayers(compareMatch.group(1)!, compareMatch.group(2)!);
    }
    // Also match without "compare" keyword
    final vsMatch = RegExp(r'^(.+?)\s+vs\s+(.+)$', caseSensitive: false).firstMatch(q);
    if (vsMatch != null) {
      final p1 = vsMatch.group(1)!.trim();
      final p2 = vsMatch.group(2)!.trim();
      // Check if both resolve to players (not teams)
      final player1 = await _findPlayer(p1);
      final player2 = await _findPlayer(p2);
      if (player1 != null && player2 != null) {
        return _buildComparisonMessages(player1, player2);
      }
      // 6. Player vs team
      if (player1 != null) {
        return await _playerVsTeam(player1, p2);
      }
    }

    // 6. Player against team
    final againstMatch = RegExp(r'(.+?)\s+against\s+(.+)', caseSensitive: false).firstMatch(q);
    if (againstMatch != null) {
      final player = await _findPlayer(againstMatch.group(1)!.trim());
      if (player != null) {
        return await _playerVsTeam(player, againstMatch.group(2)!.trim());
      }
    }

    // 1. Player stats
    final showStatsMatch = RegExp(r'show\s+(.+?)\s+stats', caseSensitive: false).firstMatch(q);
    final careerMatch = RegExp(r'(.+?)\s+career', caseSensitive: false).firstMatch(q);
    final howIsMatch = RegExp(r'how\s+is\s+(.+)', caseSensitive: false).firstMatch(q);
    final statsMatch = RegExp(r'(.+?)\s+stats', caseSensitive: false).firstMatch(q);

    String? playerQuery;
    if (showStatsMatch != null) {
      playerQuery = showStatsMatch.group(1);
    } else if (careerMatch != null) {
      playerQuery = careerMatch.group(1);
    } else if (howIsMatch != null) {
      playerQuery = howIsMatch.group(1);
    } else if (statsMatch != null) {
      playerQuery = statsMatch.group(1);
    }

    if (playerQuery != null) {
      final player = await _findPlayer(playerQuery.trim());
      if (player != null) {
        return [_playerStatsMessage(player)];
      }
      return [
        ChatMessage(
          text: "I couldn't find a player matching \"$playerQuery\". Make sure the name is spelled correctly.",
          sender: MessageSender.bot,
        ),
      ];
    }

    // Fallback: try to see if the entire query is a player name
    final fallbackPlayer = await _findPlayer(q);
    if (fallbackPlayer != null) {
      return [_playerStatsMessage(fallbackPlayer)];
    }

    // Unrecognized
    return [
      ChatMessage(
        text:
            "I can help you with player stats, rankings, and match history. Type 'help' to see what I can do!",
        sender: MessageSender.bot,
      ),
    ];
  }

  bool _matches(String query, List<String> patterns) {
    return patterns.any((p) => query.contains(p));
  }

  // -------------------------------------------------------------------------
  // Player fuzzy matching
  // -------------------------------------------------------------------------

  Future<Player?> _findPlayer(String name) async {
    final players = await _db.getAllPlayers();
    final lower = name.toLowerCase();

    // Exact match first
    for (final p in players) {
      if (p.name.toLowerCase() == lower) return p;
    }

    // Partial match
    final matches = players.where((p) => p.name.toLowerCase().contains(lower)).toList();
    if (matches.length == 1) return matches.first;

    // Check if query contains player name
    if (matches.isEmpty) {
      final reverseMatches =
          players.where((p) => lower.contains(p.name.toLowerCase())).toList();
      if (reverseMatches.length == 1) return reverseMatches.first;
    }

    // Multiple matches: pick the closest (shortest name that contains query)
    if (matches.isNotEmpty) {
      matches.sort((a, b) => a.name.length.compareTo(b.name.length));
      return matches.first;
    }

    return null;
  }

  // -------------------------------------------------------------------------
  // Team fuzzy matching
  // -------------------------------------------------------------------------

  Future<String?> _findTeamId(String name) async {
    final db = await _db.database;
    final teams = await db.query('teams', columns: ['id', 'name']);
    final lower = name.toLowerCase();

    for (final t in teams) {
      if ((t['name'] as String).toLowerCase() == lower) return t['id'] as String;
    }
    for (final t in teams) {
      if ((t['name'] as String).toLowerCase().contains(lower)) return t['id'] as String;
    }
    return null;
  }

  // -------------------------------------------------------------------------
  // Response builders
  // -------------------------------------------------------------------------

  ChatMessage _helpMessage() {
    return ChatMessage(
      text: '''Here's what you can ask me:

**Player Stats**
  "show Virat stats" or "Virat career"

**Rankings & Records**
  "top batsmen" / "top bowlers"
  "highest score" / "best bowling"
  "most sixes" / "most fours"
  "best average" / "best economy"
  "most catches" / "best fielder"

**Compare Players**
  "compare Player1 vs Player2"

**Match Info**
  "last match" / "today matches"

**Teams**
  "all teams" / "win percentage TeamName"
  "head to head Team1 vs Team2"

**Player vs Team**
  "Virat against Team A"

**Cricket Rules**
  "what is lbw" / "what is powerplay"
  "what is dls" / "what is nrr"
  "what is free hit" / "what is no ball"
  "cricket rules" / "cricket scoring"
  "turf rules" / "box cricket rules"

**App Help**
  "how to create match"
  "how to create tournament"
  "how to share live" / "app features"

**Fun & Engagement**
  "cricket fact" / "cricket quiz"
  "motivational quote" / "predict winner"

Just type a player's name to see their stats!''',
      sender: MessageSender.bot,
    );
  }

  ChatMessage _playerStatsMessage(Player p) {
    final battingAvg =
        p.totalMatches > 0 ? (p.totalRunsScored / p.totalMatches).toStringAsFixed(1) : '0.0';
    final sr = p.totalBallsFaced > 0
        ? ((p.totalRunsScored / p.totalBallsFaced) * 100).toStringAsFixed(1)
        : '0.0';
    final bowlingOvers = _formatOvers(p.totalOversBowled);
    final eco = p.totalOversBowled > 0
        ? (p.totalRunsConceded / (p.totalOversBowled / 6)).toStringAsFixed(2)
        : '-';
    final bowlingAvg = p.totalWicketsTaken > 0
        ? (p.totalRunsConceded / p.totalWicketsTaken).toStringAsFixed(1)
        : '-';

    return ChatMessage(
      text: p.name,
      sender: MessageSender.bot,
      type: MessageType.statsCard,
      data: {
        'name': p.name,
        'matches': p.totalMatches,
        'runs': p.totalRunsScored,
        'ballsFaced': p.totalBallsFaced,
        'avg': battingAvg,
        'sr': sr,
        'hs': p.highestScore,
        'fours': p.totalFours,
        'sixes': p.totalSixes,
        'fifties': p.fifties,
        'hundreds': p.hundreds,
        'wickets': p.totalWicketsTaken,
        'overs': bowlingOvers,
        'runsConceded': p.totalRunsConceded,
        'bowlingAvg': bowlingAvg,
        'eco': eco,
        'bestBowling': '${p.bestBowlingWickets}/${p.bestBowlingRuns}',
        'catches': p.totalCatches,
        'runOuts': p.totalRunOuts,
      },
    );
  }

  String _formatOvers(int balls) {
    final overs = balls ~/ 6;
    final remaining = balls % 6;
    return remaining == 0 ? '$overs' : '$overs.$remaining';
  }

  Future<List<ChatMessage>> _topBatsmen() async {
    final players = await _db.getAllPlayers();
    players.sort((a, b) => b.totalRunsScored.compareTo(a.totalRunsScored));
    final top = players.take(10).toList();

    if (top.isEmpty) {
      return [ChatMessage(text: "No player data found yet. Play some matches first!", sender: MessageSender.bot)];
    }

    final entries = <Map<String, dynamic>>[];
    for (int i = 0; i < top.length; i++) {
      final p = top[i];
      final avg = p.totalMatches > 0
          ? (p.totalRunsScored / p.totalMatches).toStringAsFixed(1)
          : '0.0';
      final sr = p.totalBallsFaced > 0
          ? ((p.totalRunsScored / p.totalBallsFaced) * 100).toStringAsFixed(1)
          : '0.0';
      entries.add({
        'rank': i + 1,
        'name': p.name,
        'runs': p.totalRunsScored,
        'balls': p.totalBallsFaced,
        'avg': avg,
        'sr': sr,
      });
    }

    return [
      ChatMessage(
        text: 'Top Batsmen',
        sender: MessageSender.bot,
        type: MessageType.rankingList,
        data: {'title': 'Top Batsmen', 'category': 'batting', 'entries': entries},
      ),
    ];
  }

  Future<List<ChatMessage>> _topBowlers() async {
    final players = await _db.getAllPlayers();
    players.sort((a, b) => b.totalWicketsTaken.compareTo(a.totalWicketsTaken));
    final top = players.where((p) => p.totalWicketsTaken > 0 || p.totalOversBowled > 0).take(10).toList();

    if (top.isEmpty) {
      return [ChatMessage(text: "No bowling data found yet. Play some matches first!", sender: MessageSender.bot)];
    }

    final entries = <Map<String, dynamic>>[];
    for (int i = 0; i < top.length; i++) {
      final p = top[i];
      final avg = p.totalWicketsTaken > 0
          ? (p.totalRunsConceded / p.totalWicketsTaken).toStringAsFixed(1)
          : '-';
      final eco = p.totalOversBowled > 0
          ? (p.totalRunsConceded / (p.totalOversBowled / 6)).toStringAsFixed(2)
          : '-';
      entries.add({
        'rank': i + 1,
        'name': p.name,
        'wickets': p.totalWicketsTaken,
        'avg': avg,
        'eco': eco,
      });
    }

    return [
      ChatMessage(
        text: 'Top Bowlers',
        sender: MessageSender.bot,
        type: MessageType.rankingList,
        data: {'title': 'Top Bowlers', 'category': 'bowling', 'entries': entries},
      ),
    ];
  }

  Future<List<ChatMessage>> _comparePlayers(String name1, String name2) async {
    final p1 = await _findPlayer(name1.trim());
    final p2 = await _findPlayer(name2.trim());

    if (p1 == null && p2 == null) {
      return [ChatMessage(text: "I couldn't find either \"$name1\" or \"$name2\".", sender: MessageSender.bot)];
    }
    if (p1 == null) {
      return [ChatMessage(text: "I couldn't find a player matching \"$name1\".", sender: MessageSender.bot)];
    }
    if (p2 == null) {
      return [ChatMessage(text: "I couldn't find a player matching \"$name2\".", sender: MessageSender.bot)];
    }

    return _buildComparisonMessages(p1, p2);
  }

  List<ChatMessage> _buildComparisonMessages(Player p1, Player p2) {
    String avg(Player p) =>
        p.totalMatches > 0 ? (p.totalRunsScored / p.totalMatches).toStringAsFixed(1) : '0.0';
    String sr(Player p) => p.totalBallsFaced > 0
        ? ((p.totalRunsScored / p.totalBallsFaced) * 100).toStringAsFixed(1)
        : '0.0';
    String eco(Player p) => p.totalOversBowled > 0
        ? (p.totalRunsConceded / (p.totalOversBowled / 6)).toStringAsFixed(2)
        : '-';

    return [
      ChatMessage(
        text: '${p1.name} vs ${p2.name}',
        sender: MessageSender.bot,
        type: MessageType.comparisonCard,
        data: {
          'p1': {
            'name': p1.name,
            'matches': p1.totalMatches,
            'runs': p1.totalRunsScored,
            'avg': avg(p1),
            'sr': sr(p1),
            'hs': p1.highestScore,
            'wickets': p1.totalWicketsTaken,
            'eco': eco(p1),
            'catches': p1.totalCatches,
          },
          'p2': {
            'name': p2.name,
            'matches': p2.totalMatches,
            'runs': p2.totalRunsScored,
            'avg': avg(p2),
            'sr': sr(p2),
            'hs': p2.highestScore,
            'wickets': p2.totalWicketsTaken,
            'eco': eco(p2),
            'catches': p2.totalCatches,
          },
        },
      ),
    ];
  }

  Future<List<ChatMessage>> _lastMatch() async {
    final db = await _db.database;
    final matches = await db.query(
      'matches',
      where: 'isMatchComplete = 1',
      orderBy: 'createdAt DESC',
      limit: 1,
    );

    if (matches.isEmpty) {
      return [ChatMessage(text: "No completed matches found yet.", sender: MessageSender.bot)];
    }

    final m = matches.first;
    final team1 = await db.query('teams', where: 'id = ?', whereArgs: [m['team1Id']]);
    final team2 = await db.query('teams', where: 'id = ?', whereArgs: [m['team2Id']]);
    final t1Name = team1.isNotEmpty ? team1.first['name'] as String : 'Team 1';
    final t2Name = team2.isNotEmpty ? team2.first['name'] as String : 'Team 2';

    return [
      ChatMessage(
        text: 'Last Match',
        sender: MessageSender.bot,
        type: MessageType.matchSummary,
        data: {
          'team1': t1Name,
          'team2': t2Name,
          'innings1': '${m['innings1Runs']}/${m['innings1Wickets']} (${_formatOvers(m['innings1Overs'] as int? ?? 0)})',
          'innings2': '${m['innings2Runs']}/${m['innings2Wickets']} (${_formatOvers(m['innings2Overs'] as int? ?? 0)})',
          'result': m['result'] ?? 'No result',
        },
      ),
    ];
  }

  Future<List<ChatMessage>> _playerVsTeam(Player player, String teamName) async {
    final teamId = await _findTeamId(teamName);
    if (teamId == null) {
      return [ChatMessage(text: "I couldn't find a team matching \"$teamName\".", sender: MessageSender.bot)];
    }

    final db = await _db.database;

    // Find matches where this team participated
    final matchRows = await db.rawQuery('''
      SELECT m.id FROM matches m
      WHERE (m.team1Id = ? OR m.team2Id = ?) AND m.isMatchComplete = 1
    ''', [teamId, teamId]);

    if (matchRows.isEmpty) {
      return [ChatMessage(text: "No completed matches found against that team.", sender: MessageSender.bot)];
    }

    final matchIds = matchRows.map((r) => r['id'] as String).toList();
    final placeholders = List.filled(matchIds.length, '?').join(', ');

    // Get player's match_players stats against this team
    final stats = await db.rawQuery('''
      SELECT
        COUNT(*) as matches,
        SUM(runsScored) as runs,
        SUM(ballsFaced) as balls,
        SUM(wicketsTaken) as wickets,
        SUM(runsConceded) as conceded,
        MAX(runsScored) as hs
      FROM match_players
      WHERE playerId = ? AND matchId IN ($placeholders)
    ''', [player.id, ...matchIds]);

    if (stats.isEmpty || (stats.first['matches'] as int? ?? 0) == 0) {
      return [ChatMessage(text: "${player.name} hasn't played against this team.", sender: MessageSender.bot)];
    }

    final s = stats.first;
    final runs = s['runs'] as int? ?? 0;
    final balls = s['balls'] as int? ?? 0;
    final matchCount = s['matches'] as int? ?? 0;
    final sr = balls > 0 ? ((runs / balls) * 100).toStringAsFixed(1) : '0.0';
    final avg = matchCount > 0 ? (runs / matchCount).toStringAsFixed(1) : '0.0';

    // Get team name properly
    final teamRows = await db.query('teams', where: 'id = ?', whereArgs: [teamId]);
    final actualTeamName = teamRows.isNotEmpty ? teamRows.first['name'] as String : teamName;

    return [
      ChatMessage(
        text: '${player.name} vs $actualTeamName',
        sender: MessageSender.bot,
        type: MessageType.statsCard,
        data: {
          'name': '${player.name} vs $actualTeamName',
          'matches': matchCount,
          'runs': runs,
          'ballsFaced': balls,
          'avg': avg,
          'sr': sr,
          'hs': s['hs'] as int? ?? 0,
          'fours': '-',
          'sixes': '-',
          'fifties': '-',
          'hundreds': '-',
          'wickets': s['wickets'] as int? ?? 0,
          'overs': '-',
          'runsConceded': s['conceded'] as int? ?? 0,
          'bowlingAvg': (s['wickets'] as int? ?? 0) > 0
              ? ((s['conceded'] as int? ?? 0) / (s['wickets'] as int)).toStringAsFixed(1)
              : '-',
          'eco': '-',
          'bestBowling': '-',
          'catches': '-',
          'runOuts': '-',
        },
      ),
    ];
  }

  Future<List<ChatMessage>> _highestScore() async {
    final players = await _db.getAllPlayers();
    players.sort((a, b) => b.highestScore.compareTo(a.highestScore));
    final top = players.where((p) => p.highestScore > 0).take(10).toList();

    if (top.isEmpty) {
      return [ChatMessage(text: "No batting records found yet.", sender: MessageSender.bot)];
    }

    final entries = <Map<String, dynamic>>[];
    for (int i = 0; i < top.length; i++) {
      entries.add({
        'rank': i + 1,
        'name': top[i].name,
        'runs': top[i].highestScore,
        'avg': '-',
        'sr': '-',
      });
    }

    return [
      ChatMessage(
        text: 'Highest Scores',
        sender: MessageSender.bot,
        type: MessageType.rankingList,
        data: {'title': 'Highest Individual Scores', 'category': 'highscore', 'entries': entries},
      ),
    ];
  }

  Future<List<ChatMessage>> _bestBowling() async {
    final players = await _db.getAllPlayers();
    players.sort((a, b) {
      final cmp = b.bestBowlingWickets.compareTo(a.bestBowlingWickets);
      if (cmp != 0) return cmp;
      return a.bestBowlingRuns.compareTo(b.bestBowlingRuns);
    });
    final top = players.where((p) => p.bestBowlingWickets > 0).take(10).toList();

    if (top.isEmpty) {
      return [ChatMessage(text: "No bowling records found yet.", sender: MessageSender.bot)];
    }

    final entries = <Map<String, dynamic>>[];
    for (int i = 0; i < top.length; i++) {
      entries.add({
        'rank': i + 1,
        'name': top[i].name,
        'wickets': top[i].bestBowlingWickets,
        'avg': '${top[i].bestBowlingWickets}/${top[i].bestBowlingRuns}',
        'eco': '-',
      });
    }

    return [
      ChatMessage(
        text: 'Best Bowling',
        sender: MessageSender.bot,
        type: MessageType.rankingList,
        data: {'title': 'Best Bowling Figures', 'category': 'bowling', 'entries': entries},
      ),
    ];
  }

  Future<List<ChatMessage>> _bestFielders() async {
    final players = await _db.getAllPlayers();
    players.sort((a, b) => b.totalCatches.compareTo(a.totalCatches));
    final top = players.where((p) => p.totalCatches > 0).take(10).toList();

    if (top.isEmpty) {
      return [ChatMessage(text: "No fielding records found yet.", sender: MessageSender.bot)];
    }

    final entries = <Map<String, dynamic>>[];
    for (int i = 0; i < top.length; i++) {
      entries.add({
        'rank': i + 1,
        'name': top[i].name,
        'wickets': top[i].totalCatches,
        'avg': '${top[i].totalRunOuts}',
        'eco': '-',
      });
    }

    return [
      ChatMessage(
        text: 'Best Fielders',
        sender: MessageSender.bot,
        type: MessageType.rankingList,
        data: {
          'title': 'Best Fielders',
          'category': 'fielding',
          'entries': entries,
        },
      ),
    ];
  }

  // -------------------------------------------------------------------------
  // Pre-built cricket rules answers
  // -------------------------------------------------------------------------

  static const Map<String, String> _cricketRules = {
    'lbw': '''**LBW (Leg Before Wicket)**

The batsman is given out LBW if the ball would have hit the stumps but is instead intercepted by the batsman's body (usually the pads). Key conditions:
- The ball must pitch in line or outside off stump (not outside leg stump).
- The ball must hit the batsman in line with the stumps, unless no shot is offered, in which case it can hit outside off stump.
- The ball must not have pitched outside the leg stump.
- The umpire must judge the ball would have gone on to hit the stumps.

This is one of the most debated dismissals in cricket and DRS technology is now used to assist umpires in making LBW decisions.''',

    'powerplay': '''**Powerplay Rules**

In limited-overs cricket (ODIs and T20s), powerplays are phases where fielding restrictions apply:

**ODIs (50 overs):**
- Powerplay 1 (Overs 1-10): Only 2 fielders allowed outside the 30-yard circle (mandatory).
- Overs 11-40: Maximum 4 fielders outside the 30-yard circle.
- Overs 41-50: Maximum 5 fielders outside the 30-yard circle.

**T20s:**
- Powerplay (Overs 1-6): Only 2 fielders allowed outside the 30-yard circle.
- Overs 7-20: Maximum 5 fielders allowed outside the 30-yard circle.

Powerplays encourage aggressive batting and make for exciting cricket in the early overs.''',

    'dls': '''**DLS (Duckworth-Lewis-Stern) Method**

The DLS method is a mathematical formula used to set revised targets in rain-interrupted limited-overs cricket matches. It was developed by statisticians Frank Duckworth and Tony Lewis, later refined by Steven Stern.

The method considers two key resources available to a batting side:
- **Wickets remaining** (out of 10)
- **Overs remaining** (out of the total)

When play is interrupted, DLS calculates the percentage of resources lost due to the interruption and adjusts the target accordingly. This ensures a fair target for the team batting second, accounting for both overs and wickets lost. It replaced the older average run rate method which was considered unfair.''',

    'nrr': '''**Net Run Rate (NRR)**

NRR is used to rank teams in tournaments when they are tied on points. It measures scoring efficiency relative to opponents.

**Formula:**
NRR = (Total runs scored / Total overs faced) - (Total runs conceded / Total overs bowled)

**Example:**
- Team scores 250 in 50 overs across matches: Run rate = 5.00
- Team concedes 200 in 50 overs across matches: Run rate = 4.00
- NRR = 5.00 - 4.00 = +1.00

A positive NRR means the team is scoring faster than opponents. When a team is bowled out, the full quota of overs is used for calculation, not the actual overs batted. Higher NRR is better.''',

    'freehit': '''**Free Hit**

A free hit is awarded to the batting side after a no-ball is bowled. On a free hit delivery:
- The batsman cannot be dismissed by the bowler (bowled, caught, LBW, stumped, or hit wicket).
- The batsman can only be run out, or dismissed for hitting the ball twice or obstructing the field.
- The field setting cannot be changed from the previous delivery unless the batsmen have changed ends.
- In T20 and ODI cricket, any type of no-ball results in a free hit. In Tests, there are no free hits.

The free hit rule was introduced in 2007 for T20 internationals and later extended to ODIs in 2015.''',

    'wide': '''**Wide Ball**

A wide ball is called by the umpire when the ball is bowled too wide or too high for the batsman to play a normal cricket shot.

**Key rules:**
- One extra run is added to the batting team's total.
- The delivery does not count as a legal ball (must be rebowled).
- In limited-overs cricket, the wide line is more strictly enforced than in Test matches.
- In T20s, any ball down the leg side is usually called wide.
- Runs scored off a wide (overthrows, byes) are added in addition to the one wide run.
- A batsman can be stumped or run out off a wide ball.

In T20 cricket, the wide line on the off side is typically marked by a crease line to help umpires.''',

    'noball': '''**No Ball**

A no ball is an illegal delivery called by the umpire. Common reasons include:
- **Front foot no ball:** The bowler's front foot lands beyond the popping crease.
- **Height no ball:** The ball reaches the batsman above waist height without bouncing (full toss).
- **Bouncer limit:** More than the allowed number of bouncers per over.
- **Throwing:** The bowler's arm straightens more than 15 degrees.

**Consequences:**
- One extra run is added to the batting team's total.
- The ball must be rebowled (does not count as a legal delivery).
- A free hit is awarded in limited-overs cricket.
- A batsman cannot be bowled, caught, LBW, stumped, or hit wicket off a no ball, but can be run out.''',

    'runout': '''**Run Out**

A batsman is run out when the fielding side breaks the stumps with the ball while the batsman is outside the crease during an attempted run.

**Key rules:**
- Either batsman can be run out at either end.
- The fielder can throw the ball to hit the stumps directly or a fielder holding the ball can break the stumps.
- The batsman must have some part of the body or bat grounded behind the popping crease to be safe.
- If both batsmen are at the same end, the one who was out of their ground is run out. If both are in, the one who was running toward that end is out.
- Run outs can happen off any delivery, including no balls and wides.
- The third umpire (TV umpire) is often used for close run out decisions.''',

    'hitwicket': '''**Hit Wicket**

A batsman is out hit wicket when they accidentally dislodge the bails from their own stumps while playing a shot or setting off for a run.

**Key rules:**
- It can happen while the batsman is playing a stroke, or immediately after playing a stroke while setting off for the first run.
- Common causes include stepping back onto the stumps, or the bat hitting the stumps during a shot.
- The delivery must be a legal ball (not a no ball).
- It counts as a bowler's wicket in the scorecard.
- Hit wicket is one of the rarest forms of dismissal in cricket, and it is often an embarrassing way to get out.''',

    'legbye': '''**Leg Bye and Bye**

**Leg Bye:** Runs scored when the ball hits the batsman's body (but not the bat or glove) and the batsmen take runs. The batsman must have attempted a shot or tried to avoid the ball for leg byes to be awarded. Leg byes are extras and do not count toward the batsman's score.

**Bye:** Runs scored when the ball passes the batsman without touching the bat or body, and the wicketkeeper fails to collect it. The batsmen run while the ball is loose. Byes are also extras and do not count toward the batsman's score but are added to the team total.

Both leg byes and byes can result in boundaries (4 runs if the ball reaches the boundary).''',

    'stumping': '''**Stumping**

Stumping is a method of dismissal carried out by the wicketkeeper. It happens when:
- The batsman steps out of the crease to play a shot (usually to a spinner).
- The batsman misses the ball.
- The wicketkeeper collects the ball and quickly removes the bails before the batsman can return behind the crease.

**Key rules:**
- Only the wicketkeeper can effect a stumping.
- The batsman must not have any part of the body or bat grounded behind the popping crease.
- Stumpings can happen off regular deliveries and wide balls, but not off no balls.
- It is credited to the bowler (as a wicket) and the wicketkeeper (as a stumping).
- The third umpire is often used for close stumping decisions.''',

    'maiden': '''**Maiden Over**

A maiden over is an over in which no runs are scored off the bat and no wides or no balls are bowled. The bowler bowls six legal deliveries and concedes zero runs.

**Key points:**
- Leg byes and byes do not count against the bowler, so an over with only leg byes or byes is still a maiden.
- Wicket maidens are maiden overs in which the bowler also takes one or more wickets - these are highly prized.
- Bowling maidens requires excellent line and length, and is considered a sign of a disciplined bowler.
- In Test cricket, maiden overs are common. In T20 cricket, bowling a maiden is quite rare and valuable, often a game-changing moment.''',

    'superover': '''**Super Over**

A Super Over is used as a tiebreaker when a limited-overs match ends in a tie (both teams finish with the same score).

**Rules:**
- Each team bats for one over (6 balls).
- Each team nominates 3 batsmen and 1 bowler for the Super Over.
- The team that scores more runs in the Super Over wins.
- If the Super Over is also tied, it goes to another Super Over (since 2019 rule change) or was previously decided by boundary count.
- The bowling team uses the same bowler for all 6 deliveries (no bowling changes).

The most famous Super Over was the 2019 ICC Cricket World Cup Final between England and New Zealand, which went to a Super Over and was ultimately decided by boundary count under the rules at that time.''',

    'followon': '''**Follow-On**

The follow-on is a rule in Test cricket that allows the team batting first to ask the other team to bat again immediately (back-to-back innings) if they trail by a significant margin after the first innings.

**Required lead:**
- In a 5-day Test: Lead of 200 or more runs.
- In a 3-4 day match: Lead of 150 or more runs.
- In a 2-day match: Lead of 100 or more runs.
- In a 1-day match: Lead of 75 or more runs.

The follow-on is a strategic decision - the captain of the leading team can choose to enforce it or bat again. The follow-on does not apply in limited-overs cricket, only in multi-innings formats.''',

    'scoring': '''**Cricket Scoring Rules**

**Basic runs:** Batsmen score by running between the wickets after hitting the ball. Each completed run = 1 run.

**Boundaries:**
- Ball crosses the rope after bouncing = 4 runs
- Ball crosses the rope without bouncing (over the rope) = 6 runs

**Extras (not credited to the batsman):**
- Wide: 1 run + any additional runs taken
- No ball: 1 run + any runs scored off the bat
- Bye: Runs taken when ball passes the batsman untouched
- Leg bye: Runs taken when ball hits the batsman's body

**Dismissals:** A batsman can be out in 10 ways: bowled, caught, LBW, run out, stumped, hit wicket, handled the ball, hit the ball twice, timed out, and obstructing the field.''',

    'teamsize': '''**Players in a Cricket Team**

Each cricket team consists of **11 players** on the field. This applies to all formats - Test matches, ODIs, and T20s.

Teams also have substitute fielders who can field but cannot bat, bowl, or keep wicket (unless using a concussion substitute rule). In some formats, teams can name a 12th or 13th player as reserve.

In turf/box cricket and gully cricket, team sizes can vary based on local rules - commonly 6-a-side, 7-a-side, or 8-a-side matches are popular.''',

    'strikerate': '''**Strike Rate (Batting)**

Strike rate measures how quickly a batsman scores runs.

**Formula:** Strike Rate = (Runs Scored / Balls Faced) x 100

**Example:** If a batsman scores 45 runs off 30 balls:
SR = (45 / 30) x 100 = 150.00

**Interpretation:**
- SR of 100 = scoring 1 run per ball (par)
- SR above 150 = aggressive batting (great for T20s)
- SR of 50-70 = slow batting (acceptable in Tests)

In T20 cricket, a good strike rate is above 130-140. In ODIs, above 85-90 is considered decent. In Tests, strike rate is less important than survival.''',

    'economyrate': '''**Economy Rate (Bowling)**

Economy rate measures how many runs a bowler concedes per over.

**Formula:** Economy Rate = Total Runs Conceded / Total Overs Bowled

**Example:** If a bowler concedes 32 runs in 4 overs:
Economy = 32 / 4 = 8.00 runs per over

**Interpretation:**
- In T20s: Below 7.0 is excellent, 7-8 is good, above 10 is expensive.
- In ODIs: Below 4.5 is excellent, 4.5-5.5 is good, above 6.5 is expensive.
- In Tests: Below 2.5 is excellent, 2.5-3.5 is good.

Lower economy rate = more restrictive bowler. Economy rate is one of the key stats for evaluating bowlers in limited-overs cricket.''',

    'battingavg': '''**Batting Average**

Batting average indicates how many runs a batsman scores per dismissal.

**Formula:** Batting Average = Total Runs Scored / Number of Times Dismissed

**Example:** If a batsman has scored 500 runs and been dismissed 10 times:
Average = 500 / 10 = 50.00

**Interpretation:**
- Above 50: World-class batsman
- 40-50: Very good batsman
- 30-40: Good batsman
- Below 30: Below average

Note: Not-out innings mean the batsman has more opportunities to increase their average. In this app, the average is calculated as total runs divided by matches played for simplicity.''',

    'bowlingavg': '''**Bowling Average**

Bowling average indicates how many runs a bowler concedes per wicket taken.

**Formula:** Bowling Average = Total Runs Conceded / Total Wickets Taken

**Example:** If a bowler has conceded 400 runs and taken 20 wickets:
Average = 400 / 20 = 20.00

**Interpretation:**
- Below 20: World-class bowler
- 20-25: Excellent bowler
- 25-30: Good bowler
- 30-35: Average bowler
- Above 35: Below average

Lower bowling average = more effective bowler. Unlike batting average, a lower number is better for bowling average.''',

    'general': '''**Cricket Rules Overview**

Cricket is played between two teams of 11 players each. One team bats while the other fields and bowls.

**Objective:** The batting team tries to score as many runs as possible. The bowling/fielding team tries to dismiss batsmen and restrict runs.

**Formats:**
- Test Cricket: Up to 5 days, 2 innings per team
- ODI: 50 overs per side, 1 innings each
- T20: 20 overs per side, 1 innings each

**Key elements:**
- An over = 6 legal deliveries
- 10 wickets = innings over (all out)
- 10 ways to get out: bowled, caught, LBW, run out, stumped, hit wicket, handled ball, hit ball twice, timed out, obstructing field

Ask me about specific rules like "what is lbw" or "what is powerplay" for detailed explanations!''',

    // Turf / Box cricket
    'hitbox': '''**Hit the Box Rule (Turf Cricket)**

In turf/box cricket, "Hit the Box" is a special scoring zone rule. A designated area or box is marked on the turf, and if the batsman hits the ball into that zone, the runs scored are doubled.

For example, if the batsman hits the ball into the box and the umpire signals it, a single becomes 2 runs, a double becomes 4 runs, and so on. This rule adds an extra strategic element to turf cricket and rewards precise shot placement. The exact box location and bonus rules may vary by local tournament rules.''',

    'powerover': '''**Power Over (Turf Cricket)**

In turf/box cricket, a Power Over is a specially designated over where the batting team can score bonus runs. During the Power Over:
- All runs scored are typically doubled (a single counts as 2, a four counts as 8).
- The batting team usually gets to choose which over they want as their Power Over.
- Some formats allow both teams to nominate one Power Over each.

This rule creates exciting moments in the match as teams strategize when to use their Power Over - usually when a set batsman is on strike and the field is favorable. The exact rules may vary by tournament.''',

    'turfcricket': '''**Turf/Box Cricket Rules**

Turf cricket (also called box cricket) is a modified format of cricket played on smaller grounds, often on artificial turf. Common rules include:

**General:**
- Teams of 6-8 players (varies by tournament)
- Matches are 6-10 overs per side
- Played in a netted or enclosed area

**Special Rules:**
- Hit the Box: Bonus runs for hitting designated zones
- Power Over: Runs are doubled in a chosen over
- Last Man Standing: Last batsman can bat alone
- Tip and Run: Batsman must run on every contact
- One-bounce catch: Catches after one bounce may be valid
- Boundary walls may give automatic runs

Rules vary by organizer, so always check local tournament rules before playing.''',

    'lastmanstanding': '''**Last Man Standing (LMS)**

Last Man Standing is a popular rule in turf and gully cricket. When all batsmen except one have been dismissed, instead of the innings ending (as in regular cricket where you need two batsmen), the last batsman can continue batting alone.

**Common variations:**
- The last batsman bats alone and runs to both ends.
- The last batsman gets a set number of balls (e.g., 6 balls) to score.
- Only boundaries count during LMS (no running between wickets).
- Some tournaments give the last batsman a "free hit" for every ball.

This rule ensures every player gets a chance to bat and adds drama to the final stages of an innings.''',
  };

  // -------------------------------------------------------------------------
  // App help answers
  // -------------------------------------------------------------------------

  static const Map<String, String> _appHelp = {
    'creatematch': '''**How to Create a Match**

Follow these steps to create a new match in CricScores:

1. Go to the **Home Screen** and tap the **"+" button** or "New Match".
2. **Select or create teams** - Choose Team 1 and Team 2 from existing teams, or create new ones.
3. **Add players** to each team by selecting from existing players or adding new ones.
4. **Set match details** - Choose the number of overs, and optionally set other rules.
5. **Toss** - Select which team won the toss and chose to bat/bowl.
6. Tap **"Start Match"** to begin scoring!

During the match, tap on run buttons (0, 1, 2, 3, 4, 6) to score. Use extras buttons for wides, no balls, and byes.''',

    'createtournament': '''**How to Create a Tournament**

To create a tournament in CricScores:

1. Navigate to the **Tournaments** section from the home screen.
2. Tap **"Create Tournament"** or the **"+" button**.
3. Enter the **tournament name** and other details.
4. **Add teams** that will participate in the tournament.
5. Choose the **format** (knockout, round-robin, etc.).
6. **Schedule matches** or let the app generate fixtures automatically.
7. Start scoring matches within the tournament - all stats will be tracked!

Tournament stats like most runs, most wickets, and point tables are automatically calculated as matches are completed.''',

    'livesharing': '''**How to Share Live Scores**

CricScores supports LAN-based live sharing so spectators can follow the match in real-time:

1. Start a match as usual.
2. On the scoring screen, look for the **"Share Live"** or **broadcast icon**.
3. Enable live sharing - the app will create a local network session.
4. Spectators on the **same WiFi network** can open CricScores and join as viewers.
5. All ball-by-ball updates will appear in real-time on their devices.

Note: Both the scorer and viewers must be connected to the same local network (WiFi/hotspot). No internet connection is required for LAN sharing.''',

    'features': '''**CricScores App Features**

Here's everything CricScores offers:

- **Ball-by-Ball Scoring:** Detailed scoring with extras, wickets, and all dismissal types
- **Player Statistics:** Comprehensive batting, bowling, and fielding stats
- **Team Management:** Create and manage multiple teams
- **Tournament Mode:** Create tournaments with automatic point tables
- **Match History:** Complete archive of all past matches
- **Player Comparison:** Compare any two players head-to-head
- **Live Sharing:** Share live scores over LAN
- **Undo Feature:** Undo the last ball if a mistake is made
- **AI Chatbot:** Ask questions about stats, rules, and more (that's me!)
- **Dark Mode:** Full dark theme support
- **Offline:** Works completely offline, no internet needed''',

    'undo': '''**How Undo Works**

The Undo feature lets you reverse the last ball if you made a scoring mistake:

1. During a live match, look for the **"Undo"** button on the scoring screen.
2. Tap **Undo** to reverse the last recorded delivery.
3. The app will remove the last ball's runs, extras, or wicket from the scorecard.
4. You can then re-enter the correct delivery.

**Important notes:**
- You can typically only undo the **most recent ball** (not multiple balls back).
- Undo will also reverse any batsman change, bowler change, or over completion that happened on that ball.
- Use undo carefully - it modifies the match record.''',
  };

  // -------------------------------------------------------------------------
  // Cricket facts
  // -------------------------------------------------------------------------

  static const List<String> _cricketFacts = [
    "The first ever cricket Test match was played between Australia and England in Melbourne in 1877. Australia won by 45 runs.",
    "Sachin Tendulkar holds the record for most runs in international cricket with 34,357 runs across all formats.",
    "The fastest century in ODI cricket was scored by AB de Villiers in just 31 balls against the West Indies in 2015.",
    "Cricket was once an Olympic sport! It was part of the 1900 Paris Olympics, and only two teams participated - Great Britain and France.",
    "A cricket ball weighs between 155.9g and 163g, and has a circumference between 22.4cm and 22.9cm.",
    "The longest cricket match ever lasted 12 days (March 3-14, 1939) between England and South Africa. It ended as a draw because England had to catch their ship home!",
    "Muttiah Muralitharan holds the record for most wickets in international cricket with 1,347 wickets across all formats.",
    "The highest team score in ODI cricket is 481/6 by England against Australia at Trent Bridge in 2018.",
    "Don Bradman's Test batting average of 99.94 is considered the greatest achievement in any major sport.",
    "The first T20 International was played between Australia and New Zealand in Auckland on February 17, 2005.",
    "Cricket bats were originally curved like hockey sticks. The straight bat was introduced in the late 18th century.",
    "Jim Laker took 19 wickets in a single Test match (19/90) against Australia in 1956 - a record that still stands.",
    "The shortest completed Test match lasted only 2 days - South Africa vs England in 2000, where England were bowled out for 2 in their first innings (but it was abandoned due to match-fixing).",
    "Virat Kohli is the fastest batsman to reach 8,000 ODI runs, achieving the feat in just 175 innings.",
    "The iconic Ashes urn, which England and Australia compete for, is only 15 cm tall and is kept at the MCC Museum at Lord's.",
    "Shahid Afridi hit the fastest ODI century in just 37 balls in 1996 (later broken by AB de Villiers).",
    "Lasith Malinga is the only bowler to take 4 wickets in 4 consecutive balls in both ODIs and T20Is.",
    "The highest individual score in Test cricket is 400 not out by Brian Lara against England in 2004.",
    "A cricket pitch is 22 yards (20.12 meters) long - the same length as a chain, an old English unit of measurement.",
    "Rohit Sharma holds the record for most double centuries in ODI cricket with 3 scores of 200+.",
    "The fastest ball ever bowled in cricket was by Shoaib Akhtar at 161.3 km/h (100.2 mph) during the 2003 World Cup.",
    "In 1932-33, England used the controversial 'Bodyline' strategy against Australia, which nearly caused a diplomatic incident between the two countries.",
    "Anil Kumble is the only bowler apart from Jim Laker to take all 10 wickets in a Test innings (10/74 vs Pakistan in 1999).",
    "The first women's cricket Test match was played between Australia and England in December 1934.",
    "Chris Gayle holds the record for the fastest century in T20 cricket - off just 30 balls for Royal Challengers Bangalore in IPL 2013.",
  ];

  // -------------------------------------------------------------------------
  // Cricket quotes
  // -------------------------------------------------------------------------

  static const List<String> _cricketQuotes = [
    '"Cricket is a game of glorious uncertainties." - Sir Neville Cardus',
    '"In cricket, as in life, you have to keep your eye on the ball." - Sachin Tendulkar',
    '"To me, cricket is a simple game: Keep it simple and just go out and play." - Shane Warne',
    '"Champions keep playing until they get it right." - Billie Jean King',
    '"It\'s not whether you get knocked down, it\'s whether you get up." - Vince Lombardi',
    '"I have failed many times, but I have never gone into a match without believing I could win." - Ricky Ponting',
    '"The more you sweat in practice, the less you bleed in the match." - Rahul Dravid',
    '"Cricket is basically baseball on valium." - Robin Williams',
    '"Hard work beats talent when talent doesn\'t work hard." - MS Dhoni',
    '"If you play good cricket, a lot of things fall into place." - Virat Kohli',
    '"Age is just a number. It\'s the attitude that matters." - Sachin Tendulkar',
    '"Self-belief and hard work will always earn you success." - Virat Kohli',
    '"I want to be remembered as someone who gave everything on the cricket field." - Jacques Kallis',
    '"Cricket has given me everything I have." - Sir Donald Bradman',
    '"Stay patient and trust your journey." - Rahul Dravid',
  ];

  // -------------------------------------------------------------------------
  // Quiz questions
  // -------------------------------------------------------------------------

  static const List<Map<String, dynamic>> _quizQuestions = [
    {
      'question': 'Who holds the record for the highest individual score in Test cricket?',
      'options': ['A) Sachin Tendulkar (248*)', 'B) Brian Lara (400*)', 'C) Virender Sehwag (319)', 'D) Matthew Hayden (380)'],
      'answer': 'B) Brian Lara scored 400 not out against England in Antigua in 2004.',
    },
    {
      'question': 'How many players are there in a cricket team?',
      'options': ['A) 9', 'B) 10', 'C) 11', 'D) 12'],
      'answer': 'C) A cricket team has 11 players on the field.',
    },
    {
      'question': 'What is the length of a cricket pitch in yards?',
      'options': ['A) 20 yards', 'B) 22 yards', 'C) 24 yards', 'D) 18 yards'],
      'answer': 'B) A cricket pitch is 22 yards (20.12 meters) long.',
    },
    {
      'question': 'Who has taken the most wickets in Test cricket?',
      'options': ['A) Shane Warne', 'B) Anil Kumble', 'C) James Anderson', 'D) Muttiah Muralitharan'],
      'answer': 'D) Muttiah Muralitharan with 800 Test wickets.',
    },
    {
      'question': 'Which country won the first Cricket World Cup in 1975?',
      'options': ['A) Australia', 'B) England', 'C) West Indies', 'D) India'],
      'answer': 'C) The West Indies won the first Cricket World Cup in 1975.',
    },
    {
      'question': 'What does LBW stand for?',
      'options': ['A) Leg Behind Wicket', 'B) Leg Before Wicket', 'C) Left Behind Wicket', 'D) Leg Beyond Wicket'],
      'answer': 'B) LBW stands for Leg Before Wicket.',
    },
    {
      'question': 'How many runs are awarded for hitting the ball over the boundary without bouncing?',
      'options': ['A) 4 runs', 'B) 5 runs', 'C) 6 runs', 'D) 8 runs'],
      'answer': 'C) 6 runs are awarded when the ball clears the boundary without bouncing.',
    },
    {
      'question': 'Who scored the fastest century in ODI cricket?',
      'options': ['A) Shahid Afridi', 'B) Corey Anderson', 'C) AB de Villiers', 'D) Chris Gayle'],
      'answer': 'C) AB de Villiers scored a century in just 31 balls vs West Indies in 2015.',
    },
    {
      'question': 'What is a hat-trick in cricket?',
      'options': ['A) Scoring 3 centuries in a row', 'B) Taking 3 wickets in 3 consecutive balls', 'C) Hitting 3 sixes in a row', 'D) Winning 3 matches in a row'],
      'answer': 'B) A hat-trick is when a bowler takes 3 wickets on 3 consecutive deliveries.',
    },
    {
      'question': 'Don Bradman\'s famous Test batting average is closest to which number?',
      'options': ['A) 89.94', 'B) 99.94', 'C) 109.94', 'D) 79.94'],
      'answer': 'B) Sir Donald Bradman\'s Test average was 99.94 - the greatest statistical achievement in any major sport.',
    },
    {
      'question': 'Which format of cricket has 20 overs per side?',
      'options': ['A) Test Match', 'B) ODI', 'C) T20', 'D) The Hundred'],
      'answer': 'C) T20 (Twenty20) cricket has 20 overs per side.',
    },
    {
      'question': 'Who is known as the "God of Cricket"?',
      'options': ['A) Virat Kohli', 'B) Brian Lara', 'C) Sachin Tendulkar', 'D) Ricky Ponting'],
      'answer': 'C) Sachin Tendulkar is known as the "God of Cricket".',
    },
    {
      'question': 'What is a "golden duck" in cricket?',
      'options': ['A) Scoring 100 on debut', 'B) Getting out on the first ball faced', 'C) Taking 5 wickets', 'D) Winning the toss'],
      'answer': 'B) A golden duck is when a batsman gets out on the very first ball they face (scoring 0).',
    },
    {
      'question': 'How many balls are there in a standard over?',
      'options': ['A) 4', 'B) 5', 'C) 6', 'D) 8'],
      'answer': 'C) A standard over consists of 6 legal deliveries.',
    },
    {
      'question': 'Which is the oldest international cricket tournament?',
      'options': ['A) IPL', 'B) The Ashes', 'C) Cricket World Cup', 'D) Champions Trophy'],
      'answer': 'B) The Ashes between England and Australia, first played in 1882.',
    },
  ];

  // -------------------------------------------------------------------------
  // Helper methods for pre-built responses
  // -------------------------------------------------------------------------

  ChatMessage _textReply(String text) {
    return ChatMessage(text: text, sender: MessageSender.bot);
  }

  String _randomCricketFact() {
    final rng = Random();
    return "**Cricket Fact:**\n\n${_cricketFacts[rng.nextInt(_cricketFacts.length)]}";
  }

  String _randomCricketQuote() {
    final rng = Random();
    return "**Cricket Quote:**\n\n${_cricketQuotes[rng.nextInt(_cricketQuotes.length)]}";
  }

  String _randomQuizQuestion() {
    final rng = Random();
    final quiz = _quizQuestions[rng.nextInt(_quizQuestions.length)];
    final options = (quiz['options'] as List).join('\n');
    return "**Cricket Quiz:**\n\n${quiz['question']}\n\n$options\n\n**Answer:** ${quiz['answer']}";
  }

  // -------------------------------------------------------------------------
  // Advanced DB query methods
  // -------------------------------------------------------------------------

  Future<List<ChatMessage>> _mostBoundaries({required bool isSixes}) async {
    final players = await _db.getAllPlayers();
    if (isSixes) {
      players.sort((a, b) => b.totalSixes.compareTo(a.totalSixes));
    } else {
      players.sort((a, b) => b.totalFours.compareTo(a.totalFours));
    }
    final top = players.where((p) => isSixes ? p.totalSixes > 0 : p.totalFours > 0).take(10).toList();

    if (top.isEmpty) {
      return [_textReply("No ${isSixes ? 'sixes' : 'fours'} data found yet. Play some matches first!")];
    }

    final entries = <Map<String, dynamic>>[];
    for (int i = 0; i < top.length; i++) {
      final p = top[i];
      entries.add({
        'rank': i + 1,
        'name': p.name,
        'runs': isSixes ? p.totalSixes : p.totalFours,
        'avg': '${p.totalRunsScored}',
        'sr': '${p.totalMatches}',
      });
    }

    return [
      ChatMessage(
        text: isSixes ? 'Most Sixes' : 'Most Fours',
        sender: MessageSender.bot,
        type: MessageType.rankingList,
        data: {
          'title': isSixes ? 'Most Sixes' : 'Most Fours',
          'category': 'batting',
          'entries': entries,
        },
      ),
    ];
  }

  Future<List<ChatMessage>> _bestBattingAverage() async {
    final players = await _db.getAllPlayers();
    final qualified = players.where((p) => p.totalMatches >= 3).toList();
    qualified.sort((a, b) {
      final avgA = a.totalMatches > 0 ? a.totalRunsScored / a.totalMatches : 0.0;
      final avgB = b.totalMatches > 0 ? b.totalRunsScored / b.totalMatches : 0.0;
      return avgB.compareTo(avgA);
    });
    final top = qualified.take(10).toList();

    if (top.isEmpty) {
      return [_textReply("Not enough data yet. Players need at least 3 matches to qualify for best average.")];
    }

    final entries = <Map<String, dynamic>>[];
    for (int i = 0; i < top.length; i++) {
      final p = top[i];
      final avg = (p.totalRunsScored / p.totalMatches).toStringAsFixed(1);
      entries.add({
        'rank': i + 1,
        'name': p.name,
        'runs': p.totalRunsScored,
        'avg': avg,
        'sr': '${p.totalMatches} mat',
      });
    }

    return [
      ChatMessage(
        text: 'Best Batting Average',
        sender: MessageSender.bot,
        type: MessageType.rankingList,
        data: {'title': 'Best Batting Average (min 3 matches)', 'category': 'batting', 'entries': entries},
      ),
    ];
  }

  Future<List<ChatMessage>> _bestBowlingEconomy() async {
    final players = await _db.getAllPlayers();
    final qualified = players.where((p) => p.totalOversBowled >= 18).toList(); // at least 3 overs
    qualified.sort((a, b) {
      final ecoA = a.totalOversBowled > 0 ? a.totalRunsConceded / (a.totalOversBowled / 6) : 999.0;
      final ecoB = b.totalOversBowled > 0 ? b.totalRunsConceded / (b.totalOversBowled / 6) : 999.0;
      return ecoA.compareTo(ecoB);
    });
    final top = qualified.take(10).toList();

    if (top.isEmpty) {
      return [_textReply("Not enough bowling data yet. Players need at least 3 overs bowled to qualify.")];
    }

    final entries = <Map<String, dynamic>>[];
    for (int i = 0; i < top.length; i++) {
      final p = top[i];
      final eco = (p.totalRunsConceded / (p.totalOversBowled / 6)).toStringAsFixed(2);
      entries.add({
        'rank': i + 1,
        'name': p.name,
        'wickets': p.totalWicketsTaken,
        'avg': eco,
        'eco': eco,
      });
    }

    return [
      ChatMessage(
        text: 'Best Bowling Economy',
        sender: MessageSender.bot,
        type: MessageType.rankingList,
        data: {'title': 'Best Economy Rate (min 3 overs)', 'category': 'bowling', 'entries': entries},
      ),
    ];
  }

  Future<List<ChatMessage>> _todayMatches() async {
    final db = await _db.database;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day).toIso8601String();
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59).toIso8601String();

    final matches = await db.rawQuery('''
      SELECT m.*, t1.name as team1Name, t2.name as team2Name
      FROM matches m
      LEFT JOIN teams t1 ON m.team1Id = t1.id
      LEFT JOIN teams t2 ON m.team2Id = t2.id
      WHERE m.createdAt BETWEEN ? AND ?
      ORDER BY m.createdAt DESC
    ''', [todayStart, todayEnd]);

    if (matches.isEmpty) {
      return [_textReply("No matches played today. Go create one!")];
    }

    final buffer = StringBuffer("**Today's Matches (${matches.length}):**\n");
    for (int i = 0; i < matches.length; i++) {
      final m = matches[i];
      final t1 = m['team1Name'] as String? ?? 'Team 1';
      final t2 = m['team2Name'] as String? ?? 'Team 2';
      final complete = (m['isMatchComplete'] as int?) == 1;
      final result = m['result'] as String? ?? 'In Progress';
      buffer.write('\n${i + 1}. $t1 vs $t2');
      if (complete) {
        buffer.write('\n   ${m['innings1Runs']}/${m['innings1Wickets']} vs ${m['innings2Runs']}/${m['innings2Wickets']}');
        buffer.write('\n   Result: $result');
      } else {
        buffer.write('\n   Status: In Progress');
      }
      buffer.write('\n');
    }

    return [_textReply(buffer.toString())];
  }

  Future<List<ChatMessage>> _allTeams() async {
    final db = await _db.database;
    final teams = await db.query('teams', orderBy: 'name ASC');

    if (teams.isEmpty) {
      return [_textReply("No teams found. Create your first team by starting a new match!")];
    }

    final buffer = StringBuffer("**All Teams (${teams.length}):**\n");
    for (int i = 0; i < teams.length; i++) {
      buffer.write('\n${i + 1}. ${teams[i]['name']}');
    }

    return [_textReply(buffer.toString())];
  }

  Future<List<ChatMessage>> _teamWinPercentage(String teamName) async {
    final teamId = await _findTeamId(teamName);
    if (teamId == null) {
      return [_textReply("I couldn't find a team matching \"$teamName\".")];
    }

    final db = await _db.database;
    final teamRows = await db.query('teams', where: 'id = ?', whereArgs: [teamId]);
    final actualName = teamRows.isNotEmpty ? teamRows.first['name'] as String : teamName;

    final allMatches = await db.rawQuery('''
      SELECT * FROM matches
      WHERE (team1Id = ? OR team2Id = ?) AND isMatchComplete = 1
    ''', [teamId, teamId]);

    if (allMatches.isEmpty) {
      return [_textReply("$actualName has no completed matches yet.")];
    }

    int wins = 0;
    int ties = 0;
    for (final m in allMatches) {
      final result = (m['result'] as String? ?? '').toLowerCase();
      if (result.contains(actualName.toLowerCase()) && result.contains('won')) {
        wins++;
      } else if (result.contains('tie') || result.contains('draw')) {
        ties++;
      }
    }

    final total = allMatches.length;
    final losses = total - wins - ties;
    final pct = (wins / total * 100).toStringAsFixed(1);

    return [_textReply('''**$actualName - Win Record**

Matches Played: $total
Wins: $wins
Losses: $losses
Ties/Draws: $ties
Win Percentage: $pct%''')];
  }

  Future<List<ChatMessage>> _headToHead(String team1Name, String team2Name) async {
    final team1Id = await _findTeamId(team1Name);
    final team2Id = await _findTeamId(team2Name);

    if (team1Id == null) return [_textReply("I couldn't find a team matching \"$team1Name\".")];
    if (team2Id == null) return [_textReply("I couldn't find a team matching \"$team2Name\".")];

    final db = await _db.database;

    final t1Rows = await db.query('teams', where: 'id = ?', whereArgs: [team1Id]);
    final t2Rows = await db.query('teams', where: 'id = ?', whereArgs: [team2Id]);
    final t1Name = t1Rows.isNotEmpty ? t1Rows.first['name'] as String : team1Name;
    final t2Name = t2Rows.isNotEmpty ? t2Rows.first['name'] as String : team2Name;

    final matches = await db.rawQuery('''
      SELECT * FROM matches
      WHERE ((team1Id = ? AND team2Id = ?) OR (team1Id = ? AND team2Id = ?))
        AND isMatchComplete = 1
      ORDER BY createdAt DESC
    ''', [team1Id, team2Id, team2Id, team1Id]);

    if (matches.isEmpty) {
      return [_textReply("No completed matches found between $t1Name and $t2Name.")];
    }

    int t1Wins = 0;
    int t2Wins = 0;
    int ties = 0;

    for (final m in matches) {
      final result = (m['result'] as String? ?? '').toLowerCase();
      if (result.contains(t1Name.toLowerCase()) && result.contains('won')) {
        t1Wins++;
      } else if (result.contains(t2Name.toLowerCase()) && result.contains('won')) {
        t2Wins++;
      } else {
        ties++;
      }
    }

    return [_textReply('''**Head to Head: $t1Name vs $t2Name**

Total Matches: ${matches.length}
$t1Name Wins: $t1Wins
$t2Name Wins: $t2Wins
Ties/No Result: $ties

Last Match Result: ${matches.first['result'] ?? 'Unknown'}''')];
  }

  Future<List<ChatMessage>> _predictWinner() async {
    final db = await _db.database;
    final teams = await db.query('teams', orderBy: 'name ASC');

    if (teams.length < 2) {
      return [_textReply("Need at least 2 teams with match history for predictions. Play more matches!")];
    }

    // Find teams with best win records
    final teamStats = <Map<String, dynamic>>[];
    for (final t in teams) {
      final teamId = t['id'] as String;
      final teamName = t['name'] as String;
      final matches = await db.rawQuery('''
        SELECT * FROM matches WHERE (team1Id = ? OR team2Id = ?) AND isMatchComplete = 1
      ''', [teamId, teamId]);

      if (matches.isEmpty) continue;

      int wins = 0;
      for (final m in matches) {
        final result = (m['result'] as String? ?? '').toLowerCase();
        if (result.contains(teamName.toLowerCase()) && result.contains('won')) {
          wins++;
        }
      }

      teamStats.add({
        'name': teamName,
        'matches': matches.length,
        'wins': wins,
        'winPct': matches.isNotEmpty ? wins / matches.length : 0.0,
      });
    }

    if (teamStats.isEmpty) {
      return [_textReply("No completed matches found yet. Play some matches first!")];
    }

    teamStats.sort((a, b) => (b['winPct'] as double).compareTo(a['winPct'] as double));

    final buffer = StringBuffer("**Performance-Based Team Rankings:**\n\n");
    for (int i = 0; i < teamStats.length && i < 5; i++) {
      final t = teamStats[i];
      final pct = ((t['winPct'] as double) * 100).toStringAsFixed(1);
      buffer.writeln('${i + 1}. ${t['name']} - $pct% win rate (${t['wins']}W in ${t['matches']}M)');
    }

    if (teamStats.isNotEmpty) {
      buffer.write('\nBased on current stats, **${teamStats.first['name']}** looks like the strongest team with a ${((teamStats.first['winPct'] as double) * 100).toStringAsFixed(1)}% win rate!');
    }

    return [_textReply(buffer.toString())];
  }

  // -------------------------------------------------------------------------
  // Build
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.backgroundDark : AppColors.backgroundLight;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: _buildAppBar(isDark),
      body: Column(
        children: [
          Expanded(child: _buildMessageList(isDark)),
          if (_isTyping) _buildTypingIndicator(isDark),
          _buildQuickChips(isDark),
          _buildInputArea(isDark),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // App bar
  // -------------------------------------------------------------------------

  PreferredSizeWidget _buildAppBar(bool isDark) {
    return AppBar(
      backgroundColor: AppColors.primaryDark,
      elevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 20),
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(Icons.smart_toy_rounded, color: AppColors.primaryDark, size: 20),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'CricScores Assistant',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                'Online - Ask me anything!',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.7),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Message list
  // -------------------------------------------------------------------------

  Widget _buildMessageList(bool isDark) {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        final message = _messages[index];
        return _buildMessage(message, isDark);
      },
    );
  }

  Widget _buildMessage(ChatMessage message, bool isDark) {
    final isBot = message.sender == MessageSender.bot;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: isBot ? MainAxisAlignment.start : MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (isBot) _buildBotAvatar(),
          if (isBot) const SizedBox(width: 8),
          Flexible(
            child: _buildBubble(message, isDark, isBot),
          ),
          if (!isBot) const SizedBox(width: 8),
          if (!isBot) _buildUserAvatar(),
        ],
      ),
    );
  }

  Widget _buildBotAvatar() {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: AppColors.accent,
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Icon(Icons.smart_toy_rounded, color: AppColors.primaryDark, size: 18),
    );
  }

  Widget _buildUserAvatar() {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Icon(Icons.person, color: Colors.white, size: 18),
    );
  }

  Widget _buildBubble(ChatMessage message, bool isDark, bool isBot) {
    if (message.type == MessageType.statsCard && message.data != null) {
      return _buildStatsCard(message.data!, isDark);
    }
    if (message.type == MessageType.comparisonCard && message.data != null) {
      return _buildComparisonCard(message.data!, isDark);
    }
    if (message.type == MessageType.rankingList && message.data != null) {
      return _buildRankingCard(message.data!, isDark);
    }
    if (message.type == MessageType.matchSummary && message.data != null) {
      return _buildMatchSummaryCard(message.data!, isDark);
    }

    return Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.75,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isBot
            ? (isDark ? AppColors.cardDark : AppColors.cardLight)
            : AppColors.primary,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: isBot ? const Radius.circular(4) : const Radius.circular(18),
          bottomRight: isBot ? const Radius.circular(18) : const Radius.circular(4),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        message.text,
        style: TextStyle(
          color: isBot
              ? (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)
              : Colors.white,
          fontSize: 14.5,
          height: 1.4,
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Stats card
  // -------------------------------------------------------------------------

  Widget _buildStatsCard(Map<String, dynamic> data, bool isDark) {
    final cardBg = isDark ? AppColors.cardDark : AppColors.cardLight;
    final headerBg = AppColors.primaryDark;
    final textPrimary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final textSecondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 8, offset: const Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: headerBg,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Center(
                    child: Text(
                      (data['name'] as String).substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data['name'] as String,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Text(
                        '${data['matches']} Matches',
                        style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Batting section
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Icon(Icons.sports_cricket, color: AppColors.accent, size: 16),
                const SizedBox(width: 6),
                Text('BATTING', style: TextStyle(color: AppColors.accent, fontWeight: FontWeight.bold, fontSize: 12, letterSpacing: 1)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                _statItem('Runs', '${data['runs']}', textPrimary, textSecondary),
                _statItem('Avg', '${data['avg']}', textPrimary, textSecondary),
                _statItem('SR', '${data['sr']}', textPrimary, textSecondary),
                _statItem('HS', '${data['hs']}', textPrimary, textSecondary),
                _statItem('50s', '${data['fifties']}', textPrimary, textSecondary),
                _statItem('100s', '${data['hundreds']}', textPrimary, textSecondary),
                _statItem('4s', '${data['fours']}', textPrimary, textSecondary),
                _statItem('6s', '${data['sixes']}', textPrimary, textSecondary),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Divider(color: isDark ? AppColors.dividerDark : AppColors.dividerLight, height: 1),
          ),

          // Bowling section
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Row(
              children: [
                Icon(Icons.sports_baseball, color: AppColors.info, size: 16),
                const SizedBox(width: 6),
                Text('BOWLING', style: TextStyle(color: AppColors.info, fontWeight: FontWeight.bold, fontSize: 12, letterSpacing: 1)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                _statItem('Wkts', '${data['wickets']}', textPrimary, textSecondary),
                _statItem('Eco', '${data['eco']}', textPrimary, textSecondary),
                _statItem('Avg', '${data['bowlingAvg']}', textPrimary, textSecondary),
                _statItem('Best', '${data['bestBowling']}', textPrimary, textSecondary),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Divider(color: isDark ? AppColors.dividerDark : AppColors.dividerLight, height: 1),
          ),

          // Fielding section
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Row(
              children: [
                Icon(Icons.sports_handball, color: AppColors.success, size: 16),
                const SizedBox(width: 6),
                Text('FIELDING', style: TextStyle(color: AppColors.success, fontWeight: FontWeight.bold, fontSize: 12, letterSpacing: 1)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                _statItem('Catches', '${data['catches']}', textPrimary, textSecondary),
                _statItem('Run Outs', '${data['runOuts']}', textPrimary, textSecondary),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statItem(String label, String value, Color textPrimary, Color textSecondary) {
    return SizedBox(
      width: 60,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: TextStyle(color: textPrimary, fontWeight: FontWeight.bold, fontSize: 15)),
          Text(label, style: TextStyle(color: textSecondary, fontSize: 11)),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Comparison card
  // -------------------------------------------------------------------------

  Widget _buildComparisonCard(Map<String, dynamic> data, bool isDark) {
    final p1 = data['p1'] as Map<String, dynamic>;
    final p2 = data['p2'] as Map<String, dynamic>;
    final cardBg = isDark ? AppColors.cardDark : AppColors.cardLight;
    final textPrimary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final textSecondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 8, offset: const Offset(0, 3)),
        ],
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.primaryDark,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    p1['name'] as String,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                    textAlign: TextAlign.center,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'VS',
                    style: TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
                Expanded(
                  child: Text(
                    p2['name'] as String,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
          // Stats rows
          _comparisonRow('Matches', '${p1['matches']}', '${p2['matches']}', textPrimary, textSecondary, isDark),
          _comparisonRow('Runs', '${p1['runs']}', '${p2['runs']}', textPrimary, textSecondary, isDark),
          _comparisonRow('Avg', '${p1['avg']}', '${p2['avg']}', textPrimary, textSecondary, isDark),
          _comparisonRow('SR', '${p1['sr']}', '${p2['sr']}', textPrimary, textSecondary, isDark),
          _comparisonRow('HS', '${p1['hs']}', '${p2['hs']}', textPrimary, textSecondary, isDark),
          _comparisonRow('Wickets', '${p1['wickets']}', '${p2['wickets']}', textPrimary, textSecondary, isDark),
          _comparisonRow('Eco', '${p1['eco']}', '${p2['eco']}', textPrimary, textSecondary, isDark),
          _comparisonRow('Catches', '${p1['catches']}', '${p2['catches']}', textPrimary, textSecondary, isDark, isLast: true),
        ],
      ),
    );
  }

  Widget _comparisonRow(
    String label,
    String val1,
    String val2,
    Color textPrimary,
    Color textSecondary,
    bool isDark, {
    bool isLast = false,
  }) {
    // Highlight the better value
    final num1 = double.tryParse(val1);
    final num2 = double.tryParse(val2);
    final better1 = num1 != null && num2 != null && num1 > num2;
    final better2 = num1 != null && num2 != null && num2 > num1;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(bottom: BorderSide(color: isDark ? AppColors.dividerDark : AppColors.dividerLight, width: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              val1,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: better1 ? AppColors.accent : textPrimary,
                fontWeight: better1 ? FontWeight.bold : FontWeight.w500,
                fontSize: 14,
              ),
            ),
          ),
          SizedBox(
            width: 80,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(color: textSecondary, fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              val2,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: better2 ? AppColors.accent : textPrimary,
                fontWeight: better2 ? FontWeight.bold : FontWeight.w500,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Ranking card
  // -------------------------------------------------------------------------

  Widget _buildRankingCard(Map<String, dynamic> data, bool isDark) {
    final title = data['title'] as String;
    final category = data['category'] as String;
    final entries = data['entries'] as List<Map<String, dynamic>>;
    final cardBg = isDark ? AppColors.cardDark : AppColors.cardLight;
    final textPrimary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final textSecondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    final isBatting = category == 'batting' || category == 'highscore';
    final isFielding = category == 'fielding';

    return Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 8, offset: const Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.primaryDark,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Row(
              children: [
                Icon(
                  isBatting
                      ? Icons.sports_cricket
                      : isFielding
                          ? Icons.sports_handball
                          : Icons.sports_baseball,
                  color: AppColors.accent,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
              ],
            ),
          ),
          // Table header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                SizedBox(width: 24, child: Text('#', style: TextStyle(color: textSecondary, fontSize: 11, fontWeight: FontWeight.w600))),
                Expanded(child: Text('Player', style: TextStyle(color: textSecondary, fontSize: 11, fontWeight: FontWeight.w600))),
                SizedBox(
                  width: 44,
                  child: Text(
                    isBatting ? (category == 'highscore' ? 'Score' : 'Runs') : isFielding ? 'Ct' : 'Wkts',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: textSecondary, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
                if (isBatting && category != 'highscore')
                  SizedBox(
                    width: 40,
                    child: Text(
                      'Balls',
                      textAlign: TextAlign.right,
                      style: TextStyle(color: textSecondary, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                SizedBox(
                  width: 40,
                  child: Text(
                    isBatting ? 'Avg' : isFielding ? 'RO' : 'Avg',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: textSecondary, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
                if (!isFielding)
                  SizedBox(
                    width: 40,
                    child: Text(
                      isBatting ? 'SR' : 'Eco',
                      textAlign: TextAlign.right,
                      style: TextStyle(color: textSecondary, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: isDark ? AppColors.dividerDark : AppColors.dividerLight, indent: 16, endIndent: 16),
          ...entries.map((e) {
            final rank = e['rank'] as int;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      '$rank',
                      style: TextStyle(
                        color: rank <= 3 ? AppColors.accent : textSecondary,
                        fontWeight: rank <= 3 ? FontWeight.bold : FontWeight.normal,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      e['name'] as String,
                      style: TextStyle(color: textPrimary, fontSize: 13, fontWeight: FontWeight.w500),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    child: Text(
                      '${isBatting ? e['runs'] : e['wickets']}',
                      textAlign: TextAlign.right,
                      style: TextStyle(color: textPrimary, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                  if (isBatting && category != 'highscore')
                    SizedBox(
                      width: 40,
                      child: Text(
                        '${e['balls'] ?? '-'}',
                        textAlign: TextAlign.right,
                        style: TextStyle(color: textSecondary, fontSize: 12),
                      ),
                    ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${e['avg']}',
                      textAlign: TextAlign.right,
                      style: TextStyle(color: textSecondary, fontSize: 12),
                    ),
                  ),
                  if (!isFielding)
                    SizedBox(
                      width: 40,
                      child: Text(
                        '${isBatting ? e['sr'] : e['eco']}',
                        textAlign: TextAlign.right,
                        style: TextStyle(color: textSecondary, fontSize: 12),
                      ),
                    ),
                ],
              ),
            );
          }),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Match summary card
  // -------------------------------------------------------------------------

  Widget _buildMatchSummaryCard(Map<String, dynamic> data, bool isDark) {
    final cardBg = isDark ? AppColors.cardDark : AppColors.cardLight;
    final textPrimary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final textSecondary = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 8, offset: const Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.primaryDark,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: const Row(
              children: [
                Icon(Icons.sports_cricket, color: AppColors.accent, size: 20),
                SizedBox(width: 10),
                Text('Last Match', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Team 1
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        data['team1'] as String,
                        style: TextStyle(color: textPrimary, fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                    Text(
                      data['innings1'] as String,
                      style: TextStyle(color: textPrimary, fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Team 2
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        data['team2'] as String,
                        style: TextStyle(color: textPrimary, fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                    Text(
                      data['innings2'] as String,
                      style: TextStyle(color: textPrimary, fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Divider(height: 1, color: isDark ? AppColors.dividerDark : AppColors.dividerLight),
                const SizedBox(height: 10),
                Text(
                  data['result'] as String,
                  style: TextStyle(color: AppColors.accent, fontWeight: FontWeight.w600, fontSize: 13),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Typing indicator
  // -------------------------------------------------------------------------

  Widget _buildTypingIndicator(bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(left: 52, bottom: 8, right: 60),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: isDark ? AppColors.cardDark : AppColors.cardLight,
            borderRadius: BorderRadius.circular(18),
          ),
          child: AnimatedBuilder(
            animation: _typingAnimController,
            builder: (context, _) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(3, (i) {
                  final delay = i * 0.3;
                  final t = (_typingAnimController.value + delay) % 1.0;
                  final scale = 0.5 + 0.5 * (1 - (2 * t - 1).abs());
                  return Padding(
                    padding: EdgeInsets.only(right: i < 2 ? 4 : 0),
                    child: Transform.scale(
                      scale: scale,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  );
                }),
              );
            },
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Quick action chips
  // -------------------------------------------------------------------------

  Widget _buildQuickChips(bool isDark) {
    final chips = ['Top Batsmen', 'Top Bowlers', 'Recent Match', 'Cricket Rules', 'Turf Rules', 'Cricket Fact', 'Help'];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: chips.map((label) {
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ActionChip(
                label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                labelStyle: TextStyle(color: AppColors.primary),
                backgroundColor: isDark ? AppColors.cardDarkElevated : AppColors.cardLightElevated,
                side: BorderSide(color: AppColors.primary.withOpacity(0.3)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                onPressed: () => _handleSend(label.toLowerCase()),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Input area
  // -------------------------------------------------------------------------

  Widget _buildInputArea(bool isDark) {
    final inputBg = isDark ? AppColors.cardDark : AppColors.cardLight;
    final containerBg = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;

    return Container(
      padding: EdgeInsets.only(
        left: 12,
        right: 12,
        top: 8,
        bottom: MediaQuery.of(context).padding.bottom + 8,
      ),
      decoration: BoxDecoration(
        color: containerBg,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: inputBg,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
                ),
              ),
              child: TextField(
                controller: _textController,
                focusNode: _focusNode,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(
                  color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                  fontSize: 14.5,
                ),
                decoration: InputDecoration(
                  hintText: 'Ask about player stats...',
                  hintStyle: TextStyle(
                    color: isDark ? AppColors.textTertiaryDark : AppColors.textTertiaryLight,
                    fontSize: 14.5,
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                ),
                onSubmitted: _handleSend,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(22),
            ),
            child: IconButton(
              icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
              onPressed: () => _handleSend(_textController.text),
            ),
          ),
        ],
      ),
    );
  }
}
