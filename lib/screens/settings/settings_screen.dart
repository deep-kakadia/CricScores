import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../providers/auth_provider.dart';
import '../../providers/match_provider.dart';
import '../../providers/tournament_provider.dart';
import '../../services/backup_service.dart';
import '../../services/update_service.dart';
import '../../theme/app_colors.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final file = await BackupService.export();
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'CricScores backup',
        ),
      );
    } catch (e) {
      _snack('Backup failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: false,
    );
    final path = picked?.files.single.path;
    if (path == null || !mounted) return;

    final file = File(path);

    // Show what is in the file BEFORE replacing anything — restoring wipes
    // everything currently stored, and that must never be a surprise.
    BackupSummary summary;
    try {
      summary = await BackupService.inspect(file);
    } on BackupException catch (e) {
      _snack(e.message);
      return;
    } catch (e) {
      _snack('Could not read that file: $e');
      return;
    }
    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore this backup?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(summary.description),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.wicket.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Everything currently on this phone — all matches, teams and '
                'player stats — will be deleted and replaced. This cannot be '
                'undone.',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.wicket),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Replace everything'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await BackupService.restore(file);
      if (!mounted) return;
      // Reload providers so the UI reflects the restored data immediately.
      await context.read<MatchProvider>().loadAllMatches();
      if (!mounted) return;
      await context.read<TournamentProvider>().loadAllTournaments();
      if (!mounted) return;
      _snack('Backup restored.');
    } on BackupException catch (e) {
      _snack(e.message);
    } catch (e) {
      _snack('Restore failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkUpdates() async {
    setState(() => _busy = true);
    try {
      final result = await UpdateService.check();
      if (!mounted) return;
      switch (result.status) {
        case UpdateStatus.upToDate:
          _snack('You are on the latest version (${result.currentVersion}).');
          break;
        case UpdateStatus.unavailable:
          _snack(result.message ?? 'Could not check for updates.');
          break;
        case UpdateStatus.available:
          await _showUpdateDialog(result);
          break;
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showUpdateDialog(UpdateResult result) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Version ${result.latestVersion} available'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('You have ${result.currentVersion}.'),
              if (result.notes != null && result.notes!.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(result.notes!),
              ],
              const SizedBox(height: 12),
              const Text(
                'The download opens in your browser. Android will ask you to '
                'allow installing from there.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              UpdateService.openDownload(result);
            },
            child: const Text('Download'),
          ),
        ],
      ),
    );
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final matchProvider = context.watch<MatchProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              if (auth.status == AuthStatus.signedIn) ...[
                _SectionHeader('Account'),
                ListTile(
                  leading: const Icon(Icons.person_outline_rounded),
                  title: Text(auth.greetingName),
                  subtitle: Text('@${auth.user?.username ?? ''}'),
                ),
                ListTile(
                  leading: const Icon(Icons.logout_rounded),
                  title: const Text('Sign out'),
                  onTap: () => context.read<AuthProvider>().signOut(),
                ),
              ],

              _SectionHeader('Appearance'),
              SwitchListTile(
                secondary: Icon(
                  matchProvider.isDarkMode
                      ? Icons.dark_mode_rounded
                      : Icons.light_mode_rounded,
                ),
                title: const Text('Dark mode'),
                value: matchProvider.isDarkMode,
                onChanged: (_) => matchProvider.toggleTheme(),
              ),

              _SectionHeader('Your data'),
              ListTile(
                leading: const Icon(Icons.query_stats_rounded),
                title: const Text('Ask about your stats'),
                subtitle: const Text('Top scorers, best bowlers, comparisons'),
                onTap: () => Navigator.pushNamed(context, '/chatbot'),
              ),
              ListTile(
                leading: const Icon(Icons.backup_rounded),
                title: const Text('Back up everything'),
                subtitle: const Text(
                  'Save all matches, teams and stats to a file you can keep',
                ),
                onTap: _busy ? null : _export,
              ),
              ListTile(
                leading: const Icon(Icons.restore_rounded),
                title: const Text('Restore from a backup'),
                subtitle: const Text('Replaces everything on this phone'),
                onTap: _busy ? null : _restore,
              ),

              _SectionHeader('About'),
              ListTile(
                leading: const Icon(Icons.system_update_rounded),
                title: const Text('Check for updates'),
                subtitle: Text('Version ${UpdateService.currentVersion}'),
                onTap: _busy ? null : _checkUpdates,
              ),
              const ListTile(
                leading: Icon(Icons.info_outline_rounded),
                title: Text('CricScores'),
                subtitle: Text(
                  'Cricket scoring that works without a signal. '
                  'Matches are saved on this phone.',
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
          if (_busy)
            const ColoredBox(
              color: Colors.black38,
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleMedium,
      ),
    );
  }
}
