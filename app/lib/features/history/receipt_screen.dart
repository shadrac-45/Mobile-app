import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

  @override
  Widget build(BuildContext context) {
    final r = _receipt;
    final profile = ref.watch(authControllerProvider).profile;
    final receiptTitle = r == null
        ? 'Receipt'
        : '${flowTerm((r['kind'] ?? '').toString())} Receipt';
    final senderLine = r == null
        ? ''
        : '${profile?.fullName ?? 'Account holder'} · Everyday Account · ${r['source_account_masked']}';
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
                        Center(
                          child: StatusBadge(
                            status: (r['status'] ?? 'PENDING').toString(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          formatPesewas(
                            (r['total_pesewas'] as num?)?.toInt() ?? 0,
                          ),
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 18),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                _Line('Reference', r['reference'].toString()),
                                _Line('Type', r['type_label'].toString()),
                                _Line(
                                  'Counterparty',
                                  r['counterparty_name'].toString(),
                                ),
                                _Line('From', senderLine),
                                _Line(
                                  'Amount',
                                  formatPesewas(
                                    (r['amount_pesewas'] as num?)?.toInt() ?? 0,
                                  ),
                                ),
                                _Line(
                                  'Fee',
                                  formatPesewas(
                                    (r['fee_pesewas'] as num?)?.toInt() ?? 0,
                                  ),
                                ),
                                _Line(
                                  'Money deducted',
                                  r['money_deducted'] == true ? 'Yes' : 'No',
                                ),
                                _Line(
                                  'Reversal',
                                  (r['reversal_status'] ?? 'NONE').toString(),
                                ),
                                _Line(
                                  'Authorisation',
                                  (r['authorisation_note'] ?? '').toString(),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        OutlinedButton.icon(
                          onPressed: _reportDispute,
                          icon: const Icon(Icons.flag_outlined),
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
