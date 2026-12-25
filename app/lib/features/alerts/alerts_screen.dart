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
          TextButton(onPressed: _markAllRead, child: const Text('Mark read')),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Active Alerts',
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
                                alert['title'].toString(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            StatusBadge(status: alert['kind'].toString()),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(alert['subtitle'].toString()),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(120, 38),
                            ),
                            onPressed: () => _recognise(alert['id'].toString()),
                            child: const Text('I recognise this'),
                          ),
                        ),
                      ],
                    ),
                  ),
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
                  child: ListTile(
                    title: Text(d['title'].toString()),
                    subtitle: Text('${d['reference']} · ${d['reason']}'),
                    trailing: StatusBadge(status: d['status'].toString()),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
