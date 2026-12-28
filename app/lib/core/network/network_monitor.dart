import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ember_bank/core/config/app_config.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';

enum NetworkTransport {
  wifi,
  mobile,
  ethernet,
  vpn,
  other,
  offline;

  String get label => switch (this) {
        NetworkTransport.wifi => 'Wi-Fi',
        NetworkTransport.mobile => 'Mobile data',
        NetworkTransport.ethernet => 'Ethernet',
        NetworkTransport.vpn => 'VPN',
        NetworkTransport.other => 'Online',
        NetworkTransport.offline => 'Offline',
      };
}

enum ServerConnectionPhase {
  connected,
  offline,
  reconnecting,
  serverUnavailable,
}

class NetworkStatusState {
  const NetworkStatusState({
    this.transport = NetworkTransport.other,
    this.phase = ServerConnectionPhase.connected,
    this.activeEndpoint,
    this.checking = false,
  });

  final NetworkTransport transport;
  final ServerConnectionPhase phase;
  final String? activeEndpoint;
  final bool checking;

  bool get isHttps =>
      activeEndpoint != null && AppConfig.isHttpsUrl(activeEndpoint!);

  bool get showBanner => phase != ServerConnectionPhase.connected;

  String get bannerMessage => switch (phase) {
        ServerConnectionPhase.connected => 'Connected securely',
        ServerConnectionPhase.offline =>
          'No internet connection — Ember Bank will reconnect automatically.',
        ServerConnectionPhase.reconnecting =>
          'Network switched (${transport.label}) — reconnecting securely…',
        ServerConnectionPhase.serverUnavailable =>
          'Ember Bank server is temporarily unreachable on ${transport.label}.',
      };

  NetworkStatusState copyWith({
    NetworkTransport? transport,
    ServerConnectionPhase? phase,
    String? activeEndpoint,
    bool? checking,
  }) {
    return NetworkStatusState(
      transport: transport ?? this.transport,
      phase: phase ?? this.phase,
      activeEndpoint: activeEndpoint ?? this.activeEndpoint,
      checking: checking ?? this.checking,
    );
  }
}

class NetworkMonitor extends Notifier<NetworkStatusState> {
  StreamSubscription<List<ConnectivityResult>>? _sub;
  bool _hadFirstSnapshot = false;

  @override
  NetworkStatusState build() {
    ref.onDispose(() {
      _sub?.cancel();
      _sub = null;
    });
    Future.microtask(_startListening);
    return const NetworkStatusState();
  }

  static NetworkTransport _classify(List<ConnectivityResult> results) {
    if (results.isEmpty ||
        results.every((r) => r == ConnectivityResult.none)) {
      return NetworkTransport.offline;
    }
    if (results.contains(ConnectivityResult.wifi)) {
      return NetworkTransport.wifi;
    }
    if (results.contains(ConnectivityResult.mobile)) {
      return NetworkTransport.mobile;
    }
    if (results.contains(ConnectivityResult.ethernet)) {
      return NetworkTransport.ethernet;
    }
    if (results.contains(ConnectivityResult.vpn)) {
      return NetworkTransport.vpn;
    }
    return NetworkTransport.other;
  }

  Future<void> _startListening() async {
    final connectivity = Connectivity();
    try {
      final initial = await connectivity.checkConnectivity();
      _hadFirstSnapshot = true;
      final transport = _classify(initial);
      if (transport == NetworkTransport.offline) {
        state = state.copyWith(
          transport: transport,
          phase: ServerConnectionPhase.offline,
        );
      } else {
        final api = ref.read(apiClientProvider);
        state = state.copyWith(
          transport: transport,
          activeEndpoint: api.resolvedBaseUrl,
        );
      }

      _sub = connectivity.onConnectivityChanged.listen(_onConnectivityChanged);
    } on MissingPluginException {
      // Unmocked platform channel in widget tests: stay quietly in connected state.
    } catch (_) {
      // Ignore platform observer errors on unsupported hosts.
    }
  }

  Future<void> _onConnectivityChanged(List<ConnectivityResult> results) async {
    final nextTransport = _classify(results);
    final prevTransport = state.transport;
    final prevPhase = state.phase;

    if (nextTransport == NetworkTransport.offline) {
      state = state.copyWith(
        transport: NetworkTransport.offline,
        phase: ServerConnectionPhase.offline,
        checking: false,
      );
      return;
    }

    if (!_hadFirstSnapshot) {
      _hadFirstSnapshot = true;
      state = state.copyWith(transport: nextTransport);
      return;
    }

    // Network interface switched (e.g. Wi-Fi <-> Mobile Data) or came back online.
    final interfaceChanged = nextTransport != prevTransport ||
        prevPhase != ServerConnectionPhase.connected;
    if (!interfaceChanged) return;

    final api = ref.read(apiClientProvider);
    api.handleNetworkInterfaceChanged(
      isMobileData: nextTransport == NetworkTransport.mobile,
    );

    state = state.copyWith(
      transport: nextTransport,
      phase: ServerConnectionPhase.reconnecting,
      checking: true,
    );

    await recheckServer(notifyAuthOnRecovery: true);
  }

  Future<bool> recheckServer({bool notifyAuthOnRecovery = true}) async {
    final api = ref.read(apiClientProvider);
    state = state.copyWith(checking: true);
    final custom = await ref
        .read(tokenStorageProvider)
        .readCustomApiBaseUrl()
        .catchError((Object _) => null);

    String? reachable;
    if (custom != null && custom.trim().isNotEmpty) {
      final ok = await api.probeHealth(custom);
      if (ok) reachable = AppConfig.normalizeBaseUrl(custom);
    }
    reachable ??= await api.discoverReachableBaseUrl();

    if (reachable != null) {
      state = state.copyWith(
        phase: ServerConnectionPhase.connected,
        activeEndpoint: reachable,
        checking: false,
      );
      if (notifyAuthOnRecovery) {
        unawaited(
          ref
              .read(authControllerProvider.notifier)
              .onNetworkRestored()
              .catchError((Object _) {}),
        );
      }
      return true;
    }

    state = state.copyWith(
      phase: state.transport == NetworkTransport.offline
          ? ServerConnectionPhase.offline
          : ServerConnectionPhase.serverUnavailable,
      checking: false,
    );
    return false;
  }
}

final networkMonitorProvider =
    NotifierProvider<NetworkMonitor, NetworkStatusState>(NetworkMonitor.new);
