import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ember_bank/core/auth/biometric_service.dart';
import 'package:ember_bank/core/formatters/money_formatter.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/theme/glass_tokens.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_glass.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';
import 'package:ember_bank/features/auth/auth_models.dart';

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
  bool _bioPromptShown = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _hideBalance = ref.read(authControllerProvider).hideBalanceOnSignin;
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybePromptBiometrics());
  }

  Future<void> _maybePromptBiometrics() async {
    if (!mounted || _bioPromptShown) return;
    final auth = ref.read(authControllerProvider);
    if (!auth.shouldPromptEnableBiometrics || !auth.biometricAvailable) return;
    _bioPromptShown = true;
    final enable = await showEmberGlassDialog<bool>(
      context: context,
      reduceTransparency: auth.reduceTransparency,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: EmberColors.brandTint,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.fingerprint_rounded,
                  color: EmberColors.brand,
                  size: 30,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Enable Biometric Login',
              textAlign: TextAlign.center,
              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Would you like to enable biometric login for faster and more secure access?',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Your device handles biometric verification. Ember Bank never stores your fingerprint or face data.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            EmberGradientButton(
              height: 48,
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Enable biometric login'),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Maybe later'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    final notifier = ref.read(authControllerProvider.notifier);
    if (enable == true) {
      final outcome = await notifier.enableBiometricLogin();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            outcome == BiometricAuthOutcome.authenticated
                ? 'Biometric login enabled for your account.'
                : outcome.userMessage,
          ),
        ),
      );
    } else {
      await notifier.dismissBiometricPrompt();
    }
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
      final responses = await Future.wait<dynamic>([
        api.get('/v1/accounts'),
        api.get(
          '/v1/transactions',
          queryParameters: {'limit': 4},
        ),
        api.get(
          '/v1/alerts',
          queryParameters: {'include_resolved': false, 'limit': 5},
        ),
      ]);
      final accts = responses[0] as List<dynamic>;
      final txs = responses[1] as Map<String, dynamic>;
      final alertsRes = responses[2] as Map<String, dynamic>;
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
    final reduceT = ref.read(authControllerProvider).reduceTransparency;
    showEmberGlassDialog<void>(
      context: context,
      reduceTransparency: reduceT,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Help Centre',
              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Ember Bank is a demo banking app for Group 8 (GCTU HCI). '
              'Use Receive Money to reveal your account number, and open any '
              'transaction receipt to report an unfamiliar debit.',
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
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
            excludeSemantics: true,
            onTap: () => context.push('/alerts').then((_) => _load()),
            child: IconButton(
              onPressed: () => context.push('/alerts').then((_) => _load()),
              icon: Badge(
                isLabelVisible: unreadCount > 0,
                backgroundColor: EmberColors.emberDeep,
                textColor: Colors.white,
                label: Text(
                  '$unreadCount',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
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
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            EmberGlassTokens.dockBottomClearance +
                MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: EmberColors.failedBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: EmberColors.failedInk),
                  ),
                ),
              ),
            // Balance card — Glass Level 3 (live blur #1 on Home)
            EmberGlassSurface(
              level: GlassLevel.level3,
              borderRadius: 22,
              padding: const EdgeInsets.all(18),
              reduceTransparency: reduceTransparency,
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
                        // Top section: official mark + Everyday Account + masked number & copy
                        Row(
                          children: [
                            Image.asset(
                              'assets/images/ember-mark-on-dark.png',
                              width: 24,
                              height: 24,
                              fit: BoxFit.contain,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${acct?.accountName ?? 'Everyday Account'}  ·  ${acct?.accountNumberMasked ?? '••••'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 44,
                              height: 44,
                              child: IconButton(
                                tooltip: 'Copy masked account number',
                                style: IconButton.styleFrom(
                                  backgroundColor: Colors.white.withValues(
                                    alpha: 0.12,
                                  ),
                                ),
                                onPressed: _copyMaskedAccount,
                                icon: const Icon(
                                  Icons.copy_outlined,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Divider(
                          color: Colors.white.withValues(alpha: 0.16),
                          height: 16,
                        ),
                        // Bottom section: Available Balance & hide/show toggle
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Available Balance',
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.88,
                                      ),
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
                                      letterSpacing: -0.4,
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
                              excludeSemantics: true,
                              onTap: () => setState(
                                () => _hideBalance = !_hideBalance,
                              ),
                              child: SizedBox(
                                width: 44,
                                height: 44,
                                child: IconButton(
                                  style: IconButton.styleFrom(
                                    backgroundColor: Colors.white.withValues(
                                      alpha: 0.12,
                                    ),
                                  ),
                                  onPressed: () => setState(
                                    () => _hideBalance = !_hideBalance,
                                  ),
                                  icon: Icon(
                                    _hideBalance
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 16),
            // Four independent quick-action tiles (centered & equal-height)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.north_east_rounded,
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
                      icon: Icons.south_west_rounded,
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
                      label: 'Airtime',
                      solid: reduceTransparency,
                      onTap: () => context
                          .push('/airtime', extra: acct?.id)
                          .then((_) => _load()),
                    ),
                  ),
                ],
              ),
            ),
            // Alert panel — Glass Level 1 (live blur #2 on Home)
            if (firstAlert != null) ...[
              const SizedBox(height: 16),
              Builder(
                builder: (context) {
                  final isDark =
                      Theme.of(context).brightness == Brightness.dark;
                  final isUnfamiliar = firstAlert['kind'] == 'unfamiliar';
                  final badgeBg = isUnfamiliar
                      ? (isDark
                          ? EmberColors.failedInk.withValues(alpha: 0.24)
                          : EmberColors.failedBg)
                      : (isDark
                          ? EmberColors.emberBright.withValues(alpha: 0.18)
                          : EmberColors.emberTint);
                  final badgeFg = isUnfamiliar
                      ? (isDark
                          ? EmberColors.failedInkDark
                          : EmberColors.failedInk)
                      : (isDark
                          ? EmberColors.emberBright
                          : EmberColors.emberDeep);
                  final titleFg = isUnfamiliar
                      ? badgeFg
                      : (isDark ? EmberColors.darkInk : EmberColors.lightInk);
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => context.push('/alerts').then((_) => _load()),
                    child: EmberGlassSurface(
                      level: GlassLevel.level1,
                      borderRadius: 16,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      reduceTransparency: reduceTransparency,
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: badgeBg,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isUnfamiliar
                                  ? Icons.warning_amber_rounded
                                  : Icons.shield_outlined,
                              color: badgeFg,
                              size: 19,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              firstAlert['title'].toString(),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                                color: titleFg,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: isDark
                                ? EmberColors.darkInk2
                                : EmberColors.lightInk2,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Recent transactions',
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor:
                        Theme.of(context).brightness == Brightness.dark
                            ? EmberGlassTokens.dockActiveInkDark
                            : EmberColors.brandInk,
                  ),
                  onPressed: () => widget.onSelectTab?.call(2),
                  child: const Text(
                    'View all',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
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
                      if (i > 0)
                        const Divider(height: 1, indent: 64, endIndent: 16),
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
    return Semantics(
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      label: label.replaceAll('\n', ' ').trim(),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: EmberGlassSurface(
          level: GlassLevel.level1,
          borderRadius: 16,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          reduceTransparency: solid,
          // Keep live BackdropFilter count <= 4 on Home (Balance + Alert + Dock = 3).
          enableBlur: false,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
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
              const SizedBox(height: 7),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.18,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

bool _isCreditTx(Map<String, dynamic> tx) {
  final dir = (tx['direction'] ?? '').toString().toUpperCase();
  if (dir == 'CREDIT' || dir == 'IN') return true;
  final typeLabel = (tx['type_label'] ?? '').toString().toLowerCase();
  final kind = (tx['kind'] ?? '').toString().toLowerCase();
  return typeLabel.contains('received') ||
      typeLabel.contains('credit') ||
      kind == 'credit' ||
      kind == 'received';
}

IconData _categoryIconForTx(Map<String, dynamic> tx, bool isCredit) {
  if (isCredit) return Icons.south_west_rounded;
  final kind = (tx['kind'] ?? '').toString().toLowerCase();
  final typeLabel = (tx['type_label'] ?? '').toString().toLowerCase();
  if (kind == 'purchase' || typeLabel.contains('airtime')) {
    return Icons.phone_android_rounded;
  }
  if (typeLabel.contains('electricity') || typeLabel.contains('power')) {
    return Icons.bolt_rounded;
  }
  if (typeLabel.contains('online')) {
    return Icons.shopping_bag_outlined;
  }
  if (kind == 'payment' || typeLabel.contains('bill')) {
    return Icons.receipt_long_outlined;
  }
  return Icons.swap_horiz_rounded;
}

String _shortDateForTx(Object? raw) {
  if (raw == null) return '';
  final dt = DateTime.tryParse(raw.toString())?.toLocal();
  if (dt == null) return '';
  final now = DateTime.now();
  if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
    return 'Today, ${DateFormat('h:mm a').format(dt)}';
  }
  return DateFormat('d MMM').format(dt);
}

class _CompactTxRow extends StatelessWidget {
  const _CompactTxRow({required this.tx});

  final Map<String, dynamic> tx;

  @override
  Widget build(BuildContext context) {
    final amount = (tx['amount_pesewas'] as num?)?.toInt() ?? 0;
    final status = (tx['status'] ?? 'PENDING').toString().toUpperCase();
    final name = (tx['counterparty_name'] ?? 'Transaction').toString();
    final typeLabel = (tx['type_label'] ?? '').toString();
    final id = tx['transaction_id'].toString();
    final isCredit = _isCreditTx(tx);
    final datePart = _shortDateForTx(tx['created_at']);
    final subtitleText = [
      if (typeLabel.isNotEmpty) typeLabel,
      if (datePart.isNotEmpty) datePart,
    ].join(' · ');

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (Color statusColor, IconData statusIcon, String stateWord) =
        switch (status) {
      'SUCCESSFUL' => (
        isDark ? EmberColors.successInkDark : EmberColors.successInk,
        Icons.check_circle_rounded,
        'Successful',
      ),
      'FAILED' => (
        isDark ? EmberColors.failedInkDark : EmberColors.failedInk,
        Icons.cancel_rounded,
        'Failed',
      ),
      _ => (
        isDark ? EmberColors.pendingInkDark : EmberColors.pendingSlate,
        Icons.schedule_rounded,
        'Pending',
      ),
    };

    final signPrefix = isCredit ? '+ ' : '- ';
    final amountColor = status == 'FAILED'
        ? statusColor
        : isCredit
            ? (isDark ? EmberColors.successInkDark : EmberColors.successInk)
            : (isDark ? EmberColors.darkInk : EmberColors.lightInk);

    final leadBg = isCredit
        ? (isDark
            ? EmberColors.successInk.withValues(alpha: 0.22)
            : EmberColors.successBg)
        : (isDark ? EmberColors.darkSurface2 : EmberColors.lightSurface2);
    final leadFg = isCredit
        ? (isDark ? EmberColors.successInkDark : EmberColors.successInk)
        : (isDark ? EmberColors.brandInkDark : EmberColors.brandInk);

    return Semantics(
      label:
          '$name, ${isCredit ? 'received' : 'paid'} ${formatPesewas(amount)}, $stateWord',
      button: true,
      excludeSemantics: true,
      onTap: () => context.push('/receipt/$id'),
      child: InkWell(
        onTap: () => context.push('/receipt/$id'),
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: leadBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _categoryIconForTx(tx, isCredit),
                  color: leadFg,
                  size: 19,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                      ),
                    ),
                    if (subtitleText.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitleText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$signPrefix${formatPesewas(amount)}',
                    style: TextStyle(
                      color: amountColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusIcon, color: statusColor, size: 13.5),
                      const SizedBox(width: 4),
                      Text(
                        stateWord,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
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
