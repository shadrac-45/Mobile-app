import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nova_bank/core/formatters/money_formatter.dart';
import 'package:nova_bank/core/network/api_client.dart';
import 'package:nova_bank/core/providers.dart';
import 'package:nova_bank/core/theme/nova_theme.dart';
import 'package:nova_bank/features/auth/auth_controller.dart';
import 'package:nova_bank/features/auth/auth_models.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  AccountSummary? _account;
  List<Map<String, dynamic>> _recent = [];
  bool _loading = true;
  bool _hideBalance = false;
  String? _revealedNumber;
  Timer? _remaskTimer;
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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      final accts = await api.get('/v1/accounts') as List<dynamic>;
      final txs = await api.get(
        '/v1/transactions',
        queryParameters: {'limit': 5},
      ) as Map<String, dynamic>;
      if (!mounted) return;
      final profile = ref.read(authControllerProvider).profile;
      setState(() {
        _account = accts.isNotEmpty
            ? AccountSummary.fromJson(accts.first as Map<String, dynamic>)
            : null;
        _recent = ((txs['items'] as List<dynamic>?) ?? [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        _hideBalance = profile?.preferences.hideBalanceOnSignin ?? false;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _revealAccountNumber() async {
    final acct = _account;
    if (acct == null) return;
    if (_revealedNumber != null) {
      _remaskTimer?.cancel();
      setState(() => _revealedNumber = null);
      return;
    }
    try {
      final data = await ref
          .read(apiClientProvider)
          .post('/v1/accounts/${acct.id}/reveal') as Map<String, dynamic>;
      final full = data['account_number'].toString();
      final seconds = (data['mask_after_seconds'] as num?)?.toInt() ?? 8;
      if (!mounted) return;
      setState(() => _revealedNumber = full);
      _remaskTimer?.cancel();
      _remaskTimer = Timer(Duration(seconds: seconds), () {
        if (mounted) setState(() => _revealedNumber = null);
      });
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.detail)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authControllerProvider).profile;
    final acct = _account;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Hello, ${profile?.firstName ?? 'there'}',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            Text(
              'Nova Bank · Demo Account',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: NovaColors.failedBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: NovaColors.failedInk),
                  ),
                ),
              ),
            // Hero Everyday Account Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFB03A0A), Color(0xFF702006)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: NovaColors.brand.withValues(alpha: 0.25),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: _loading && acct == null
                  ? const SizedBox(
                      height: 110,
                      child: Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              acct?.accountName ?? 'Everyday Account',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (acct != null) StatusBadge(status: acct.status),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _hideBalance
                                    ? 'GH₵ ••••••'
                                    : formatPesewas(
                                        acct?.availableBalancePesewas ?? 0,
                                      ),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 30,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () => setState(
                                () => _hideBalance = !_hideBalance,
                              ),
                              icon: Icon(
                                _hideBalance
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        if ((acct?.activeHoldsPesewas ?? 0) > 0)
                          Text(
                            'Pending holds: ${formatPesewas(acct!.activeHoldsPesewas)}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _revealedNumber ??
                                  acct?.accountNumberMasked ??
                                  '••••',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.4,
                              ),
                            ),
                            TextButton.icon(
                              onPressed: _revealAccountNumber,
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white,
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.16),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                              ),
                              icon: Icon(
                                _revealedNumber != null
                                    ? Icons.lock_outline
                                    : Icons.remove_red_eye_outlined,
                                size: 16,
                              ),
                              label: Text(
                                _revealedNumber != null ? 'Mask' : 'Reveal',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 18),
            // Quick Actions
            Row(
              children: [
                Expanded(
                  child: _QuickAction(
                    icon: Icons.send_rounded,
                    label: 'Transfer',
                    onTap: () => context
                        .push('/transfer', extra: acct?.id)
                        .then((_) => _load()),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickAction(
                    icon: Icons.receipt_rounded,
                    label: 'Pay Bill',
                    onTap: () => context
                        .push('/bills', extra: acct?.id)
                        .then((_) => _load()),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickAction(
                    icon: Icons.phone_android_rounded,
                    label: 'Airtime',
                    onTap: () => context
                        .push('/airtime', extra: acct?.id)
                        .then((_) => _load()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Recent Activity',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_recent.isEmpty && !_loading)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('No transactions yet.'),
                ),
              )
            else
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < _recent.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _TransactionRow(tx: _recent[i]),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Ink(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Theme.of(context).colorScheme.outline),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
                size: 20,
              ),
            ),
            const SizedBox(height: 8),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({required this.tx});

  final Map<String, dynamic> tx;

  @override
  Widget build(BuildContext context) {
    final amount = (tx['amount_pesewas'] as num?)?.toInt() ?? 0;
    final status = (tx['status'] ?? 'PENDING').toString();
    final id = tx['transaction_id'].toString();
    return ListTile(
      onTap: () => context.push('/receipt/$id'),
      title: Text(
        (tx['counterparty_name'] ?? 'Transaction').toString(),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text((tx['type_label'] ?? tx['kind'] ?? '').toString()),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            formatPesewas(amount),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          StatusBadge(status: status),
        ],
      ),
    );
  }
}
