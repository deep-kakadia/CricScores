import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/ball.dart';
import '../../models/match.dart';
import '../../models/player.dart';
import '../../models/team.dart';
import '../../providers/lan_provider.dart';
import '../../providers/live_provider.dart';
import '../../providers/auth_provider.dart';
import '../../utils/join_key.dart';
import '../../engines/rule_engine.dart';
import '../../engines/commentary_engine.dart';
import '../ground_preview/ground_preview_screen.dart';
import '../../providers/match_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/celebration_overlay.dart';
import '../../widgets/live_dashboard_widget.dart';
import 'edit_ball_dialog.dart';
import 'batsman_selection_dialog.dart';
import 'bowler_selection_dialog.dart';
import 'innings_complete_dialog.dart';
import 'super_over_dialog.dart';
import 'wicket_dialog.dart';

/// The main live-scoring screen. Users score ball-by-ball here during a match.
///
/// Layout:
///   TOP    -- Live scorecard card (score, batsmen, bowler, badges)
///   MIDDLE -- Ball timeline for the current over + previous over summary
///   BOTTOM -- Scoring controls (runs, extras, wicket, undo, toggles)
class ScoringScreen extends StatefulWidget {
  const ScoringScreen({super.key});

  @override
  State<ScoringScreen> createState() => _ScoringScreenState();
}

class _ScoringScreenState extends State<ScoringScreen>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;
  late final TabController _tabController;

  // Track whether we're currently in an extras mode (user tapped Wide / NB etc
  // before tapping a run button).
  String? _pendingExtra; // 'wide', 'noBall', 'legBye', 'bye'
  bool _hitBoxActive = false;

  // Active celebration overlay (four, six, or wicket).
  CelebrationType? _activeCelebration;

  // For animated score updates
  int _previousRuns = 0;
  int _previousWickets = 0;

  bool _hasSelectedOpeners = false;

  // Tracks the last ephemeral notice we surfaced via SnackBar so we don't
  // show the same one twice on rebuilds.
  String? _lastNoticeShown;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.15).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _tabController = TabController(length: 6, vsync: this);

    // Show opener selection when screen first loads
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAndSelectOpeners();
      // Wire up the LAN provider so when control is transferred to a remote
      // scorer, score_action messages from that scorer are applied to our
      // local MatchProvider and the resulting state is broadcast.
      final lan = context.read<LanProvider>();
      lan.onRemoteScoreAction = _applyRemoteScoreAction;
    });
  }

  /// Apply a score-action received from a transferred scorer to this admin
  /// device's MatchProvider, then broadcast the new state to all clients.
  Future<void> _applyRemoteScoreAction(Map<String, dynamic> action) async {
    final provider = _provider();
    final match = provider.currentMatch;
    if (match == null) return;
    final kind = action['kind'] as String?;
    try {
      switch (kind) {
        case 'ball':
          final ball = Ball.fromMap(
              action['ball'] as Map<String, dynamic>);
          await provider.recordBall(ball);
          break;
        case 'undo':
          await provider.undoLastBall();
          break;
        case 'penalty':
          final delta = (action['delta'] as num?)?.toInt() ?? 0;
          await provider.addPenalty(delta);
          break;
      }
    } catch (e) {
      debugPrint('Failed to apply remote score action: $e');
      return;
    }
    // Re-broadcast the updated match state so the remote scorer sees it.
    final lan = context.read<LanProvider>();
    if (lan.isHosting && provider.currentMatch != null) {
      lan.broadcastUpdate(provider.currentMatch!);
    }
    final live = context.read<LiveProvider>();
    if (live.isBroadcasting && provider.currentMatch != null) {
      live.broadcastState(provider.currentMatch!);
    }
  }

  /// Check if openers/bowler need to be selected (first time or after innings change)
  void _checkAndSelectOpeners() {
    final provider = _provider();
    final match = provider.currentMatch;
    if (match == null) return;

    // If no striker is set, we need to select openers
    if (match.currentBatsmanStrikeId == null && !_hasSelectedOpeners) {
      _hasSelectedOpeners = true;
      _selectOpeningBatsmen();
    }
  }

  @override
  void dispose() {
    // Detach the remote score-action handler so we don't leak a closure
    // referencing a disposed State.
    try {
      final lan = context.read<LanProvider>();
      lan.onRemoteScoreAction = null;
    } catch (_) {}
    _pulseController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Squads bottom sheet -- used by the Live tab's Squads quick chip.
  // ---------------------------------------------------------------------------

  void _showSquadsBottomSheet(CricketMatch match) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final isDark = theme.brightness == Brightness.dark;

        Widget teamSection(Team team) {
          final players =
              team.playingXI.isNotEmpty ? team.playingXI : team.squad;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 8),
                child: Text(
                  team.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              if (players.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Text('No players in this squad.'),
                )
              else
                ...players.map(
                  (p) => ListTile(
                    dense: true,
                    leading: const Icon(Icons.person, size: 20),
                    title: Text(p.name),
                  ),
                ),
            ],
          );
        }

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          minChildSize: 0.3,
          maxChildSize: 0.9,
          builder: (_, controller) {
            return SingleChildScrollView(
              controller: controller,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        const Text(
                          'Squads',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: isDark
                        ? AppColors.dividerDark
                        : AppColors.dividerLight,
                  ),
                  teamSection(match.team1),
                  Divider(
                    height: 1,
                    color: isDark
                        ? AppColors.dividerDark
                        : AppColors.dividerLight,
                  ),
                  teamSection(match.team2),
                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  MatchProvider _provider() => context.read<MatchProvider>();

  CricketMatch get _match => _provider().currentMatch!;

  List<Ball> get _currentBalls => _provider().currentBalls;

  /// Balls bowled in the current over (legal + illegal).
  List<Ball> get _currentOverBalls {
    final balls = _currentBalls;
    if (balls.isEmpty) return [];

    // Current over number based on legal balls bowled.
    final legalBalls = _provider().currentOvers;
    final currentOverNumber = legalBalls ~/ 6;

    // Collect all balls that belong to the current over.
    final overBalls = <Ball>[];
    int legalCount = 0;
    for (final b in balls) {
      // Count legal balls to track which over we're in.
      final overIndex = b.overNumber;
      if (overIndex == currentOverNumber) {
        overBalls.add(b);
      } else if (overIndex > currentOverNumber) {
        break;
      }
    }

    // Fallback: take trailing balls from the list that share the same
    // over number as the last ball, or are extras in the current over.
    if (overBalls.isEmpty && balls.isNotEmpty) {
      final lastOverNum = balls.last.overNumber;
      for (int i = balls.length - 1; i >= 0; i--) {
        if (balls[i].overNumber == lastOverNum) {
          overBalls.insert(0, balls[i]);
        } else {
          break;
        }
      }
    }

    return overBalls;
  }

  /// Previous over balls.
  List<Ball> get _previousOverBalls {
    final balls = _currentBalls;
    final legalBalls = _provider().currentOvers;
    final currentOverNumber = legalBalls ~/ 6;
    if (currentOverNumber < 1) return [];

    final previousOverNumber = currentOverNumber - 1;
    return balls.where((b) => b.overNumber == previousOverNumber).toList();
  }

  String _oversFormatted(int totalBalls) {
    return '${totalBalls ~/ 6}.${totalBalls % 6}';
  }

  String _strikeRate(int runs, int balls) {
    if (balls == 0) return '0.0';
    return ((runs / balls) * 100).toStringAsFixed(1);
  }

  String _bowlerOversFormatted(double overs) {
    final whole = overs.truncate();
    final fraction = ((overs - whole) * 10).round();
    return '$whole.$fraction';
  }

  String _bowlerEconomy(Player bowler) {
    final whole = bowler.oversBowled.truncate();
    final balls = ((bowler.oversBowled - whole) * 10).round();
    final totalOvers = whole + balls / 6.0;
    if (totalOvers <= 0) return '0.00';
    return (bowler.runsConceded / totalOvers).toStringAsFixed(2);
  }

  // ---------------------------------------------------------------------------
  // Scoring Actions
  // ---------------------------------------------------------------------------

  Future<void> _recordRuns(int baseRuns) async {
    final provider = _provider();
    final match = provider.currentMatch;
    if (match == null) return;

    final strikerId = match.currentBatsmanStrikeId;
    final bowlerId = match.currentBowlerId;
    if (strikerId == null || bowlerId == null) return;

    // Show ground preview for shot placement (skip for dot balls and extras)
    String? shotZone;
    if (baseRuns > 0 && _pendingExtra == null) {
      shotZone = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) => GroundPreviewScreen(
            runs: baseRuns,
            groundType: match.config.groundType,
          ),
        ),
      );
      if (!mounted) return;
    }

    // Generate commentary based on shot zone
    final striker = provider.striker;
    final bowlerPlayer = provider.currentBowler;
    String? commentary;
    if (shotZone != null && striker != null && bowlerPlayer != null) {
      commentary = CommentaryEngine.generate(
        batsmanName: striker.name,
        bowlerName: bowlerPlayer.name,
        runs: baseRuns,
        shotZone: shotZone,
        isWide: false,
        isNoBall: false,
        isWicket: false,
        isPowerOver: match.currentOverIsPowerOver,
        isHitBox: _hitBoxActive,
      );
    }

    final ball = Ball(
      matchId: match.id,
      innings: match.currentInnings,
      overNumber: 0,
      ballNumber: 0,
      batsmanId: strikerId,
      bowlerId: bowlerId,
      baseRuns: baseRuns,
      isWide: _pendingExtra == 'wide',
      isNoBall: _pendingExtra == 'noBall',
      isLegBye: _pendingExtra == 'legBye',
      isBye: _pendingExtra == 'bye',
      isHitBox: _hitBoxActive,
      shotZone: shotZone,
      commentary: commentary,
    );

    // Reset pending extra AND hit box (auto-off after each ball).
    setState(() {
      _pendingExtra = null;
      _hitBoxActive = false;
    });

    await provider.recordBall(ball);
    HapticFeedback.lightImpact();

    // Broadcast to LAN viewers
    final lan = context.read<LanProvider>();
    if (lan.isHosting && provider.currentMatch != null) {
      lan.broadcastBall(ball);
      lan.broadcastUpdate(provider.currentMatch!);
    }

    // Broadcast to internet viewers. Fire-and-forget: it queues and retries on
    // its own, so a bad signal at the ground never blocks scoring.
    final live = context.read<LiveProvider>();
    if (live.isBroadcasting && provider.currentMatch != null) {
      live.broadcastBall(provider.currentMatch!, ball);
    }

    // Trigger celebration overlay for boundaries.
    if (baseRuns == 4) {
      setState(() => _activeCelebration = CelebrationType.four);
    } else if (baseRuns == 6) {
      setState(() => _activeCelebration = CelebrationType.six);
    }

    // Check post-ball events.
    _checkPostBallEvents();
  }

  Future<void> _handleWicket() async {
    final provider = _provider();
    final match = provider.currentMatch;
    if (match == null) return;

    final strikerPlayer = provider.striker;
    final nonStrikerPlayer = provider.nonStriker;
    final bowlerId = match.currentBowlerId;
    // The non-striker is legitimately absent in Last Man Standing, where one
    // batsman bats alone. Requiring it here meant the Wicket button silently
    // did nothing in that mode and the last man could never be dismissed.
    if (strikerPlayer == null || bowlerId == null) {
      return;
    }

    // Step 1: Show wicket type selection.
    final wicketResult = await showModalBottomSheet<WicketResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.55,
        maxChildSize: 0.85,
        minChildSize: 0.3,
        builder: (ctx, controller) => WicketDialog(
          fieldingTeam: match.bowlingTeam?.playingXI ?? [],
          striker: strikerPlayer,
          nonStriker: nonStrikerPlayer,
          isFreeHit: provider.isFreeHit,
          isWide: _pendingExtra == 'wide',
          isNoBall: _pendingExtra == 'noBall',
        ),
      ),
    );

    if (wicketResult == null || !mounted) return;

    // Step 2: Select new batsman.
    final battingXI = match.battingTeam?.playingXI ?? [];
    final availableBatsmen = RuleEngine.getAvailableBatsmen(battingXI);
    final suggestedBatsman = RuleEngine.suggestBatsman(availableBatsmen);

    // Determine the title: if run-out of non-striker, new batsman goes
    // to non-striker end.
    final isNonStrikerOut =
        nonStrikerPlayer != null &&
            wicketResult.outBatsmanId == nonStrikerPlayer.id;
    final dialogTitle = isNonStrikerOut
        ? 'Select New Non-Striker'
        : 'Select New Striker';

    Player? newBatsman;
    if (availableBatsmen.isNotEmpty) {
      newBatsman = await showModalBottomSheet<Player>(
        context: context,
        isScrollControlled: true,
        isDismissible: false,
        enableDrag: false,
        backgroundColor: Colors.transparent,
        builder: (_) => DraggableScrollableSheet(
          initialChildSize: 0.55,
          maxChildSize: 0.85,
          minChildSize: 0.3,
          builder: (ctx, controller) => BatsmanSelectionDialog(
            availableBatsmen: availableBatsmen,
            suggestedBatsman: suggestedBatsman,
            title: dialogTitle,
          ),
        ),
      );
      if (newBatsman == null || !mounted) return;
    }

    // Step 3: Record the ball.
    final strikerId = match.currentBatsmanStrikeId!;
    final ball = Ball(
      matchId: match.id,
      innings: match.currentInnings,
      overNumber: 0,
      ballNumber: 0,
      batsmanId: strikerId,
      bowlerId: bowlerId,
      baseRuns: 0,
      isWicket: true,
      wicketType: wicketResult.wicketType,
      outBatsmanId: wicketResult.outBatsmanId,
      caughtById: wicketResult.caughtById,
      runOutById: wicketResult.runOutById,
      newBatsmanId: newBatsman?.id,
    );

    await provider.recordBall(ball);

    // Step 4: Replace the dismissed batsman.
    if (newBatsman != null) {
      provider.changeBatsman(wicketResult.outBatsmanId, newBatsman);
    }

    HapticFeedback.heavyImpact();

    // Broadcast to LAN viewers
    final lanW = context.read<LanProvider>();
    if (lanW.isHosting && provider.currentMatch != null) {
      lanW.broadcastUpdate(provider.currentMatch!);
    }

    final liveW = context.read<LiveProvider>();
    if (liveW.isBroadcasting && provider.currentMatch != null) {
      liveW.broadcastBall(provider.currentMatch!, ball);
    }

    // Trigger celebration overlay for wicket.
    setState(() => _activeCelebration = CelebrationType.wicket);

    // Check post-ball events.
    _checkPostBallEvents();
  }

  void _checkPostBallEvents() {
    if (!mounted) return;
    final provider = _provider();
    final match = provider.currentMatch;
    if (match == null) return;

    // Check innings completion.
    if (match.currentInnings == 1 &&
        match.innings1Status == InningsStatus.completed) {
      _showInningsCompleteDialog();
      return;
    }
    if (match.currentInnings == 2 &&
        match.innings2Status == InningsStatus.completed) {
      if (match.innings1Runs == match.innings2Runs) {
        // Tied (either normal or after a super over) -- show super over dialog.
        _showSuperOverDialog();
      } else {
        _showInningsCompleteDialog();
      }
      return;
    }
    if (match.isMatchComplete) {
      _showInningsCompleteDialog();
      return;
    }

    // Check over completion.
    if (match.currentOverBalls == 0 && _currentBalls.isNotEmpty) {
      // Over just completed (reset to 0 by provider).
      _showBowlerSelectionDialog();
    }
  }

  Future<void> _showBowlerSelectionDialog() async {
    final provider = _provider();
    final match = provider.currentMatch;
    if (match == null) return;

    final bowlingXI = match.bowlingTeam?.playingXI ?? [];
    final availableBowlers = RuleEngine.getAvailableBowlers(
      bowlingXI,
      match.config.bowlerLimitEnabled,
      match.config.maxOversPerBowler,
    );

    // Who bowled the over that just finished. Prefer the provider's tracked
    // value: it is also rebuilt when a saved match is resumed, whereas
    // currentBowlerId only happens to hold the right id at an over boundary.
    final lastBowlerId = provider.lastOverBowlerId ?? match.currentBowlerId;
    final suggestedBowler =
        RuleEngine.suggestBowler(availableBowlers, lastBowlerId);

    if (!mounted) return;

    final selectedBowler = await showModalBottomSheet<Player>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.55,
        maxChildSize: 0.85,
        minChildSize: 0.3,
        builder: (ctx, controller) => BowlerSelectionDialog(
          bowlingTeam: bowlingXI,
          lastBowlerId: lastBowlerId,
          suggestedBowler: suggestedBowler,
          bowlerLimitEnabled: match.config.bowlerLimitEnabled,
          maxOversPerBowler: match.config.maxOversPerBowler,
        ),
      ),
    );

    if (selectedBowler != null && mounted) {
      provider.selectBowler(selectedBowler);
    }
  }

  Future<void> _showInningsCompleteDialog() async {
    final provider = _provider();
    final match = provider.currentMatch;
    if (match == null || !mounted) return;

    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => InningsCompleteDialog(match: match),
    );

    if (!mounted) return;

    if (result == 'start_second_innings') {
      await provider.startSecondInnings();
      if (!mounted) return;
      // Prompt for opening batsmen and bowler for 2nd innings.
      _selectOpeningBatsmen();
    } else if (result == 'match_complete') {
      Navigator.of(context).pop();
    }
  }

  Future<void> _showSuperOverDialog() async {
    final provider = _provider();
    final match = provider.currentMatch;
    if (match == null || !mounted) return;

    final decision = await showModalBottomSheet<SuperOverDecision>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => SuperOverDialog(
        match: match,
        superOverEnabled: match.config.superOverEnabled,
      ),
    );

    if (!mounted) return;

    if (decision == SuperOverDecision.playSuperOver) {
      // Start another super over (increments superOverCount automatically).
      await provider.startSuperOver();
      if (!mounted) return;
      _selectOpeningBatsmen();
    } else if (decision == SuperOverDecision.boundaryCount) {
      // Match decided by boundary count -- exit to match summary.
      Navigator.of(context).pop();
    } else if (decision == SuperOverDecision.declareTied) {
      // User chose to declare the match tied (no boundary winner found).
      await provider.declareMatchTied();
      if (!mounted) return;
      Navigator.of(context).pop();
    }
  }

  /// Sheet for starting / stopping internet sharing and reading out the key.
  Future<void> _showLiveShareSheet(CricketMatch match) async {
    final auth = context.read<AuthProvider>();

    if (auth.status != AuthStatus.signedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sign in to share this match online.'),
        ),
      );
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Consumer<LiveProvider>(
        builder: (ctx, l, _) {
          final key = match.joinKey;
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                20,
                24,
                20 + MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l.isBroadcasting ? 'Sharing online' : 'Share online',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l.isBroadcasting
                        ? 'Anyone with this key can watch from anywhere.'
                        : 'Viewers will need this key to watch.',
                    textAlign: TextAlign.center,
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 20),
                  if (key != null)
                    SelectableText(
                      JoinKey.format(key),
                      style: Theme.of(ctx).textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 3,
                          ),
                    )
                  else
                    const Text('This match has no key.'),
                  const SizedBox(height: 18),
                  if (l.isBroadcasting) ...[
                    Text(
                      l.connection == LiveConnection.live
                          ? '${l.viewerCount} watching'
                          : 'Waiting for connection'
                              '${l.pendingPushes > 0 ? " (${l.pendingPushes} queued)" : ""}',
                      style: Theme.of(ctx).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        if (key != null)
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(
                                    text: 'Watch live on CricScores. '
                                        'Match key: ${JoinKey.formatCompact(key)}',
                                  ),
                                );
                                if (ctx.mounted) Navigator.pop(ctx);
                              },
                              icon: const Icon(Icons.copy_rounded),
                              label: const Text('Copy'),
                            ),
                          ),
                        if (key != null) const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.wicket,
                            ),
                            onPressed: () async {
                              await l.stopBroadcast();
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                            icon: const Icon(Icons.stop_rounded),
                            label: const Text('Stop'),
                          ),
                        ),
                      ],
                    ),
                  ] else
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton.icon(
                        onPressed: key == null
                            ? null
                            : () async {
                                final started = await l.startBroadcast(match);
                                if (!ctx.mounted) return;
                                if (!started && l.errorMessage != null) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(content: Text(l.errorMessage!)),
                                  );
                                }
                              },
                        icon: const Icon(Icons.podcasts_rounded),
                        label: const Text('Start sharing'),
                      ),
                    ),
                  if (l.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      l.errorMessage!,
                      textAlign: TextAlign.center,
                      style: Theme.of(ctx)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: AppColors.wicket),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Prompts for opening batsmen (striker + non-striker) and then the bowler.
  Future<void> _selectOpeningBatsmen() async {
    final provider = _provider();
    final match = provider.currentMatch;
    if (match == null || !mounted) return;

    final battingXI = match.battingTeam?.playingXI ?? [];
    final availableBatsmen = RuleEngine.getAvailableBatsmen(battingXI);

    // Select striker.
    final striker = await showModalBottomSheet<Player>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.55,
        maxChildSize: 0.85,
        minChildSize: 0.3,
        builder: (ctx, controller) => BatsmanSelectionDialog(
          availableBatsmen: availableBatsmen,
          suggestedBatsman: RuleEngine.suggestBatsman(availableBatsmen),
          title: 'Select Striker',
        ),
      ),
    );

    if (striker == null || !mounted) return;
    provider.selectBatsman(striker);

    // Select non-striker.
    final remainingBatsmen = RuleEngine.getAvailableBatsmen(battingXI);
    final nonStriker = await showModalBottomSheet<Player>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.55,
        maxChildSize: 0.85,
        minChildSize: 0.3,
        builder: (ctx, controller) => BatsmanSelectionDialog(
          availableBatsmen: remainingBatsmen,
          suggestedBatsman: RuleEngine.suggestBatsman(remainingBatsmen),
          title: 'Select Non-Striker',
        ),
      ),
    );

    if (nonStriker == null || !mounted) return;
    provider.selectBatsman(nonStriker);

    // Select bowler.
    await _showBowlerSelectionDialogInitial();
  }

  Future<void> _showBowlerSelectionDialogInitial() async {
    final provider = _provider();
    final match = provider.currentMatch;
    if (match == null || !mounted) return;

    final bowlingXI = match.bowlingTeam?.playingXI ?? [];
    final availableBowlers = RuleEngine.getAvailableBowlers(
      bowlingXI,
      match.config.bowlerLimitEnabled,
      match.config.maxOversPerBowler,
    );
    final suggestedBowler = RuleEngine.suggestBowler(availableBowlers, null);

    final selectedBowler = await showModalBottomSheet<Player>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.55,
        maxChildSize: 0.85,
        minChildSize: 0.3,
        builder: (ctx, controller) => BowlerSelectionDialog(
          bowlingTeam: bowlingXI,
          suggestedBowler: suggestedBowler,
          bowlerLimitEnabled: match.config.bowlerLimitEnabled,
          maxOversPerBowler: match.config.maxOversPerBowler,
        ),
      ),
    );

    if (selectedBowler != null && mounted) {
      provider.selectBowler(selectedBowler);
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Consumer<MatchProvider>(
      builder: (context, provider, _) {
        final match = provider.currentMatch;
        if (match == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Live Scoring')),
            body: const Center(child: Text('No match loaded.')),
          );
        }

        // Detect score changes for animation
        final currentRuns = provider.currentRuns;
        final currentWickets = provider.currentWickets;
        final scoreChanged = currentRuns != _previousRuns || currentWickets != _previousWickets;
        if (scoreChanged) {
          _previousRuns = currentRuns;
          _previousWickets = currentWickets;
        }

        return Scaffold(
          backgroundColor:
              isDark ? AppColors.backgroundDark : AppColors.backgroundLight,
          appBar: AppBar(
            title: Text(
              '${match.team1.name} vs ${match.team2.name}',
              style: const TextStyle(fontSize: 16),
            ),
            centerTitle: true,
            actions: [
              // Internet live sharing: shows the match key and viewer count.
              Consumer<LiveProvider>(
                builder: (context, live, _) {
                  if (!live.isAvailable) return const SizedBox.shrink();
                  return IconButton(
                    icon: Icon(
                      live.isBroadcasting
                          ? Icons.podcasts_rounded
                          : Icons.podcasts_outlined,
                      color: live.isBroadcasting
                          ? (live.connection == LiveConnection.live
                              ? Colors.greenAccent
                              : Colors.amberAccent)
                          : null,
                      size: 20,
                    ),
                    tooltip: live.isBroadcasting
                        ? 'Live online (${live.viewerCount} watching)'
                        : 'Share online',
                    onPressed: () => _showLiveShareSheet(match),
                  );
                },
              ),
              // LAN Share Live button
              Consumer<LanProvider>(
                builder: (context, lan, _) {
                  return IconButton(
                    icon: Icon(
                      lan.isHosting ? Icons.wifi : Icons.wifi_off,
                      color: lan.isHosting ? Colors.greenAccent : null,
                      size: 20,
                    ),
                    tooltip: lan.isHosting
                        ? 'Live (${lan.viewerCount} viewers)'
                        : 'Share Live',
                    onPressed: () async {
                      if (lan.isHosting) {
                        await lan.stopSharing();
                      } else {
                        await lan.startSharing();
                        lan.broadcastUpdate(match);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Live sharing started! IP: ${lan.serverIp}'),
                              backgroundColor: Colors.green,
                            ),
                          );
                        }
                      }
                    },
                  );
                },
              ),
              // Transfer Scoring button (admin only, when hosting and not
              // already transferred).
              Consumer<LanProvider>(
                builder: (context, lan, _) {
                  if (!(lan.isAdmin && lan.isHosting)) {
                    return const SizedBox.shrink();
                  }
                  if (lan.hasTransferredControl) {
                    return const SizedBox.shrink();
                  }
                  return IconButton(
                    icon: const Icon(
                      Icons.swap_horizontal_circle,
                      color: Colors.amberAccent,
                      size: 22,
                    ),
                    tooltip: 'Transfer scoring',
                    onPressed: () => _showTransferSheet(lan),
                  );
                },
              ),
              if (match.isSuperOver)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'SUPER OVER',
                    style: TextStyle(
                      color: AppColors.warning,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ),
            ],
            bottom: TabBar(
              controller: _tabController,
              indicatorColor: AppColors.accent,
              labelColor: AppColors.accent,
              unselectedLabelColor: isDark ? Colors.white54 : Colors.black54,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: const [
                Tab(text: 'Scoring'),
                Tab(text: 'Live'),
                Tab(text: 'Scorecard'),
                Tab(text: 'Commentary'),
                Tab(text: 'Stats'),
                Tab(text: 'Overs'),
              ],
            ),
          ),
          body: Stack(
            children: [
              TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Scoring Controls
                  Column(
                    children: [
                      // TOP -- Live Scorecard
                      _buildScorecardSection(provider, theme, isDark),

                      // MIDDLE -- Ball Timeline
                      _buildBallTimeline(provider, theme, isDark),

                      // BOTTOM -- Scoring Controls (or take-back placeholder
                      // when scoring has been transferred away)
                      Expanded(
                        child: Consumer<LanProvider>(
                          builder: (context, lan, _) {
                            if (lan.isAdmin && lan.hasTransferredControl) {
                              return _buildTransferredPlaceholder(
                                  lan, theme, isDark);
                            }
                            return _buildScoringControls(
                                provider, theme, isDark);
                          },
                        ),
                      ),
                    ],
                  ),

                  // Tab 2: Live dashboard widget (in-play overview)
                  LiveDashboardWidget(
                    match: match,
                    isCompletedMatch: false,
                    onGraphsTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content:
                              Text('Graphs available after the match.'),
                        ),
                      );
                    },
                    onStatsTap: () => _tabController.animateTo(4),
                    onSquadsTap: () => _showSquadsBottomSheet(match),
                    onHighlightsTap: () => _tabController.animateTo(3),
                  ),

                  // Tab 3: Live Full Scorecard
                  _buildLiveScorecard(provider, theme, isDark),

                  // Tab 4: Commentary
                  _buildCommentaryTab(provider, theme, isDark),

                  // Tab 5: Stats
                  _buildStatsTab(provider, theme, isDark),

                  // Tab 6: Overs
                  _buildOversTab(provider, theme, isDark),
                ],
              ),
              if (_activeCelebration != null)
                CelebrationOverlay(
                  type: _activeCelebration!,
                  onComplete: () {
                    setState(() => _activeCelebration = null);
                  },
                ),

              // Take-back banner -- shown to the admin while another device
              // currently has scoring control.
              Consumer<LanProvider>(
                builder: (context, lan, _) {
                  // Surface ephemeral notices via SnackBar (one-shot).
                  final notice = lan.ephemeralNotice;
                  if (notice != null && notice != _lastNoticeShown) {
                    _lastNoticeShown = notice;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(notice)),
                      );
                      lan.clearEphemeralNotice();
                    });
                  }
                  if (!(lan.isAdmin && lan.hasTransferredControl)) {
                    return const SizedBox.shrink();
                  }
                  return Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Material(
                      color: Colors.amber.shade700,
                      child: SafeArea(
                        bottom: false,
                        child: InkWell(
                          onTap: () => lan.takeBackControl(),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            child: Row(
                              children: [
                                const Icon(Icons.shield_moon,
                                    color: Colors.white, size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Scoring with ${lan.activeScorerLabel ?? "viewer"}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton.icon(
                                  onPressed: () => lan.takeBackControl(),
                                  icon: const Icon(Icons.flash_on, size: 16),
                                  label: const Text('TAKE BACK'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: Colors.amber.shade800,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 6),
                                    textStyle: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Transfer scoring sheet (admin only)
  // ---------------------------------------------------------------------------

  void _showTransferSheet(LanProvider lan) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.55,
          maxChildSize: 0.85,
          minChildSize: 0.3,
          builder: (ctx, controller) {
            final theme = Theme.of(ctx);
            final isDark = theme.brightness == Brightness.dark;
            return Container(
              decoration: BoxDecoration(
                color: isDark ? AppColors.cardDark : Colors.white,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Consumer<LanProvider>(
                builder: (ctx, lan, _) {
                  final clients = lan.connectedClients;
                  return Column(
                    children: [
                      const SizedBox(height: 8),
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade400,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        child: Row(
                          children: [
                            const Icon(Icons.swap_horizontal_circle,
                                color: Colors.amber),
                            const SizedBox(width: 8),
                            Text(
                              'Transfer Scoring',
                              style:
                                  theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      if (lan.pendingTransferClientId != null) ...[
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Text(
                                  'Waiting for acceptance...',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                              TextButton(
                                onPressed: () =>
                                    lan.cancelPendingTransfer(),
                                child: const Text('Cancel'),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                      ],
                      Expanded(
                        child: clients.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.devices_other,
                                          size: 48,
                                          color: Colors.grey),
                                      const SizedBox(height: 8),
                                      Text(
                                        'No connected viewers yet.\nWait for someone to join the live match.',
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : ListView.separated(
                                controller: controller,
                                itemCount: clients.length,
                                separatorBuilder: (_, __) =>
                                    const Divider(height: 1),
                                itemBuilder: (ctx, index) {
                                  final c = clients[index];
                                  final isPending =
                                      lan.pendingTransferClientId == c.id;
                                  final label = c.name?.isNotEmpty == true
                                      ? c.name!
                                      : (c.deviceId?.isNotEmpty == true
                                          ? c.deviceId!
                                          : c.id);
                                  return ListTile(
                                    leading: const CircleAvatar(
                                      backgroundColor: AppColors.primary,
                                      child: Icon(Icons.phone_android,
                                          color: Colors.white, size: 18),
                                    ),
                                    title: Text(label,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600)),
                                    subtitle: Text(c.ip),
                                    trailing: ElevatedButton(
                                      onPressed: isPending ||
                                              lan.pendingTransferClientId !=
                                                  null
                                          ? null
                                          : () {
                                              lan.requestTransfer(c.id,
                                                  label: label);
                                            },
                                      child: Text(isPending
                                          ? 'Requested'
                                          : 'Transfer'),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  /// Placeholder shown in place of the scoring controls when the admin has
  /// transferred scoring control to a remote device.
  Widget _buildTransferredPlaceholder(
      LanProvider lan, ThemeData theme, bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.shield_moon,
              size: 56,
              color: Colors.amber.shade700,
            ),
            const SizedBox(height: 12),
            Text(
              'Scoring is being controlled by\n${lan.activeScorerLabel ?? "another device"}',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Match state will continue to update on this screen as the scorer records balls.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => lan.takeBackControl(),
              icon: const Icon(Icons.flash_on),
              label: const Text('TAKE BACK SCORING CONTROL'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.amber.shade700,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                    horizontal: 18, vertical: 12),
                textStyle: const TextStyle(
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  //  TOP SECTION -- Live Scorecard
  // ===========================================================================

  Widget _buildScorecardSection(
      MatchProvider provider, ThemeData theme, bool isDark) {
    final match = provider.currentMatch!;
    final battingTeamName = match.battingTeam?.name ?? 'Batting';
    final runs = provider.currentRuns;
    final wickets = provider.currentWickets;
    final oversStr = provider.currentOversFormatted;
    final crr = provider.currentRunRate;
    final isSecondInnings = match.currentInnings == 2;
    final rrr = provider.requiredRunRate;
    final runsNeeded = provider.runsNeeded;
    final ballsRem = provider.ballsRemaining;

    final strikerPlayer = provider.striker;
    final nonStrikerPlayer = provider.nonStriker;
    final bowlerPlayer = provider.currentBowler;

    // Build toss summary line
    String tossLine = '';
    if (match.tossWonByTeamId != null && match.tossDecision != null) {
      final tossTeam = match.team1.id == match.tossWonByTeamId
          ? match.team1.name
          : match.team2.name;
      final decision =
          match.tossDecision == 'bat' ? 'elected to bat' : 'elected to bowl';
      tossLine = '$tossTeam won toss and $decision';
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(0, 0, 0, 0),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? [const Color(0xFF0D1B2A), const Color(0xFF1A2940)]
              : [const Color(0xFF1B3A5C), const Color(0xFF2E5F8A)],
        ),
      ),
      child: Column(
        children: [
          // ── Score block ──────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Column(
              children: [
                // Team name
                Text(
                  battingTeamName,
                  style: const TextStyle(
                    color: Color(0xFFB0C4D8),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 4),
                // Large score
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '$runs/$wickets',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 42,
                        fontWeight: FontWeight.bold,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '($oversStr)',
                      style: const TextStyle(
                        color: Color(0xFFB0C4D8),
                        fontSize: 18,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                // Toss line
                if (tossLine.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    tossLine,
                    style: const TextStyle(
                      color: Color(0xFF8AA4BE),
                      fontSize: 11,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),

          // ── Badges row ────────────────────────────────────────────────────
          if (provider.isPowerOverActive || provider.isFreeHit) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (provider.isPowerOverActive)
                  AnimatedBuilder(
                    animation: _pulseAnimation,
                    builder: (context, child) => Transform.scale(
                      scale: _pulseAnimation.value,
                      child: child,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.powerOver,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'POWER OVER',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 10,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ),
                if (provider.isPowerOverActive && provider.isFreeHit)
                  const SizedBox(width: 6),
                if (provider.isFreeHit)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.wicket,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'FREE HIT',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 10,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
              ],
            ),
          ],

          // ── 2nd-innings chase bar ─────────────────────────────────────────
          if (isSecondInnings) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Need $runsNeeded from $ballsRem ball${ballsRem == 1 ? '' : 's'}',
                    style: const TextStyle(
                      color: Color(0xFFFFD600),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'RRR: ${rrr.isFinite ? rrr.toStringAsFixed(2) : '--'}',
                    style: TextStyle(
                      color: rrr > crr
                          ? const Color(0xFFFF6B6B)
                          : const Color(0xFF6BFF9E),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 10),

          // ── Batsmen row ────────────────────────────────────────────────────
          if (strikerPlayer != null || nonStrikerPlayer != null)
            Container(
              color: Colors.white.withValues(alpha: 0.05),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Column(
                children: [
                  if (strikerPlayer != null)
                    _buildBatsmanRow(theme, isDark,
                        player: strikerPlayer, isStriker: true),
                  if (strikerPlayer != null && nonStrikerPlayer != null)
                    const SizedBox(height: 5),
                  if (nonStrikerPlayer != null)
                    _buildBatsmanRow(theme, isDark,
                        player: nonStrikerPlayer, isStriker: false),
                ],
              ),
            ),

          // ── Bowler row ────────────────────────────────────────────────────
          if (bowlerPlayer != null)
            Container(
              color: Colors.white.withValues(alpha: 0.03),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              child: _buildBowlerRow(theme, isDark, bowlerPlayer),
            ),

          // ── CRR strip ─────────────────────────────────────────────────────
          Container(
            width: double.infinity,
            color: Colors.black.withValues(alpha: 0.25),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            child: Text(
              'CRR: ${crr.toStringAsFixed(2)}',
              style: const TextStyle(
                color: Color(0xFF8AA4BE),
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBatsmanRow(
    ThemeData theme,
    bool isDark, {
    required Player player,
    required bool isStriker,
  }) {
    final sr = _strikeRate(player.runsScored, player.ballsFaced);
    return Row(
      children: [
        SizedBox(
          width: 16,
          child: isStriker
              ? const Icon(Icons.sports_cricket,
                  size: 12, color: Color(0xFFFFD600))
              : null,
        ),
        const SizedBox(width: 2),
        Expanded(
          child: Text(
            '${player.name}${isStriker ? '*' : ''}',
            style: TextStyle(
              color: isStriker ? Colors.white : const Color(0xFFB0C4D8),
              fontWeight: isStriker ? FontWeight.bold : FontWeight.w500,
              fontSize: 13,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(
          '${player.runsScored}(${player.ballsFaced})',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
        const SizedBox(width: 10),
        Text(
          '4s:${player.fours}  6s:${player.sixes}  SR:$sr',
          style: const TextStyle(
            color: Color(0xFF7A99B5),
            fontSize: 10,
          ),
        ),
      ],
    );
  }

  Widget _buildBowlerRow(ThemeData theme, bool isDark, Player bowler) {
    final oversStr = _bowlerOversFormatted(bowler.oversBowled);
    final economy = _bowlerEconomy(bowler);
    return Row(
      children: [
        const Icon(Icons.sports, size: 13, color: Color(0xFF8AA4BE)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            bowler.name,
            style: const TextStyle(
              color: Color(0xFFB0C4D8),
              fontWeight: FontWeight.w500,
              fontSize: 13,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(
          '$oversStr-${bowler.maidens}-${bowler.runsConceded}-${bowler.wicketsTaken}',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
        const SizedBox(width: 10),
        Text(
          'Eco: $economy',
          style: const TextStyle(
            color: Color(0xFF7A99B5),
            fontSize: 10,
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  //  MIDDLE SECTION -- Ball Timeline
  // ===========================================================================

  Widget _buildBallTimeline(
      MatchProvider provider, ThemeData theme, bool isDark) {
    final currentOver = _currentOverBalls;
    final previousOver = _previousOverBalls;
    final totalLegalBalls = provider.currentOvers;
    final currentOverNumber = totalLegalBalls ~/ 6;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Current over label
          Row(
            children: [
              Text(
                'Over ${currentOverNumber + 1}',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                  color: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                ),
              ),
              const Spacer(),
              if (currentOver.isNotEmpty)
                Text(
                  '${currentOver.where((b) => RuleEngine.isLegalBall(b)).length}/6',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark
                        ? AppColors.textTertiaryDark
                        : AppColors.textTertiaryLight,
                    fontSize: 10,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),

          // Ball circles -- scrollable row (compact)
          SizedBox(
            height: 32,
            child: currentOver.isEmpty
                ? Center(
                    child: Text(
                      _currentBalls.isNotEmpty ? 'New Over' : 'No balls bowled yet',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: _currentBalls.isNotEmpty ? FontWeight.w600 : null,
                        fontSize: 11,
                        color: _currentBalls.isNotEmpty
                            ? AppColors.primary
                            : (isDark
                                ? AppColors.textTertiaryDark
                                : AppColors.textTertiaryLight),
                      ),
                    ),
                  )
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: currentOver.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 5),
                    itemBuilder: (context, index) {
                      final ball = currentOver[index];
                      // Long-press to correct a delivery already recorded.
                      // Undo only reaches the last ball, but mistakes are
                      // usually noticed a few deliveries later.
                      return GestureDetector(
                        onLongPress: () => _editBall(ball),
                        child: _buildBallCircle(ball, theme, isDark),
                      );
                    },
                  ),
          ),

          // Previous over summary
          if (previousOver.isNotEmpty) ...[
            const SizedBox(height: 6),
            Divider(
              height: 1,
              color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
            ),
            const SizedBox(height: 4),
            _buildPreviousOverSummary(
                previousOver, currentOverNumber, theme, isDark),
          ],
        ],
      ),
    );
  }

  Widget _buildBallCircle(Ball ball, ThemeData theme, bool isDark) {
    String label;
    Color bgColor;
    Color textColor = Colors.white;

    if (ball.isWicket) {
      label = 'W';
      bgColor = AppColors.wicket;
    } else if (ball.isWide) {
      label = 'Wd';
      bgColor = AppColors.extra;
      textColor = Colors.black87;
    } else if (ball.isNoBall) {
      label = 'NB';
      bgColor = AppColors.extra;
      textColor = Colors.black87;
    } else if (ball.isLegBye || ball.isBye) {
      label = '${ball.runsScored}${ball.isLegBye ? 'lb' : 'b'}';
      bgColor = AppColors.extra;
      textColor = Colors.black87;
    } else {
      label = '${ball.runsScored}';
      bgColor = AppColors.ballColor(
        ball.runsScored,
        isWicket: ball.isWicket,
        isExtra: false,
      );
      if (ball.runsScored == 0) {
        textColor = Colors.white;
      } else if (ball.runsScored == 1 || ball.runsScored == 2 ||
          ball.runsScored == 3) {
        textColor = isDark ? Colors.black87 : Colors.white;
      }
    }

    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: bgColor,
        shape: BoxShape.circle,
        border: ball.isFreeHit
            ? Border.all(color: AppColors.wicket, width: 2)
            : null,
        boxShadow: [
          if (ball.isPowerOver)
            BoxShadow(
              color: AppColors.powerOver.withOpacity(0.5),
              blurRadius: 4,
              spreadRadius: 0,
            ),
        ],
      ),
      child: Center(
        child: Text(
          label,
          style: TextStyle(
            color: textColor,
            fontWeight: FontWeight.bold,
            fontSize: label.length > 2 ? 9 : 11,
          ),
        ),
      ),
    );
  }

  Widget _buildPreviousOverSummary(
    List<Ball> balls,
    int currentOverNumber,
    ThemeData theme,
    bool isDark,
  ) {
    final ballLabels = balls.map((b) {
      if (b.isWicket) return 'W';
      if (b.isWide) return 'Wd';
      if (b.isNoBall) return 'NB';
      return '${b.runsScored}';
    }).join('  ');

    final totalRuns = balls.fold<int>(0, (sum, b) => sum + b.runsScored);

    return Text(
      'Over $currentOverNumber:  $ballLabels  =  $totalRuns runs',
      style: theme.textTheme.bodySmall?.copyWith(
        color: isDark
            ? AppColors.textTertiaryDark
            : AppColors.textTertiaryLight,
        fontSize: 11,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  // ===========================================================================
  //  BOTTOM SECTION -- Scoring Controls
  // ===========================================================================

  Widget _buildScoringControls(
      MatchProvider provider, ThemeData theme, bool isDark) {
    final match = provider.currentMatch!;
    final config = match.config;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
      child: Column(
        children: [
          // ── Pending extra indicator (subtle top strip) ──────────────────
          if (_pendingExtra != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.extra.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                    color: AppColors.extra.withValues(alpha: 0.3), width: 1),
              ),
              child: Row(
                children: [
                  Text(
                    _pendingExtra!.toUpperCase(),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.accentDark,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    '+ tap runs',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => setState(() => _pendingExtra = null),
                    child: const Icon(Icons.close, size: 14, color: Colors.grey),
                  ),
                ],
              ),
            ),

          // ── Row 1: 0, 1, 2  +  UNDO ──────────────────────────────────────
          SizedBox(
            height: 54,
            child: Row(
              children: [
                _runButton(0, '0', AppColors.dotBall, Colors.white, theme),
                const SizedBox(width: 5),
                _runButton(
                    1,
                    '1',
                    isDark ? AppColors.cardDarkElevated : Colors.white,
                    isDark ? Colors.white : Colors.black87,
                    theme),
                const SizedBox(width: 5),
                _runButton(
                    2,
                    '2',
                    isDark ? AppColors.cardDarkElevated : Colors.white,
                    isDark ? Colors.white : Colors.black87,
                    theme),
                const SizedBox(width: 5),
                // UNDO button — wider, teal outlined
                Expanded(
                  flex: 2,
                  child: _outlinedActionButton(
                    label: 'UNDO',
                    icon: Icons.undo_rounded,
                    borderColor: Colors.teal,
                    textColor: Colors.teal,
                    onTap: () async {
                      // Capture the ball being removed before the undo, so it
                      // can also be withdrawn from the live feed — otherwise a
                      // viewer joining later would replay a delivery that no
                      // longer happened.
                      final removed = provider.currentBalls.isNotEmpty
                          ? provider.currentBalls.last.id
                          : null;
                      await provider.undoLastBall();
                      HapticFeedback.mediumImpact();
                      if (!context.mounted) return;
                      final live = context.read<LiveProvider>();
                      if (live.isBroadcasting &&
                          provider.currentMatch != null) {
                        if (removed != null) {
                          live.broadcastBallRemoved(removed);
                        }
                        live.broadcastState(provider.currentMatch!);
                      }
                      final lanUndo = context.read<LanProvider>();
                      if (lanUndo.isHosting && provider.currentMatch != null) {
                        lanUndo.broadcastUpdate(provider.currentMatch!);
                      }
                    },
                    isDark: isDark,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 5),

          // ── Row 2: 3, 4 FOUR, 6 SIX, 5/7 ────────────────────────────────
          SizedBox(
            height: 54,
            child: Row(
              children: [
                _runButton(
                    3,
                    '3',
                    isDark ? AppColors.cardDarkElevated : Colors.white,
                    isDark ? Colors.white : Colors.black87,
                    theme),
                const SizedBox(width: 5),
                _runButton(4, '4', AppColors.four, Colors.white, theme,
                    sublabel: 'FOUR'),
                const SizedBox(width: 5),
                _runButton(6, '6', AppColors.six, Colors.white, theme,
                    sublabel: 'SIX'),
                const SizedBox(width: 5),
                _fiveSevenButton(theme),
              ],
            ),
          ),

          const SizedBox(height: 5),

          // ── Row 3: OUT (outlined red, medium height) ─────────────────────
          SizedBox(
            height: 46,
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _handleWicket,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.wicket, width: 1.8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                backgroundColor: AppColors.wicket.withValues(alpha: 0.07),
                padding: EdgeInsets.zero,
              ),
              child: const Text(
                'OUT',
                style: TextStyle(
                  color: AppColors.wicket,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  letterSpacing: 2,
                ),
              ),
            ),
          ),

          const SizedBox(height: 5),

          // ── Row 4: Extras ─────────────────────────────────────────────────
          SizedBox(
            height: 38,
            child: Row(
              children: [
                _extraButton('wide', 'WD', theme, isDark, config.extrasEnabled),
                const SizedBox(width: 5),
                _extraButton('noBall', 'NB', theme, isDark, config.extrasEnabled),
                const SizedBox(width: 5),
                _extraButton('bye', 'BYE', theme, isDark, config.extrasEnabled),
                const SizedBox(width: 5),
                _extraButton('legBye', 'LB', theme, isDark, config.extrasEnabled),
              ],
            ),
          ),

          const SizedBox(height: 5),

          // ── Row 5: Special controls ─────────────────────────────────────
          SizedBox(
            height: 44,
            child: Row(
              children: [
                // Power Over toggle
                if (config.powerOverEnabled) ...[
                  _specialButton(
                    icon: Icons.bolt,
                    label: 'Power',
                    color: provider.isPowerOverActive
                        ? AppColors.powerOver
                        : AppColors.powerOver.withValues(alpha: 0.15),
                    textColor: provider.isPowerOverActive
                        ? Colors.white
                        : AppColors.powerOver,
                    onTap: () {
                      if (provider.isPowerOverActive) {
                        provider.deactivatePowerOver();
                      } else {
                        provider.activatePowerOver();
                      }
                      HapticFeedback.selectionClick();
                    },
                    theme: theme,
                  ),
                  const SizedBox(width: 5),
                ],

                // Hit Box toggle
                if (config.hitBoxEnabled) ...[
                  _specialButton(
                    icon: Icons.crop_square,
                    label: _hitBoxActive ? 'HitBox ON' : 'HitBox',
                    color: _hitBoxActive
                        ? AppColors.hitBox
                        : AppColors.hitBox.withValues(alpha: 0.15),
                    textColor: _hitBoxActive ? Colors.white : AppColors.hitBox,
                    onTap: () {
                      setState(() => _hitBoxActive = !_hitBoxActive);
                      HapticFeedback.selectionClick();
                    },
                    theme: theme,
                  ),
                  const SizedBox(width: 5),
                ],

                // Retired Hurt
                _specialButton(
                  icon: Icons.personal_injury,
                  label: 'Retire',
                  color: isDark
                      ? AppColors.cardDarkElevated
                      : AppColors.cardLightElevated,
                  textColor: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                  onTap: () async {
                    final striker = provider.striker;
                    if (striker == null) return;
                    final battingXI = match.battingTeam?.playingXI ?? [];
                    final available = RuleEngine.getAvailableBatsmen(battingXI);
                    if (available.isEmpty) return;
                    if (!context.mounted) return;
                    // Ask for replacement FIRST, then retire
                    final newBatsman = await showModalBottomSheet<Player>(
                      context: context,
                      isScrollControlled: true,
                      isDismissible: true,
                      enableDrag: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => DraggableScrollableSheet(
                        initialChildSize: 0.55,
                        maxChildSize: 0.85,
                        minChildSize: 0.3,
                        builder: (ctx, controller) => BatsmanSelectionDialog(
                          availableBatsmen: available,
                          suggestedBatsman: RuleEngine.suggestBatsman(available),
                          title: 'Select Replacement for ${striker.name}',
                        ),
                      ),
                    );
                    if (newBatsman != null && context.mounted) {
                      provider.retireHurt(striker);
                      provider.selectBatsman(newBatsman);
                      HapticFeedback.mediumImpact();
                    }
                    // If cancelled (null), nothing happens — striker stays
                  },
                  theme: theme,
                ),
                const SizedBox(width: 5),

                // Penalty
                _specialButton(
                  icon: Icons.gavel,
                  label: 'Penalty',
                  color: Colors.deepOrange.withValues(alpha: 0.85),
                  textColor: Colors.white,
                  onTap: () => _showPenaltyDialog(provider),
                  theme: theme,
                ),
                const SizedBox(width: 5),

                // Abandon the match with no result.
                _specialButton(
                  icon: Icons.umbrella,
                  label: 'Abandon',
                  color: Colors.blueGrey.withValues(alpha: 0.85),
                  textColor: Colors.white,
                  onTap: () => _showNoResultDialog(provider),
                  theme: theme,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Teal outlined button used for UNDO (not a scoring button).
  Widget _outlinedActionButton({
    required String label,
    required IconData icon,
    required Color borderColor,
    required Color textColor,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor, width: 1.5),
          ),
          child: Center(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 14, color: textColor),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _runButton(
    int runs,
    String label,
    Color bgColor,
    Color textColor,
    ThemeData theme, {
    String? sublabel,
  }) {
    final isDarkBg = bgColor.computeLuminance() < 0.4;
    final effectiveBorder = (!isDarkBg && bgColor != AppColors.dotBall)
        ? Border.all(
            color: Colors.grey.withValues(alpha: 0.25),
            width: 1,
          )
        : null;

    return Expanded(
      child: Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        elevation: 0,
        child: InkWell(
          onTap: () => _recordRuns(runs),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: effectiveBorder,
            ),
            child: Center(
              child: sublabel != null
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            color: textColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 22,
                            height: 1.0,
                          ),
                        ),
                        Text(
                          sublabel,
                          style: TextStyle(
                            color: textColor.withValues(alpha: 0.8),
                            fontWeight: FontWeight.w600,
                            fontSize: 9,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    )
                  : Text(
                      label,
                      style: TextStyle(
                        color: textColor,
                        fontWeight: FontWeight.bold,
                        fontSize: runs == 0 ? 14 : 20,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  /// Button that shows a dialog to pick 5 or 7 runs.
  Widget _fiveSevenButton(ThemeData theme) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () => _showFiveSevenDialog(),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.teal, width: 1.5),
            ),
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Text(
                    '5,7',
                    style: TextStyle(
                      color: Colors.teal,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  Text(
                    'runs',
                    style: TextStyle(
                      color: Colors.teal,
                      fontSize: 9,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showFiveSevenDialog() {
    showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Select Runs'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Colors.teal,
                child: Text('5', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
              title: const Text('5 Runs'),
              onTap: () {
                Navigator.pop(ctx);
                _recordRuns(5);
              },
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Colors.cyan,
                child: Text('7', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
              title: const Text('7 Runs'),
              onTap: () {
                Navigator.pop(ctx);
                _recordRuns(7);
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  /// Corrects or removes a delivery already recorded in this innings.
  Future<void> _editBall(Ball ball) async {
    final provider = _provider();
    final batsman = provider.currentMatch == null
        ? null
        : _nameOf(ball.batsmanId);
    final bowler = _nameOf(ball.bowlerId);

    final result = await showDialog<EditBallResult>(
      context: context,
      builder: (_) => EditBallDialog(
        ball: ball,
        batsmanName: batsman ?? 'Batter',
        bowlerName: bowler ?? 'Bowler',
      ),
    );
    if (result == null || !mounted) return;

    if (result.deleted) {
      await provider.deleteBall(ball.id);
    } else if (result.ball != null) {
      await provider.editBall(ball.id, result.ball!);
    }
    if (!mounted) return;

    HapticFeedback.mediumImpact();
    final live = context.read<LiveProvider>();
    if (live.isBroadcasting && provider.currentMatch != null) {
      if (result.deleted) live.broadcastBallRemoved(ball.id);
      live.broadcastState(provider.currentMatch!);
    }
    final lan = context.read<LanProvider>();
    if (lan.isHosting && provider.currentMatch != null) {
      lan.broadcastUpdate(provider.currentMatch!);
    }
  }

  String? _nameOf(String playerId) {
    final match = _provider().currentMatch;
    if (match == null) return null;
    for (final team in [match.team1, match.team2]) {
      for (final p in [...team.playingXI, ...team.squad]) {
        if (p.id == playerId) return p.name;
      }
    }
    return null;
  }

  /// Abandons the match — rain, bad light, an unplayable ground.
  Future<void> _showNoResultDialog(MatchProvider provider) async {
    final controller = TextEditingController(text: 'Rain');
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Abandon match?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'The match ends with no result. In a tournament each side gets '
              'one point and the match is left out of net run rate.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Reason',
                hintText: 'Rain, bad light, unfit ground',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.warning),
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Abandon'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reason == null || !mounted) return;

    await provider.declareNoResult(reason: reason);
    if (!mounted) return;

    final live = context.read<LiveProvider>();
    if (live.isBroadcasting && provider.currentMatch != null) {
      live.broadcastState(provider.currentMatch!);
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _showPenaltyDialog(MatchProvider provider) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Penalty Runs'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Colors.green,
                child: Icon(Icons.add, color: Colors.white),
              ),
              title: const Text('+5 Runs'),
              subtitle: const Text('Add 5 penalty runs to batting team'),
              onTap: () {
                Navigator.pop(ctx);
                provider.addPenalty(5);
                HapticFeedback.mediumImpact();
              },
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Colors.red,
                child: Icon(Icons.remove, color: Colors.white),
              ),
              title: const Text('-5 Runs'),
              subtitle: const Text('Deduct 5 penalty runs from batting team'),
              onTap: () {
                Navigator.pop(ctx);
                provider.addPenalty(-5);
                HapticFeedback.mediumImpact();
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  Widget _extraButton(
    String extraType,
    String label,
    ThemeData theme,
    bool isDark,
    bool enabled,
  ) {
    final isSelected = _pendingExtra == extraType;
    final Color activeBg = AppColors.extra;
    final Color inactiveBg = isDark
        ? AppColors.cardDark
        : AppColors.cardLightElevated;

    return Expanded(
      child: Material(
        color: isSelected ? activeBg : inactiveBg,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () {
            setState(() {
              _pendingExtra = isSelected ? null : extraType;
            });
            HapticFeedback.selectionClick();
          },
          borderRadius: BorderRadius.circular(10),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isSelected
                    ? activeBg
                    : AppColors.extra.withValues(alpha: 0.5),
                width: 1,
              ),
            ),
            child: Center(
              child: Text(
                enabled ? label : '$label¹',
                style: TextStyle(
                  color: isSelected ? Colors.black87 : AppColors.extra,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                  letterSpacing: 0.4,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _specialButton({
    required IconData icon,
    required String label,
    required Color color,
    required Color textColor,
    required VoidCallback onTap,
    required ThemeData theme,
  }) {
    return Expanded(
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              // Six action buttons now share this row; min stops the column
              // overflowing vertically if the row is ever made shorter.
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: textColor, size: 16),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w600,
                    fontSize: 10,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  //  TAB 2 -- Live Full Scorecard (updated in real-time)
  // ===========================================================================

  Player? _findPlayerById(String id) {
    final match = _provider().currentMatch!;
    for (final p in match.team1.playingXI) {
      if (p.id == id) return p;
    }
    for (final p in match.team2.playingXI) {
      if (p.id == id) return p;
    }
    for (final p in match.team1.squad) {
      if (p.id == id) return p;
    }
    for (final p in match.team2.squad) {
      if (p.id == id) return p;
    }
    return null;
  }

  Widget _buildLiveScorecard(
      MatchProvider provider, ThemeData theme, bool isDark) {
    final match = provider.currentMatch!;
    final battingTeam = match.battingTeam;
    final bowlingTeam = match.bowlingTeam;
    if (battingTeam == null || bowlingTeam == null) {
      return const Center(child: Text('Match not started'));
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Green Score Header — ALWAYS ON TOP
          _buildAnimatedScoreHeader(provider, theme, isDark),
          const SizedBox(height: 12),

          // 2. Current batting (live batsmen on crease)
          _buildLiveBattingTable(match, battingTeam, theme, isDark),
          const SizedBox(height: 8),

          // 3. Extras & Total
          _buildExtrasAndTotal(provider, theme, isDark),
          const SizedBox(height: 12),

          // 4. Current Bowling
          _buildLiveBowlingTable(match, bowlingTeam, theme, isDark),
          const SizedBox(height: 12),

          // 5. Partnership
          _buildPartnershipCard(provider, theme, isDark),
          const SizedBox(height: 12),

          // 6. Over-by-over summary
          _buildOverSummary(provider, theme, isDark),

          // 7. 1st Innings scorecard at BOTTOM (only when in 2nd innings)
          if (match.currentInnings == 2) ...[
            const SizedBox(height: 16),
            _buildInningsScorecardFromBalls(
              match,
              match.innings1Balls,
              '1st Innings',
              false,
              theme,
              isDark,
            ),
          ],
        ],
      ),
    );
  }

  /// Build a full innings scorecard (batting + extras + bowling) from ball data.
  /// Used for 1st innings when viewing from 2nd innings (player objects may be reset).
  Widget _buildInningsScorecardFromBalls(
      CricketMatch match,
      List<Ball> inningsBalls,
      String label,
      bool isCurrent,
      ThemeData theme,
      bool isDark) {
    if (inningsBalls.isEmpty) return const SizedBox.shrink();

    // Determine batting & bowling teams from the innings number
    final inningsNum = inningsBalls.first.innings;
    Team battingTeam;
    Team bowlingTeam;
    if (inningsNum == 1) {
      // In 2nd innings, battingTeam has been swapped: current bowlingTeam batted 1st
      battingTeam = match.bowlingTeam ?? match.team1;
      bowlingTeam = match.battingTeam ?? match.team2;
    } else {
      battingTeam = match.battingTeam ?? match.team1;
      bowlingTeam = match.bowlingTeam ?? match.team2;
    }

    // -- Compute batting stats from balls --
    final batsmanIds = <String>[];
    for (final b in inningsBalls) {
      if (!batsmanIds.contains(b.batsmanId)) batsmanIds.add(b.batsmanId);
      // Include non-strikers from ball data
      if (b.nonStrikerId.isNotEmpty && !batsmanIds.contains(b.nonStrikerId)) {
        batsmanIds.add(b.nonStrikerId);
      }
      // Include run-out victims
      if (b.isWicket && b.outBatsmanId != null && !batsmanIds.contains(b.outBatsmanId!)) {
        batsmanIds.add(b.outBatsmanId!);
      }
    }

    final batStats = <String, Map<String, int>>{};
    for (final id in batsmanIds) {
      int runs = 0, balls = 0, fours = 0, sixes = 0;
      for (final b in inningsBalls) {
        if (b.batsmanId == id) {
          if (!b.isWide) balls++;
          if (!b.isWide && !b.isLegBye && !b.isBye) {
            runs += b.isNoBall ? b.baseRuns : b.runsScored;
            if (b.baseRuns == 4 && !b.isLegBye && !b.isBye) fours++;
            if (b.baseRuns == 6 && !b.isLegBye && !b.isBye) sixes++;
          }
        }
      }
      batStats[id] = {'runs': runs, 'balls': balls, 'fours': fours, 'sixes': sixes};
    }

    // -- Compute bowling stats from balls --
    final bowlerIds = <String>[];
    for (final b in inningsBalls) {
      if (!bowlerIds.contains(b.bowlerId)) bowlerIds.add(b.bowlerId);
    }

    final bowlStats = <String, Map<String, dynamic>>{};
    for (final id in bowlerIds) {
      int legalBalls = 0, runsConceded = 0, wickets = 0, maidens = 0;
      final overRuns = <int, int>{};
      final overLegalBalls = <int, int>{};
      for (final b in inningsBalls) {
        if (b.bowlerId == id) {
          runsConceded += b.runsScored;
          if (!b.isWide && !b.isNoBall) {
            legalBalls++;
          }
          if (b.isWicket && b.wicketType != WicketType.runOut) wickets++;
          overRuns.putIfAbsent(b.overNumber, () => 0);
          overRuns[b.overNumber] = overRuns[b.overNumber]! + b.runsScored;
          overLegalBalls.putIfAbsent(b.overNumber, () => 0);
          if (!b.isWide && !b.isNoBall) {
            overLegalBalls[b.overNumber] = overLegalBalls[b.overNumber]! + 1;
          }
        }
      }
      // Count maidens: overs with 6 legal balls and 0 runs
      for (final ov in overRuns.keys) {
        if (overRuns[ov] == 0 && (overLegalBalls[ov] ?? 0) >= 6) maidens++;
      }
      bowlStats[id] = {
        'legalBalls': legalBalls,
        'runs': runsConceded,
        'wickets': wickets,
        'maidens': maidens,
      };
    }

    // -- Compute extras --
    int wides = 0, noBalls = 0, legByes = 0, byes = 0;
    for (final b in inningsBalls) {
      if (b.isWide) wides += b.runsScored;
      if (b.isNoBall) noBalls += b.runsScored;
      if (b.isLegBye) legByes += b.runsScored;
      if (b.isBye) byes += b.runsScored;
    }
    final totalExtras = wides + noBalls + legByes + byes;

    // Total runs & wickets & overs
    final totalRuns = inningsBalls.fold<int>(0, (s, b) => s + b.runsScored);
    int totalWickets = 0;
    for (final b in inningsBalls) {
      if (b.isWicket) totalWickets++;
    }
    int totalLegalBalls = 0;
    for (final b in inningsBalls) {
      if (!b.isWide && !b.isNoBall) totalLegalBalls++;
    }
    final oversStr = '${totalLegalBalls ~/ 6}.${totalLegalBalls % 6}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: isDark ? AppColors.cardDark : AppColors.cardLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark ? AppColors.dividerDark : AppColors.dividerLight,
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.sports_cricket_rounded,
                  size: 16,
                  color: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight),
              const SizedBox(width: 8),
              Text(
                '$label: ',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                ),
              ),
              Text(
                '${battingTeam.name} - $totalRuns/$totalWickets ($oversStr ov)',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Batting table from ball data
        Card(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Batting', style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                )),
                const Divider(),
                Row(
                  children: [
                    const Expanded(flex: 3, child: Text('Batter', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                    ...[' R', ' B', '4s', '6s', ' SR'].map((h) => Expanded(
                      child: Text(h, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    )),
                  ],
                ),
                const Divider(height: 8),
                ...batsmanIds.map((id) {
                  final stats = batStats[id]!;
                  final player = _findPlayerById(id);
                  final name = player?.name ?? 'Unknown';
                  final r = stats['runs']!;
                  final b = stats['balls']!;
                  final f = stats['fours']!;
                  final s = stats['sixes']!;
                  final sr = b > 0 ? (r / b * 100).toStringAsFixed(1) : '0.0';
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Text(
                            name,
                            style: const TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Expanded(child: Text('$r', textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold,
                            color: r >= 50 ? Colors.amber : null,
                          ))),
                        Expanded(child: Text('$b', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                        Expanded(child: Text('$f', textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: f > 0 ? AppColors.four : null))),
                        Expanded(child: Text('$s', textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: s > 0 ? AppColors.six : null))),
                        Expanded(child: Text(sr, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                      ],
                    ),
                  );
                }),
                const Divider(height: 12),
                // Extras row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Extras: $totalExtras',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '(wd $wides, nb $noBalls, lb $legByes, b $byes)',
                      style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black45),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),

        // Bowling table from ball data
        Card(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Bowling', style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                )),
                const Divider(),
                Row(
                  children: [
                    const Expanded(flex: 3, child: Text('Bowler', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                    ...[' O', ' M', ' R', ' W', 'Eco'].map((h) => Expanded(
                      child: Text(h, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    )),
                  ],
                ),
                const Divider(height: 8),
                ...bowlerIds.map((id) {
                  final stats = bowlStats[id]!;
                  final player = _findPlayerById(id);
                  final name = player?.name ?? 'Unknown';
                  final legalB = stats['legalBalls'] as int;
                  final oversDisp = '${legalB ~/ 6}.${legalB % 6}';
                  final r = stats['runs'] as int;
                  final w = stats['wickets'] as int;
                  final m = stats['maidens'] as int;
                  final ecoVal = legalB > 0 ? (r * 6.0 / legalB) : 0.0;
                  final eco = ecoVal.toStringAsFixed(1);
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Text(
                            name,
                            style: const TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Expanded(child: Text(oversDisp, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                        Expanded(child: Text('$m', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                        Expanded(child: Text('$r', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                        Expanded(child: Text('$w', textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold,
                            color: w > 0 ? AppColors.wicket : null))),
                        Expanded(child: Text(eco, textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12,
                            color: ecoVal < 6 ? Colors.green : (ecoVal > 8 ? Colors.red : Colors.amber)))),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAnimatedScoreHeader(
      MatchProvider provider, ThemeData theme, bool isDark) {
    final match = provider.currentMatch!;
    final runs = provider.currentRuns;
    final wickets = provider.currentWickets;
    final overs = provider.currentOversFormatted;
    final crr = provider.currentRunRate;
    final isSecond = match.currentInnings == 2;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOut,
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF1B5E20), const Color(0xFF0D3B0F)]
              : [const Color(0xFF4CAF50), const Color(0xFF2E7D32)],
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            match.battingTeam?.name ?? '',
            style: theme.textTheme.titleMedium?.copyWith(
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 4),
          TweenAnimationBuilder<int>(
            tween: IntTween(begin: _previousRuns, end: runs),
            duration: const Duration(milliseconds: 600),
            builder: (context, value, child) {
              return Text(
                '$value/$wickets',
                style: const TextStyle(
                  fontSize: 48,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: 2,
                ),
              );
            },
          ),
          Text(
            '($overs ov)  CRR: ${crr.toStringAsFixed(2)}',
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
          if (isSecond) ...[
            const SizedBox(height: 4),
            Text(
              'Need ${provider.runsNeeded} from ${provider.ballsRemaining} balls  |  RRR: ${provider.requiredRunRate.toStringAsFixed(2)}',
              style: const TextStyle(
                color: Colors.yellowAccent,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // _buildFirstInningsSummary has been replaced by _buildInningsScorecardFromBalls

  Widget _buildLiveBattingTable(
      CricketMatch match, Team battingTeam, ThemeData theme, bool isDark) {
    final playingXI = battingTeam.playingXI;
    final batsmenWhoBatted = playingXI.where((p) =>
        p.status == PlayerStatus.batting ||
        p.status == PlayerStatus.out ||
        p.status == PlayerStatus.retiredHurt).toList();

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Batting', style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            )),
            const Divider(),
            // Header
            Row(
              children: [
                const Expanded(flex: 3, child: Text('Batter', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                ...[' R', ' B', '4s', '6s', ' SR'].map((h) => Expanded(
                  child: Text(h, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                )),
              ],
            ),
            const Divider(height: 8),
            // Batsman rows
            ...batsmenWhoBatted.map((p) {
              final isStriker = p.id == match.currentBatsmanStrikeId;
              final sr = p.ballsFaced > 0
                  ? (p.runsScored / p.ballsFaced * 100).toStringAsFixed(1)
                  : '0.0';
              return Container(
                padding: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  color: isStriker ? AppColors.primary.withValues(alpha: 0.1) : null,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              '${p.name}${isStriker ? ' *' : ''}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isStriker ? FontWeight.bold : FontWeight.normal,
                                color: p.status == PlayerStatus.out ? Colors.red.shade300 : null,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(child: Text('${p.runsScored}', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold,
                        color: p.runsScored >= 50 ? Colors.amber : null,
                      ))),
                    Expanded(child: Text('${p.ballsFaced}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                    Expanded(child: Text('${p.fours}', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: p.fours > 0 ? AppColors.four : null))),
                    Expanded(child: Text('${p.sixes}', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: p.sixes > 0 ? AppColors.six : null))),
                    Expanded(child: Text(sr, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                  ],
                ),
              );
            }),
            // Yet to bat
            const Divider(height: 12),
            Text(
              'Yet to bat: ${playingXI.where((p) => p.status == PlayerStatus.yetToBat).map((p) => p.name).join(', ')}',
              style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black45),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExtrasAndTotal(
      MatchProvider provider, ThemeData theme, bool isDark) {
    final balls = provider.currentBalls;
    int wides = 0, noBalls = 0, legByes = 0, byes = 0;
    for (final b in balls) {
      if (b.isWide) wides += b.runsScored;
      if (b.isNoBall) noBalls += b.runsScored;
      if (b.isLegBye) legByes += b.runsScored;
      if (b.isBye) byes += b.runsScored;
    }
    final totalExtras = wides + noBalls + legByes + byes;

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Extras: $totalExtras',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
            Text(
              '(wd $wides, nb $noBalls, lb $legByes, b $byes)',
              style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black45),
            ),
            Text(
              'Total: ${provider.currentRuns}/${provider.currentWickets}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveBowlingTable(
      CricketMatch match, Team bowlingTeam, ThemeData theme, bool isDark) {
    final bowlers = bowlingTeam.playingXI.where((p) => p.oversBowled > 0).toList();

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Bowling', style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            )),
            const Divider(),
            Row(
              children: [
                const Expanded(flex: 3, child: Text('Bowler', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                ...[' O', ' M', ' R', ' W', 'Eco'].map((h) => Expanded(
                  child: Text(h, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                )),
              ],
            ),
            const Divider(height: 8),
            ...bowlers.map((p) {
              final isCurrent = p.id == match.currentBowlerId;
              final eco = p.oversBowled > 0
                  ? (p.runsConceded / p.oversBowled).toStringAsFixed(1)
                  : '0.0';
              final ecoVal = double.tryParse(eco) ?? 0;
              return Container(
                padding: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  color: isCurrent ? AppColors.primary.withValues(alpha: 0.1) : null,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        '${p.name}${isCurrent ? ' *' : ''}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(child: Text('${p.oversBowled}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                    Expanded(child: Text('${p.maidens}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                    Expanded(child: Text('${p.runsConceded}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                    Expanded(child: Text('${p.wicketsTaken}', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold,
                        color: p.wicketsTaken > 0 ? AppColors.wicket : null))),
                    Expanded(child: Text(eco, textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12,
                        color: ecoVal < 6 ? Colors.green : (ecoVal > 8 ? Colors.red : Colors.amber)))),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildPartnershipCard(
      MatchProvider provider, ThemeData theme, bool isDark) {
    final match = provider.currentMatch!;
    final striker = provider.striker;
    final nonStriker = provider.nonStriker;
    if (striker == null) return const SizedBox.shrink();

    // Calculate current partnership from balls
    final balls = provider.currentBalls;
    int partRuns = 0, partBalls = 0;
    // Walk backwards from latest ball to find when last wicket fell
    for (int i = balls.length - 1; i >= 0; i--) {
      if (balls[i].isWicket) break;
      partRuns += balls[i].runsScored;
      if (!balls[i].isWide && !balls[i].isNoBall) partBalls++;
    }

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Partnership', style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            )),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Column(
                  children: [
                    Text(striker.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    Text('${striker.runsScored}(${striker.ballsFaced})', style: const TextStyle(fontSize: 12)),
                  ],
                ),
                Column(
                  children: [
                    Text('$partRuns', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                    Text('($partBalls balls)', style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black45)),
                  ],
                ),
                if (nonStriker != null) Column(
                  children: [
                    Text(nonStriker.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    Text('${nonStriker.runsScored}(${nonStriker.ballsFaced})', style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverSummary(
      MatchProvider provider, ThemeData theme, bool isDark) {
    final balls = provider.currentBalls;
    if (balls.isEmpty) return const SizedBox.shrink();

    // Group balls by over
    final Map<int, List<Ball>> overMap = {};
    int legalCount = 0;
    for (final b in balls) {
      final overNum = legalCount ~/ 6;
      overMap.putIfAbsent(overNum, () => []);
      overMap[overNum]!.add(b);
      if (!b.isWide && !b.isNoBall) legalCount++;
    }

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Over Summary', style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            )),
            const Divider(),
            ...overMap.entries.map((entry) {
              final overRuns = entry.value.fold<int>(0, (sum, b) => sum + b.runsScored);
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 50,
                      child: Text('Ov ${entry.key + 1}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                    Expanded(
                      child: Wrap(
                        spacing: 4,
                        children: entry.value.map((b) {
                          String label;
                          Color color;
                          if (b.isWicket) {
                            label = 'W';
                            color = AppColors.wicket;
                          } else if (b.isWide) {
                            label = 'Wd';
                            color = AppColors.extra;
                          } else if (b.isNoBall) {
                            label = 'NB';
                            color = AppColors.extra;
                          } else if (b.baseRuns == 4) {
                            label = '4';
                            color = AppColors.four;
                          } else if (b.baseRuns == 6) {
                            label = '6';
                            color = AppColors.six;
                          } else {
                            label = '${b.baseRuns}';
                            color = b.baseRuns == 0 ? AppColors.dotBall : Colors.white;
                          }
                          return Container(
                            width: 26,
                            height: 26,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.2),
                              border: Border.all(color: color, width: 1),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Text(label, style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.bold)),
                          );
                        }).toList(),
                      ),
                    ),
                    SizedBox(
                      width: 30,
                      child: Text('$overRuns', textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  //  TAB 3 -- Commentary Feed
  // ===========================================================================

  Widget _buildCommentaryTab(
      MatchProvider provider, ThemeData theme, bool isDark) {
    final balls = provider.currentBalls;
    if (balls.isEmpty) {
      return const Center(child: Text('No deliveries yet'));
    }

    // Show balls in reverse order (latest first)
    final reversed = balls.reversed.toList();

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: reversed.length,
      itemBuilder: (context, index) {
        final ball = reversed[index];
        final overBall = '${ball.overNumber + 1}.${ball.ballNumber}';

        Color dotColor;
        String eventLabel;
        if (ball.isWicket) {
          dotColor = AppColors.wicket;
          eventLabel = 'W';
        } else if (ball.isWide) {
          dotColor = AppColors.extra;
          eventLabel = 'Wd';
        } else if (ball.isNoBall) {
          dotColor = AppColors.extra;
          eventLabel = 'NB';
        } else if (ball.baseRuns == 4) {
          dotColor = AppColors.four;
          eventLabel = '4';
        } else if (ball.baseRuns == 6) {
          dotColor = AppColors.six;
          eventLabel = '6';
        } else {
          dotColor = ball.baseRuns == 0 ? AppColors.dotBall : Colors.white;
          eventLabel = '${ball.baseRuns}';
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: isDark ? AppColors.cardDark : AppColors.cardLight,
            borderRadius: BorderRadius.circular(10),
            border: ball.isWicket
                ? Border.all(color: AppColors.wicket.withValues(alpha: 0.3))
                : null,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Over.ball number
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: dotColor.withValues(alpha: 0.15),
                  border: Border.all(color: dotColor, width: 1.5),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(eventLabel,
                    style: TextStyle(color: dotColor, fontWeight: FontWeight.bold, fontSize: 12)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(overBall,
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white38 : Colors.black38,
                        )),
                    const SizedBox(height: 2),
                    Text(
                      ball.commentary ?? _generateFallbackCommentary(ball),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: ball.isWicket || ball.baseRuns >= 4
                            ? FontWeight.w600
                            : FontWeight.normal,
                        color: ball.isWicket ? AppColors.wicket : null,
                      ),
                    ),
                    if (ball.runsScored != ball.baseRuns && ball.runsScored > 0)
                      Text(
                        '${ball.runsScored} runs (with multipliers)',
                        style: TextStyle(fontSize: 10, color: AppColors.powerOver),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _generateFallbackCommentary(Ball ball) {
    if (ball.isWicket) return 'WICKET! Batsman is out.';
    if (ball.isWide) return 'Wide ball, ${ball.baseRuns} extra run(s).';
    if (ball.isNoBall) return 'No ball! Free hit next.';
    if (ball.baseRuns == 0) return 'Dot ball, no run.';
    if (ball.baseRuns == 4) return 'FOUR! Boundary.';
    if (ball.baseRuns == 6) return 'SIX! Over the boundary!';
    return '${ball.baseRuns} run(s) taken.';
  }

  // ===========================================================================
  //  TAB 4 -- Stats / Top Performers
  // ===========================================================================

  Widget _buildStatsTab(
      MatchProvider provider, ThemeData theme, bool isDark) {
    final match = provider.currentMatch!;
    final battingTeam = match.battingTeam;
    final bowlingTeam = match.bowlingTeam;
    if (battingTeam == null || bowlingTeam == null) {
      return const Center(child: Text('Match not started'));
    }

    // Build a player lookup (id -> Player) so we can resolve names from ballsg.
    final playerById = <String, Player>{};
    for (final p in match.team1.playingXI) {
      playerById[p.id] = p;
    }
    for (final p in match.team2.playingXI) {
      playerById[p.id] = p;
    }

    final allBalls = [...match.innings1Balls, ...match.innings2Balls];

    // ---------- Batsmen ----------
    final batRuns = <String, Map<String, dynamic>>{};
    for (final b in allBalls) {
      if (b.isWide) continue;
      final id = b.batsmanId;
      batRuns.putIfAbsent(id, () => {
            'name': playerById[id]?.name ?? 'Unknown',
            'runs': 0,
            'balls': 0,
            'fours': 0,
            'sixes': 0,
          });
      batRuns[id]!['balls'] = (batRuns[id]!['balls'] as int) + 1;
      if (!b.isLegBye && !b.isBye) {
        final runs = b.isNoBall ? b.baseRuns : b.runsScored;
        batRuns[id]!['runs'] = (batRuns[id]!['runs'] as int) + runs;
        if (b.baseRuns == 4) {
          batRuns[id]!['fours'] = (batRuns[id]!['fours'] as int) + 1;
        }
        if (b.baseRuns == 6) {
          batRuns[id]!['sixes'] = (batRuns[id]!['sixes'] as int) + 1;
        }
      }
    }
    final topBatsmen = batRuns.entries.toList()
      ..sort((a, b) =>
          (b.value['runs'] as int).compareTo(a.value['runs'] as int));

    // ---------- Bowlers ----------
    final bowlStats = <String, Map<String, dynamic>>{};
    for (final b in allBalls) {
      final id = b.bowlerId;
      bowlStats.putIfAbsent(id, () => {
            'name': playerById[id]?.name ?? 'Unknown',
            'wickets': 0,
            'runs': 0,
            'balls': 0,
          });
      if (!b.isWide && !b.isNoBall) {
        bowlStats[id]!['balls'] = (bowlStats[id]!['balls'] as int) + 1;
      }
      if (!b.isLegBye && !b.isBye) {
        bowlStats[id]!['runs'] =
            (bowlStats[id]!['runs'] as int) + b.runsScored;
      }
      if (b.isWicket &&
          b.wicketType != WicketType.runOut &&
          b.wicketType != WicketType.retiredHurt) {
        bowlStats[id]!['wickets'] = (bowlStats[id]!['wickets'] as int) + 1;
      }
    }
    final topBowlers = bowlStats.entries.toList()
      ..sort((a, b) =>
          (b.value['wickets'] as int).compareTo(a.value['wickets'] as int));

    // ---------- Fielders ----------
    final fieldStats = <String, Map<String, dynamic>>{};
    for (final b in allBalls) {
      if (!b.isWicket) continue;
      if (b.caughtById != null) {
        fieldStats.putIfAbsent(b.caughtById!, () => {
              'name': playerById[b.caughtById!]?.name ?? 'Unknown',
              'catches': 0,
              'runOuts': 0,
            });
        fieldStats[b.caughtById!]!['catches'] =
            (fieldStats[b.caughtById!]!['catches'] as int) + 1;
      }
      if (b.runOutById != null) {
        fieldStats.putIfAbsent(b.runOutById!, () => {
              'name': playerById[b.runOutById!]?.name ?? 'Unknown',
              'catches': 0,
              'runOuts': 0,
            });
        fieldStats[b.runOutById!]!['runOuts'] =
            (fieldStats[b.runOutById!]!['runOuts'] as int) + 1;
      }
    }
    final topFielders = fieldStats.entries.toList()
      ..sort((a, b) {
        final at = (a.value['catches'] as int) + (a.value['runOuts'] as int);
        final bt = (b.value['catches'] as int) + (b.value['runOuts'] as int);
        return bt.compareTo(at);
      });

    // ---------- MVP ----------
    final mvpScore = <String, double>{};
    final mvpName = <String, String>{};
    batRuns.forEach((id, s) {
      mvpScore[id] = (mvpScore[id] ?? 0) + (s['runs'] as int).toDouble();
      mvpName[id] = s['name'] as String;
    });
    bowlStats.forEach((id, s) {
      mvpScore[id] = (mvpScore[id] ?? 0) + (s['wickets'] as int) * 25.0;
      mvpName[id] = s['name'] as String;
    });
    fieldStats.forEach((id, s) {
      mvpScore[id] = (mvpScore[id] ?? 0) +
          ((s['catches'] as int) + (s['runOuts'] as int)) * 10.0;
      mvpName[id] = s['name'] as String;
    });
    final mvpSorted = mvpScore.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    // Build leaderboard entry lists.
    List<Map<String, dynamic>> batEntries = topBatsmen.take(5).map((e) {
      final s = e.value;
      final runs = s['runs'] as int;
      final balls = s['balls'] as int;
      final sr = balls > 0
          ? (runs / balls * 100).toStringAsFixed(1)
          : '0.0';
      return {
        'name': s['name'] as String,
        'value': '$runs',
        'subtitle':
            '${balls}b  SR $sr  ${s['fours']}x4  ${s['sixes']}x6',
      };
    }).toList();

    List<Map<String, dynamic>> bowlEntries = topBowlers
        .where((e) => (e.value['balls'] as int) > 0)
        .take(5)
        .map((e) {
      final s = e.value;
      final wkts = s['wickets'] as int;
      final runs = s['runs'] as int;
      final balls = s['balls'] as int;
      final overs = balls / 6.0;
      final eco = balls > 0
          ? (runs / overs).toStringAsFixed(1)
          : '0.0';
      final oversStr = '${balls ~/ 6}.${balls % 6}';
      return {
        'name': s['name'] as String,
        'value': '$wkts/$runs',
        'subtitle': '$oversStr ov  Eco $eco',
      };
    }).toList();

    List<Map<String, dynamic>> fieldEntries = topFielders.take(5).map((e) {
      final s = e.value;
      final c = s['catches'] as int;
      final ro = s['runOuts'] as int;
      return {
        'name': s['name'] as String,
        'value': '${c + ro}',
        'subtitle': '$c catches  $ro run outs',
      };
    }).toList();

    List<Map<String, dynamic>> mvpEntries = mvpSorted.take(5).map((e) {
      return {
        'name': mvpName[e.key] ?? 'Unknown',
        'value': '${e.value.toStringAsFixed(0)} pts',
        'subtitle': 'MVP score',
      };
    }).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildStatsLeaderboard(
            theme: theme,
            isDark: isDark,
            title: 'Top 5 Batsmen',
            icon: Icons.sports_cricket,
            iconColor: AppColors.four,
            entries: batEntries,
          ),
          const SizedBox(height: 12),
          _buildStatsLeaderboard(
            theme: theme,
            isDark: isDark,
            title: 'Top 5 Bowlers',
            icon: Icons.sports,
            iconColor: AppColors.wicket,
            entries: bowlEntries,
          ),
          const SizedBox(height: 12),
          _buildStatsLeaderboard(
            theme: theme,
            isDark: isDark,
            title: 'Top 5 Fielders',
            icon: Icons.catching_pokemon,
            iconColor: AppColors.success,
            entries: fieldEntries,
          ),
          const SizedBox(height: 12),
          _buildStatsLeaderboard(
            theme: theme,
            isDark: isDark,
            title: 'Top 5 MVP',
            icon: Icons.emoji_events,
            iconColor: Colors.amber,
            entries: mvpEntries,
          ),
          const SizedBox(height: 16),
          // Match Summary
          _statsSection(
            theme, isDark,
            title: 'Match Summary',
            icon: Icons.info_outline,
            iconColor: AppColors.accent,
            children: [
              _summaryRow(theme, isDark, 'Total Fours',
                  '${batRuns.values.fold<int>(0, (s, m) => s + (m['fours'] as int))}'),
              _summaryRow(theme, isDark, 'Total Sixes',
                  '${batRuns.values.fold<int>(0, (s, m) => s + (m['sixes'] as int))}'),
              _summaryRow(theme, isDark, 'Total Wickets',
                  '${bowlStats.values.fold<int>(0, (s, m) => s + (m['wickets'] as int))}'),
              _summaryRow(theme, isDark, 'Current Run Rate',
                  provider.currentRunRate.toStringAsFixed(2)),
              if (match.currentInnings == 2) ...[
                _summaryRow(theme, isDark, 'Required Run Rate',
                    provider.requiredRunRate.isFinite
                        ? provider.requiredRunRate.toStringAsFixed(2)
                        : '--'),
                _summaryRow(theme, isDark, 'Runs Needed',
                    '${provider.runsNeeded}'),
                _summaryRow(theme, isDark, 'Balls Remaining',
                    '${provider.ballsRemaining}'),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // Reusable leaderboard card: title icon + ranked rows with avatar / value.
  Widget _buildStatsLeaderboard({
    required ThemeData theme,
    required bool isDark,
    required String title,
    required IconData icon,
    required Color iconColor,
    required List<Map<String, dynamic>> entries,
  }) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: iconColor),
                const SizedBox(width: 8),
                Text(title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    )),
              ],
            ),
            const Divider(height: 16),
            if (entries.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('No data yet',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
              )
            else
              ...List.generate(entries.length, (i) {
                final e = entries[i];
                final name = (e['name'] as String?) ?? 'Unknown';
                final value = (e['value'] as String?) ?? '';
                final subtitle = (e['subtitle'] as String?) ?? '';
                final color = _avatarColorForName(name);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 22,
                        child: Text('${i + 1}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white54
                                  : Colors.black45,
                            )),
                      ),
                      CircleAvatar(
                        radius: 14,
                        backgroundColor: color,
                        child: Text(
                          name.isNotEmpty ? name[0].toUpperCase() : '?',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name,
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600)),
                            if (subtitle.isNotEmpty)
                              Text(subtitle,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark
                                        ? Colors.white54
                                        : Colors.black45,
                                  )),
                          ],
                        ),
                      ),
                      Text(value,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: iconColor,
                          )),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Color _avatarColorForName(String name) {
    if (name.isEmpty) return AppColors.primary;
    const palette = <Color>[
      Color(0xFF1976D2),
      Color(0xFF388E3C),
      Color(0xFFD32F2F),
      Color(0xFF7B1FA2),
      Color(0xFFF57C00),
      Color(0xFF0097A7),
      Color(0xFFC2185B),
      Color(0xFF512DA8),
      Color(0xFF455A64),
      Color(0xFF00796B),
    ];
    return palette[name.hashCode.abs() % palette.length];
  }

  Widget _statsSection(ThemeData theme, bool isDark, {
    required String title,
    required IconData icon,
    required Color iconColor,
    required List<Widget> children,
  }) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: iconColor),
                const SizedBox(width: 8),
                Text(title, style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                )),
              ],
            ),
            const Divider(height: 16),
            if (children.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('No data yet', style: TextStyle(fontSize: 12, color: Colors.grey)),
              )
            else
              ...children,
          ],
        ),
      ),
    );
  }

  Widget _summaryRow(ThemeData theme, bool isDark, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 12,
              color: isDark ? Colors.white54 : Colors.black54)),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  // ===========================================================================
  //  TAB 5 -- Over-by-Over Summary
  // ===========================================================================

  Widget _buildOversTab(
      MatchProvider provider, ThemeData theme, bool isDark) {
    final balls = provider.currentBalls;
    if (balls.isEmpty) {
      return const Center(child: Text('No overs bowled yet'));
    }

    // Group balls by over
    final Map<int, List<Ball>> overMap = {};
    int legalCount = 0;
    for (final b in balls) {
      final overNum = b.overNumber;
      overMap.putIfAbsent(overNum, () => []);
      overMap[overNum]!.add(b);
      if (!b.isWide && !b.isNoBall) legalCount++;
    }

    final overEntries = overMap.entries.toList()..sort((a, b) => b.key.compareTo(a.key));

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: overEntries.length,
      itemBuilder: (context, index) {
        final entry = overEntries[index];
        final overNum = entry.key + 1;
        final overBalls = entry.value;
        final overRuns = overBalls.fold<int>(0, (s, b) => s + b.runsScored);
        final overWickets = overBalls.where((b) => b.isWicket).length;
        final isMaiden = overRuns == 0 && overBalls.where((b) => !b.isWide && !b.isNoBall).length >= 6;

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          color: isMaiden ? Colors.green.withValues(alpha: 0.08) : null,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('Over $overNum',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    const Spacer(),
                    if (isMaiden)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text('MAIDEN',
                            style: TextStyle(fontSize: 9, color: Colors.green, fontWeight: FontWeight.bold)),
                      ),
                    const SizedBox(width: 8),
                    Text('$overRuns runs',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    if (overWickets > 0) ...[
                      const SizedBox(width: 6),
                      Text('$overWickets W',
                          style: const TextStyle(color: AppColors.wicket, fontWeight: FontWeight.bold, fontSize: 12)),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  children: overBalls.map((b) {
                    String label;
                    Color color;
                    if (b.isWicket) {
                      label = 'W';
                      color = AppColors.wicket;
                    } else if (b.isWide) {
                      label = 'Wd';
                      color = AppColors.extra;
                    } else if (b.isNoBall) {
                      label = 'NB';
                      color = AppColors.extra;
                    } else if (b.baseRuns == 4) {
                      label = '4';
                      color = AppColors.four;
                    } else if (b.baseRuns == 6) {
                      label = '6';
                      color = AppColors.six;
                    } else {
                      label = '${b.baseRuns}';
                      color = b.baseRuns == 0 ? AppColors.dotBall : Colors.white;
                    }
                    return Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.15),
                        border: Border.all(color: color, width: 1.5),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Text(label,
                          style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.bold)),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
