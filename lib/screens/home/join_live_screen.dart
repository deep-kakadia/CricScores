import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/ball.dart';
import '../../providers/lan_provider.dart';
import '../../theme/app_colors.dart';
import '../../widgets/celebration_overlay.dart';
import '../../widgets/live_dashboard_widget.dart';
import '../../widgets/squads_tab_widget.dart';
import '../../models/match.dart';
import '../../models/player.dart';

/// Screen for VIEWERS to discover, join, and watch a live match shared over
/// LAN (WiFi / hotspot) by the match creator.
class JoinLiveScreen extends StatefulWidget {
  const JoinLiveScreen({super.key});

  @override
  State<JoinLiveScreen> createState() => _JoinLiveScreenState();
}

class _JoinLiveScreenState extends State<JoinLiveScreen>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;
  late final TabController _viewerTabController;

  CelebrationType? _activeCelebration;
  StreamSubscription<Map<String, dynamic>>? _ballEventSub;
  String? _lastSeenBallId;
  bool _initialBallSeen = false;

  // Tracks the last ephemeral notice we surfaced so we don't show duplicates.
  String? _lastNoticeShown;
  bool _transferDialogOpen = false;
  String? _pendingExtra; // 'wide' | 'noBall' | 'legBye' | 'bye'

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _viewerTabController = TabController(length: 5, vsync: this);

    // Start scanning automatically
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<LanProvider>().discoverMatches();
      _listenForBallEvents();
    });
  }

  void _listenForBallEvents() {
    final lan = context.read<LanProvider>();
    _ballEventSub?.cancel();
    _ballEventSub = lan.ballEvents.listen((ball) {
      if (!mounted) return;
      final baseRuns = ball['baseRuns'] as int? ?? 0;
      final isWicket = ball['isWicket'] as bool? ?? false;
      CelebrationType? type;
      if (isWicket) {
        type = CelebrationType.wicket;
      } else if (baseRuns == 6) {
        type = CelebrationType.six;
      } else if (baseRuns == 4) {
        type = CelebrationType.four;
      }
      if (type != null) {
        setState(() => _activeCelebration = type);
      }
    });
  }

  @override
  void dispose() {
    _ballEventSub?.cancel();
    _pulseController.dispose();
    _viewerTabController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final lan = context.watch<LanProvider>();

    // Re-attach ball event listener whenever we are connected
    // (the stream is recreated on each connect()).
    if (lan.isViewing && _ballEventSub == null) {
      _listenForBallEvents();
    }
    if (!lan.isViewing && _ballEventSub != null) {
      _ballEventSub?.cancel();
      _ballEventSub = null;
    }

    // Detect new ball from viewerMatch and trigger celebration if 4/6/W.
    final match = lan.viewerMatch;
    if (match != null) {
      final allBalls = [...match.innings1Balls, ...match.innings2Balls];
      if (allBalls.isNotEmpty) {
        final latest = allBalls.last;
        final ballKey = latest.id;
        if (_lastSeenBallId != ballKey) {
          _lastSeenBallId = ballKey;
          // Skip on first build (no animation when we first connect mid-match)
          if (_initialBallSeen) {
            CelebrationType? type;
            if (latest.isWicket) {
              type = CelebrationType.wicket;
            } else if (latest.baseRuns == 6) {
              type = CelebrationType.six;
            } else if (latest.baseRuns == 4) {
              type = CelebrationType.four;
            }
            if (type != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                setState(() => _activeCelebration = type);
              });
            }
          } else {
            _initialBallSeen = true;
          }
        }
      }
    }

    // Surface ephemeral notices from the LAN provider via SnackBar.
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

    // If admin asked us to take over scoring, show the accept/reject dialog.
    if (lan.hasPendingIncomingTransfer && !_transferDialogOpen) {
      _transferDialogOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _showIncomingTransferDialog(lan);
      });
    }

    // If connected and we have match data, show the live scorecard
    if (lan.isViewing && lan.viewerMatch != null) {
      return _buildLiveScorecard(context, lan);
    }

    // Otherwise show the discovery / connection screen
    return Scaffold(
      appBar: AppBar(
        title: const Text('Join Live Match'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Status area
            _buildStatusCard(context, lan),
            const SizedBox(height: 24),

            // Server list or scanning indicator
            if (lan.isScanning)
              _buildScanningIndicator(context)
            else if (lan.discoveredServers.isEmpty)
              _buildNoServersFound(context, lan)
            else
              _buildServerList(context, lan),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Discovery widgets
  // ---------------------------------------------------------------------------

  Widget _buildStatusCard(BuildContext context, LanProvider lan) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              Icons.wifi_rounded,
              color: AppColors.info,
              size: 32,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LAN Live Sharing',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    lan.statusMessage.isEmpty
                        ? 'Connect to a match shared on your local network'
                        : lan.statusMessage,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScanningIndicator(BuildContext context) {
    final theme = Theme.of(context);

    return Expanded(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (context, child) {
                return Opacity(
                  opacity: _pulseAnimation.value,
                  child: Icon(
                    Icons.radar_rounded,
                    size: 80,
                    color: AppColors.info,
                  ),
                );
              },
            ),
            const SizedBox(height: 24),
            Text(
              'Searching for live matches...',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Make sure you are on the same WiFi or hotspot\nas the match creator.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.brightness == Brightness.dark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 24),
            const CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }

  Widget _buildNoServersFound(BuildContext context, LanProvider lan) {
    final theme = Theme.of(context);

    return Expanded(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.wifi_off_rounded,
              size: 64,
              color: AppColors.textTertiaryDark,
            ),
            const SizedBox(height: 16),
            Text(
              'No live matches found',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Make sure the match creator has started sharing\nand you are on the same network.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.brightness == Brightness.dark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => lan.discoverMatches(),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Scan Again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildServerList(BuildContext context, LanProvider lan) {
    final theme = Theme.of(context);

    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Available Matches',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: lan.isScanning ? null : () => lan.discoverMatches(),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Rescan'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: lan.discoveredServers.length,
              itemBuilder: (context, index) {
                final ip = lan.discoveredServers[index];
                return _buildServerTile(context, ip, lan);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildServerTile(
      BuildContext context, String ip, LanProvider lan) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.sports_cricket_rounded,
            color: AppColors.primary,
          ),
        ),
        title: Text(
          'Live Match',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          ip,
          style: theme.textTheme.bodySmall?.copyWith(
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
        ),
        trailing: ElevatedButton(
          onPressed: () => lan.joinMatch(ip),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          ),
          child: const Text('Join'),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Live scorecard (read-only viewer)
  // ---------------------------------------------------------------------------

  Widget _buildLiveScorecard(BuildContext context, LanProvider lan) {
    final match = lan.viewerMatch!;
    final theme = Theme.of(context);

    void noOpSnack() {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Available in scorecard view.'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${match.team1.name} vs ${match.team2.name}',
          overflow: TextOverflow.ellipsis,
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () async {
            await lan.leaveMatch();
          },
        ),
        actions: [
          // Connection status indicator
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'LIVE',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.error,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(width: 6),
                AnimatedBuilder(
                  animation: _pulseAnimation,
                  builder: (context, child) {
                    return Opacity(
                      opacity: _pulseAnimation.value,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: lan.isViewing
                              ? AppColors.success
                              : AppColors.error,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Role banner (visible when this device is the active scorer)
              _buildRoleBanner(context, lan),

              // Scoring panel (visible only for the scorer role)
              _buildScorerControls(context, lan),

              // Connection status banner -- reconnecting
              if (lan.statusMessage.contains('reconnecting'))
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 8),
                  color: AppColors.warning.withValues(alpha: 0.2),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Reconnecting...',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.warning,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),

              // Tab bar for viewers — Live, Scorecard, Commentary, Stats, Overs
              Material(
                color: theme.scaffoldBackgroundColor,
                child: TabBar(
                  controller: _viewerTabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  indicatorColor: AppColors.accent,
                  labelColor: AppColors.accent,
                  unselectedLabelColor: theme.brightness == Brightness.dark
                      ? Colors.white54
                      : Colors.black54,
                  tabs: const [
                    Tab(text: 'Live'),
                    Tab(text: 'Scorecard'),
                    Tab(text: 'Commentary'),
                    Tab(text: 'Stats'),
                    Tab(text: 'Overs'),
                  ],
                ),
              ),

              // Tab content
              Expanded(
                child: TabBarView(
                  controller: _viewerTabController,
                  children: [
                    LiveDashboardWidget(
                      match: match,
                      isCompletedMatch: match.isMatchComplete,
                      onGraphsTap: () => _viewerTabController.animateTo(4),
                      onStatsTap: () => _viewerTabController.animateTo(3),
                      onSquadsTap: () => _showViewerSquads(context, match),
                      onHighlightsTap: () => _viewerTabController.animateTo(2),
                    ),
                    _buildViewerScorecard(context, match),
                    _buildViewerCommentary(context, match),
                    _buildViewerStats(context, match),
                    _buildViewerOvers(context, match),
                  ],
                ),
              ),
            ],
          ),
          if (_activeCelebration != null)
            CelebrationOverlay(
              type: _activeCelebration!,
              onComplete: () =>
                  setState(() => _activeCelebration = null),
            ),
        ],
      ),
    );
  }


  // ---------------------------------------------------------------------------
  // Transfer flow -- viewer side
  // ---------------------------------------------------------------------------

  void _showIncomingTransferDialog(LanProvider lan) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.swap_horizontal_circle, color: Colors.amber),
              SizedBox(width: 8),
              Text('Take Over Scoring?'),
            ],
          ),
          content: const Text(
            'The match admin is asking you to take over scoring control. '
            'You will be able to record balls and the admin will see your '
            'updates live.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                lan.rejectTransfer();
                _transferDialogOpen = false;
                Navigator.of(ctx).pop();
              },
              child: const Text('REJECT'),
            ),
            ElevatedButton(
              onPressed: () {
                lan.acceptTransfer();
                _transferDialogOpen = false;
                Navigator.of(ctx).pop();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.amber.shade700,
                foregroundColor: Colors.white,
              ),
              child: const Text('ACCEPT'),
            ),
          ],
        );
      },
    ).whenComplete(() {
      _transferDialogOpen = false;
    });
  }

  // ---------------------------------------------------------------------------
  // Role banner -- shown above the scorecard for scorer / admin-as-viewer
  // ---------------------------------------------------------------------------

  Widget _buildRoleBanner(BuildContext context, LanProvider lan) {
    if (lan.role == LanRole.scorer) {
      return Container(
        width: double.infinity,
        color: Colors.green.shade700,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            const Icon(Icons.radio_button_checked,
                color: Colors.white, size: 16),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'SCORING  -  You are now controlling this match',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            TextButton(
              onPressed: () => lan.releaseControl(),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'RELEASE',
                style: TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 11),
              ),
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }

  // ---------------------------------------------------------------------------
  // Scorer controls -- shown to a viewer who has been promoted to scorer.
  // The controls do NOT mutate local state; they send a `score_action`
  // message to the admin, which applies it and broadcasts the new state
  // back to all clients.
  // ---------------------------------------------------------------------------

  Widget _buildScorerControls(BuildContext context, LanProvider lan) {
    if (lan.role != LanRole.scorer || lan.viewerMatch == null) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.green.shade700.withValues(alpha: 0.5),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.sports_cricket,
                  size: 16, color: Colors.green),
              const SizedBox(width: 6),
              Text('Scoring Panel',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  )),
              const Spacer(),
              if (_pendingExtra != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    _pendingExtra!.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.amber,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          // Run buttons row 1
          Row(
            children: [
              _scorerRunButton(0),
              const SizedBox(width: 6),
              _scorerRunButton(1),
              const SizedBox(width: 6),
              _scorerRunButton(2),
              const SizedBox(width: 6),
              _scorerRunButton(3),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _scorerRunButton(4, color: AppColors.four),
              const SizedBox(width: 6),
              _scorerRunButton(6, color: AppColors.six),
              const SizedBox(width: 6),
              _scorerWicketButton(),
              const SizedBox(width: 6),
              _scorerUndoButton(lan),
            ],
          ),
          const SizedBox(height: 6),
          // Extras row
          Row(
            children: [
              _scorerExtraToggle('wide', 'WD'),
              const SizedBox(width: 6),
              _scorerExtraToggle('noBall', 'NB'),
              const SizedBox(width: 6),
              _scorerExtraToggle('bye', 'BYE'),
              const SizedBox(width: 6),
              _scorerExtraToggle('legBye', 'LB'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _scorerRunButton(int runs, {Color? color}) {
    return Expanded(
      child: ElevatedButton(
        onPressed: () => _scorerRecordRuns(runs),
        style: ElevatedButton.styleFrom(
          backgroundColor: color ?? AppColors.cardLightElevated,
          foregroundColor:
              color != null ? Colors.white : AppColors.textPrimaryLight,
          padding: const EdgeInsets.symmetric(vertical: 10),
        ),
        child: Text(
          '$runs',
          style: const TextStyle(
              fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ),
    );
  }

  Widget _scorerWicketButton() {
    return Expanded(
      child: OutlinedButton(
        onPressed: () => _scorerRecordWicket(),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: AppColors.wicket, width: 1.5),
          padding: const EdgeInsets.symmetric(vertical: 10),
          backgroundColor: AppColors.wicket.withValues(alpha: 0.08),
        ),
        child: const Text(
          'OUT',
          style: TextStyle(
            color: AppColors.wicket,
            fontWeight: FontWeight.bold,
            fontSize: 14,
            letterSpacing: 1.2,
          ),
        ),
      ),
    );
  }

  Widget _scorerUndoButton(LanProvider lan) {
    return Expanded(
      child: OutlinedButton.icon(
        onPressed: () {
          lan.sendScoreAction({'kind': 'undo'});
        },
        icon: const Icon(Icons.undo, size: 16, color: Colors.teal),
        label: const Text(
          'UNDO',
          style: TextStyle(color: Colors.teal,
              fontWeight: FontWeight.bold, fontSize: 12),
        ),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: Colors.teal, width: 1.2),
          padding: const EdgeInsets.symmetric(vertical: 10),
        ),
      ),
    );
  }

  Widget _scorerExtraToggle(String type, String label) {
    final selected = _pendingExtra == type;
    return Expanded(
      child: OutlinedButton(
        onPressed: () {
          setState(() {
            _pendingExtra = selected ? null : type;
          });
        },
        style: OutlinedButton.styleFrom(
          backgroundColor: selected
              ? AppColors.extra
              : AppColors.extra.withValues(alpha: 0.10),
          side: BorderSide(
            color: AppColors.extra.withValues(alpha: 0.6),
            width: 1,
          ),
          padding: const EdgeInsets.symmetric(vertical: 8),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.black87 : AppColors.extra,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  void _scorerRecordRuns(int baseRuns) {
    final lan = context.read<LanProvider>();
    final match = lan.viewerMatch;
    if (match == null) return;
    final strikerId = match.currentBatsmanStrikeId;
    final bowlerId = match.currentBowlerId;
    if (strikerId == null || bowlerId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Cannot score: striker or bowler not set'),
      ));
      return;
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
    );
    lan.sendScoreAction({
      'kind': 'ball',
      'ball': ball.toMap(),
    });
    setState(() => _pendingExtra = null);
  }

  void _scorerRecordWicket() {
    final lan = context.read<LanProvider>();
    final match = lan.viewerMatch;
    if (match == null) return;
    final strikerId = match.currentBatsmanStrikeId;
    final bowlerId = match.currentBowlerId;
    if (strikerId == null || bowlerId == null) return;
    final ball = Ball(
      matchId: match.id,
      innings: match.currentInnings,
      overNumber: 0,
      ballNumber: 0,
      batsmanId: strikerId,
      bowlerId: bowlerId,
      baseRuns: 0,
      isWicket: true,
      outBatsmanId: strikerId,
    );
    lan.sendScoreAction({
      'kind': 'ball',
      'ball': ball.toMap(),
    });
    setState(() => _pendingExtra = null);
  }

  // ---------------------------------------------------------------------------
  // Viewer tab content builders
  // ---------------------------------------------------------------------------

  Player? _findPlayer(CricketMatch match, String id) {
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

  String _formatOvers(int totalBalls) {
    return '${totalBalls ~/ 6}.${totalBalls % 6}';
  }

  void _showViewerSquads(BuildContext context, CricketMatch match) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        minChildSize: 0.4,
        builder: (ctx, controller) => Container(
          decoration: BoxDecoration(
            color: Theme.of(ctx).scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SquadsTabWidget(match: match),
        ),
      ),
    );
  }

  Widget _buildViewerScorecard(BuildContext context, CricketMatch match) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inn1 = match.innings1Balls;
    final inn2 = match.innings2Balls;

    // Compute batting & bowling stats per innings from balls
    Map<String, dynamic> computeStats(List<Ball> balls) {
      final batsmen = <String, Map<String, dynamic>>{};
      final bowlers = <String, Map<String, dynamic>>{};
      final ids = <String>[];
      final bowlIds = <String>[];
      for (final b in balls) {
        if (!ids.contains(b.batsmanId)) ids.add(b.batsmanId);
        if (b.nonStrikerId.isNotEmpty && !ids.contains(b.nonStrikerId)) ids.add(b.nonStrikerId);
        if (!bowlIds.contains(b.bowlerId)) bowlIds.add(b.bowlerId);
      }
      for (final id in ids) {
        int runs = 0, ballsFaced = 0, fours = 0, sixes = 0;
        for (final b in balls) {
          if (b.batsmanId == id) {
            if (!b.isWide) ballsFaced++;
            if (!b.isWide && !b.isLegBye && !b.isBye) {
              final r = b.isNoBall ? b.baseRuns : b.runsScored;
              runs += r;
              if (b.baseRuns == 4) fours++;
              if (b.baseRuns == 6) sixes++;
            }
          }
        }
        batsmen[id] = {'runs': runs, 'balls': ballsFaced, 'fours': fours, 'sixes': sixes};
      }
      for (final id in bowlIds) {
        int legal = 0, runs = 0, wkts = 0;
        for (final b in balls) {
          if (b.bowlerId == id) {
            if (!b.isWide && !b.isNoBall) legal++;
            if (!b.isLegBye && !b.isBye) runs += b.runsScored;
            if (b.isWicket && b.wicketType != WicketType.runOut && b.wicketType != WicketType.retiredHurt) wkts++;
          }
        }
        bowlers[id] = {'legal': legal, 'runs': runs, 'wkts': wkts};
      }
      return {'batsmen': batsmen, 'bowlers': bowlers, 'orderedBatsmen': ids, 'orderedBowlers': bowlIds};
    }

    Widget inningsCard(String label, int innings, List<Ball> balls, int runs, int wickets, int overs) {
      if (balls.isEmpty) return const SizedBox.shrink();
      final stats = computeStats(balls);
      final battingTeam = innings == 1
          ? (match.battingTeam ?? match.team1)
          : (match.battingTeam?.id == match.team1.id ? match.team2 : match.team1);
      return Card(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('$label - ${battingTeam.name}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  Text('$runs/$wickets (${_formatOvers(overs)})',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.success)),
                ],
              ),
              const Divider(),
              const Row(children: [
                Expanded(flex: 3, child: Text('Batter', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                Expanded(child: Text('R', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                Expanded(child: Text('B', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                Expanded(child: Text('4s', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                Expanded(child: Text('6s', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                Expanded(child: Text('SR', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
              ]),
              for (final id in stats['orderedBatsmen'] as List<String>)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Expanded(flex: 3, child: Text(_findPlayer(match, id)?.name ?? '?',
                        style: const TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis)),
                    Expanded(child: Text('${stats['batsmen'][id]['runs']}',
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                    Expanded(child: Text('${stats['batsmen'][id]['balls']}',
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                    Expanded(child: Text('${stats['batsmen'][id]['fours']}',
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.four))),
                    Expanded(child: Text('${stats['batsmen'][id]['sixes']}',
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.six))),
                    Expanded(child: Text(
                        stats['batsmen'][id]['balls'] > 0
                            ? (stats['batsmen'][id]['runs'] / stats['batsmen'][id]['balls'] * 100).toStringAsFixed(1)
                            : '0.0',
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                  ]),
                ),
              const Divider(),
              const Text('Bowling', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 4),
              for (final id in stats['orderedBowlers'] as List<String>)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Expanded(flex: 3, child: Text(_findPlayer(match, id)?.name ?? '?',
                        style: const TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis)),
                    Expanded(child: Text(_formatOvers(stats['bowlers'][id]['legal']),
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                    Expanded(child: Text('${stats['bowlers'][id]['runs']}',
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                    Expanded(child: Text('${stats['bowlers'][id]['wkts']}',
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.wicket))),
                  ]),
                ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          inningsCard('Innings 1', 1, inn1, match.innings1Runs, match.innings1Wickets, match.innings1Overs),
          inningsCard('Innings 2', 2, inn2, match.innings2Runs, match.innings2Wickets, match.innings2Overs),
        ],
      ),
    );
  }

  Widget _buildViewerCommentary(BuildContext context, CricketMatch match) {
    final allBalls = <Ball>[
      ...match.innings2Balls.reversed,
      ...match.innings1Balls.reversed,
    ];
    if (allBalls.isEmpty) return const Center(child: Text('No deliveries yet'));
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: allBalls.length,
      itemBuilder: (context, index) {
        final ball = allBalls[index];
        final batsman = _findPlayer(match, ball.batsmanId)?.name ?? '?';
        final bowler = _findPlayer(match, ball.bowlerId)?.name ?? '?';
        final overBall = '${ball.overNumber + 1}.${ball.ballNumber}';

        Color chipColor = AppColors.dotBall;
        String chipText = '${ball.baseRuns}';
        if (ball.isWicket) { chipColor = AppColors.wicket; chipText = 'W'; }
        else if (ball.isWide) { chipColor = AppColors.extra; chipText = 'Wd'; }
        else if (ball.isNoBall) { chipColor = AppColors.extra; chipText = 'NB'; }
        else if (ball.baseRuns == 4) { chipColor = AppColors.four; chipText = '4'; }
        else if (ball.baseRuns == 6) { chipColor = AppColors.six; chipText = '6'; }

        return Card(
          margin: const EdgeInsets.only(bottom: 6),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 32, height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: chipColor.withValues(alpha: 0.15),
                  border: Border.all(color: chipColor, width: 1.5),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(chipText, style: TextStyle(color: chipColor, fontSize: 11, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$overBall  Inn ${ball.innings}', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                const SizedBox(height: 2),
                Text(ball.commentary ?? '$bowler to $batsman, ${chipText == 'W' ? 'WICKET!' : '$chipText run(s)'}',
                    style: const TextStyle(fontSize: 13)),
              ])),
            ]),
          ),
        );
      },
    );
  }

  Widget _buildViewerStats(BuildContext context, CricketMatch match) {
    final allBalls = [...match.innings1Balls, ...match.innings2Balls];

    final batRuns = <String, int>{};
    final batBalls = <String, int>{};
    final bowlWkts = <String, int>{};
    final bowlRuns = <String, int>{};

    for (final b in allBalls) {
      if (!b.isWide) batBalls[b.batsmanId] = (batBalls[b.batsmanId] ?? 0) + 1;
      if (!b.isWide && !b.isLegBye && !b.isBye) {
        batRuns[b.batsmanId] = (batRuns[b.batsmanId] ?? 0) + (b.isNoBall ? b.baseRuns : b.runsScored);
      }
      if (b.isWicket && b.wicketType != WicketType.runOut && b.wicketType != WicketType.retiredHurt) {
        bowlWkts[b.bowlerId] = (bowlWkts[b.bowlerId] ?? 0) + 1;
      }
      if (!b.isLegBye && !b.isBye) bowlRuns[b.bowlerId] = (bowlRuns[b.bowlerId] ?? 0) + b.runsScored;
    }

    final topBat = batRuns.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final topBowl = bowlWkts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('Top Batsmen', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        for (final e in topBat.take(5))
          Card(
            margin: const EdgeInsets.only(bottom: 4),
            child: ListTile(
              dense: true,
              title: Text(_findPlayer(match, e.key)?.name ?? '?'),
              trailing: Text('${e.value} (${batBalls[e.key] ?? 0})',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.four)),
            ),
          ),
        const SizedBox(height: 12),
        const Text('Top Bowlers', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        for (final e in topBowl.take(5))
          Card(
            margin: const EdgeInsets.only(bottom: 4),
            child: ListTile(
              dense: true,
              title: Text(_findPlayer(match, e.key)?.name ?? '?'),
              trailing: Text('${e.value}/${bowlRuns[e.key] ?? 0}',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.wicket)),
            ),
          ),
      ],
    );
  }

  Widget _buildViewerOvers(BuildContext context, CricketMatch match) {
    final allBalls = [...match.innings2Balls, ...match.innings1Balls];
    if (allBalls.isEmpty) return const Center(child: Text('No overs bowled yet'));

    // Group by innings + over
    final Map<String, List<Ball>> map = {};
    for (final b in allBalls) {
      final key = '${b.innings}-${b.overNumber}';
      map.putIfAbsent(key, () => []).add(b);
    }
    final keys = map.keys.toList()
      ..sort((a, b) {
        final aParts = a.split('-').map(int.parse).toList();
        final bParts = b.split('-').map(int.parse).toList();
        if (aParts[0] != bParts[0]) return bParts[0].compareTo(aParts[0]);
        return bParts[1].compareTo(aParts[1]);
      });

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: keys.length,
      itemBuilder: (context, idx) {
        final key = keys[idx];
        final parts = key.split('-').map(int.parse).toList();
        final balls = map[key]!;
        final overRuns = balls.fold<int>(0, (s, b) => s + b.runsScored);
        return Card(
          margin: const EdgeInsets.only(bottom: 6),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('Over ${parts[1] + 1} (Inn ${parts[0]})',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                const Spacer(),
                Text('$overRuns runs', style: const TextStyle(fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 8),
              Wrap(spacing: 5, runSpacing: 4, children: balls.map((b) {
                Color c = AppColors.dotBall;
                String t = '${b.baseRuns}';
                if (b.isWicket) { c = AppColors.wicket; t = 'W'; }
                else if (b.isWide) { c = AppColors.extra; t = 'Wd'; }
                else if (b.isNoBall) { c = AppColors.extra; t = 'NB'; }
                else if (b.baseRuns == 4) { c = AppColors.four; t = '4'; }
                else if (b.baseRuns == 6) { c = AppColors.six; t = '6'; }
                return Container(
                  width: 28, height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.withValues(alpha: 0.15),
                    border: Border.all(color: c, width: 1.5),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(t, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.bold)),
                );
              }).toList()),
            ]),
          ),
        );
      },
    );
  }
}
