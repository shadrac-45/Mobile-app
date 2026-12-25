import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/theme/glass_tokens.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_glass.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';
import 'package:ember_bank/features/auth/auth_models.dart';

class ReceiveMoneyScreen extends ConsumerStatefulWidget {
  const ReceiveMoneyScreen({super.key, this.accountId});

  final String? accountId;

  @override
  ConsumerState<ReceiveMoneyScreen> createState() => _ReceiveMoneyScreenState();
}

class _ReceiveMoneyScreenState extends ConsumerState<ReceiveMoneyScreen> {
  AccountSummary? _account;
  String? _revealedNumber;
  Timer? _remaskTimer;
  int _secondsLeft = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _remaskTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final accts = await ref.read(apiClientProvider).get('/v1/accounts')
          as List<dynamic>;
      if (!mounted) return;
      AccountSummary? match;
      for (final raw in accts) {
        final summary = AccountSummary.fromJson(raw as Map<String, dynamic>);
        if (widget.accountId == null || summary.id == widget.accountId) {
          match = summary;
          break;
        }
      }
      setState(() => _account = match);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reveal() async {
    final acct = _account;
    if (acct == null) return;
    try {
      final data = await ref
          .read(apiClientProvider)
          .post('/v1/accounts/${acct.id}/reveal') as Map<String, dynamic>;
      final full = data['account_number'].toString();
      final seconds = (data['mask_after_seconds'] as num?)?.toInt() ?? 8;
      if (!mounted) return;
      _remaskTimer?.cancel();
      setState(() {
        _revealedNumber = full;
        _secondsLeft = seconds;
      });
      _remaskTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        if (_secondsLeft <= 1) {
          timer.cancel();
          setState(() {
            _revealedNumber = null;
            _secondsLeft = 0;
          });
        } else {
          setState(() => _secondsLeft -= 1);
        }
      });
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.detail)),
        );
      }
    }
  }

  void _hide() {
    _remaskTimer?.cancel();
    setState(() {
      _revealedNumber = null;
      _secondsLeft = 0;
    });
  }

  Future<void> _copyNumber() async {
    final value = _revealedNumber ?? _account?.accountNumberMasked;
    if (value == null) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account details copied to clipboard.')),
      );
    }
  }

  Future<void> _shareDetails() async {
    final profile = ref.read(authControllerProvider).profile;
    final number = _revealedNumber ?? _account?.accountNumberMasked ?? '••••';
    final text =
        'Ember Bank\nName: ${profile?.fullName ?? 'Account holder'}\nAccount: Everyday Account\nNumber: $number';
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Share message copied (ready to paste).'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authControllerProvider).profile;
    final acct = _account;
    final isRevealed = _revealedNumber != null;

    return Scaffold(
      appBar: AppBar(title: const Text('Receive Money')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Account holder',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                profile?.fullName ?? 'Ember Bank Customer',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                acct?.accountName ?? 'Everyday Account',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _revealedNumber ??
                                    acct?.accountNumberMasked ??
                                    '••••',
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.6,
                                ),
                              ),
                              if (isRevealed) ...[
                                const SizedBox(height: 6),
                                Text(
                                  'Auto-hiding in ${_secondsLeft}s for privacy.',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: EmberColors.brandInk,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: isRevealed ? _hide : _reveal,
                              icon: Icon(
                                isRevealed
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                              label: Text(isRevealed ? 'Hide' : 'Reveal'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _copyNumber,
                              icon: const Icon(Icons.copy_outlined),
                              label: const Text('Copy'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _shareDetails,
                        icon: const Icon(Icons.share_outlined),
                        label: const Text('Share Details'),
                      ),
                      const SizedBox(height: 16),
                      EmberGlassSurface(
                        level: GlassLevel.level1,
                        borderRadius: 14,
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          'Your account number stays masked by default and re-masks after 8 seconds for privacy.',
                          style: TextStyle(
                            fontSize: 13,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}
