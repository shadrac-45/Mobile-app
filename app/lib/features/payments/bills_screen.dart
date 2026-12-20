import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_bank/core/formatters/money_formatter.dart';
import 'package:nova_bank/core/network/api_client.dart';
import 'package:nova_bank/core/providers.dart';
import 'package:nova_bank/core/theme/nova_theme.dart';
import 'package:nova_bank/features/payments/pin_confirm_sheet.dart';

class BillsScreen extends ConsumerStatefulWidget {
  const BillsScreen({super.key, this.accountId});

  final String? accountId;

  @override
  ConsumerState<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends ConsumerState<BillsScreen> {
  final _refCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  List<Map<String, dynamic>> _billers = [];
  String? _selectedBillerId;
  String? _accountId;
  String? _customerName;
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
    _refCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final api = ref.read(apiClientProvider);
    try {
      final list = await api.get('/v1/billers') as List<dynamic>;
      if (_accountId == null) {
        final accts = await api.get('/v1/accounts') as List<dynamic>;
        if (accts.isNotEmpty) {
          _accountId = (accts.first as Map<String, dynamic>)['id'].toString();
        }
      }
      if (!mounted) return;
      setState(() {
        _billers = list.map((e) => e as Map<String, dynamic>).toList();
        if (_billers.isNotEmpty) {
          _selectedBillerId = _billers.first['id'].toString();
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    }
  }

  Future<void> _lookup() async {
    if (_selectedBillerId == null || _refCtrl.text.trim().length < 4) return;
    setState(() {
      _loading = true;
      _error = null;
      _customerName = null;
    });
    try {
      final res = await ref.read(apiClientProvider).post(
        '/v1/billers/$_selectedBillerId/lookup',
        data: {'customer_ref': _refCtrl.text.trim()},
      ) as Map<String, dynamic>;
      if (!mounted) return;
      if (res['found'] == true) {
        setState(() => _customerName = res['customer_name']?.toString());
      } else {
        setState(() => _error = 'Customer reference not found.');
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pay() async {
    final pesewas = parseCedisToPesewas(_amountCtrl.text);
    if (_accountId == null || _selectedBillerId == null || pesewas == null) {
      setState(() => _error = 'Enter a valid amount and reference.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final quote = await ref.read(apiClientProvider).post(
        '/v1/payments/quotes',
        data: {
          'kind': 'payment',
          'account_id': _accountId,
          'amount_pesewas': pesewas,
          'biller_id': _selectedBillerId,
          'customer_ref': _refCtrl.text.trim(),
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
    return Scaffold(
      appBar: AppBar(title: const Text('Pay Bill')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          DropdownButtonFormField<String>(
            initialValue: _selectedBillerId,
            items: _billers
                .map(
                  (b) => DropdownMenuItem(
                    value: b['id'].toString(),
                    child: Text(b['name'].toString()),
                  ),
                )
                .toList(),
            onChanged: (v) => setState(() {
              _selectedBillerId = v;
              _customerName = null;
            }),
            decoration: const InputDecoration(labelText: 'Biller'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _refCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Meter / customer reference',
                    hintText: '0542871934',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(84, 52),
                ),
                onPressed: _loading ? null : _lookup,
                child: const Text('Lookup'),
              ),
            ],
          ),
          if (_customerName != null) ...[
            const SizedBox(height: 8),
            Text(
              'Account holder: $_customerName',
              style: const TextStyle(
                color: NovaColors.successInk,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            controller: _amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Amount (GH₵)',
              hintText: '100.00',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: NovaColors.failedInk)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _loading ? null : _pay,
            child: const Text('Review Quote'),
          ),
        ],
      ),
    );
  }
}
