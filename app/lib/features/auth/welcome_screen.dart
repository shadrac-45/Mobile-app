import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_brand_widgets.dart';
import 'package:ember_bank/core/widgets/server_url_dialog.dart';

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  Future<void> _editServerUrl() => showServerUrlDialog(context, ref);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inkColor = isDark ? EmberColors.darkInk : EmberColors.brandNavy;
    final subColor = isDark ? EmberColors.darkInk2 : EmberColors.lightInk2;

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
