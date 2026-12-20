import 'package:flutter/material.dart';
import 'package:nova_bank/core/theme/nova_theme.dart';

/// Searchable, text-only list of licensed banks in Ghana (NB-UI-1.0 §2.2, TRF-13).
/// No bank logos, icons, or brand colours are used anywhere in this screen.
class ChooseBankScreen extends StatefulWidget {
  const ChooseBankScreen({
    super.key,
    required this.banks,
    this.selectedBankId,
  });

  final List<Map<String, dynamic>> banks;
  final String? selectedBankId;

  @override
  State<ChooseBankScreen> createState() => _ChooseBankScreenState();
}

class _ChooseBankScreenState extends State<ChooseBankScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filteredBanks {
    final sorted = List<Map<String, dynamic>>.from(widget.banks)
      ..sort(
        (a, b) => (a['name']?.toString() ?? '').toLowerCase().compareTo(
              (b['name']?.toString() ?? '').toLowerCase(),
            ),
      );
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return sorted;
    return sorted.where((bank) {
      final name = (bank['name']?.toString() ?? '').toLowerCase();
      final official = (bank['official_name']?.toString() ?? '').toLowerCase();
      final terms = (bank['search_terms']?.toString() ?? '').toLowerCase();
      return name.contains(q) || official.contains(q) || terms.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final banks = _filteredBanks;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Choose bank')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? NovaColors.darkSurface2 : NovaColors.pendingBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark
                      ? NovaColors.darkLine
                      : NovaColors.pendingInk.withValues(alpha: 0.25),
                ),
              ),
              child: Text(
                'Bank names are real. Every account in this demo is simulated.',
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? NovaColors.darkInk : NovaColors.pendingInk,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (value) => setState(() => _query = value),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Search banks',
                hintText: 'Name, official name, or abbreviation (e.g. GCB)',
                suffixIcon: _query.isNotEmpty
                    ? TextButton(
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                        child: const Text('Clear'),
                      )
                    : null,
              ),
            ),
          ),
          Expanded(
            child: banks.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No banks match your search.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: banks.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final bank = banks[index];
                      final isSelected =
                          bank['id']?.toString() == widget.selectedBankId;
                      return InkWell(
                        key: ValueKey('bank-row-${bank['code'] ?? index}'),
                        onTap: () => Navigator.pop(context, bank),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 52),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 14,
                          ),
                          color: isSelected
                              ? (isDark
                                  ? NovaColors.darkSurface2
                                  : NovaColors.brandTint)
                              : null,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            bank['name']?.toString() ?? '',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: isDark
                                  ? NovaColors.darkInk
                                  : NovaColors.lightInk,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
