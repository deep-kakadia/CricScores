import 'package:flutter/material.dart';

import '../../models/match.dart';
import '../../models/player.dart';
import '../../models/team.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';

/// Playing XI selection screen.
///
/// Expects route arguments as a Map with keys:
///   - 'team1': Team
///   - 'team2': Team
///   - 'config': MatchConfig
///   - 'matchType': MatchType
///   - 'tournamentId': String? (optional)
///
/// After confirming, navigates to the toss screen with the same arguments plus
/// the updated teams (with playingXI, twelfthMan, bench populated).
class PlayingXIScreen extends StatefulWidget {
  const PlayingXIScreen({super.key});

  @override
  State<PlayingXIScreen> createState() => _PlayingXIScreenState();
}

class _PlayingXIScreenState extends State<PlayingXIScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  late Team _team1;
  late Team _team2;
  late MatchConfig _config;
  late MatchType _matchType;
  String? _tournamentId;
  String? _existingMatchId;

  // Selection state: player id -> selected
  final Map<String, bool> _team1Selected = {};
  final Map<String, bool> _team2Selected = {};

  // 12th man selection
  String? _team1TwelfthMan;
  String? _team2TwelfthMan;

  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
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

        // Pre-tick whoever played last time for this team, so a regular side
        // does not have to be re-picked from scratch every match. Falls back
        // to nothing selected for a brand-new team.
        final lastXI1 = _team1.playingXI.map((p) => p.id).toSet();
        final lastXI2 = _team2.playingXI.map((p) => p.id).toSet();

        for (final p in _team1.squad) {
          _team1Selected[p.id] = lastXI1.contains(p.id);
        }
        for (final p in _team2.squad) {
          _team2Selected[p.id] = lastXI2.contains(p.id);
        }

        // Never pre-select more than the match allows (the squad may have
        // shrunk, or the format changed since the last match).
        void trim(Map<String, bool> selected) {
          var allowed = _config.playersPerTeam;
          for (final id in selected.keys.toList()) {
            if (selected[id] != true) continue;
            if (allowed > 0) {
              allowed--;
            } else {
              selected[id] = false;
            }
          }
        }

        trim(_team1Selected);
        trim(_team2Selected);
      }
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  int get _requiredCount => _config.playersPerTeam;

  int get _team1SelectedCount =>
      _team1Selected.values.where((v) => v).length;

  int get _team2SelectedCount =>
      _team2Selected.values.where((v) => v).length;

  void _togglePlayer(String playerId, Map<String, bool> selectionMap,
      int currentCount, String? twelfthManId, bool isTeam1) {
    final isSelected = selectionMap[playerId] ?? false;

    if (!isSelected && currentCount >= _requiredCount) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Already selected $_requiredCount players. Deselect one first.'),
        ),
      );
      return;
    }

    setState(() {
      selectionMap[playerId] = !isSelected;
      // If deselecting a 12th man, clear it
      if (isSelected) {
        if (isTeam1 && _team1TwelfthMan == playerId) {
          _team1TwelfthMan = null;
        } else if (!isTeam1 && _team2TwelfthMan == playerId) {
          _team2TwelfthMan = null;
        }
      }
    });
  }

  void _confirmSelection() {
    if (_team1SelectedCount != _requiredCount) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '${_team1.name}: Select exactly $_requiredCount players '
              '($_team1SelectedCount selected)'),
        ),
      );
      return;
    }
    if (_team2SelectedCount != _requiredCount) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '${_team2.name}: Select exactly $_requiredCount players '
              '($_team2SelectedCount selected)'),
        ),
      );
      return;
    }

    // Build playing XI and bench for each team
    _team1.playingXI = _team1.squad
        .where((p) => _team1Selected[p.id] == true)
        .toList();
    _team1.twelfthMan = _team1TwelfthMan != null
        ? _team1.squad.cast<Player?>().firstWhere(
            (p) => p?.id == _team1TwelfthMan,
            orElse: () => null)
        : null;
    _team1.bench = _team1.squad
        .where((p) =>
            _team1Selected[p.id] != true && p.id != _team1TwelfthMan)
        .toList();

    _team2.playingXI = _team2.squad
        .where((p) => _team2Selected[p.id] == true)
        .toList();
    _team2.twelfthMan = _team2TwelfthMan != null
        ? _team2.squad.cast<Player?>().firstWhere(
            (p) => p?.id == _team2TwelfthMan,
            orElse: () => null)
        : null;
    _team2.bench = _team2.squad
        .where((p) =>
            _team2Selected[p.id] != true && p.id != _team2TwelfthMan)
        .toList();

    Navigator.pushNamed(
      context,
      '/toss',
      arguments: {
        'team1': _team1,
        'team2': _team2,
        'config': _config,
        'matchType': _matchType,
        'tournamentId': _tournamentId,
        'existingMatchId': _existingMatchId,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Choose players'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(kTextTabBarHeight),
          child: Material(color: AppColors.card, child: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: _team1.name),
            Tab(text: _team2.name),
          ],
        )),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildTeamList(
                  theme,
                  team: _team1,
                  selectionMap: _team1Selected,
                  selectedCount: _team1SelectedCount,
                  twelfthManId: _team1TwelfthMan,
                  isTeam1: true,
                ),
                _buildTeamList(
                  theme,
                  team: _team2,
                  selectionMap: _team2Selected,
                  selectedCount: _team2SelectedCount,
                  twelfthManId: _team2TwelfthMan,
                  isTeam1: false,
                ),
              ],
            ),
          ),

          // Bottom bar with count + confirm
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              border: Border(
                top: BorderSide(
                  color:
                      theme.dividerTheme.color ?? AppColors.dividerDark,
                  width: 1,
                ),
              ),
            ),
            child: Column(
              children: [
                // Selection status
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildCountChip(
                      theme,
                      label: _team1.name,
                      count: _team1SelectedCount,
                      required_: _requiredCount,
                    ),
                    _buildCountChip(
                      theme,
                      label: _team2.name,
                      count: _team2SelectedCount,
                      required_: _requiredCount,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _confirmSelection,
                    child: const Text('Continue to toss'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCountChip(
    ThemeData theme, {
    required String label,
    required int count,
    required int required_,
  }) {
    final isComplete = count == required_;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: isComplete
            ? AppColors.success.withValues(alpha: 0.15)
            : AppColors.warning.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '$label: $count/$required_',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: isComplete ? AppColors.success : AppColors.warning,
        ),
      ),
    );
  }

  Widget _buildTeamList(
    ThemeData theme, {
    required Team team,
    required Map<String, bool> selectionMap,
    required int selectedCount,
    required String? twelfthManId,
    required bool isTeam1,
  }) {
    if (team.squad.isEmpty) {
      return Center(
        child: Text(
          '${team.name} has no players in the squad.\n'
          'Go back and add players first.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Header
        Text(
          'Select $_requiredCount players for the playing XI',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),

        // Player list
        ...team.squad.map((player) {
          final isSelected = selectionMap[player.id] ?? false;
          final isTwelfthMan = isTeam1
              ? _team1TwelfthMan == player.id
              : _team2TwelfthMan == player.id;

          return Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: InkWell(
              borderRadius: AppTheme.cardBorderRadius,
              onTap: () => _togglePlayer(
                  player.id, selectionMap, selectedCount, twelfthManId,
                  isTeam1),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    // Checkbox
                    Checkbox(
                      value: isSelected,
                      activeColor: theme.colorScheme.primary,
                      onChanged: (_) => _togglePlayer(
                        player.id,
                        selectionMap,
                        selectedCount,
                        twelfthManId,
                        isTeam1,
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Player name
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            player.name,
                            style: theme.textTheme.titleSmall,
                          ),
                          if (isTwelfthMan)
                            Text(
                              '12th Man',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.info,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                    // 12th man button (only for unselected)
                    if (!isSelected)
                      TextButton(
                        onPressed: () {
                          setState(() {
                            if (isTeam1) {
                              _team1TwelfthMan =
                                  _team1TwelfthMan == player.id
                                      ? null
                                      : player.id;
                            } else {
                              _team2TwelfthMan =
                                  _team2TwelfthMan == player.id
                                      ? null
                                      : player.id;
                            }
                          });
                        },
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          textStyle: const TextStyle(fontSize: 12),
                          foregroundColor: isTwelfthMan
                              ? AppColors.info
                              : theme.colorScheme.onSurface
                                  .withValues(alpha: 0.5),
                        ),
                        child: Text(
                            isTwelfthMan ? 'Remove 12th' : '12th Man'),
                      ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}
