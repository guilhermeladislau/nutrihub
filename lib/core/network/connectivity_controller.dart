import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Estado efetivo de conectividade considerado pelo motor de sincronizacao.
enum NetworkStatus {
  online('Online'),
  offline('Sem internet'),
  simulatedAirplane('Modo avião simulado');

  const NetworkStatus(this.labelPtBr);

  final String labelPtBr;

  bool get isOnline => this == NetworkStatus.online;
}

/// Estado combinado entre rede do dispositivo e simulacao de modo aviao.
final class ConnectivityState {
  const ConnectivityState({
    required this.platformConnected,
    required this.simulatedAirplaneMode,
  });

  final bool platformConnected;
  final bool simulatedAirplaneMode;

  NetworkStatus get status {
    if (simulatedAirplaneMode) {
      return NetworkStatus.simulatedAirplane;
    }
    return platformConnected ? NetworkStatus.online : NetworkStatus.offline;
  }

  bool get isOnline => status.isOnline;

  ConnectivityState copyWith({
    bool? platformConnected,
    bool? simulatedAirplaneMode,
  }) {
    return ConnectivityState(
      platformConnected: platformConnected ?? this.platformConnected,
      simulatedAirplaneMode:
          simulatedAirplaneMode ?? this.simulatedAirplaneMode,
    );
  }
}

/// Controlador reativo de conectividade com suporte a Modo Aviao simulado
/// para validacao local e testes automatizados offline -> online.
class ConnectivityController extends Notifier<ConnectivityState> {
  ConnectivityController({
    this._connectivity,
    this._listenToPlatform = true,
  });

  final Connectivity? _connectivity;
  final bool _listenToPlatform;
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _disposed = false;

  @override
  ConnectivityState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      final sub = _subscription;
      if (sub != null) {
        unawaited(sub.cancel());
      }
    });

    if (_listenToPlatform) {
      unawaited(_initPlatformConnectivity());
    }

    return const ConnectivityState(
      platformConnected: true,
      simulatedAirplaneMode: false,
    );
  }

  Future<void> _initPlatformConnectivity() async {
    final plugin = _connectivity ?? Connectivity();
    try {
      final initial = await plugin.checkConnectivity();
      if (!_disposed) {
        state = state.copyWith(
          platformConnected: _hasNetworkAccess(initial),
        );
      }

      _subscription = plugin.onConnectivityChanged.listen(
        (results) {
          if (_disposed) {
            return;
          }
          state = state.copyWith(
            platformConnected: _hasNetworkAccess(results),
          );
        },
        onError: (_) {
          // Em plataformas/testes sem canal nativo, mantem estado atual.
        },
      );
    } on MissingPluginException {
      // Ambiente headless de teste: mantem `platformConnected = true`.
    } on PlatformException {
      // Falha transitoria de consulta de rede: mantem fallback seguro.
    }
  }

  /// Ativa ou desativa a simulacao de Modo Aviao na UI/testes.
  void setSimulatedAirplaneMode(bool enabled) {
    state = state.copyWith(simulatedAirplaneMode: enabled);
  }

  /// Permite simular queda ou retorno de rede em testes unitarios/widget.
  void setPlatformConnectivityForTesting(bool hasConnection) {
    state = state.copyWith(platformConnected: hasConnection);
  }

  static bool _hasNetworkAccess(List<ConnectivityResult> results) {
    if (results.isEmpty) {
      return false;
    }
    return results.any((result) => result != ConnectivityResult.none);
  }
}

final connectivityControllerProvider =
    NotifierProvider<ConnectivityController, ConnectivityState>(
      ConnectivityController.new,
    );
