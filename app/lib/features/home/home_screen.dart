import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nova_bank/core/formatters/money_formatter.dart';
import 'package:nova_bank/core/network/api_client.dart';
import 'package:nova_bank/core/providers.dart';
import 'package:nova_bank/core/theme/nova_theme.dart';
import 'package:nova_bank/features/auth/auth_controller.dart';
import 'package:nova_bank/features/auth/auth_models.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.onSelectTab});

  final void Function(int tabIndex)? onSelectTab;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  AccountSummary? _account;
  List<Map<String, dynamic>> _recent = [];
  List<Map<String, dynamic>> _alerts = [];
  bool _loading = true;
  bool _hideBalance = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _hideBalance = ref.read(authControllerProvider).hideBalanceOnSignin;
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      if (mounted && !_hideBalance) {
        setState(() => _hideBalance = true);
      }
    }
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
        queryParameters: {'limit': 4},
      ) as Map<String, dynamic>;
      final alertsRes = await api.get(
        '/v1/alerts',
        queryParameters: {'include_resolved': false, 'limit': 5},
      ) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _account = accts.isNotEmpty
            ? AccountSummary.fromJson(accts.first as Map<String, dynamic>)
            : null;
        _recent = ((txs['items'] as List<dynamic>?) ?? [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        _alerts = ((alertsRes['items'] as List<dynamic>?) ?? [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _copyMaskedAccount() async {
    final masked = _account?.accountNumberMasked;
    if (masked == null) return;
    await Clipboard.setData(ClipboardData(text: masked));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Masked account number copied. Tap Receive Money to reveal.'),
        ),
      );
    }
  }

  void _showHelpDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Help Centre'),
        content: const Text(
          'Ember Bank is a demo banking app for Group 8 (GCTU HCI). '
          'Use Receive Money to reveal your account number, and open any '
          'transaction receipt to report an unfamiliar debit.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final profile = auth.profile;
    final reduceTransparency = auth.reduceTransparency;
    final acct = _account;
    final unreadCount = _alerts.where((a) => a['unread'] == true).length;
    final firstAlert = _alerts.isNotEmpty ? _alerts.first : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Hello, ${profile?.firstName ?? 'there'}',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        actions: [
          Semantics(
            label: unreadCount > 0 ? 'Alerts, $unreadCount unread' : 'Alerts',
            button: true,
            child: IconButton(
              onPressed: () => widget.onSelectTab?.call(2),
              icon: Badge(
                isLabelVisible: unreadCount > 0,
                backgroundColor: NovaColors.brand,
                textColor: Colors.white,
                label: Text('$unreadCount'),
                child: const Icon(Icons.notifications_outlined),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Help',
            onPressed: _showHelpDialog,
            icon: const Icon(Icons.help_outline_rounded),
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
            // Compact two-section balance card (~92% opaque terracotta glass)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                color: reduceTransparency ? const Color(0xFF9A3412) : null,
                gradient: reduceTransparency
                    ? null
                    : LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          const Color(0xFFB03A0A).withValues(alpha: 0.94),
                          const Color(0xFF702006).withValues(alpha: 0.96),
                        ],
                      ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.28),
                ),
                boxShadow: reduceTransparency
                    ? null
                    : [
                        BoxShadow(
                          color: NovaColors.brand.withValues(alpha: 0.22),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
              ),
              child: _loading && acct == null
                  ? const SizedBox(
                      height: 96,
                      child: Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Top section: masked account number & copy
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              acct?.accountNumberMasked ?? '••••',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.4,
                              ),
                            ),
                            SizedBox(
                              height: 44,
                              child: IconButton(
                                tooltip: 'Copy masked account number',
                                onPressed: _copyMaskedAccount,
                                icon: const Icon(
                                  Icons.copy_outlined,
                                  color: Colors.white,
                                  size: 19,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Divider(color: Colors.white24, height: 12),
                        // Bottom section: Available Balance & hide/show toggle
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Available Balance',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _hideBalance
                                        ? 'GH₵ ••••••'
                                        : formatPesewas(
                                            acct?.availableBalancePesewas ?? 0,
                                          ),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Semantics(
                              label: _hideBalance
                                  ? 'Show balance'
                                  : 'Hide balance',
                              button: true,
                              child: IconButton(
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
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 16),
            // Four independent quick-action tiles
            Row(
              children: [
                Expanded(
                  child: _QuickActionTile(
                    icon: Icons.arrow_upward_rounded,
                    label: 'Send\nMoney',
                    solid: reduceTransparency,
                    onTap: () => context
                        .push('/transfer', extra: acct?.id)
                        .then((_) => _load()),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickActionTile(
                    icon: Icons.arrow_downward_rounded,
                    label: 'Receive\nMoney',
                    solid: reduceTransparency,
                    onTap: () => context
                        .push('/receive', extra: acct?.id)
                        .then((_) => _load()),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickActionTile(
                    icon: Icons.receipt_long_outlined,
                    label: 'Pay\nBills',
                    solid: reduceTransparency,
                    onTap: () => context
                        .push('/bills', extra: acct?.id)
                        .then((_) => _load()),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickActionTile(
                    icon: Icons.phone_android_rounded,
                    label: 'Airtime\n',
                    solid: reduceTransparency,
                    onTap: () => context
                        .push('/airtime', extra: acct?.id)
                        .then((_) => _load()),
                  ),
                ),
              ],
            ),
            // Single alert panel only when something needs attention
            if (firstAlert != null) ...[
              const SizedBox(height: 16),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => widget.onSelectTab?.call(2),
                child: Ink(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: firstAlert['kind'] == 'unfamiliar'
                        ? NovaColors.failedBg
                        : NovaColors.pendingBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: (firstAlert['kind'] == 'unfamiliar'
                              ? NovaColors.failedInk
                              : NovaColors.pendingSlate)
                          .withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        firstAlert['kind'] == 'unfamiliar'
                            ? Icons.warning_amber_rounded
                            : Icons.schedule_rounded,
                        color: firstAlert['kind'] == 'unfamiliar'
                            ? NovaColors.failedInk
                            : NovaColors.pendingSlate,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          firstAlert['title'].toString(),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: firstAlert['kind'] == 'unfamiliar'
                                ? NovaColors.failedInk
                                : NovaColors.pendingSlate,
                          ),
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Recent transactions',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                TextButton(
                  onPressed: () => widget.onSelectTab?.call(1),
                  child: const Text('View all'),
                ),
              ],
            ),
            const SizedBox(height: 6),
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
                      _CompactTxRow(tx: _recent[i]),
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

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.label,
    required this.solid,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool solid;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).cardTheme.color ?? Colors.white;
    return Semantics(
      button: true,
      label: label.replaceAll('\n', ' ').trim(),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(
            color: solid ? bg : bg.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Theme.of(context).colorScheme.outline),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                  size: 19,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactTxRow extends StatelessWidget {
  const _CompactTxRow({required this.tx});

  final Map<String, dynamic> tx;

  @override
  Widget build(BuildContext context) {
    final amount = (tx['amount_pesewas'] as num?)?.toInt() ?? 0;
    final status = (tx['status'] ?? 'PENDING').toString().toUpperCase();
    final name = (tx['counterparty_name'] ?? 'Transaction').toString();
    final id = tx['transaction_id'].toString();

    final (Color color, IconData icon, String stateWord) = switch (status) {
      'SUCCESSFUL' => (
        NovaColors.successInk,
        Icons.check_circle_outline_rounded,
        'Successful',
      ),
      'FAILED' => (
        NovaColors.failedInk,
        Icons.cancel_outlined,
        'Failed',
      ),
      _ => (
        NovaColors.pendingSlate,
        Icons.schedule_rounded,
        'Pending',
      ),
    };

    return Semantics(
      label: '$name, ${formatPesewas(amount)}, $stateWord',
      button: true,
      child: ListTile(
        minTileHeight: 54,
        onTap: () => context.push('/receipt/$id'),
        title: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              formatPesewas(amount),
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
            const SizedBox(width: 6),
            Icon(icon, color: color, size: 18),
          ],
        ),
      ),
    );
  }
}
