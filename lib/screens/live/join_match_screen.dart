import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/live_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/join_key.dart';
import '../../widgets/join_key_field.dart';
import 'live_viewer_screen.dart';

/// Enter a match key to watch a live match from anywhere.
class JoinMatchScreen extends StatefulWidget {
  const JoinMatchScreen({super.key});

  @override
  State<JoinMatchScreen> createState() => _JoinMatchScreenState();
}

class _JoinMatchScreenState extends State<JoinMatchScreen> {
  String _key = '';
  String? _error;
  bool _joining = false;

  Future<void> _join() async {
    FocusScope.of(context).unfocus();

    final problem = JoinKey.validationError(_key);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    setState(() {
      _joining = true;
      _error = null;
    });

    final live = context.read<LiveProvider>();
    final ok = await live.watchByKey(_key);
    if (!mounted) return;

    setState(() => _joining = false);

    if (!ok) {
      setState(() => _error = live.errorMessage ?? 'Could not join.');
      return;
    }

    HapticFeedback.lightImpact();
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const LiveViewerScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final live = context.watch<LiveProvider>();
    final auth = context.watch<AuthProvider>();

    final needsAccount =
        live.isAvailable && auth.status != AuthStatus.signedIn;

    return Scaffold(
      appBar: AppBar(title: const Text('Watch live')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppTheme.gutter),
          children: [
            Text('Enter the match key', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 6),
            Text('The scorer finds it under Share on their phone.',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: 24),
            if (!live.isAvailable)
              const _Notice('Watching online is not available in this version '
                  'of the app.')
            else if (needsAccount) ...[
              const _Notice('Sign in to watch a match online.'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.pushNamed(context, '/login'),
                child: const Text('Sign in'),
              ),
            ] else ...[
              JoinKeyField(
                autofocus: true,
                enabled: !_joining,
                errorText: _error,
                onChanged: (value) => setState(() {
                  _key = value;
                  _error = null;
                }),
                onCompleted: (_) => _join(),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _joining ? null : _join,
                child: Text(_joining ? 'Joining...' : 'Watch match'),
              ),
            ],
            const SizedBox(height: 28),
            Card(
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                title: const Text('No internet at the ground?'),
                subtitle: const Text('Find a match on the same Wi-Fi'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.pushNamed(context, '/join-live'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primaryTint,
        borderRadius: AppTheme.buttonBorderRadius,
      ),
      child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
    );
  }
}
