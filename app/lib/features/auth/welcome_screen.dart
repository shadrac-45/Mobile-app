import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nova_bank/core/providers.dart';
import 'package:nova_bank/core/theme/nova_theme.dart';
import 'package:nova_bank/core/widgets/ember_brand_widgets.dart';
import 'package:nova_bank/core/widgets/ember_glass.dart';

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  Future<void> _editServerUrl() async {
    final storage = ref.read(tokenStorageProvider);
    final api = ref.read(apiClientProvider);
    final current = await api.getBaseUrl();
    if (!mounted) return;
    final ctrl = TextEditingController(text: current);
    final saved = await showEmberGlassDialog<String>(
      context: context,
      builder: (ctx) => Padding(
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
              controller: ctrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                hintText: 'http://127.0.0.1:8000',
                helperText: 'USB: 127.0.0.1:8000 · Emulator: 10.0.2.2:8000',
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(84, 44)),
                  onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (saved != null) {
      await storage.saveCustomApiBaseUrl(saved);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Server URL set to $saved')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inkColor = isDark ? NovaColors.darkInk : NovaColors.brandNavy;
    final subColor = isDark ? NovaColors.darkInk2 : NovaColors.lightInk2;

    return EmberWaveAuthScaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: 'Server URL',
            icon: Icon(Icons.dns_outlined, color: inkColor),
            onPressed: _editServerUrl,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Spacer(),
            const EmberBrandHeader(markHeight: 92, wordmarkSize: 36),
            const SizedBox(height: 18),
            Text(
              'Clear, everyday banking built around you.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: subColor,
                  ),
            ),
            const Spacer(),
            EmberGradientButton(
              onPressed: () => context.push('/sign-in'),
              child: const Text('Sign in'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => context.push('/register'),
              child: const Text('Create account'),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
