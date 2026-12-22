import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../database/database_helper.dart';
import '../../models/match.dart';
import '../../models/team.dart';
import '../../models/tournament.dart';
import '../../providers/tournament_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import 'create_team_screen.dart';

/// Step-by-step match setup wizard using a PageView.
///
/// Steps:
///   1. Match Type (Random / Tournament)
///   2. Ground Type (Cricket Ground / Turf-Box Cricket)
///   3. Select Teams
///   4. Match Rules
///   5. Review & proceed to Playing XI selection
class MatchSetupScreen extends StatefulWidget {
  const MatchSetupScreen({super.key});

  @override
  State<MatchSetupScreen> createState() => _MatchSetupScreenState();
}

class _MatchSetupScreenState extends State<MatchSetupScreen> {
  final _pageController = PageController();
  final _db = DatabaseHelper.instance;

  int _currentStep = 0;
  static const int _totalSteps = 5;

  // -- Step 1: Match Type --
  MatchType _matchType = MatchType.random;
  Tournament? _selectedTournament;

  // -- Step 2: Ground Type --
  GroundType _groundType = GroundType.normal;

  // -- Step 3: Teams --
  Team? _team1;
  Team? _team2;
  List<Team> _existingTeams = [];

  // -- Step 4: Rules --
  int _totalOvers = 20;
  int _playersPerTeam = 11;
  bool _extrasEnabled = false;
  bool _hitBoxEnabled = false;
  bool _powerOverEnabled = false;
  int _powerOverCount = 1;
  bool _bowlerLimitEnabled = false;
  int _maxOversPerBowler = 4;
  bool _lastManStanding = false;
  bool _superOverEnabled = true;

  final _oversController = TextEditingController(text: '20');
  final _bowlerLimitController = TextEditingController(text: '4');

  @override
  void initState() {
    super.initState();
    _loadTeams();
  }

  Future<void> _loadTeams() async {
    final teams = await _db.getAllTeams();
    if (mounted) setState(() => _existingTeams = teams);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _oversController.dispose();
    _bowlerLimitController.dispose();
    super.dispose();
  }

  void _goToPage(int page) {
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
    setState(() => _currentStep = page);
  }

  void _next() {
    if (!_validateCurrentStep()) return;
    if (_currentStep < _totalSteps - 1) {
      _goToPage(_currentStep + 1);
    }
  }

  void _back() {
    if (_currentStep > 0) {
      _goToPage(_currentStep - 1);
    } else {
      Navigator.pop(context);
    }
  }

  bool _validateCurrentStep() {
    switch (_currentStep) {
      case 0: // Match type
        if (_matchType == MatchType.tournament &&
            _selectedTournament == null) {
          _showSnack('Please select a tournament');
          return false;
        }
        return true;
      case 1: // Ground type - always valid
        return true;
      case 2: // Teams
        if (_team1 == null || _team2 == null) {
          _showSnack('Please select both teams');
          return false;
        }
        if (_team1!.id == _team2!.id) {
          _showSnack('Please select two different teams');
          return false;
        }
        return true;
      case 3: // Rules
        final overs = int.tryParse(_oversController.text);
        if (overs == null || overs < 1 || overs > 50) {
          _showSnack('Overs must be between 1 and 50');
          return false;
        }
        _totalOvers = overs;
        if (_bowlerLimitEnabled) {
          final limit = int.tryParse(_bowlerLimitController.text);
          if (limit == null || limit < 1 || limit > _totalOvers) {
            _showSnack('Bowler limit must be between 1 and $_totalOvers');
            return false;
          }
          _maxOversPerBowler = limit;
        }
        return true;
      default:
        return true;
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
  }

  void _proceedToPlayingXI() {
    final config = MatchConfig(
      totalOvers: _totalOvers,
      playersPerTeam: _playersPerTeam,
      groundType: _groundType,
      extrasEnabled: _extrasEnabled,
      hitBoxEnabled: _hitBoxEnabled,
      powerOverEnabled: _powerOverEnabled,
      powerOverCount: _powerOverCount,
      bowlerLimitEnabled: _bowlerLimitEnabled,
      maxOversPerBowler: _maxOversPerBowler,
      lastManStandingEnabled: _lastManStanding,
      superOverEnabled: _superOverEnabled,
    );

    Navigator.pushNamed(
      context,
      '/playing-xi',
      arguments: {
        'team1': _team1,
        'team2': _team2,
        'config': config,
        'matchType': _matchType,
        'tournamentId': _selectedTournament?.id,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopScope(
      canPop: _currentStep == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Match Setup'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _back,
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: LinearProgressIndicator(
              value: (_currentStep + 1) / _totalSteps,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation<Color>(
                  theme.colorScheme.primary),
              minHeight: 4,
            ),
          ),
        ),
        body: Column(
          children: [
            // Step indicator
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: List.generate(_totalSteps, (i) {
                  final isActive = i == _currentStep;
                  final isDone = i < _currentStep;
                  return Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      height: 4,
                      decoration: BoxDecoration(
                        color: isDone
                            ? theme.colorScheme.primary
                            : isActive
                                ? theme.colorScheme.primary
                                    .withValues(alpha: 0.5)
                                : theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  );
                }),
              ),
            ),

            // Pages
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (page) =>
                    setState(() => _currentStep = page),
                children: [
                  _buildStep1MatchType(theme),
                  _buildStep2GroundType(theme),
                  _buildStep3Teams(theme),
                  _buildStep4Rules(theme),
                  _buildStep5Review(theme),
                ],
              ),
            ),

            // Navigation buttons
            _buildNavigationBar(theme),
          ],
        ),
      ),
    );
  }

  Widget _buildNavigationBar(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(
          top: BorderSide(
            color: theme.dividerTheme.color ?? AppColors.dividerDark,
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          if (_currentStep > 0)
            Expanded(
              child: OutlinedButton(
                onPressed: _back,
                child: const Text('Back'),
              ),
            ),
          if (_currentStep > 0) const SizedBox(width: 12),
          Expanded(
            flex: _currentStep == 0 ? 1 : 1,
            child: ElevatedButton(
              onPressed: _currentStep == _totalSteps - 1
                  ? _proceedToPlayingXI
                  : _next,
              child: Text(
                _currentStep == _totalSteps - 1 ? 'Select Playing XI' : 'Next',
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Step 1: Match Type
  // ---------------------------------------------------------------------------

  Widget _buildStep1MatchType(ThemeData theme) {
    final tournaments =
        context.watch<TournamentProvider>().tournaments;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Match Type', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text('Choose the type of match',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 20),

        _SelectionCard(
          icon: Icons.sports_cricket_rounded,
          title: 'Random Match',
          subtitle: 'A quick friendly match between two teams',
          isSelected: _matchType == MatchType.random,
          onTap: () => setState(() {
            _matchType = MatchType.random;
            _selectedTournament = null;
          }),
        ),
        const SizedBox(height: 12),
        _SelectionCard(
          icon: Icons.emoji_events_rounded,
          title: 'Tournament Match',
          subtitle: 'Part of an ongoing tournament',
          isSelected: _matchType == MatchType.tournament,
          onTap: () => setState(() => _matchType = MatchType.tournament),
        ),

        if (_matchType == MatchType.tournament) ...[
          const SizedBox(height: 20),
          Text('Select Tournament', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (tournaments.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text('No tournaments found',
                        style: theme.textTheme.bodyMedium),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => Navigator.pushNamed(
                          context, '/create-tournament'),
                      child: const Text('Create Tournament'),
                    ),
                  ],
                ),
              ),
            )
          else
            ...tournaments.map((t) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: RadioListTile<String>(
                    value: t.id,
                    groupValue: _selectedTournament?.id,
                    title: Text(t.name, style: theme.textTheme.titleSmall),
                    subtitle: Text(
                      '${t.teams.length} teams',
                      style: theme.textTheme.bodySmall,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: AppTheme.cardBorderRadius,
                    ),
                    onChanged: (_) =>
                        setState(() => _selectedTournament = t),
                  ),
                )),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Step 2: Ground Type
  // ---------------------------------------------------------------------------

  Widget _buildStep2GroundType(ThemeData theme) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Ground Type', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text('Select the playing ground type',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 20),

        _GroundTypeCard(
          title: 'Cricket Ground',
          subtitle: 'Standard circular cricket ground',
          icon: Icons.circle_outlined,
          isSelected: _groundType == GroundType.normal,
          onTap: () => setState(() {
            _groundType = GroundType.normal;
            _hitBoxEnabled = false;
            _powerOverEnabled = false;
          }),
        ),
        const SizedBox(height: 12),
        _GroundTypeCard(
          title: 'Turf / Box Cricket',
          subtitle: 'Rectangular turf or box cricket format',
          icon: Icons.rectangle_outlined,
          isSelected: _groundType == GroundType.turf,
          onTap: () => setState(() => _groundType = GroundType.turf),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Step 3: Select Teams
  // ---------------------------------------------------------------------------

  Widget _buildStep3Teams(ThemeData theme) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Select Teams', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text('Choose the two teams for this match',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 20),

        // Team 1
        _TeamSelector(
          label: 'Team 1',
          selectedTeam: _team1,
          existingTeams: _existingTeams,
          otherTeam: _team2,
          onTeamSelected: (team) => setState(() => _team1 = team),
          onClearTeam: () => setState(() => _team1 = null),
          onCreateTeam: () => _openCreateTeam(1),
        ),
        const SizedBox(height: 16),

        Center(
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Text(
              'VS',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Team 2
        _TeamSelector(
          label: 'Team 2',
          selectedTeam: _team2,
          existingTeams: _existingTeams,
          otherTeam: _team1,
          onTeamSelected: (team) => setState(() => _team2 = team),
          onClearTeam: () => setState(() => _team2 = null),
          onCreateTeam: () => _openCreateTeam(2),
        ),
      ],
    );
  }

  Future<void> _openCreateTeam(int teamNumber) async {
    final team = await Navigator.push<Team>(
      context,
      MaterialPageRoute(builder: (_) => const CreateTeamScreen()),
    );
    if (team != null && mounted) {
      setState(() {
        if (teamNumber == 1) {
          _team1 = team;
        } else {
          _team2 = team;
        }
        // Reload teams list
        _loadTeams();
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Step 4: Match Rules
  // ---------------------------------------------------------------------------

  Widget _buildStep4Rules(ThemeData theme) {
    final isTurf = _groundType == GroundType.turf;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Match Rules', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text('Configure the match settings',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 20),

        // Overs
        TextFormField(
          controller: _oversController,
          decoration: const InputDecoration(
            labelText: 'Total Overs',
            hintText: '1 - 50',
            prefixIcon: Icon(Icons.repeat_rounded),
          ),
          keyboardType: TextInputType.number,
          onChanged: (val) {
            final v = int.tryParse(val);
            if (v != null) _totalOvers = v;
          },
        ),
        const SizedBox(height: 16),

        // Players per team - free number input
        _buildTextField(
          theme,
          title: 'Players per Team',
          icon: Icons.group_rounded,
          initialValue: '$_playersPerTeam',
          keyboardType: TextInputType.number,
          hint: 'e.g. 7, 9, 11, 12...',
          onChanged: (val) {
            final v = int.tryParse(val);
            if (v != null && v >= 2 && v <= 30) {
              setState(() => _playersPerTeam = v);
            }
          },
        ),
        const SizedBox(height: 12),

        // Extra runs toggle
        _buildSwitchTile(
          theme,
          title: 'Extra Runs',
          subtitle: 'Wide, No Ball, Leg Bye, Bye',
          icon: Icons.add_circle_outline_rounded,
          value: _extrasEnabled,
          onChanged: (val) => setState(() => _extrasEnabled = val),
        ),

        // Turf-specific options
        if (isTurf) ...[
          _buildSwitchTile(
            theme,
            title: 'Hit Box',
            subtitle: 'Bonus runs for hitting the box',
            icon: Icons.crop_square_rounded,
            value: _hitBoxEnabled,
            onChanged: (val) => setState(() => _hitBoxEnabled = val),
          ),
          _buildSwitchTile(
            theme,
            title: 'Power Over',
            subtitle: 'Designated overs with scoring bonuses',
            icon: Icons.flash_on_rounded,
            value: _powerOverEnabled,
            onChanged: (val) => setState(() => _powerOverEnabled = val),
          ),
          if (_powerOverEnabled)
            Padding(
              padding: const EdgeInsets.only(left: 48),
              child: _buildDropdownTile(
                theme,
                title: 'Power Over Count',
                icon: Icons.looks_one_rounded,
                value: _powerOverCount,
                items: [1, 2],
                onChanged: (val) =>
                    setState(() => _powerOverCount = val!),
              ),
            ),
        ],

        _buildSwitchTile(
          theme,
          title: 'Bowler Over Limit',
          subtitle: 'Restrict maximum overs per bowler',
          icon: Icons.block_rounded,
          value: _bowlerLimitEnabled,
          onChanged: (val) => setState(() => _bowlerLimitEnabled = val),
        ),
        if (_bowlerLimitEnabled)
          Padding(
            padding: const EdgeInsets.only(left: 48, right: 16),
            child: TextFormField(
              controller: _bowlerLimitController,
              decoration: const InputDecoration(
                labelText: 'Max Overs per Bowler',
                hintText: 'e.g. 4',
                prefixIcon: Icon(Icons.sports_rounded),
              ),
              keyboardType: TextInputType.number,
              onChanged: (val) {
                final v = int.tryParse(val);
                if (v != null) _maxOversPerBowler = v;
              },
            ),
          ),

        _buildSwitchTile(
          theme,
          title: 'Last Man Standing',
          subtitle: 'Last batsman can continue batting alone',
          icon: Icons.person_rounded,
          value: _lastManStanding,
          onChanged: (val) => setState(() => _lastManStanding = val),
        ),

        _buildSwitchTile(
          theme,
          title: 'Super Over on Tie',
          subtitle: 'Play a super over if the match ties',
          icon: Icons.sports_score_rounded,
          value: _superOverEnabled,
          onChanged: (val) => setState(() => _superOverEnabled = val),
        ),
      ],
    );
  }

  Widget _buildSwitchTile(
    ThemeData theme, {
    required String title,
    required String subtitle,
    required IconData icon,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: SwitchListTile(
        title: Text(title, style: theme.textTheme.titleSmall),
        subtitle:
            Text(subtitle, style: theme.textTheme.bodySmall),
        secondary: Icon(icon, color: theme.colorScheme.primary),
        value: value,
        onChanged: onChanged,
        shape: RoundedRectangleBorder(
          borderRadius: AppTheme.cardBorderRadius,
        ),
      ),
    );
  }

  Widget _buildDropdownTile<T>(
    ThemeData theme, {
    required String title,
    required IconData icon,
    required T value,
    required List<T> items,
    required ValueChanged<T?> onChanged,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon, color: theme.colorScheme.primary),
        title: Text(title, style: theme.textTheme.titleSmall),
        trailing: DropdownButton<T>(
          value: value,
          underline: const SizedBox.shrink(),
          items: items
              .map((item) => DropdownMenuItem<T>(
                    value: item,
                    child: Text('$item'),
                  ))
              .toList(),
          onChanged: onChanged,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: AppTheme.cardBorderRadius,
        ),
      ),
    );
  }

  Widget _buildTextField(
    ThemeData theme, {
    required String title,
    required IconData icon,
    required String initialValue,
    required TextInputType keyboardType,
    required String hint,
    required ValueChanged<String> onChanged,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon, color: theme.colorScheme.primary),
        title: Text(title, style: theme.textTheme.titleSmall),
        trailing: SizedBox(
          width: 80,
          child: TextFormField(
            initialValue: initialValue,
            keyboardType: keyboardType,
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              hintText: hint,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onChanged: onChanged,
          ),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: AppTheme.cardBorderRadius,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Step 5: Review
  // ---------------------------------------------------------------------------

  Widget _buildStep5Review(ThemeData theme) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Review', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text('Confirm your match settings',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 20),

        _ReviewItem(
            label: 'Match Type',
            value: _matchType == MatchType.random
                ? 'Random Match'
                : 'Tournament Match'),
        if (_selectedTournament != null)
          _ReviewItem(
              label: 'Tournament', value: _selectedTournament!.name),
        _ReviewItem(
            label: 'Ground Type',
            value: _groundType == GroundType.normal
                ? 'Cricket Ground'
                : 'Turf / Box Cricket'),
        _ReviewItem(
            label: 'Team 1', value: _team1?.name ?? 'Not selected'),
        _ReviewItem(
            label: 'Team 2', value: _team2?.name ?? 'Not selected'),
        const Divider(height: 24),
        _ReviewItem(label: 'Total Overs', value: '$_totalOvers'),
        _ReviewItem(
            label: 'Players per Team', value: '$_playersPerTeam'),
        _ReviewItem(
            label: 'Extra Runs', value: _extrasEnabled ? 'ON' : 'OFF'),
        if (_groundType == GroundType.turf) ...[
          _ReviewItem(
              label: 'Hit Box', value: _hitBoxEnabled ? 'ON' : 'OFF'),
          _ReviewItem(
              label: 'Power Over',
              value: _powerOverEnabled
                  ? 'ON ($_powerOverCount)'
                  : 'OFF'),
        ],
        _ReviewItem(
            label: 'Bowler Limit',
            value: _bowlerLimitEnabled
                ? 'ON ($_maxOversPerBowler overs)'
                : 'OFF'),
        _ReviewItem(
            label: 'Last Man Standing',
            value: _lastManStanding ? 'ON' : 'OFF'),
        _ReviewItem(
            label: 'Super Over on Tie',
            value: _superOverEnabled ? 'ON' : 'OFF'),
      ],
    );
  }
}

// =============================================================================
// Supporting Widgets
// =============================================================================

class _SelectionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isSelected;
  final VoidCallback onTap;

  const _SelectionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Material(
      borderRadius: AppTheme.cardBorderRadius,
      clipBehavior: Clip.antiAlias,
      color: isSelected
          ? colorScheme.primary.withValues(alpha: 0.12)
          : theme.cardColor,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: AppTheme.cardBorderRadius,
            border: Border.all(
              color: isSelected
                  ? colorScheme.primary
                  : theme.dividerTheme.color ?? Colors.transparent,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isSelected
                      ? colorScheme.primary.withValues(alpha: 0.15)
                      : colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 28,
                  color: isSelected
                      ? colorScheme.primary
                      : colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(subtitle, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              if (isSelected)
                Icon(Icons.check_circle_rounded,
                    color: colorScheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroundTypeCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _GroundTypeCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Material(
      borderRadius: AppTheme.cardBorderRadius,
      clipBehavior: Clip.antiAlias,
      color: isSelected
          ? colorScheme.primary.withValues(alpha: 0.12)
          : theme.cardColor,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: AppTheme.cardBorderRadius,
            border: Border.all(
              color: isSelected
                  ? colorScheme.primary
                  : theme.dividerTheme.color ?? Colors.transparent,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              // Ground preview
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: isSelected
                      ? colorScheme.primary.withValues(alpha: 0.15)
                      : colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 36,
                  color: isSelected
                      ? colorScheme.primary
                      : colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(subtitle, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              if (isSelected)
                Icon(Icons.check_circle_rounded,
                    color: colorScheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _TeamSelector extends StatelessWidget {
  final String label;
  final Team? selectedTeam;
  final List<Team> existingTeams;
  final Team? otherTeam;
  final ValueChanged<Team> onTeamSelected;
  final VoidCallback onClearTeam;
  final VoidCallback onCreateTeam;

  const _TeamSelector({
    required this.label,
    required this.selectedTeam,
    required this.existingTeams,
    required this.otherTeam,
    required this.onTeamSelected,
    required this.onClearTeam,
    required this.onCreateTeam,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),

            if (selectedTeam != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colorScheme.primary.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor:
                          colorScheme.primary.withValues(alpha: 0.2),
                      child: Text(
                        selectedTeam!.name.isNotEmpty
                            ? selectedTeam!.name[0].toUpperCase()
                            : '?',
                        style: TextStyle(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(selectedTeam!.name,
                              style: theme.textTheme.titleSmall),
                          Text(
                            '${selectedTeam!.squad.length} players',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: onClearTeam,
                      tooltip: 'Change team',
                    ),
                  ],
                ),
              ),
            ] else ...[
              // Team selection dropdown
              if (existingTeams.isNotEmpty)
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(
                    hintText: 'Select a team',
                    prefixIcon: Icon(Icons.group_rounded),
                  ),
                  items: existingTeams
                      .where((t) => t.id != otherTeam?.id)
                      .map((t) => DropdownMenuItem(
                            value: t.id,
                            child: Text(t.name),
                          ))
                      .toList(),
                  onChanged: (teamId) {
                    if (teamId != null) {
                      final team = existingTeams
                          .firstWhere((t) => t.id == teamId);
                      onTeamSelected(team);
                    }
                  },
                ),
              if (existingTeams.isNotEmpty) const SizedBox(height: 8),
              Center(
                child: OutlinedButton.icon(
                  onPressed: onCreateTeam,
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: const Text('Create New Team'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReviewItem extends StatelessWidget {
  final String label;
  final String value;

  const _ReviewItem({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: theme.textTheme.bodyMedium),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}
