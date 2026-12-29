import 'package:flutter/material.dart';

import '../../database/database_helper.dart';
import '../../models/player.dart';
import '../../models/team.dart';
import '../../theme/app_colors.dart';

/// Screen for creating a new team or editing an existing one.
///
/// When [initialTeam] is provided the screen opens in edit mode.
/// On save the team is persisted via [DatabaseHelper] and popped back with the
/// saved [Team] as the navigation result.
class CreateTeamScreen extends StatefulWidget {
  final Team? initialTeam;

  const CreateTeamScreen({super.key, this.initialTeam});

  @override
  State<CreateTeamScreen> createState() => _CreateTeamScreenState();
}

class _CreateTeamScreenState extends State<CreateTeamScreen> {
  final _formKey = GlobalKey<FormState>();
  final _teamNameController = TextEditingController();
  final _db = DatabaseHelper.instance;

  final List<TextEditingController> _playerControllers = [];

  /// The saved player each box started with, when editing a team.
  final Map<TextEditingController, Player> _existing = {};
  List<Team> _existingTeams = [];
  bool _showExistingTeams = false;
  bool _isSaving = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialTeam != null) {
      _teamNameController.text = widget.initialTeam!.name;
      for (final player in widget.initialTeam!.squad) {
        final box = TextEditingController(text: player.name);
        _playerControllers.add(box);
        _existing[box] = player;
      }
    } else {
      // Start with 5 empty player fields
      for (int i = 0; i < 5; i++) {
        _playerControllers.add(TextEditingController());
      }
    }
    _loadExistingTeams();
  }

  Future<void> _loadExistingTeams() async {
    final teams = await _db.getAllTeams();
    if (mounted) {
      setState(() {
        _existingTeams = teams;
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _teamNameController.dispose();
    for (final c in _playerControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _addPlayerField() {
    if (_playerControllers.length >= 18) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maximum 18 players per team')),
      );
      return;
    }
    setState(() {
      _playerControllers.add(TextEditingController());
    });
  }

  void _removePlayerField(int index) {
    if (_playerControllers.length <= 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Minimum 5 players required')),
      );
      return;
    }
    setState(() {
      _existing.remove(_playerControllers[index]);
      _playerControllers[index].dispose();
      _playerControllers.removeAt(index);
    });
  }

  Future<void> _saveTeam() async {
    if (!_formKey.currentState!.validate()) return;

    // Collect non-empty player names
    final playerNames = _playerControllers
        .map((c) => c.text.trim())
        .where((name) => name.isNotEmpty)
        .toList();

    if (playerNames.length < 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Please add at least 5 players with names')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final teamName = _teamNameController.text.trim();

      if (widget.initialTeam != null) {
        // Edit mode - update existing team
        final team = widget.initialTeam!;
        team.name = teamName;
        // Keep each player's identity, so their past matches and career
        // figures stay with them, even if the name was corrected.
        team.squad = [
          for (final c in _playerControllers)
            if (c.text.trim().isNotEmpty)
              (_existing[c] ?? Player(name: c.text.trim(), teamId: team.id))
                ..name = c.text.trim(),
        ];
        final kept = {for (final p in team.squad) p.id};
        team.playingXI =
            team.playingXI.where((p) => kept.contains(p.id)).toList();
        if (!kept.contains(team.twelfthMan?.id)) team.twelfthMan = null;
        team.bench = team.bench?.where((p) => kept.contains(p.id)).toList();
        await _db.updateTeam(team);
        if (mounted) Navigator.pop(context, team);
      } else {
        // Create new team
        final team = Team(name: teamName);
        team.squad = playerNames
            .map((name) => Player(name: name, teamId: team.id))
            .toList();
        await _db.insertTeam(team);
        if (mounted) Navigator.pop(context, team);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving team: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _editTeam(Team team) {
    Navigator.push<Team>(
      context,
      MaterialPageRoute(
        builder: (_) => CreateTeamScreen(initialTeam: team),
      ),
    ).then((updatedTeam) {
      if (updatedTeam != null) {
        _loadExistingTeams();
      }
    });
  }

  void _selectTeam(Team team) {
    Navigator.pop(context, team);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.initialTeam != null ? 'Edit Team' : 'Create Team',
        ),
        actions: [
          if (widget.initialTeam == null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              onPressed: () =>
                  setState(() => _showExistingTeams = !_showExistingTeams),
              child: Text(_showExistingTeams ? 'New team' : 'My teams'),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: _showExistingTeams
          ? _buildExistingTeamsList(theme, isDark)
          : _buildCreateForm(theme, isDark),
    );
  }

  Widget _buildExistingTeamsList(ThemeData theme, bool isDark) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_existingTeams.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.group_off_rounded,
              size: 64,
              color: theme.colorScheme.primary.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              'No teams saved yet',
              style: theme.textTheme.titleMedium?.copyWith(
                color:
                    theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () =>
                  setState(() => _showExistingTeams = false),
              child: const Text('Create New Team'),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _existingTeams.length,
      itemBuilder: (context, index) {
        final team = _existingTeams[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: CircleAvatar(
              backgroundColor:
                  theme.colorScheme.primary.withValues(alpha: 0.15),
              child: Text(
                team.name.isNotEmpty ? team.name[0].toUpperCase() : '?',
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Text(team.name, style: theme.textTheme.titleSmall),
            subtitle: Text(
              '${team.squad.length} players',
              style: theme.textTheme.bodySmall,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.edit_rounded, size: 20),
                  tooltip: 'Edit',
                  onPressed: () => _editTeam(team),
                ),
                const SizedBox(width: 4),
                ElevatedButton(
                  onPressed: () => _selectTeam(team),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    textStyle: const TextStyle(fontSize: 13),
                  ),
                  child: const Text('Select'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCreateForm(ThemeData theme, bool isDark) {
    return Form(
      key: _formKey,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Team Name Field
                TextFormField(
                  controller: _teamNameController,
                  decoration: const InputDecoration(
                    labelText: 'Team Name',
                    hintText: 'Enter team name',
                    prefixIcon: Icon(Icons.group_rounded),
                  ),
                  textCapitalization: TextCapitalization.words,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter a team name';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),

                // Players Header
                Row(
                  children: [
                    Icon(Icons.person_rounded,
                        size: 20, color: theme.colorScheme.primary),
                    const SizedBox(width: 8),
                    Text('Players', style: theme.textTheme.titleMedium),
                    const Spacer(),
                    Text(
                      '${_playerControllers.length}/18',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Minimum 5, maximum 18 players',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),

                // Player Fields
                ...List.generate(_playerControllers.length, (index) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        // Player number
                        SizedBox(
                          width: 28,
                          child: Text(
                            '${index + 1}.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                        // Name field
                        Expanded(
                          child: TextFormField(
                            controller: _playerControllers[index],
                            decoration: InputDecoration(
                              hintText: 'Player ${index + 1} name',
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                              isDense: true,
                            ),
                            textCapitalization: TextCapitalization.words,
                          ),
                        ),
                        // Remove button
                        IconButton(
                          icon: Icon(
                            Icons.remove_circle_outline_rounded,
                            color: _playerControllers.length > 5
                                ? AppColors.error
                                : theme.disabledColor,
                            size: 22,
                          ),
                          onPressed: _playerControllers.length > 5
                              ? () => _removePlayerField(index)
                              : null,
                          tooltip: 'Remove player',
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  );
                }),

                const SizedBox(height: 8),

                // Add Player Button
                OutlinedButton.icon(
                  onPressed:
                      _playerControllers.length < 18 ? _addPlayerField : null,
                  icon: const Icon(Icons.person_add_rounded, size: 20),
                  label: const Text('Add Player'),
                ),
              ],
            ),
          ),

          // Save Team Button
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _saveTeam,
                child: _isSaving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : Text(widget.initialTeam != null
                        ? 'Update Team'
                        : 'Save Team'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
