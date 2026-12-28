import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ember_bank/core/formatters/money_formatter.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_glass.dart';
import 'package:ember_bank/features/payments/pin_confirm_sheet.dart';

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

  String? get _disabledReason {
    if (_accountId == null) return 'Loading your account...';
    if (_selectedNetworkId == null) return 'Select a mobile network.';
    if (!RegExp(r'^0\d{9}$').hasMatch(_phoneCtrl.text.trim())) {
      return 'Enter a 10-digit phone number starting with 0.';
    }
    if (parseCedisToPesewas(_amountCtrl.text) == null) {
      return 'Choose or enter an amount greater than GH₵ 0.00.';
    }
    return null;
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
    if (_disabledReason != null || pesewas == null) return;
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
    final reason = _disabledReason;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final enteredPesewas = parseCedisToPesewas(_amountCtrl.text);

    return Scaffold(
      appBar: AppBar(title: const Text('Airtime')),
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
                    'Network & Phone Number',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  // NB-UI-1.0 §3 (AIR-01): Text-only networks from one list, no Image/Icon inside network-option-*.
                  ..._networks.map((n) {
                    final id = n['id'].toString();
                    final name = n['name'].toString();
                    final helperText = n['helper_text']?.toString();
                    final selected = _selectedNetworkId == id;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        key: ValueKey('network-option-${n['code'] ?? id}'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() => _selectedNetworkId = id),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 52),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? (isDark
                                    ? EmberColors.darkSurface2
                                    : EmberColors.brandTint)
                                : (isDark
                                    ? EmberColors.darkSurface
                                    : EmberColors.lightSurface),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: selected
                                  ? (isDark
                                      ? EmberColors.brandElectric
                                      : EmberColors.brand)
                                  : (isDark
                                      ? EmberColors.darkLine
                                      : EmberColors.lightLine),
                              width: selected ? 1.6 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: isDark
                                            ? EmberColors.darkInk
                                            : EmberColors.lightInk,
                                      ),
                                    ),
                                    if (helperText != null &&
                                        helperText.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        helperText,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              Container(
                                width: 18,
                                height: 18,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: selected
                                      ? (isDark
                                          ? EmberColors.brandElectric
                                          : EmberColors.brand)
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: selected
                                        ? (isDark
                                            ? EmberColors.brandElectric
                                            : EmberColors.brand)
                                        : (isDark
                                            ? EmberColors.darkLine
                                            : EmberColors.lightLine),
                                    width: 1.6,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    maxLength: 10,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Phone number',
                      hintText: '0245550101',
                      counterText: '',
                    ),
                  ),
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
                    'Top-Up Amount',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: ['5', '10', '20', '50'].map((amt) {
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
                    ),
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
                          ? 'Fee: GH₵ 0.00 (Free)'
                          : 'Fee: GH₵ 0.00 (Free)  ·  Total: ${formatPesewas(enteredPesewas)}',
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
            onPressed: (_loading || reason != null) ? null : _buy,
            loading: _loading,
            child: const Text('Review Purchase'),
          ),
          if (reason != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                reason,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
