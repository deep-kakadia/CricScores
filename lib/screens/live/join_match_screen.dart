import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/live_provider.dart';
import '../../theme/app_colors.dart';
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
        child: LayoutBuilder(
          builder: (context, constraints) {
            final pad = constraints.maxWidth < 360 ? 20.0 : 28.0;
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(pad, 24, pad, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.podcasts_rounded,
                      size: 56,
                      color: AppColors.primary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Enter the match key',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Ask the scorer for the 8-character key shown on their '
                      'match screen.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 28),

                    if (!live.isAvailable)
                      const _Notice(
                        icon: Icons.cloud_off_rounded,
                        text:
                            'Live viewing is not set up in this build of the '
                            'app. Matches can still be scored offline.',
                      )
                    else if (needsAccount)
                      const _Notice(
                        icon: Icons.lock_outline_rounded,
                        text:
                            'Sign in to watch a live match. Your account also '
                            'lets the scorer see who is watching.',
                      )
                    else ...[
                      JoinKeyField(
                        autofocus: true,
                        enabled: !_joining,
                        errorText: _error,
                        onChanged: (value) {
                          setState(() {
                            _key = value;
                            if (_error != null) _error = null;
                          });
                        },
                        onCompleted: (_) => _join(),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        height: 52,
                        child: FilledButton(
                          onPressed: _joining ? null : _join,
                          child: _joining
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Watch match'),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'The key is not case sensitive. The letters I, L and O '
                        'are never used, so those are the digits 1 and 0.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.warning),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}
