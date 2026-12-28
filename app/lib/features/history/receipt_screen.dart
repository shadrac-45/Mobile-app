import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ember_bank/core/formatters/money_formatter.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_glass.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';
import 'package:ember_bank/features/payments/pin_confirm_sheet.dart';

class ReceiptScreen extends ConsumerStatefulWidget {
  const ReceiptScreen({super.key, required this.transactionId});

  final String transactionId;

  @override
  ConsumerState<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends ConsumerState<ReceiptScreen> {
  Map<String, dynamic>? _receipt;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ref
          .read(apiClientProvider)
          .get('/v1/transactions/${widget.transactionId}/receipt')
          as Map<String, dynamic>;
      if (mounted) setState(() => _receipt = data);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reportDispute() async {
    final ctrl = TextEditingController(text: 'I do not recognise this debit');
    final reason = await showEmberGlassDialog<String>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Report Issue',
              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Describe the issue'),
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
                  style: FilledButton.styleFrom(minimumSize: const Size(120, 44)),
                  onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                  child: const Text('Submit Report'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (reason == null || reason.length < 4) return;
    try {
      final res = await ref.read(apiClientProvider).post(
        '/v1/disputes',
        data: {
          'transaction_id': widget.transactionId,
          'reason': reason,
        },
      ) as Map<String, dynamic>;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Dispute filed: ${res['reference']}')),
      );
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.detail)),
        );
      }
    }
  }

  String _formatReceiptDate(Map<String, dynamic> r) {
    final raw = r['completed_at'] ?? r['created_at'];
    if (raw == null) return '';
    final dt = DateTime.tryParse(raw.toString())?.toUtc();
    if (dt == null) return '';
    return '${DateFormat('d MMM yyyy · HH:mm').format(dt)} UTC';
  }

  Future<void> _copyReceiptSummary(
    Map<String, dynamic> r,
    String senderName,
  ) async {
    final total = formatPesewas((r['total_pesewas'] as num?)?.toInt() ?? 0);
    final summary = [
      'Ember Bank — ${flowTerm((r['kind'] ?? '').toString())} Receipt (Demo)',
      'Status: ${(r['status'] ?? 'PENDING').toString().toUpperCase()}',
      'Total: $total',
      'Reference: ${r['reference']}',
      'Counterparty: ${r['counterparty_name']}',
      'From: $senderName · Everyday Account (${r['source_account_masked']})',
    ].join('\n');
    await Clipboard.setData(ClipboardData(text: summary));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Receipt summary copied to clipboard.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _receipt;
    final profile = ref.watch(authControllerProvider).profile;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final receiptTitle = r == null
        ? 'Receipt'
        : '${flowTerm((r['kind'] ?? '').toString())} Receipt';
    final senderName = profile?.fullName ?? 'Account holder';
    final reversalStatus = (r?['reversal_status'] ?? 'NONE')
        .toString()
        .toUpperCase();
    final showReversal = reversalStatus != 'NONE' && reversalStatus.isNotEmpty;
    final timestamp = r == null ? '' : _formatReceiptDate(r);

    return Scaffold(
      appBar: AppBar(title: Text(receiptTitle)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : r == null
                  ? const Center(child: Text('Receipt unavailable.'))
                  : ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        Card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? EmberColors.darkSurface2
                                      : EmberColors.lightSurface2,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(18),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Image.asset(
                                      isDark
                                          ? 'assets/images/ember-mark-on-dark.png'
                                          : 'assets/images/ember-logo-mark.png',
                                      width: 22,
                                      height: 22,
                                      fit: BoxFit.contain,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'EMBER BANK · OFFICIAL DEMO RECEIPT',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.9,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  18,
                                  18,
                                  16,
                                ),
                                child: Column(
                                  children: [
                                    StatusBadge(
                                      status:
                                          (r['status'] ?? 'PENDING').toString(),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      formatPesewas(
                                        (r['total_pesewas'] as num?)?.toInt() ??
                                            0,
                                      ),
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -0.4,
                                          ),
                                    ),
                                    if (timestamp.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        timestamp,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 16),
                                    const Divider(height: 1),
                                    const SizedBox(height: 10),
                                    _Line('Reference', r['reference'].toString()),
                                    _Line('Type', r['type_label'].toString()),
                                    _Line(
                                      'Counterparty',
                                      r['counterparty_name'].toString(),
                                    ),
                                    _Line(
                                      'From',
                                      '$senderName\nEveryday Account · ${r['source_account_masked']}',
                                    ),
                                    _Line(
                                      'Amount',
                                      formatPesewas(
                                        (r['amount_pesewas'] as num?)
                                                ?.toInt() ??
                                            0,
                                      ),
                                    ),
                                    _Line(
                                      'Fee',
                                      formatPesewas(
                                        (r['fee_pesewas'] as num?)?.toInt() ??
                                            0,
                                      ),
                                    ),
                                    _Line(
                                      'Money deducted',
                                      r['money_deducted'] == true
                                          ? 'Yes'
                                          : 'No',
                                    ),
                                    if (showReversal)
                                      _Line(
                                        'Reversal',
                                        reversalStatus.replaceAll('_', ' '),
                                      ),
                                    if ((r['authorisation_note'] ?? '')
                                        .toString()
                                        .isNotEmpty)
                                      _Line(
                                        'Authorisation',
                                        r['authorisation_note'].toString(),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: () => _copyReceiptSummary(r, senderName),
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          label: const Text('Copy Receipt Summary'),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: isDark
                                ? EmberColors.failedInkDark
                                : EmberColors.failedInk,
                            side: BorderSide(
                              color: (isDark
                                      ? EmberColors.failedInkDark
                                      : EmberColors.failedInk)
                                  .withValues(alpha: 0.55),
                            ),
                          ),
                          onPressed: _reportDispute,
                          icon: const Icon(Icons.flag_outlined, size: 18),
                          label: const Text('Report Unfamiliar Debit'),
                        ),
                      ],
                    ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
