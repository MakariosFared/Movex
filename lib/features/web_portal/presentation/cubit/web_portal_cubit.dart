import 'dart:async';
import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:movex/core/network/movex_local_server.dart';
import 'package:movex/features/discovery/data/udp_discovery_service.dart';
import 'package:movex/features/web_portal/data/portal_share_registry.dart';

class WebPortalState extends Equatable {
  const WebPortalState({
    this.portalEnabled = true,
    this.pinRequired = false,
    this.pin = '4829',
    this.sharedFiles = const [],
  });

  final bool portalEnabled;
  final bool pinRequired;
  final String pin;
  final List<PortalSharedFile> sharedFiles;

  WebPortalState copyWith({
    bool? portalEnabled,
    bool? pinRequired,
    String? pin,
    List<PortalSharedFile>? sharedFiles,
  }) {
    return WebPortalState(
      portalEnabled: portalEnabled ?? this.portalEnabled,
      pinRequired: pinRequired ?? this.pinRequired,
      pin: pin ?? this.pin,
      sharedFiles: sharedFiles ?? this.sharedFiles,
    );
  }

  @override
  List<Object?> get props => [portalEnabled, pinRequired, pin, sharedFiles];
}

class WebPortalCubit extends Cubit<WebPortalState> {
  WebPortalCubit({
    required MovexLocalServer server,
    required PortalShareRegistry registry,
    required this._discovery,
  })  : _server = server,
        _registry = registry,
        super(
          WebPortalState(
            portalEnabled: server.portalEnabled,
            pinRequired: server.pinRequired,
            pin: server.pin,
            sharedFiles: registry.items,
          ),
        ) {
    _sub = _registry.stream.listen((items) {
      if (!isClosed) emit(state.copyWith(sharedFiles: items));
    });
  }

  final MovexLocalServer _server;
  final PortalShareRegistry _registry;
  final UdpDiscoveryService _discovery;
  StreamSubscription<List<PortalSharedFile>>? _sub;

  void setPortalEnabled(bool enabled) {
    _server.configurePortal(portalEnabled: enabled);
    _discovery.updateServerState(httpPort: _server.port, portalEnabled: enabled);
    emit(state.copyWith(portalEnabled: enabled));
  }

  void setPinRequired(bool requiredPin) {
    _server.configurePortal(pinRequired: requiredPin);
    emit(state.copyWith(pinRequired: requiredPin));
  }

  void regeneratePin() {
    final nextPin = _server.regeneratePin();
    emit(state.copyWith(pin: nextPin));
  }

  Future<void> shareFiles(List<File> files) async {
    await _registry.addFiles(files);
  }

  void removeSharedFile(String id) {
    _registry.removeFile(id);
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
