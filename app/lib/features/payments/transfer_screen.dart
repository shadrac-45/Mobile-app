import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_bank/core/formatters/money_formatter.dart';
import 'package:nova_bank/core/network/api_client.dart';
import 'package:nova_bank/core/providers.dart';
import 'package:nova_bank/core/theme/nova_theme.dart';
import 'package:nova_bank/features/payments/pin_confirm_sheet.dart';

class TransferScreen extends ConsumerStatefulWidget {
  const TransferScreen({super.key, this.accountId});

  final String? accountId;

  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  final _acctCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  List<Map<String, dynamic>> _banks = [];
  String? _selectedBankId;
  String? _accountId;
  String? _verifiedName;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _accountId = widget.accountId;
    _init();
  }

  @override
  void dispose() {
    _acctCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  String? get _disabledReason {
    if (_accountId == null) return 'Loading your account...';
    if (_selectedBankId == null) return 'Choose a destination bank.';
    if (_verifiedName == null) return 'Verify the recipient account number first.';
    if (parseCedisToPesewas(_amountCtrl.text) == null) {
      return 'Enter an amount greater than GH₵ 0.00.';
    }
    return null;
  }

  Future<void> _init() async {
    final api = ref.read(apiClientProvider);
    try {
      final banks = await api.get('/v1/banks') as List<dynamic>;
      if (_accountId == null) {
        final accts = await api.get('/v1/accounts') as List<dynamic>;
        if (accts.isNotEmpty) {
          _accountId = (accts.first as Map<String, dynamic>)['id'].toString();
        }
      }
      if (!mounted) return;
      setState(() {
        _banks = banks.map((e) => e as Map<String, dynamic>).toList();
        if (_banks.isNotEmpty) _selectedBankId = _banks.first['id'].toString();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    }
  }

  Future<void> _lookup() async {
    if (_selectedBankId == null || _acctCtrl.text.trim().length < 4) return;
    setState(() {
      _loading = true;
      _error = null;
      _verifiedName = null;
    });
    try {
      final res = await ref.read(apiClientProvider).post(
        '/v1/recipients/lookup',
        data: {
          'bank_id': _selectedBankId,
          'account_number': _acctCtrl.text.trim(),
        },
      ) as Map<String, dynamic>;
      if (!mounted) return;
      if (res['found'] == true) {
        setState(() => _verifiedName = res['recipient_name']?.toString());
      } else {
        setState(() => _error = 'Account not found at selected bank.');
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _quoteAndConfirm() async {
    final pesewas = parseCedisToPesewas(_amountCtrl.text);
    if (_disabledReason != null || pesewas == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final quote = await ref.read(apiClientProvider).post(
        '/v1/payments/quotes',
        data: {
          'kind': 'transfer',
          'account_id': _accountId,
          'amount_pesewas': pesewas,
          'bank_id': _selectedBankId,
          'account_number': _acctCtrl.text.trim(),
          'note': _noteCtrl.text.trim(),
        },
      ) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() => _loading = false);
      final result = await showPinConfirmAndSubmit(
        context: context,
        ref: ref,
        quote: quote,
      );
      if (result != null && mounted) {
        await showModalBottomSheet<void>(
          context: context,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          builder: (_) => PaymentResultSheet(initialResult: result),
        );
        if (mounted) Navigator.pop(context);
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reason = _disabledReason;
    return Scaffold(
      appBar: AppBar(title: const Text('Send Money')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          DropdownButtonFormField<String>(
            initialValue: _selectedBankId,
            items: _banks
                .map(
                  (b) => DropdownMenuItem(
                    value: b['id'].toString(),
                    child: Text(b['name'].toString()),
                  ),
                )
                .toList(),
            onChanged: (v) => setState(() {
              _selectedBankId = v;
              _verifiedName = null;
            }),
            decoration: const InputDecoration(labelText: 'Destination bank'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _acctCtrl,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() => _verifiedName = null),
                  decoration: const InputDecoration(
                    labelText: 'Account number',
                    hintText: '1000200030',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(84, 52),
                ),
                onPressed: _loading ? null : _lookup,
                child: const Text('Verify'),
              ),
            ],
          ),
          if (_verifiedName != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: NovaColors.successBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Verified recipient: $_verifiedName',
                      style: const TextStyle(
                        color: NovaColors.successInk,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _verifiedName = null),
                    child: const Text('Edit'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            controller: _amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Amount (GH₵)',
              hintText: '50.00',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteCtrl,
            decoration: const InputDecoration(labelText: 'Note (optional)'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: NovaColors.failedInk)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: (_loading || reason != null) ? null : _quoteAndConfirm,
            child: const Text('Review Transfer'),
          ),
          if (reason != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                reason,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
