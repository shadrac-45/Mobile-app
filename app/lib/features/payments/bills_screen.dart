import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ember_bank/core/formatters/money_formatter.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_glass.dart';
import 'package:ember_bank/features/payments/pin_confirm_sheet.dart';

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
  String? _selectedOption;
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

  Map<String, dynamic>? get _selectedBiller {
    for (final b in _billers) {
      if (b['id'].toString() == _selectedBillerId) return b;
    }
    return null;
  }

  String get _refLabel {
    final biller = _selectedBiller;
    if (biller == null) return 'Customer reference';
    final category = (biller['category'] ?? '').toString().toLowerCase();
    return category == 'electricity' ? 'Meter number' : 'Customer reference';
  }

  List<String> get _optionChips {
    final opts = (_selectedBiller?['options'] as Map<String, dynamic>?) ?? {};
    final chips = opts['chips'];
    if (chips is List) {
      return chips.map((c) => c.toString()).toList();
    }
    return const [];
  }

  String? get _disabledReason {
    if (_accountId == null) return 'Loading your account...';
    if (_selectedBillerId == null) return 'Select a service provider.';
    if (_refCtrl.text.trim().length < 4) {
      return 'Enter your ${_refLabel.toLowerCase()}.';
    }
    if (parseCedisToPesewas(_amountCtrl.text) == null) {
      return 'Enter an amount greater than GH₵ 0.00.';
    }
    return null;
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
    if (_disabledReason != null || pesewas == null) return;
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
          'option': _selectedOption ?? '',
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
        await showEmberGlassBottomSheet<void>(
          context: context,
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
    final chips = _optionChips;
    final reason = _disabledReason;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final enteredPesewas = parseCedisToPesewas(_amountCtrl.text);

    return Scaffold(
      appBar: AppBar(title: const Text('Pay Bills')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Service Provider & Reference',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedBillerId,
                    items: _billers
                        .map(
                          (b) => DropdownMenuItem(
                            value: b['id'].toString(),
                            child: Text(
                              '${b['name']} — ${b['description']}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    isExpanded: true,
                    onChanged: (v) => setState(() {
                      _selectedBillerId = v;
                      _selectedOption = null;
                      _customerName = null;
                    }),
                    decoration: const InputDecoration(
                      labelText: 'Select service provider',
                    ),
                  ),
                  if (chips.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: chips.map((chip) {
                        return ChoiceChip(
                          label: Text(chip),
                          selected: _selectedOption == chip,
                          onSelected: (_) =>
                              setState(() => _selectedOption = chip),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _refCtrl,
                          onChanged: (_) =>
                              setState(() => _customerName = null),
                          decoration: InputDecoration(
                            labelText: _refLabel,
                            hintText: '0542871934',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(88, 52),
                        ),
                        onPressed: _loading ? null : _lookup,
                        child: const Text('Lookup'),
                      ),
                    ],
                  ),
                  if (_customerName != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: EmberColors.successBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: EmberColors.successInk.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: EmberColors.successInk,
                            size: 19,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Account holder: $_customerName',
                              style: const TextStyle(
                                color: EmberColors.successInk,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Payment Amount',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Amount (GH₵)',
                      hintText: '250.00',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: ['50', '100', '250', '500'].map((amt) {
                      final selected = _amountCtrl.text.trim() == amt ||
                          _amountCtrl.text.trim() == '$amt.00';
                      return ChoiceChip(
                        label: Text('GH₵ $amt'),
                        selected: selected,
                        onSelected: (_) =>
                            setState(() => _amountCtrl.text = amt),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? EmberColors.darkSurface2
                          : EmberColors.lightSurface2,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      enteredPesewas == null
                          ? 'Bill payment fee: GH₵ 2.00'
                          : 'Bill payment fee: GH₵ 2.00  ·  Total debit: ${formatPesewas(enteredPesewas + 200)}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: EmberColors.failedInk)),
          ],
          const SizedBox(height: 18),
          EmberGradientButton(
            onPressed: (_loading || reason != null) ? null : _pay,
            loading: _loading,
            child: const Text('Review Payment'),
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
