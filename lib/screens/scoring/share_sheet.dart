import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/match.dart';
import '../../providers/auth_provider.dart';
import '../../providers/lan_provider.dart';
import '../../providers/live_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../utils/join_key.dart';
import '../../widgets/app_sheet.dart';

/// Lets other people watch: anywhere with the match key, or nearby on Wi-Fi.
Future<void> showShareSheet(BuildContext context, CricketMatch match) {
  return showAppSheet<void>(
    context,
    title: 'Let others watch',
    builder: (_) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          AppTheme.gutter, 0, AppTheme.gutter, AppTheme.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Online(match: match),
          const Padding(
              padding: EdgeInsets.symmetric(vertical: 18), child: Divider()),
          _OnWifi(match: match),
        ],
      ),
    ),
  );
}

class _Online extends StatelessWidget {
  const _Online({required this.match});
  final CricketMatch match;

  @override
  Widget build(BuildContext context) {
    final live = context.watch<LiveProvider>();
    final signedIn =
        context.watch<AuthProvider>().status == AuthStatus.signedIn;
    final text = Theme.of(context).textTheme;
    final key = match.joinKey;
    final on = live.isBroadcasting;

    final note = !live.isAvailable
        ? 'Online sharing is not available in this version of the app.'
        : !signedIn
            ? 'Sign in to share this match online.'
            : !on
                ? 'Anyone with this key can watch from anywhere.'
                : live.connection == LiveConnection.live
                    ? 'Live now. ${live.viewerCount} watching.'
                    : 'Waiting for a signal. The score is sent as soon as '
                        'there is one.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Online', style: text.titleMedium),
        const SizedBox(height: 4),
        Text(note, style: text.bodySmall),
        if (live.isAvailable && signedIn && key != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
            decoration: BoxDecoration(
              color: AppColors.primaryTint,
              borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SelectableText(
                JoinKey.format(key),
                style: text.headlineMedium
                    ?.copyWith(color: AppColors.primary, letterSpacing: 2),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (!on)
            FilledButton(
              onPressed: () => live.startBroadcast(match),
              child: const Text('Start sharing'),
            )
          else ...[
            FilledButton(
              onPressed: () => SharePlus.instance.share(ShareParams(
                text: 'Watch ${match.team1.name} v ${match.team2.name} live '
                    'on CricScores. Match key: ${JoinKey.formatCompact(key)}',
              )),
              child: const Text('Send the key'),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () async {
                      await Clipboard.setData(
                          ClipboardData(text: JoinKey.formatCompact(key)));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Key copied')));
                      }
                    },
                    child: const Text('Copy key'),
                  ),
                ),
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(
                        foregroundColor: AppColors.wicket),
                    onPressed: live.stopBroadcast,
                    child: const Text('Stop sharing'),
                  ),
                ),
              ],
            ),
          ],
        ],
        if (live.errorMessage != null) ...[
          const SizedBox(height: 8),
          Text(live.errorMessage!,
              style: text.bodySmall?.copyWith(color: AppColors.wicket)),
        ],
      ],
    );
  }
}

class _OnWifi extends StatelessWidget {
  const _OnWifi({required this.match});
  final CricketMatch match;

  @override
  Widget build(BuildContext context) {
    final lan = context.watch<LanProvider>();
    final text = Theme.of(context).textTheme;
    final waiting = lan.pendingTransferClientId != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Same Wi-Fi', style: text.titleMedium),
        const SizedBox(height: 4),
        Text(
          lan.isHosting
              ? 'Sharing nearby. ${lan.viewerCount} watching.'
              : 'Works at the ground with no internet. Others open Watch live '
                  'and look for a match nearby.',
          style: text.bodySmall,
        ),
        const SizedBox(height: 12),
        if (!lan.isHosting)
          OutlinedButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              try {
                await lan.startSharing();
                lan.broadcastUpdate(match);
              } catch (_) {
                messenger.showSnackBar(const SnackBar(
                    content: Text('Connect to Wi-Fi or a hotspot first.')));
              }
            },
            child: const Text('Share on this Wi-Fi'),
          )
        else ...[
          if (waiting)
            Row(
              children: [
                Expanded(
                    child: Text('Waiting for them to accept...',
                        style: text.bodyMedium)),
                TextButton(
                    onPressed: lan.cancelPendingTransfer,
                    child: const Text('Cancel')),
              ],
            )
          else if (lan.connectedClients.isNotEmpty &&
              !lan.hasTransferredControl) ...[
            Text('Hand scoring to', style: text.titleSmall),
            for (final (i, c) in lan.connectedClients.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_name(c.name, i)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => lan.requestTransfer(c.id, label: _name(c.name, i)),
              ),
          ],
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.wicket),
            onPressed: lan.stopSharing,
            child: const Text('Stop Wi-Fi sharing'),
          ),
        ],
      ],
    );
  }

  static String _name(String? name, int i) =>
      (name ?? '').trim().isEmpty ? 'Phone ${i + 1}' : name!;
}
