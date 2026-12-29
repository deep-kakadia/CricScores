import 'package:flutter/material.dart';

import '../models/player.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Every bottom sheet in the app: same handle, title and padding.
///
/// With [mustAnswer] the sheet cannot be swiped or backed away by accident;
/// it must then offer its own way out.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required WidgetBuilder builder,
  bool mustAnswer = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    isDismissible: !mustAnswer,
    enableDrag: !mustAnswer,
    useSafeArea: true,
    builder: (ctx) {
      final text = Theme.of(ctx).textTheme;
      return PopScope(
        canPop: !mustAnswer,
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.85),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(top: 10, bottom: 14),
                      decoration: BoxDecoration(
                        color: AppColors.outline,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                        AppTheme.gutter, 0, AppTheme.gutter, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: text.titleLarge),
                        if (subtitle != null) ...[
                          const SizedBox(height: 4),
                          Text(subtitle, style: text.bodySmall),
                        ],
                      ],
                    ),
                  ),
                  Flexible(child: builder(ctx)),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// What a sheet that must be answered can come back with besides a choice.
enum SheetExit { undo, leave }

/// Pick one player. Returns a [Player], or a [SheetExit] if that was offered.
Future<Object?> pickPlayer(
  BuildContext context, {
  required String title,
  String? subtitle,
  required List<Player> players,
  String? suggestedId,
  String? Function(Player)? detail,
  String? Function(Player)? blockedBecause,
  bool mustAnswer = false,
  SheetExit? exit,
}) {
  int rank(Player p) => blockedBecause?.call(p) != null
      ? 2
      : p.id == suggestedId
          ? 0
          : 1;
  // Keep the team's own order within each group.
  final indexed = players.indexed.toList()
    ..sort((a, b) {
      final r = rank(a.$2).compareTo(rank(b.$2));
      return r != 0 ? r : a.$1.compareTo(b.$1);
    });

  return showAppSheet<Object>(
    context,
    title: title,
    subtitle: subtitle,
    mustAnswer: mustAnswer,
    builder: (ctx) {
      final text = Theme.of(ctx).textTheme;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: indexed.length,
              separatorBuilder: (_, __) => const Divider(
                  indent: AppTheme.gutter, endIndent: AppTheme.gutter),
              itemBuilder: (_, i) {
                final p = indexed[i].$2;
                final blocked = blockedBecause?.call(p);
                return ListTile(
                  enabled: blocked == null,
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.gutter, vertical: 2),
                  title: Text(p.name),
                  subtitle: p.id == suggestedId && blocked == null
                      ? Text('Suggested',
                          style: text.bodySmall
                              ?.copyWith(color: AppColors.primary))
                      : null,
                  trailing: Text(blocked ?? detail?.call(p) ?? '',
                      style: text.bodySmall),
                  onTap: () => Navigator.pop(ctx, p),
                );
              },
            ),
          ),
          if (exit != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: TextButton(
                onPressed: () => Navigator.pop(ctx, exit),
                child: Text(
                    exit == SheetExit.undo ? 'Undo last ball' : 'Not now'),
              ),
            )
          else
            const SizedBox(height: 12),
        ],
      );
    },
  );
}

/// A yes/no question. Returns true only for yes.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String yes,
  String no = 'Cancel',
  bool destructive = false,
}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false), child: Text(no)),
        FilledButton(
          style: destructive ? destructiveButton() : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return answer ?? false;
}

ButtonStyle destructiveButton() => FilledButton.styleFrom(
      backgroundColor: AppColors.wicket,
      foregroundColor: AppColors.onWicket,
    );
