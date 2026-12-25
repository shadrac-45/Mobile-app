import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ember_bank/core/config/app_config.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_glass.dart';

/// Shared dialog for viewing, testing, resetting, and saving the backend URL.
Future<void> showServerUrlDialog(BuildContext context, WidgetRef ref) async {
  final storage = ref.read(tokenStorageProvider);
  final api = ref.read(apiClientProvider);
  final current = await api.getBaseUrl();
  if (!context.mounted) return;

  final ctrl = TextEditingController(text: current);
  String? statusText;
  bool statusOk = false;
  bool testing = false;

  final action = await showEmberGlassDialog<({bool reset, String url})>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        Future<void> runTest() async {
          final normalized = AppConfig.normalizeBaseUrl(ctrl.text);
          if (normalized.isEmpty) {
            setDialogState(() {
              statusOk = false;
              statusText = 'Enter a server URL first.';
            });
            return;
          }
          setDialogState(() {
            testing = true;
            statusText = null;
          });
          final ok = await api.probeHealth(normalized);
          if (!ctx.mounted) return;
          setDialogState(() {
            testing = false;
            statusOk = ok;
            statusText = ok
                ? 'Connected to Ember Bank API ($normalized).'
                : 'Could not reach Ember Bank API at $normalized.';
          });
        }

        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Backend Server URL',
                style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('server-url-input'),
                controller: ctrl,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: const InputDecoration(
                  hintText: 'http://192.168.x.x:8000',
                  helperText:
                      'Wi-Fi: http://<PC-IP>:8000 · USB: 127.0.0.1:8000 · Emulator: 10.0.2.2:8000',
                  helperMaxLines: 2,
                ),
              ),
              if (statusText != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: statusOk ? EmberColors.successBg : EmberColors.failedBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    statusText!,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: statusOk
                          ? EmberColors.successInk
                          : EmberColors.failedInk,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: testing ? null : () => Navigator.pop(ctx),
                    child: const Text('Cancel'),
                  ),
                  OutlinedButton(
                    onPressed: testing ? null : runTest,
                    child: testing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Test'),
                  ),
                  TextButton(
                    onPressed: testing
                        ? null
                        : () => Navigator.pop(ctx, (reset: true, url: '')),
                    child: const Text('Auto'),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(84, 44),
                    ),
                    onPressed: testing
                        ? null
                        : () => Navigator.pop(
                              ctx,
                              (
                                reset: false,
                                url: AppConfig.normalizeBaseUrl(ctrl.text),
                              ),
                            ),
                    child: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    ),
  );
  ctrl.dispose();

  if (action == null) return;
  if (action.reset || action.url.isEmpty) {
    await storage.saveCustomApiBaseUrl('');
    api.resetBaseUrlCache();
    final found = await api.discoverReachableBaseUrl();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            found != null
                ? 'Auto-detected server: $found'
                : 'Reset to auto-detect (no reachable server found yet).',
          ),
        ),
      );
    }
    return;
  }

  await storage.saveCustomApiBaseUrl(action.url);
  api.resetBaseUrlCache();
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Server URL set to ${action.url}')),
    );
  }
}
