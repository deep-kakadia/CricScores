import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/match.dart';
import '../../models/player.dart';
import '../../models/team.dart';
import '../../models/tournament.dart';
import '../../providers/tournament_provider.dart';
import '../../database/database_helper.dart';
import '../../theme/app_colors.dart';
import 'tournament_details_screen.dart';

/// Screen for creating a new tournament with teams, groups, and configuration.
class CreateTournamentScreen extends StatefulWidget {
  const CreateTournamentScreen({super.key});

  @override
  State<CreateTournamentScreen> createState() => _CreateTournamentScreenState();
}

class _CreateTournamentScreenState extends State<CreateTournamentScreen> {
  final _nameController = TextEditingController();
  final _db = DatabaseHelper.instance;
  final _pageController = PageController();

  int _currentStep = 0;
  static const int _totalSteps = 5; // Name, Teams, Config, Groups, Review

  // Config
  int _totalOvers = 20;
  int _playersPerTeam = 11;
  GroundType _groundType = GroundType.normal;
  bool _extrasEnabled = true;
  bool _bowlerLimitEnabled = true;
  int _maxOversPerBowler = 4;
  bool _superOverEnabled = true;

  // Teams
  List<Team> _availableTeams = [];
  final List<Team> _selectedTeams = [];
  bool _isLoading = true;

  // Groups
  int _numberOfGroups = 1;
  int _qualifyPerGroup = 2;
  Map<String, List<String>> _groups = {};

  // Preview fixtures
  List<CricketMatch> _previewFixtures = [];

  @override
  void initState() {
    super.initState();
    _loadTeams();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadTeams() async {
    final teams = await _db.getAllTeams();
    if (mounted) {
      setState(() {
        _availableTeams = teams;
        _isLoading = false;
      });
    }
  }

  void _updateMaxOversPerBowler() {
    final maxPossible = (_totalOvers / 2).ceil();
    if (_maxOversPerBowler > maxPossible) {
      _maxOversPerBowler = maxPossible;
    }
  }

  void _autoAssignGroups() {
    final provider = context.read<TournamentProvider>();
    setState(() {
      _groups = provider.autoAssignGroups(_selectedTeams, _numberOfGroups);
    });
  }

  void _generatePreviewFixtures() {
    final tournament = Tournament(
      name: _nameController.text.trim(),
      teams: List.from(_selectedTeams),
      groups: Map.from(_groups),
      numberOfGroups: _numberOfGroups,
    );

    final provider = context.read<TournamentProvider>();
    setState(() {
      _previewFixtures = provider.generateGroupFixtures(tournament);
    });
  }

  List<int> get _validGroupCounts {
    final teamCount = _selectedTeams.length;
    final counts = <int>[];
    for (final n in [1, 2, 4, 8]) {
      if (teamCount >= n * 2) {
        // Need at least 2 teams per group
        counts.add(n);
      }
    }
    if (counts.isEmpty) counts.add(1);
    return counts;
  }

  void _goToStep(int step) {
    if (step < 0 || step >= _totalSteps) return;

    // Validate before moving forward
    if (step > _currentStep) {
      if (_currentStep == 0) {
        if (_nameController.text.trim().isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Enter a tournament name')),
          );
          return;
        }
      } else if (_currentStep == 1) {
        if (_selectedTeams.length < 2) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Select at least 2 teams')),
          );
          return;
        }
      } else if (_currentStep == 3) {
        // Moving from groups to review: auto-assign if needed and generate preview
        if (_groups.isEmpty) {
          _autoAssignGroups();
        }
        _generatePreviewFixtures();
      }
    }

    setState(() => _currentStep = step);
    _pageController.animateToPage(
      step,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _createTournament() async {
    if (_selectedTeams.length < 2) return;

    final config = MatchConfig(
      totalOvers: _totalOvers,
      playersPerTeam: _playersPerTeam,
      groundType: _groundType,
      extrasEnabled: _extrasEnabled,
      bowlerLimitEnabled: _bowlerLimitEnabled,
      maxOversPerBowler: _maxOversPerBowler,
      superOverEnabled: _superOverEnabled,
    );

    if (_groups.isEmpty) {
      _autoAssignGroups();
    }

    final tournament = Tournament(
      name: _nameController.text.trim(),
      teams: List.from(_selectedTeams),
      defaultConfig: config,
      numberOfGroups: _numberOfGroups,
      groups: Map.from(_groups),
      qualifyPerGroup: _qualifyPerGroup,
      stage: 'group',
    );

    final provider = context.read<TournamentProvider>();
    await provider.createTournament(tournament);
    await provider.generateAndStoreGroupFixtures();

    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => TournamentDetailsScreen(
            tournamentId: tournament.id,
          ),
        ),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_stepTitles[_currentStep]),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Step indicator
                _buildStepIndicator(context),

                // Page content
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _buildNameStep(context),
                      _buildTeamSelectionStep(context),
                      _buildMatchConfigStep(context),
                      _buildGroupSetupStep(context),
                      _buildReviewStep(context),
                    ],
                  ),
                ),

                // Navigation buttons
                _buildNavigationButtons(context),
              ],
            ),
    );
  }

  static const _stepTitles = [
    'Tournament Name',
    'Select Teams',
    'Match Config',
    'Group Setup',
    'Review & Create',
  ];

  Widget _buildStepIndicator(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: isDark ? AppColors.cardDarkElevated : AppColors.cardLightElevated,
      child: Row(
        children: List.generate(_totalSteps, (i) {
          final isActive = i == _currentStep;
          final isDone = i < _currentStep;
          return Expanded(
            child: Container(
              height: 4,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: isDone
                    ? AppColors.success
                    : isActive
                        ? AppColors.primary
                        : (isDark ? AppColors.dividerDark : AppColors.dividerLight),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildNavigationButtons(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          if (_currentStep > 0)
            Expanded(
              child: OutlinedButton(
                onPressed: () => _goToStep(_currentStep - 1),
                child: const Text('Back'),
              ),
            ),
          if (_currentStep > 0) const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: ElevatedButton(
              onPressed: _currentStep < _totalSteps - 1
                  ? () => _goToStep(_currentStep + 1)
                  : _createTournament,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: Text(
                _currentStep < _totalSteps - 1 ? 'Next' : 'Create Tournament',
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Step 1: Name
  // ---------------------------------------------------------------------------

  Widget _buildNameStep(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          TextFormField(
            controller: _nameController,
            decoration: const InputDecoration(
              labelText: 'Tournament Name',
              hintText: 'e.g. Weekend Premier League',
              prefixIcon: Icon(Icons.emoji_events_rounded),
            ),
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _goToStep(1),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Step 2: Team selection
  // ---------------------------------------------------------------------------

  Widget _buildTeamSelectionStep(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Teams',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _showCreateTeamDialog,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('New Team'),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Selected teams
          if (_selectedTeams.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _selectedTeams.map((team) {
                return Chip(
                  label: Text(team.name),
                  deleteIcon: const Icon(Icons.close, size: 16),
                  onDeleted: () {
                    setState(() {
                      _selectedTeams.removeWhere((t) => t.id == team.id);
                    });
                  },
                  backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                  labelStyle: TextStyle(
                    color: isDark ? Colors.white : AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                );
              }).toList(),
            ),

          const SizedBox(height: 8),

          // Available teams
          if (_availableTeams.isNotEmpty)
            Card(
              child: Column(
                children: _availableTeams.map((team) {
                  final isSelected =
                      _selectedTeams.any((t) => t.id == team.id);
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          isSelected ? AppColors.primary : AppColors.cardDark,
                      child: Icon(
                        isSelected
                            ? Icons.check_rounded
                            : Icons.groups_rounded,
                        color: isSelected ? Colors.white : null,
                        size: 20,
                      ),
                    ),
                    title: Text(team.name),
                    subtitle: Text(
                      '${team.squad.length} players in squad',
                      style: theme.textTheme.bodySmall,
                    ),
                    onTap: () {
                      setState(() {
                        if (isSelected) {
                          _selectedTeams.removeWhere((t) => t.id == team.id);
                        } else {
                          _selectedTeams.add(team);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ),

          if (_availableTeams.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.groups_rounded,
                        size: 40,
                        color: theme.iconTheme.color?.withValues(alpha: 0.3),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'No teams found. Create new teams first.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),

          const SizedBox(height: 4),
          Text(
            '${_selectedTeams.length} team${_selectedTeams.length == 1 ? '' : 's'} selected (min 2)',
            style: theme.textTheme.bodySmall?.copyWith(
              color: _selectedTeams.length < 2
                  ? AppColors.error
                  : AppColors.success,
            ),
          ),
        ],
      ),
    );
  }

  void _showCreateTeamDialog() {
    final nameController = TextEditingController();
    final playerControllers = <TextEditingController>[];
    for (int i = 0; i < _playersPerTeam; i++) {
      playerControllers.add(TextEditingController());
    }

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Create New Team'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Team Name',
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...List.generate(_playersPerTeam, (i) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextField(
                        controller: playerControllers[i],
                        decoration: InputDecoration(
                          labelText: 'Player ${i + 1}',
                          isDense: true,
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final teamName = nameController.text.trim();
                if (teamName.isEmpty) return;

                final players = <Player>[];
                for (final c in playerControllers) {
                  final name = c.text.trim();
                  if (name.isNotEmpty) {
                    players.add(Player(name: name));
                  }
                }

                if (players.isEmpty) return;

                final team = Team(
                  name: teamName,
                  squad: players,
                  playingXI: players.take(_playersPerTeam).toList(),
                );

                await _db.insertTeam(team);

                if (mounted) {
                  setState(() {
                    _availableTeams.add(team);
                    _selectedTeams.add(team);
                  });
                  Navigator.pop(ctx);
                }
              },
              child: const Text('Create'),
            ),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Step 3: Match config
  // ---------------------------------------------------------------------------

  Widget _buildMatchConfigStep(BuildContext context) {
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Default Match Configuration',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // Overs
                  _buildConfigRow(
                    context,
                    'Total Overs',
                    Icons.replay_rounded,
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildOversChip(5),
                        _buildOversChip(10),
                        _buildOversChip(15),
                        _buildOversChip(20),
                      ],
                    ),
                  ),
                  const Divider(height: 24),

                  // Players per team
                  _buildConfigRow(
                    context,
                    'Players Per Team',
                    Icons.people_rounded,
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildPlayersChip(5),
                        _buildPlayersChip(7),
                        _buildPlayersChip(11),
                      ],
                    ),
                  ),
                  const Divider(height: 24),

                  // Ground type
                  _buildConfigRow(
                    context,
                    'Ground Type',
                    Icons.stadium_rounded,
                    SegmentedButton<GroundType>(
                      segments: const [
                        ButtonSegment(
                          value: GroundType.normal,
                          label: Text('Normal'),
                        ),
                        ButtonSegment(
                          value: GroundType.turf,
                          label: Text('Turf'),
                        ),
                      ],
                      selected: {_groundType},
                      onSelectionChanged: (v) {
                        setState(() => _groundType = v.first);
                      },
                      style: ButtonStyle(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                  const Divider(height: 24),

                  // Extras toggle
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Extras Enabled'),
                    subtitle: const Text('Wide, No Ball, Leg Bye, Bye'),
                    value: _extrasEnabled,
                    onChanged: (v) => setState(() => _extrasEnabled = v),
                  ),

                  // Bowler limit
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Bowler Over Limit'),
                    subtitle: Text('Max $_maxOversPerBowler overs per bowler'),
                    value: _bowlerLimitEnabled,
                    onChanged: (v) => setState(() => _bowlerLimitEnabled = v),
                  ),

                  if (_bowlerLimitEnabled)
                    Slider(
                      value: _maxOversPerBowler.toDouble(),
                      min: 1,
                      max: _totalOvers.toDouble(),
                      divisions: _totalOvers - 1,
                      label: '$_maxOversPerBowler',
                      onChanged: (v) =>
                          setState(() => _maxOversPerBowler = v.round()),
                    ),

                  // Super over
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Super Over'),
                    subtitle: const Text('In case of a tie'),
                    value: _superOverEnabled,
                    onChanged: (v) => setState(() => _superOverEnabled = v),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConfigRow(
      BuildContext context, String label, IconData icon, Widget child) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(label, style: theme.textTheme.bodyMedium),
        ),
        child,
      ],
    );
  }

  Widget _buildOversChip(int overs) {
    final isSelected = _totalOvers == overs;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: ChoiceChip(
        label: Text('$overs'),
        selected: isSelected,
        onSelected: (v) {
          setState(() {
            _totalOvers = overs;
            _updateMaxOversPerBowler();
          });
        },
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 4),
      ),
    );
  }

  Widget _buildPlayersChip(int count) {
    final isSelected = _playersPerTeam == count;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: ChoiceChip(
        label: Text('$count'),
        selected: isSelected,
        onSelected: (v) {
          setState(() => _playersPerTeam = count);
        },
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 4),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Step 4: Group setup
  // ---------------------------------------------------------------------------

  Widget _buildGroupSetupStep(BuildContext context) {
    final theme = Theme.of(context);
    final validCounts = _validGroupCounts;

    // Ensure current selection is valid
    if (!validCounts.contains(_numberOfGroups)) {
      _numberOfGroups = validCounts.last;
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Group Setup',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),

          // Number of groups
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Number of Groups',
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: validCounts.map((count) {
                      final isSelected = _numberOfGroups == count;
                      return ChoiceChip(
                        label: Text('$count'),
                        selected: isSelected,
                        onSelected: (v) {
                          setState(() {
                            _numberOfGroups = count;
                            _autoAssignGroups();
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),

                  // Qualify per group
                  Text('Qualifiers Per Group',
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [1, 2].map((count) {
                      final isSelected = _qualifyPerGroup == count;
                      return ChoiceChip(
                        label: Text('Top $count'),
                        selected: isSelected,
                        onSelected: (v) {
                          setState(() => _qualifyPerGroup = count);
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Auto assign button
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _autoAssignGroups,
              icon: const Icon(Icons.shuffle_rounded, size: 18),
              label: const Text('Auto-Assign Teams to Groups'),
            ),
          ),
          const SizedBox(height: 16),

          // Show groups
          if (_groups.isNotEmpty)
            ..._groups.entries.map((entry) {
              final groupName = entry.key;
              final teamIds = entry.value;
              final groupTeams = teamIds
                  .map((id) => _selectedTeams
                      .cast<Team?>()
                      .firstWhere((t) => t?.id == id, orElse: () => null))
                  .whereType<Team>()
                  .toList();

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.group_work_rounded,
                              size: 18, color: AppColors.primary),
                          const SizedBox(width: 8),
                          Text(
                            groupName,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${groupTeams.length} teams',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                      const Divider(height: 12),
                      ...groupTeams.map((team) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 14,
                                  backgroundColor: AppColors.primary
                                      .withValues(alpha: 0.15),
                                  child: Text(
                                    team.name.isNotEmpty
                                        ? team.name[0].toUpperCase()
                                        : '?',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(team.name,
                                    style: theme.textTheme.bodySmall),
                              ],
                            ),
                          )),
                    ],
                  ),
                ),
              );
            }),

          // Info about knockout format
          if (_groups.isNotEmpty) ...[
            const SizedBox(height: 8),
            Card(
              color: AppColors.info.withValues(alpha: 0.1),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded,
                        size: 18, color: AppColors.info),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _getKnockoutFormatDescription(),
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _getKnockoutFormatDescription() {
    final totalQualifiers = _numberOfGroups * _qualifyPerGroup;
    String knockout = '';
    if (totalQualifiers >= 8) {
      knockout = 'Quarter Finals -> Semi Finals -> Final';
    } else if (totalQualifiers >= 4) {
      knockout = 'Semi Finals -> Final';
    } else if (totalQualifiers >= 2) {
      knockout = 'Final';
    } else {
      knockout = 'No knockout stage';
    }
    return 'Top $_qualifyPerGroup from each group qualify ($totalQualifiers teams total). '
        'Knockout: $knockout';
  }

  // ---------------------------------------------------------------------------
  // Step 5: Review
  // ---------------------------------------------------------------------------

  Widget _buildReviewStep(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Tournament info card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.emoji_events_rounded,
                          color: AppColors.accent, size: 24),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _nameController.text.trim().isEmpty
                              ? 'Unnamed Tournament'
                              : _nameController.text.trim(),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildReviewRow(
                      context, 'Teams', '${_selectedTeams.length}'),
                  _buildReviewRow(context, 'Groups', '$_numberOfGroups'),
                  _buildReviewRow(
                      context, 'Qualifiers/Group', '$_qualifyPerGroup'),
                  _buildReviewRow(context, 'Overs', '$_totalOvers'),
                  _buildReviewRow(
                      context, 'Players/Team', '$_playersPerTeam'),
                  _buildReviewRow(
                      context,
                      'Total Group Matches',
                      '${_previewFixtures.length}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Groups summary
          Text(
            'Groups',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          ..._groups.entries.map((entry) {
            final groupName = entry.key;
            final teamIds = entry.value;
            final groupTeams = teamIds
                .map((id) => _selectedTeams
                    .cast<Team?>()
                    .firstWhere((t) => t?.id == id, orElse: () => null))
                .whereType<Team>()
                .toList();

            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppColors.primary,
                  child: Text(
                    groupName.replaceAll('Group ', ''),
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14),
                  ),
                ),
                title: Text(groupName,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  groupTeams.map((t) => t.name).join(', '),
                  style: theme.textTheme.bodySmall,
                ),
              ),
            );
          }),
          const SizedBox(height: 16),

          // Fixture preview
          Text(
            'Fixtures (${_previewFixtures.length} matches)',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          ..._previewFixtures.asMap().entries.map((entry) {
            final idx = entry.key;
            final match = entry.value;
            // Find which group this match belongs to
            String matchGroup = '';
            for (final gEntry in _groups.entries) {
              if (gEntry.value.contains(match.team1.id) &&
                  gEntry.value.contains(match.team2.id)) {
                matchGroup = gEntry.key;
                break;
              }
            }

            return Card(
              margin: const EdgeInsets.only(bottom: 4),
              child: ListTile(
                dense: true,
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: isDark
                      ? AppColors.cardDarkElevated
                      : AppColors.cardLightElevated,
                  child: Text(
                    '${idx + 1}',
                    style: theme.textTheme.labelSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                title: Text(
                  '${match.team1.name} vs ${match.team2.name}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                trailing: Text(
                  matchGroup,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.primary,
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildReviewRow(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          Text(value,
              style: theme.textTheme.bodySmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
