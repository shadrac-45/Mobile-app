import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ember_bank/core/formatters/money_formatter.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/theme/glass_tokens.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_glass.dart';
import 'package:uuid/uuid.dart';

/// Canonical flow terminology from the refinement report:
/// transfer -> Transfer, payment -> Payment, purchase -> Purchase.
String flowTerm(String kind) {
  return switch (kind.toLowerCase()) {
    'transfer' => 'Transfer',
    'payment' => 'Payment',
    'purchase' => 'Purchase',
    _ => 'Transaction',
  };
}

Future<bool> confirmDiscardDraft(BuildContext context, String kind) async {
  final term = flowTerm(kind);
  final discard = await showEmberGlassDialog<bool>(
    context: context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Cancel $term?',
            style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 10),
          Text(
            'If you cancel now, this ${term.toLowerCase()} draft will be discarded.',
          ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Keep going'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: EmberColors.failedInk,
                  minimumSize: const Size(88, 44),
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  return discard == true;
}

Future<Map<String, dynamic>?> showPinConfirmAndSubmit({
  required BuildContext context,
  required WidgetRef ref,
  required Map<String, dynamic> quote,
}) {
  return showEmberGlassBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    useSafeArea: true,
    builder: (ctx) => _PinConfirmSheet(quote: quote),
  );
}

class _PinConfirmSheet extends ConsumerStatefulWidget {
  const _PinConfirmSheet({required this.quote});

  final Map<String, dynamic> quote;

  @override
  ConsumerState<_PinConfirmSheet> createState() => _PinConfirmSheetState();
}

/// Executes payment confirmation with strict idempotency reconciliation on
/// ambiguous network drops (Rule 3.6: Void-on-missing idempotency lookup),
/// guaranteeing zero duplicate debits when mobile connections drop mid-flight.
Future<({
  Map<String, dynamic>? transaction,
  bool rotateIdempotencyKey,
  ApiException? error,
})> confirmPaymentSafely({
  required ApiClient api,
  required String quoteId,
  required String pin,
  required String idempotencyKey,
}) async {
  try {
    final result = await api.post(
      '/v1/payments/confirm',
      idempotencyKey: idempotencyKey,
      data: {
        'quote_id': quoteId,
        'pin': pin,
      },
    ) as Map<String, dynamic>;
    return (
      transaction: result,
      rotateIdempotencyKey: false,
      error: null,
    );
  } on ApiException catch (e) {
    if (!e.isTransientServerOrNetworkFailure) {
      return (
        transaction: null,
        rotateIdempotencyKey: false,
        error: e,
      );
    }

    // Ambiguous transport drop: query backend's atomic idempotency ledger
    // to check whether the debit succeeded or was safely voided.
    try {
      final lookup = await api.get(
        '/v1/transactions/by-idempotency/${Uri.encodeComponent(idempotencyKey)}',
      ) as Map<String, dynamic>;
      if (lookup['found'] == true && lookup['transaction'] is Map) {
        final tx = (lookup['transaction'] as Map)
            .map((k, v) => MapEntry(k.toString(), v));
        return (
          transaction: tx,
          rotateIdempotencyKey: false,
          error: null,
        );
      }
      if (lookup['voided'] == true) {
        return (
          transaction: null,
          rotateIdempotencyKey: true,
          error: const ApiException(
            statusCode: 0,
            code: 'CONFIRM_NOT_RECEIVED_VOIDED',
            title: 'No money deducted',
            detail:
                'Connection interrupted before confirmation reached Ember Bank. No money was deducted — you may safely try again.',
          ),
        );
      }
    } on ApiException {
      // Still offline during lookup: keep the SAME idempotency key so a subsequent
      // retry returns the original result if processed or executes at most once.
    }

    return (
      transaction: null,
      rotateIdempotencyKey: false,
      error: const ApiException(
        statusCode: 0,
        code: 'CONFIRM_STATUS_UNCERTAIN',
        title: 'Connection interrupted',
        detail:
            'Connection dropped while confirming. Reconnect and tap Confirm again to safely verify status without duplicating this transaction.',
      ),
    );
  }
}

class _PinConfirmSheetState extends ConsumerState<_PinConfirmSheet> {
  final _pinCtrl = TextEditingController();
  String _idempotencyKey = 'mob-${const Uuid().v4()}';
  bool _submitting = false;
  String? _error;

  String get _kind => (widget.quote['kind'] ?? 'payment').toString();
  String get _term => flowTerm(_kind);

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
      final outcome = await confirmPaymentSafely(
        api: ref.read(apiClientProvider),
        quoteId: widget.quote['quote_id'].toString(),
        pin: pin,
        idempotencyKey: _idempotencyKey,
      );
      if (outcome.rotateIdempotencyKey) {
        _idempotencyKey = 'mob-${const Uuid().v4()}';
      }
      if (!mounted) return;
      if (outcome.transaction != null) {
        Navigator.pop(context, outcome.transaction);
      } else if (outcome.error != null) {
        setState(() => _error = outcome.error!.detail);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _handleCancel() async {
    final discard = await confirmDiscardDraft(context, _kind);
    if (discard && mounted) {
      Navigator.pop(context, null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary =
        (widget.quote['summary'] as Map<String, dynamic>?) ?? const {};
    final amount = (widget.quote['amount_pesewas'] as num?)?.toInt() ?? 0;
    final fee = (widget.quote['fee_pesewas'] as num?)?.toInt() ?? 0;
    final total = (widget.quote['total_pesewas'] as num?)?.toInt() ?? 0;
    final pinValid = _pinCtrl.text.trim().length == 4;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        14,
        24,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .onSurfaceVariant
                    .withValues(alpha: 0.32),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          Text(
            'Confirm $_term with PIN',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 14),
          // Level 3 summary box ("Paying <name>") per NB-UI-1.0 §4.4
          EmberGlassSurface(
            level: GlassLevel.level3,
            borderRadius: 18,
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Paying ${(summary['counterparty_name'] ?? 'Counterparty')}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                ),
                Text(
                  formatPesewas(total),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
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
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Enter 4-digit PIN to authorise',
              prefixIcon: Icon(Icons.lock_outline),
              counterText: '',
            ),
          ),
          if (!pinValid)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Enter all 4 digits of your PIN to confirm this ${_term.toLowerCase()}.',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: EmberColors.failedInk)),
          ],
          const SizedBox(height: 16),
          EmberGradientButton(
            onPressed: (_submitting || !pinValid) ? null : _confirm,
            loading: _submitting,
            child: Text('Confirm $_term'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _submitting ? null : _handleCancel,
            child: const Text('Cancel'),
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
  late DateTime _lastUpdated;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _tx = widget.initialResult;
    _lastUpdated = DateTime.now();
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    try {
      final updated = await ref
          .read(apiClientProvider)
          .post('/v1/transactions/${_tx['transaction_id']}/refresh')
          as Map<String, dynamic>;
      if (mounted) {
        setState(() {
          _tx = updated;
          _lastUpdated = DateTime.now();
        });
      }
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
    final kind = (_tx['kind'] ?? 'payment').toString();
    final term = flowTerm(kind);
    final status = (_tx['status'] ?? 'PENDING').toString().toUpperCase();
    final reversal = (_tx['reversal_status'] ?? 'NONE').toString();
    final deducted = _tx['money_deducted'] == true;
    final total = (_tx['total_pesewas'] as num?)?.toInt() ?? 0;

    final title = switch (status) {
      'SUCCESSFUL' => '$term Successful',
      'FAILED' => '$term Failed',
      _ => '$term Pending',
    };

    final (String guidance, Color bg, Color fg) = switch (status) {
      'SUCCESSFUL' => (
        'Your ${term.toLowerCase()} is complete.',
        EmberColors.successBg,
        EmberColors.successInk,
      ),
      'FAILED' when !deducted => (
        'No money has been deducted.',
        EmberColors.failedBg,
        EmberColors.failedInk,
      ),
      'FAILED' => (
        'Your money will be returned within 1 business day (sample).',
        EmberColors.warnBg,
        EmberColors.warnInk,
      ),
      _ => (
        'Do not repeat this ${term.toLowerCase()}. Last updated: ${_formatTime(_lastUpdated)}',
        EmberColors.pendingBg,
        EmberColors.pendingSlate,
      ),
    };

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: StatusBadge(status: status)),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 4),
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
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              guidance,
              textAlign: TextAlign.center,
              style: TextStyle(color: fg, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 12),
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
              label: const Text('Refresh status'),
            ),
          if (status == 'FAILED' && deducted)
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.support_agent_outlined),
              label: const Text('Contact support'),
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
