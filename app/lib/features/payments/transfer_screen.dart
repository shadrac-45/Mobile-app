import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ember_bank/core/formatters/money_formatter.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_glass.dart';
import 'package:ember_bank/features/payments/choose_bank_screen.dart';
import 'package:ember_bank/features/payments/pin_confirm_sheet.dart';

class TransferScreen extends ConsumerStatefulWidget {
  const TransferScreen({super.key, this.accountId});

  final String? accountId;

  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  final _acctCtrl = TextEditingController();
  final _acctFocus = FocusNode();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  List<Map<String, dynamic>> _banks = [];
  String? _selectedBankId;
  String? _selectedBankName;
  String? _accountId;
  String? _accountMasked;
  int? _availablePesewas;
  String? _verifiedName;
  bool _notFound = false;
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
    _acctFocus.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  String get _cleanedAccountNumber => _acctCtrl.text.trim();

  String? get _checkDisabledReason {
    if (_selectedBankId == null) return 'Choose a destination bank first.';
    if (!RegExp(r'^\d{10}$').hasMatch(_cleanedAccountNumber)) {
      return 'Enter a 10-digit account number to check recipient.';
    }
    return null;
  }

  String? get _disabledReason {
    if (_accountId == null) return 'Loading your account...';
    if (_selectedBankId == null) return 'Choose a destination bank.';
    if (_verifiedName == null) return 'Check the recipient account number first.';
    if (parseCedisToPesewas(_amountCtrl.text) == null) {
      return 'Enter an amount greater than GH₵ 0.00.';
    }
    return null;
  }

  Future<void> _init() async {
    final api = ref.read(apiClientProvider);
    try {
      final banks = await api.get('/v1/banks') as List<dynamic>;
      final accts = await api.get('/v1/accounts') as List<dynamic>;
      Map<String, dynamic>? matchedAcct;
      for (final raw in accts) {
        final m = raw as Map<String, dynamic>;
        if (_accountId == null || m['id'].toString() == _accountId) {
          matchedAcct = m;
          break;
        }
      }
      if (!mounted) return;
      setState(() {
        _banks = banks.map((e) => e as Map<String, dynamic>).toList();
        if (matchedAcct != null) {
          _accountId ??= matchedAcct['id'].toString();
          _accountMasked = matchedAcct['account_number_masked']?.toString();
          _availablePesewas =
              (matchedAcct['available_balance_pesewas'] as num?)?.toInt();
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    }
  }

  void _fillDemoRecipient() {
    Map<String, dynamic>? gcb;
    for (final b in _banks) {
      final name = (b['name'] ?? '').toString().toLowerCase();
      if (name.contains('gcb')) {
        gcb = b;
        break;
      }
    }
    setState(() {
      if (gcb != null) {
        _selectedBankId = gcb['id']?.toString();
        _selectedBankName = gcb['name']?.toString();
      }
      _acctCtrl.text = '1000200030';
      _verifiedName = null;
      _notFound = false;
      _error = null;
    });
  }

  Future<void> _openChooseBank() async {
    final chosen = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => ChooseBankScreen(
          banks: _banks,
          selectedBankId: _selectedBankId,
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _selectedBankId = chosen['id']?.toString();
      _selectedBankName = chosen['name']?.toString();
      _verifiedName = null;
      _notFound = false;
      _error = null;
    });
  }

  void _editRecipientDetails() {
    setState(() {
      _verifiedName = null;
      _notFound = false;
      _error = null;
    });
    _acctFocus.requestFocus();
  }

  void _showHelpDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Help finding an account'),
        content: const Text(
          'Check that both the bank and the 10-digit account number match. '
          'In this demo, only simulated accounts exist — for example, '
          'GCB Bank, 1000200030.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _lookup() async {
    if (_checkDisabledReason != null) return;
    setState(() {
      _loading = true;
      _error = null;
      _verifiedName = null;
      _notFound = false;
    });
    try {
      final res = await ref.read(apiClientProvider).post(
        '/v1/recipients/lookup',
        data: {
          'bank_id': _selectedBankId,
          'account_number': _cleanedAccountNumber,
        },
      ) as Map<String, dynamic>;
      if (!mounted) return;
      if (res['found'] == true) {
        setState(() {
          _verifiedName = res['recipient_name']?.toString();
          _notFound = false;
        });
      } else {
        setState(() {
          _verifiedName = null;
          _notFound = true;
        });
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
          'account_number': _cleanedAccountNumber,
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
    final checkReason = _checkDisabledReason;
    final reason = _disabledReason;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final enteredPesewas = parseCedisToPesewas(_amountCtrl.text);
    final feePesewas = enteredPesewas == null
        ? null
        : (enteredPesewas <= 50000 ? 100 : 250);

    return Scaffold(
      appBar: AppBar(title: const Text('Send Money')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (_availablePesewas != null) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? EmberColors.darkSurface
                      : EmberColors.lightSurface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isDark
                        ? EmberColors.darkLine
                        : EmberColors.lightLine,
                  ),
                ),
                child: Text(
                  'From: Everyday (${_accountMasked ?? '••••'})  ·  ${formatPesewas(_availablePesewas!)}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          // Card 1: Recipient Lookup & Verification
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Recipient',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      if (_verifiedName != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: EmberColors.successBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                size: 14,
                                color: EmberColors.successInk,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Verified',
                                style: TextStyle(
                                  color: EmberColors.successInk,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: _banks.isEmpty ? null : _openChooseBank,
                    borderRadius: BorderRadius.circular(16),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Destination bank',
                        suffixIcon: Icon(Icons.chevron_right_rounded),
                      ),
                      child: Text(
                        _selectedBankName ?? 'Choose bank',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: _selectedBankName == null
                              ? FontWeight.w400
                              : FontWeight.w600,
                          color: _selectedBankName == null
                              ? Theme.of(context).colorScheme.onSurfaceVariant
                              : Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _acctCtrl,
                    focusNode: _acctFocus,
                    keyboardType: TextInputType.number,
                    maxLength: 10,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {
                      _verifiedName = null;
                      _notFound = false;
                      _error = null;
                    }),
                    decoration: const InputDecoration(
                      labelText: 'Account number',
                      hintText: '1000200030',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Non-truncating interactive demo sample pill (fits 360dp cleanly)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: _fillDemoRecipient,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? EmberColors.darkSurface2
                              : EmberColors.lightSurface2,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Example for the demo: GCB Bank, 1000200030',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_verifiedName == null) ...[
                    const SizedBox(height: 12),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed:
                          (_loading || checkReason != null) ? null : _lookup,
                      child: const Text('Check recipient'),
                    ),
                    if (checkReason != null && !_notFound)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          checkReason,
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                  if (_verifiedName != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: EmberColors.successBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: EmberColors.successInk.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: EmberColors.successInk,
                            size: 22,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Account found',
                                  style: TextStyle(
                                    color: EmberColors.successInk,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  _verifiedName!,
                                  style: const TextStyle(
                                    color: EmberColors.successInk,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  '${_selectedBankName ?? ''} · $_cleanedAccountNumber',
                                  style: const TextStyle(
                                    color: EmberColors.successInk,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              minimumSize: const Size(52, 44),
                            ),
                            onPressed: _editRecipientDetails,
                            child: const Text('Edit'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_notFound) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: EmberColors.failedBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: EmberColors.failedInk.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'We could not find this account',
                            style: TextStyle(
                              color: EmberColors.failedInk,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'No money has been deducted.',
                            style: TextStyle(color: EmberColors.failedInk),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              OutlinedButton(
                                onPressed: _editRecipientDetails,
                                child: const Text('Edit recipient details'),
                              ),
                              TextButton(
                                onPressed: _showHelpDialog,
                                child: const Text('Get help'),
                              ),
                            ],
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
          // Card 2: Transfer Amount & Note
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Amount & Note',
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
                      hintText: '200.00',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: ['50', '100', '200', '500'].map((amt) {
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
                  if (enteredPesewas != null && feePesewas != null) ...[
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
                        'Transfer fee: ${formatPesewas(feePesewas)}  ·  Total debit: ${formatPesewas(enteredPesewas + feePesewas)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: _noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Note (optional)',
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
            onPressed: (_loading || reason != null) ? null : _quoteAndConfirm,
            loading: _loading && _verifiedName != null,
            child: const Text('Review Transfer'),
          ),
          if (reason != null && _verifiedName != null)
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
