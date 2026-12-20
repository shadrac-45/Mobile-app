import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_bank/core/formatters/money_formatter.dart';
import 'package:nova_bank/core/network/api_client.dart';
import 'package:nova_bank/core/providers.dart';
import 'package:nova_bank/core/theme/nova_theme.dart';
import 'package:uuid/uuid.dart';

Future<Map<String, dynamic>?> showPinConfirmAndSubmit({
  required BuildContext context,
  required WidgetRef ref,
  required Map<String, dynamic> quote,
}) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _PinConfirmSheet(quote: quote),
  );
}

class _PinConfirmSheet extends ConsumerStatefulWidget {
  const _PinConfirmSheet({required this.quote});

  final Map<String, dynamic> quote;

  @override
  ConsumerState<_PinConfirmSheet> createState() => _PinConfirmSheetState();
}

class _PinConfirmSheetState extends ConsumerState<_PinConfirmSheet> {
  final _pinCtrl = TextEditingController();
  final _idempotencyKey = 'mob-${const Uuid().v4()}';
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final pin = _pinCtrl.text.trim();
    if (pin.length != 4) {
      setState(() => _error = 'Enter your 4-digit PIN.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result = await ref.read(apiClientProvider).post(
        '/v1/payments/confirm',
        idempotencyKey: _idempotencyKey,
        data: {
          'quote_id': widget.quote['quote_id'],
          'pin': pin,
        },
      ) as Map<String, dynamic>;
      if (mounted) Navigator.pop(context, result);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary =
        (widget.quote['summary'] as Map<String, dynamic>?) ?? const {};
    final amount = (widget.quote['amount_pesewas'] as num?)?.toInt() ?? 0;
    final fee = (widget.quote['fee_pesewas'] as num?)?.toInt() ?? 0;
    final total = (widget.quote['total_pesewas'] as num?)?.toInt() ?? 0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        20,
        24,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Confirm Payment',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  _Row(
                    label: 'To',
                    value: (summary['counterparty_name'] ?? 'Counterparty')
                        .toString(),
                  ),
                  _Row(label: 'Amount', value: formatPesewas(amount)),
                  _Row(label: 'Fee', value: formatPesewas(fee)),
                  const Divider(),
                  _Row(
                    label: 'Total',
                    value: formatPesewas(total),
                    bold: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _pinCtrl,
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 4,
            decoration: const InputDecoration(
              labelText: 'Enter 4-digit PIN to authorise',
              prefixIcon: Icon(Icons.lock_outline),
              counterText: '',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: NovaColors.failedInk)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _submitting ? null : _confirm,
            child: _submitting
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : const Text('Authorise & Pay'),
          ),
        ],
      ),
    );
  }
}

class PaymentResultSheet extends ConsumerStatefulWidget {
  const PaymentResultSheet({super.key, required this.initialResult});

  final Map<String, dynamic> initialResult;

  @override
  ConsumerState<PaymentResultSheet> createState() => _PaymentResultSheetState();
}

class _PaymentResultSheetState extends ConsumerState<PaymentResultSheet> {
  late Map<String, dynamic> _tx;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _tx = widget.initialResult;
  }

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    try {
      final updated = await ref
          .read(apiClientProvider)
          .post('/v1/transactions/${_tx['transaction_id']}/refresh')
          as Map<String, dynamic>;
      if (mounted) setState(() => _tx = updated);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.detail)),
        );
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = (_tx['status'] ?? 'PENDING').toString();
    final reversal = (_tx['reversal_status'] ?? 'NONE').toString();
    final deducted = _tx['money_deducted'] == true;
    final total = (_tx['total_pesewas'] as num?)?.toInt() ?? 0;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: StatusBadge(status: status)),
          const SizedBox(height: 12),
          Text(
            formatPesewas(total),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            'Reference: ${_tx['reference']}',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  _Row(label: 'Money deducted', value: deducted ? 'Yes' : 'No'),
                  if (reversal != 'NONE')
                    _Row(label: 'Reversal status', value: reversal),
                  if (_tx['failure_reason'] != null)
                    _Row(
                      label: 'Reason',
                      value: _tx['failure_reason'].toString(),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (status == 'PENDING')
            OutlinedButton.icon(
              onPressed: _refreshing ? null : _refresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh Status'),
            ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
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
              style: TextStyle(
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
