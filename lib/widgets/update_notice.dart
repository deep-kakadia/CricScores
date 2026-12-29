import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/update_service.dart';

/// Tells people a newer version is out. The app is not on the Play Store, so
/// nothing else would.
///
/// Looks once each time the app is opened, and shows nothing when there is no
/// internet or nothing new. "Later" hides that version for good; the next
/// version shows again.
class UpdateNotice extends StatefulWidget {
  const UpdateNotice({
    super.key,
    this.check = UpdateService.check,
    this.download = UpdateService.openDownload,
  });

  final Future<UpdateResult> Function() check;
  final Future<void> Function(UpdateResult) download;

  @override
  State<UpdateNotice> createState() => _UpdateNoticeState();
}

class _UpdateNoticeState extends State<UpdateNotice> {
  static const _hiddenKey = 'update_hidden_version';
  UpdateResult? _update;

  @override
  void initState() {
    super.initState();
    _look();
  }

  Future<void> _look() async {
    final result = await widget.check();
    if (result.status != UpdateStatus.available) return;
    String? hidden;
    try {
      hidden = (await SharedPreferences.getInstance()).getString(_hiddenKey);
    } catch (_) {
      // Not being able to read the choice is no reason to hide an update.
    }
    if (!mounted || hidden == result.latestVersion) return;
    setState(() => _update = result);
  }

  Future<void> _later() async {
    final version = _update?.latestVersion;
    setState(() => _update = null);
    if (version == null) return;
    try {
      await (await SharedPreferences.getInstance())
          .setString(_hiddenKey, version);
    } catch (e) {
      debugPrint('Choice not saved: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final update = _update;
    if (update == null) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('New version available', style: text.titleMedium),
              const SizedBox(height: 2),
              Text(
                'Version ${update.latestVersion} is ready. '
                'Your matches and teams stay on this phone.',
                style: text.bodySmall,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                        onPressed: _later, child: const Text('Later')),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => widget.download(update),
                      child: const Text('Update'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
