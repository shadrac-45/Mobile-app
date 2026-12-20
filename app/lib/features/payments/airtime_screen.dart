import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_bank/core/formatters/money_formatter.dart';
import 'package:nova_bank/core/network/api_client.dart';
import 'package:nova_bank/core/providers.dart';
import 'package:nova_bank/core/theme/nova_theme.dart';
import 'package:nova_bank/features/payments/pin_confirm_sheet.dart';

class AirtimeScreen extends ConsumerStatefulWidget {
  const AirtimeScreen({super.key, this.accountId});

  final String? accountId;

  @override
  ConsumerState<AirtimeScreen> createState() => _AirtimeScreenState();
}

class _AirtimeScreenState extends ConsumerState<AirtimeScreen> {
  final _phoneCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  List<Map<String, dynamic>> _networks = [];
  String? _selectedNetworkId;
  String? _accountId;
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
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final api = ref.read(apiClientProvider);
    try {
      final list = await api.get('/v1/networks') as List<dynamic>;
      if (_accountId == null) {
        final accts = await api.get('/v1/accounts') as List<dynamic>;
        if (accts.isNotEmpty) {
          _accountId = (accts.first as Map<String, dynamic>)['id'].toString();
        }
      }
      if (!mounted) return;
      setState(() {
        _networks = list.map((e) => e as Map<String, dynamic>).toList();
        if (_networks.isNotEmpty) {
          _selectedNetworkId = _networks.first['id'].toString();
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    }
  }

  Future<void> _buy() async {
    final pesewas = parseCedisToPesewas(_amountCtrl.text);
    if (_accountId == null || _selectedNetworkId == null || pesewas == null) {
      setState(() => _error = 'Enter a valid phone number and amount.');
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
          'kind': 'purchase',
          'account_id': _accountId,
          'amount_pesewas': pesewas,
          'network_id': _selectedNetworkId,
          'phone_number': _phoneCtrl.text.trim(),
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
      appBar: AppBar(title: const Text('Buy Airtime')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          DropdownButtonFormField<String>(
            initialValue: _selectedNetworkId,
            items: _networks
                .map(
                  (n) => DropdownMenuItem(
                    value: n['id'].toString(),
                    child: Text(n['name'].toString()),
                  ),
                )
                .toList(),
            onChanged: (v) => setState(() => _selectedNetworkId = v),
            decoration: const InputDecoration(labelText: 'Network'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Phone number',
              hintText: '0245550101',
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            children: ['5', '10', '20', '50'].map((amt) {
              return ActionChip(
                label: Text('GH₵ $amt'),
                onPressed: () => _amountCtrl.text = amt,
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Amount (GH₵)',
              helperText: 'Airtime purchases are fee-free.',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: NovaColors.failedInk)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _loading ? null : _buy,
            child: const Text('Review Quote'),
          ),
        ],
      ),
    );
  }
}
