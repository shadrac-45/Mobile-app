import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_bank/core/formatters/money_formatter.dart';
import 'package:nova_bank/core/network/api_client.dart';
import 'package:nova_bank/core/providers.dart';
import 'package:nova_bank/core/theme/nova_theme.dart';
import 'package:nova_bank/features/payments/choose_bank_screen.dart';
import 'package:nova_bank/features/payments/pin_confirm_sheet.dart';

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
      if (_accountId == null) {
        final accts = await api.get('/v1/accounts') as List<dynamic>;
        if (accts.isNotEmpty) {
          _accountId = (accts.first as Map<String, dynamic>)['id'].toString();
        }
      }
      if (!mounted) return;
      setState(() {
        _banks = banks.map((e) => e as Map<String, dynamic>).toList();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    }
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
    final checkReason = _checkDisabledReason;
    final reason = _disabledReason;
    return Scaffold(
      appBar: AppBar(title: const Text('Send Money')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          InkWell(
            onTap: _banks.isEmpty ? null : _openChooseBank,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Destination bank',
                suffixIcon: Icon(Icons.chevron_right),
              ),
              child: Text(
                _selectedBankName ?? 'Choose bank',
                style: TextStyle(
                  fontSize: 16,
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
              helperText: 'Example for the demo: GCB Bank, 1000200030',
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: (_loading || checkReason != null) ? null : _lookup,
            child: const Text('Check recipient'),
          ),
          if (checkReason != null && _verifiedName == null && !_notFound)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                checkReason,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (_verifiedName != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: NovaColors.successBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: NovaColors.successInk.withValues(alpha: 0.25),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Account found',
                    style: TextStyle(
                      color: NovaColors.successInk,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$_verifiedName · ${_selectedBankName ?? ''}',
                    style: const TextStyle(
                      color: NovaColors.successInk,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Account number: $_cleanedAccountNumber',
                    style: const TextStyle(
                      color: NovaColors.successInk,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(44, 44),
                    ),
                    onPressed: _editRecipientDetails,
                    child: const Text('Edit recipient details'),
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
                color: NovaColors.failedBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: NovaColors.failedInk.withValues(alpha: 0.25),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'We could not find this account',
                    style: TextStyle(
                      color: NovaColors.failedInk,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'No money has been deducted.',
                    style: TextStyle(color: NovaColors.failedInk),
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
