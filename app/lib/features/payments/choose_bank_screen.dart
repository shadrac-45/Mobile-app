import 'package:flutter/material.dart';
import 'package:ember_bank/core/theme/glass_tokens.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/core/widgets/ember_glass.dart';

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
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: EmberGlassSurface(
              level: GlassLevel.level1,
              borderRadius: 14,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: isDark ? EmberColors.brandInkDark : EmberColors.brand,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Bank names are real. Every account in this demo is simulated.',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark
                            ? EmberColors.darkInk
                            : EmberColors.lightInk,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (value) => setState(() => _query = value),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search 23 banks (e.g. GCB, Stanbic, ADB)...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear',
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close_rounded, size: 20),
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
                : Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      0,
                      16,
                      MediaQuery.paddingOf(context).bottom + 16,
                    ),
                    child: Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListView.separated(
                        padding: EdgeInsets.zero,
                        itemCount: banks.length,
                        separatorBuilder: (_, _) => const Divider(
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                        ),
                        itemBuilder: (context, index) {
                          final bank = banks[index];
                          final isSelected =
                              bank['id']?.toString() == widget.selectedBankId;
                          // Strictly text-only inside bank-row-* (no Image or Icon widgets per TRF-13).
                          return InkWell(
                            key: ValueKey('bank-row-${bank['code'] ?? index}'),
                            onTap: () => Navigator.pop(context, bank),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 52),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              color: isSelected
                                  ? (isDark
                                      ? EmberColors.darkSurface2
                                      : EmberColors.brandTint)
                                  : null,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      bank['name']?.toString() ?? '',
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: isSelected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: isDark
                                            ? EmberColors.darkInk
                                            : EmberColors.lightInk,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isSelected
                                          ? (isDark
                                              ? EmberColors.brandElectric
                                              : EmberColors.brand)
                                          : Colors.transparent,
                                      border: Border.all(
                                        color: isSelected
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
                          );
                        },
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
