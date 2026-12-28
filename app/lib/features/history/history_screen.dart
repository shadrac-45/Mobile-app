import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ember_bank/core/formatters/money_formatter.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/theme/glass_tokens.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _searchCtrl = TextEditingController();
  final List<Map<String, dynamic>> _items = [];
  String? _typeFilter;
  String? _nextCursor;
  bool _hasMore = false;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _items.clear();
        _nextCursor = null;
        _hasMore = false;
      }
    });
    try {
      final params = <String, dynamic>{'limit': 20};
      if (_searchCtrl.text.trim().isNotEmpty) {
        params['q'] = _searchCtrl.text.trim();
      }
      if (_typeFilter != null) params['type'] = _typeFilter;
      if (!reset && _nextCursor != null) params['cursor'] = _nextCursor;

      final data = await ref
          .read(apiClientProvider)
          .get('/v1/transactions', queryParameters: params)
          as Map<String, dynamic>;
      if (!mounted) return;
      final fetched = ((data['items'] as List<dynamic>?) ?? [])
          .map((e) => e as Map<String, dynamic>)
          .toList();
      setState(() {
        _items.addAll(fetched);
        _nextCursor = data['next_cursor']?.toString();
        _hasMore = data['has_more'] == true;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detail);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _isCredit(Map<String, dynamic> tx) {
    final dir = (tx['direction'] ?? '').toString().toUpperCase();
    if (dir == 'CREDIT' || dir == 'IN') return true;
    final typeLabel = (tx['type_label'] ?? '').toString().toLowerCase();
    final kind = (tx['kind'] ?? '').toString().toLowerCase();
    return typeLabel.contains('received') ||
        typeLabel.contains('credit') ||
        kind == 'credit' ||
        kind == 'received';
  }

  IconData _iconForTx(Map<String, dynamic> tx, bool isCredit) {
    if (isCredit) return Icons.south_west_rounded;
    final kind = (tx['kind'] ?? '').toString().toLowerCase();
    final typeLabel = (tx['type_label'] ?? '').toString().toLowerCase();
    if (kind == 'purchase' || typeLabel.contains('airtime')) {
      return Icons.phone_android_rounded;
    }
    if (typeLabel.contains('electricity') || typeLabel.contains('power')) {
      return Icons.bolt_rounded;
    }
    if (typeLabel.contains('online')) {
      return Icons.shopping_bag_outlined;
    }
    if (kind == 'payment' || typeLabel.contains('bill')) {
      return Icons.receipt_long_outlined;
    }
    return Icons.swap_horiz_rounded;
  }

  String _formatDate(Object? raw) {
    if (raw == null) return '';
    final dt = DateTime.tryParse(raw.toString())?.toLocal();
    if (dt == null) return '';
    return DateFormat('d MMM, h:mm a').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _load(reset: true),
              decoration: InputDecoration(
                hintText: 'Search reference or name...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() {});
                          _load(reset: true);
                        },
                      )
                    : null,
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (final entry in <(String?, String)>[
                  (null, 'All'),
                  ('transfer', 'Transfers'),
                  ('payment', 'Bills'),
                  ('purchase', 'Airtime'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(entry.$2),
                      selected: _typeFilter == entry.$1,
                      onSelected: (_) {
                        setState(() => _typeFilter = entry.$1);
                        _load(reset: true);
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _error!,
                style: const TextStyle(color: EmberColors.failedInk),
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _load(reset: true),
              child: ListView.builder(
                padding: EdgeInsets.fromLTRB(
                  16,
                  0,
                  16,
                  EmberGlassTokens.dockBottomClearance +
                      MediaQuery.paddingOf(context).bottom,
                ),
                itemCount: _items.length + (_hasMore ? 1 : 0),
                itemBuilder: (ctx, i) {
                  if (i == _items.length) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: OutlinedButton(
                        onPressed: _loading ? null : () => _load(),
                        child: const Text('Load more'),
                      ),
                    );
                  }
                  final tx = _items[i];
                  final amount = (tx['amount_pesewas'] as num?)?.toInt() ?? 0;
                  final status = (tx['status'] ?? 'PENDING').toString();
                  final id = tx['transaction_id'].toString();
                  final isCredit = _isCredit(tx);
                  final sign = isCredit ? '+ ' : '- ';
                  final dateText = _formatDate(tx['created_at']);
                  final typeLabel = (tx['type_label'] ?? '').toString();
                  final subtitle = [
                    if (typeLabel.isNotEmpty) typeLabel,
                    if (dateText.isNotEmpty) dateText,
                  ].join(' · ');
                  final refText = (tx['reference'] ?? '').toString();
                  final amountColor = isCredit
                      ? (isDark
                          ? EmberColors.successInkDark
                          : EmberColors.successInk)
                      : (isDark ? EmberColors.darkInk : EmberColors.lightInk);
                  final leadBg = isCredit
                      ? (isDark
                          ? EmberColors.successInk.withValues(alpha: 0.22)
                          : EmberColors.successBg)
                      : (isDark
                          ? EmberColors.darkSurface2
                          : EmberColors.lightSurface2);
                  final leadFg = isCredit
                      ? (isDark
                          ? EmberColors.successInkDark
                          : EmberColors.successInk)
                      : (isDark
                          ? EmberColors.brandInkDark
                          : EmberColors.brandInk);

                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => context.push('/receipt/$id'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: leadBg,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _iconForTx(tx, isCredit),
                                color: leadFg,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (tx['counterparty_name'] ?? 'Transaction')
                                        .toString(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                  ),
                                  if (subtitle.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                  if (refText.isNotEmpty) ...[
                                    const SizedBox(height: 5),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? EmberColors.darkSurface2
                                            : EmberColors.lightSurface2,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        refText,
                                        maxLines: 1,
                                        softWrap: false,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 0.2,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '$sign${formatPesewas(amount)}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    color: amountColor,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                StatusBadge(status: status),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
