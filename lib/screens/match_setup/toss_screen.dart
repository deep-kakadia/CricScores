import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/match.dart';
import '../../models/team.dart';
import '../../providers/match_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';

/// Toss screen.
///
/// Expects route arguments as a Map with keys:
///   - 'team1': Team
///   - 'team2': Team
///   - 'config': MatchConfig
///   - 'matchType': MatchType
///   - 'tournamentId': String? (optional)
///
/// After toss decisions, creates the [CricketMatch] via [MatchProvider] and
/// navigates to the scoring screen.
class TossScreen extends StatefulWidget {
  const TossScreen({super.key});

  @override
  State<TossScreen> createState() => _TossScreenState();
}

class _TossScreenState extends State<TossScreen>
    with SingleTickerProviderStateMixin {
  late Team _team1;
  late Team _team2;
  late MatchConfig _config;
  late MatchType _matchType;
  String? _tournamentId;
  String? _existingMatchId;

  String? _tossWinnerId;
  String? _tossDecision; // "bat" or "bowl"

  bool _isFlipping = false;
  bool _initialized = false;

  late AnimationController _flipController;
  late Animation<double> _flipAnimation;

  @override
  void initState() {
    super.initState();
    _flipController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _flipAnimation = Tween<double>(begin: 0, end: 6 * pi)
        .animate(CurvedAnimation(
      parent: _flipController,
      curve: Curves.easeInOut,
    ));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      final args =
          ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      if (args != null) {
        _team1 = args['team1'] as Team;
        _team2 = args['team2'] as Team;
        _config = args['config'] as MatchConfig;
        _matchType = args['matchType'] as MatchType;
        _tournamentId = args['tournamentId'] as String?;
        _existingMatchId = args['existingMatchId'] as String?;
      }
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _flipController.dispose();
    super.dispose();
  }

  Future<void> _animateFlip(String winnerId) async {
    setState(() => _isFlipping = true);
    await _flipController.forward(from: 0);
    setState(() {
      _tossWinnerId = winnerId;
      _isFlipping = false;
    });
  }

  void _selectTossWinner(String teamId) {
    if (_isFlipping) return;
    _animateFlip(teamId);
  }

  void _selectDecision(String decision) {
    setState(() => _tossDecision = decision);
  }

  Future<void> _startMatch() async {
    if (_tossWinnerId == null || _tossDecision == null) return;

    final tossWinner =
        _tossWinnerId == _team1.id ? _team1 : _team2;
    final tossLoser =
        _tossWinnerId == _team1.id ? _team2 : _team1;

    final Team battingTeam;
    final Team bowlingTeam;

    if (_tossDecision == 'bat') {
      battingTeam = tossWinner;
      bowlingTeam = tossLoser;
    } else {
      battingTeam = tossLoser;
      bowlingTeam = tossWinner;
    }

    final match = CricketMatch(
      id: _existingMatchId,
      team1: _team1,
      team2: _team2,
      config: _config,
      matchType: _matchType,
      tournamentId: _tournamentId,
      tossWonByTeamId: _tossWinnerId,
      tossDecision: _tossDecision,
      battingTeam: battingTeam,
      bowlingTeam: bowlingTeam,
    );

    final provider = context.read<MatchProvider>();
    await provider.createMatch(match);

    if (mounted) {
      // Navigate to scoring, clearing the setup stack
      Navigator.pushNamedAndRemoveUntil(
        context,
        '/scoring',
        (route) => route.isFirst,
        arguments: match.id,
      );
    }
  }

  String get _tossWinnerName {
    if (_tossWinnerId == null) return '';
    return _tossWinnerId == _team1.id ? _team1.name : _team2.name;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Toss')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const SizedBox(height: 16),

            // Coin flip animation
            _CoinFlipWidget(
              animation: _flipAnimation,
              child: Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      AppColors.accent,
                      AppColors.accentDark,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.3),
                      blurRadius: 16,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Center(
                  child: Icon(
                    _tossWinnerId != null
                        ? Icons.check_rounded
                        : Icons.monetization_on_rounded,
                    size: 40,
                    color: Colors.black87,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 32),

            // Step 1: Who won the toss?
            if (_tossWinnerId == null) ...[
              Text(
                'Who won the toss?',
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: _TossTeamButton(
                      teamName: _team1.name,
                      color: AppColors.team1Default,
                      onTap: () => _selectTossWinner(_team1.id),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _TossTeamButton(
                      teamName: _team2.name,
                      color: AppColors.team2Default,
                      onTap: () => _selectTossWinner(_team2.id),
                    ),
                  ),
                ],
              ),
            ],

            // Step 2: Chose to bat or bowl?
            if (_tossWinnerId != null && _tossDecision == null) ...[
              Text(
                '$_tossWinnerName won the toss!',
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: colorScheme.primary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Chose to?',
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: _DecisionButton(
                      label: 'Bat',
                      icon: Icons.sports_cricket_rounded,
                      color: AppColors.primary,
                      onTap: () => _selectDecision('bat'),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _DecisionButton(
                      label: 'Bowl',
                      icon: Icons.sports_baseball_rounded,
                      color: AppColors.team2Default,
                      onTap: () => _selectDecision('bowl'),
                    ),
                  ),
                ],
              ),
            ],

            // Summary + Start Match
            if (_tossWinnerId != null && _tossDecision != null) ...[
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.success,
                        size: 48,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        '$_tossWinnerName won the toss',
                        style: theme.textTheme.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'and chose to ${_tossDecision == 'bat' ? 'Bat' : 'Bowl'} first',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: colorScheme.primary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      const Divider(),
                      const SizedBox(height: 12),

                      // Batting order
                      _SummaryRow(
                        label: 'Batting first',
                        value: _tossDecision == 'bat'
                            ? _tossWinnerName
                            : (_tossWinnerId == _team1.id
                                ? _team2.name
                                : _team1.name),
                        icon: Icons.sports_cricket_rounded,
                      ),
                      const SizedBox(height: 8),
                      _SummaryRow(
                        label: 'Bowling first',
                        value: _tossDecision == 'bowl'
                            ? _tossWinnerName
                            : (_tossWinnerId == _team1.id
                                ? _team2.name
                                : _team1.name),
                        icon: Icons.sports_baseball_rounded,
                      ),
                      const SizedBox(height: 20),

                      // Change toss button
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _tossWinnerId = null;
                            _tossDecision = null;
                          });
                        },
                        child: const Text('Change Toss'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _startMatch,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text(
                    'Start Match',
                    style: TextStyle(fontSize: 16),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Supporting Widgets
// =============================================================================

class _TossTeamButton extends StatelessWidget {
  final String teamName;
  final Color color;
  final VoidCallback onTap;

  const _TossTeamButton({
    required this.teamName,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: AppTheme.cardBorderRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [color, color.withValues(alpha: 0.7)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                  child: Text(
                    teamName.isNotEmpty ? teamName[0].toUpperCase() : '?',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  teamName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DecisionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _DecisionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: AppTheme.cardBorderRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [color, color.withValues(alpha: 0.7)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
            child: Column(
              children: [
                Icon(icon, size: 40, color: Colors.white),
                const SizedBox(height: 12),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _SummaryRow({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: 10),
        Text(label, style: theme.textTheme.bodyMedium),
        const Spacer(),
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ],
    );
  }
}

/// Coin flip animation widget using a 3D Y-axis rotation.
class _CoinFlipWidget extends StatelessWidget {
  final Animation<double> animation;
  final Widget child;

  const _CoinFlipWidget({
    required this.animation,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..rotateY(animation.value),
          child: child,
        );
      },
      child: child,
    );
  }
}
