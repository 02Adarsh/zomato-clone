import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models/app_update.dart';
import '../../state/update_provider.dart';
import 'common.dart';

/// Shows a non-blocking update dialog when a newer release is available.
/// The dialog itself owns the download/install progress and error state.
class UpdatePrompt extends StatefulWidget {
  const UpdatePrompt({super.key, required this.child});
  final Widget child;

  @override
  State<UpdatePrompt> createState() => _UpdatePromptState();
}

class _UpdatePromptState extends State<UpdatePrompt> {
  AppUpdateInfo? _shownFor;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowUpdate());
  }

  @override
  Widget build(BuildContext context) {
    // Watch the provider so a newly arrived update is shown without a reload.
    context.watch<UpdateProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowUpdate());
    return widget.child;
  }

  void _maybeShowUpdate() {
    if (!mounted || _dialogOpen) return;
    final update = context.read<UpdateProvider>().availableUpdate;
    if (update == null || identical(update, _shownFor)) return;
    _shownFor = update;
    _dialogOpen = true;
    showDialog<void>(
      context: context,
      barrierDismissible: !update.mandatory,
      builder: (dialogContext) => Consumer<UpdateProvider>(
        builder: (context, provider, _) {
          final current = provider.availableUpdate ?? update;
          return AlertDialog(
            title: const Text('A new Zomato version is available'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Version ${current.version} · build ${current.buildNumber}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (current.notes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(current.notes),
                ],
                if (provider.installing) ...[
                  const SizedBox(height: 18),
                  LinearProgressIndicator(value: provider.downloadProgress),
                  const SizedBox(height: 6),
                  Text(
                      'Downloading… ${(provider.downloadProgress * 100).round()}%'),
                ],
                if (provider.error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    provider.error!,
                    style: const TextStyle(color: Colors.red, height: 1.35),
                  ),
                ],
                if (provider.message != null) ...[
                  const SizedBox(height: 12),
                  Text(provider.message!),
                ],
              ],
            ),
            actions: [
              if (!current.mandatory && !provider.installing)
                TextButton(
                  onPressed: () {
                    provider.dismissUpdate();
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Not now'),
                ),
              if (provider.message != null && !provider.installing)
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Done'),
                )
              else
                ElevatedButton.icon(
                  onPressed: provider.installing
                      ? null
                      : () async {
                          await provider.installUpdate();
                          if (provider.message != null &&
                              dialogContext.mounted) {
                            Navigator.pop(dialogContext);
                            AppSnack.show(
                                context, provider.message ?? 'Update ready');
                          }
                        },
                  icon: const Icon(Icons.download_rounded),
                  label: Text(provider.installing
                      ? 'Downloading…'
                      : 'Download & install'),
                ),
            ],
          );
        },
      ),
    ).whenComplete(() => _dialogOpen = false);
  }
}
