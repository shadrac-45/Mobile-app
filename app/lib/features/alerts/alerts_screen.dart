import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';

class AlertsScreen extends ConsumerStatefulWidget {
  const AlertsScreen({super.key});

  @override
  ConsumerState<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends ConsumerState<AlertsScreen> {
  List<Map<String, dynamic>> _alerts = [];
  List<Map<String, dynamic>> _disputes = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final api = ref.read(apiClientProvider);
      final alertsRes = await api.get(
        '/v1/alerts',
        queryParameters: {'include_resolved': false},
      ) as Map<String, dynamic>;
      final disputesRes =
          await api.get('/v1/disputes') as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _alerts = ((alertsRes['items'] as List<dynamic>?) ?? [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        _disputes = ((disputesRes['items'] as List<dynamic>?) ?? [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
      });
    } on ApiException {
      // Errors are reflected via empty/refresh state.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markAllRead() async {
    await ref.read(apiClientProvider).post('/v1/alerts/mark-read');
    _load();
  }

  Future<void> _recognise(String alertId) async {
    await ref.read(apiClientProvider).post('/v1/alerts/$alertId/recognise');
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Alerts & Disputes'),
        actions: [
          TextButton(
            onPressed: _markAllRead,
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _alerts.isEmpty
                  ? 'Active Alerts'
                  : 'Active Alerts (${_alerts.length})',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            if (_alerts.isEmpty && !_loading)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No unresolved alerts.'),
                ),
              )
            else
              for (final alert in _alerts)
                Builder(
                  builder: (context) {
                    final isDark =
                        Theme.of(context).brightness == Brightness.dark;
                    final kind = (alert['kind'] ?? '').toString().toLowerCase();
                    final isUnfamiliar = kind == 'unfamiliar';
                    final badgeBg = isUnfamiliar
                        ? (isDark
                            ? EmberColors.failedInk.withValues(alpha: 0.24)
                            : EmberColors.failedBg)
                        : (isDark
                            ? EmberColors.darkSurface2
                            : EmberColors.brandTint);
                    final badgeFg = isUnfamiliar
                        ? (isDark
                            ? EmberColors.failedInkDark
                            : EmberColors.failedInk)
                        : (isDark
                            ? EmberColors.brandInkDark
                            : EmberColors.brand);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: badgeBg,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    isUnfamiliar
                                        ? Icons.warning_amber_rounded
                                        : Icons.shield_outlined,
                                    color: badgeFg,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        alert['title'].toString(),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14.5,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        alert['subtitle'].toString(),
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                StatusBadge(status: alert['kind'].toString()),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerRight,
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(140, 40),
                                ),
                                onPressed: () =>
                                    _recognise(alert['id'].toString()),
                                child: const Text('I recognise this'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            const SizedBox(height: 20),
            Text(
              'Dispute Reports',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            if (_disputes.isEmpty && !_loading)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No dispute reports submitted.'),
                ),
              )
            else
              for (final d in _disputes)
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                d['title'].toString(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? EmberColors.darkSurface2
                                    : EmberColors.lightSurface2,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                d['reference'].toString(),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Reason: ${d['reason']}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        StatusBadge(status: d['status'].toString()),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
