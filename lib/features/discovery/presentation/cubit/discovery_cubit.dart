import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:movex/core/network/lan_ip_helper.dart';
import 'package:movex/core/network/movex_local_server.dart';
import 'package:movex/features/discovery/data/udp_discovery_service.dart';
import 'package:movex/features/discovery/domain/entities/peer_device.dart';

class DiscoveryState extends Equatable {
  const DiscoveryState({
    this.peers = const [],
    this.lanIp,
    this.httpPort = 45846,
    this.serverRunning = false,
    this.isLoading = true,
    this.errorMessage,
  });

  final List<PeerDevice> peers;
  final String? lanIp;
  final int httpPort;
  final bool serverRunning;
  final bool isLoading;
  final String? errorMessage;

  String? get portalUrl => lanIp == null ? null : 'http://$lanIp:$httpPort';

  DiscoveryState copyWith({
    List<PeerDevice>? peers,
    String? lanIp,
    int? httpPort,
    bool? serverRunning,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return DiscoveryState(
      peers: peers ?? this.peers,
      lanIp: lanIp ?? this.lanIp,
      httpPort: httpPort ?? this.httpPort,
      serverRunning: serverRunning ?? this.serverRunning,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        peers,
        lanIp,
        httpPort,
        serverRunning,
        isLoading,
        errorMessage,
      ];
}

class DiscoveryCubit extends Cubit<DiscoveryState> {
  DiscoveryCubit({
    required this._discovery,
    required this._server,
  })  : super(const DiscoveryState());

  final UdpDiscoveryService _discovery;
  final MovexLocalServer _server;
  StreamSubscription<List<PeerDevice>>? _sub;

  Future<void> init() async {
    _sub ??= _discovery.peersStream.listen((peers) {
      if (!isClosed) {
        emit(state.copyWith(peers: peers, isLoading: false, clearError: true));
      }
    });

    try {
      final port = await _server.start();
      await _discovery.start(
        httpPort: port,
        portalEnabled: _server.portalEnabled,
      );
      final ip = await LanIpHelper.getPrimaryLanIp();
      if (isClosed) return;
      emit(
        state.copyWith(
          peers: _discovery.currentPeers,
          lanIp: ip,
          httpPort: port,
          serverRunning: _server.isRunning,
          isLoading: false,
          clearError: true,
        ),
      );
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(isLoading: false, errorMessage: e.toString()));
    }
  }

  Future<void> refresh() async {
    await _discovery.refreshNow();
    final ip = await LanIpHelper.getPrimaryLanIp();
    if (isClosed) return;
    emit(
      state.copyWith(
        peers: _discovery.currentPeers,
        lanIp: ip,
        httpPort: _server.port,
        serverRunning: _server.isRunning,
        clearError: true,
      ),
    );
  }

  Future<PeerDevice> connectManual(String ip, int port) async {
    final peer = await _discovery.addManualPeer(ip, port);
    if (!isClosed) {
      emit(state.copyWith(peers: _discovery.currentPeers, clearError: true));
    }
    return peer;
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
