import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:movex/features/discovery/domain/entities/peer_device.dart';
import 'package:movex/features/trusted_devices/data/trusted_devices_repository.dart';
import 'package:movex/features/trusted_devices/domain/entities/trusted_device.dart';

class TrustedDevicesState extends Equatable {
  const TrustedDevicesState({this.devices = const []});

  final List<TrustedDevice> devices;

  bool isTrusted(String deviceId) =>
      devices.any((d) => d.deviceId == deviceId && d.autoAccept);

  @override
  List<Object?> get props => [devices];
}

class TrustedDevicesCubit extends Cubit<TrustedDevicesState> {
  TrustedDevicesCubit(this._repo)
      : super(TrustedDevicesState(devices: _repo.getAll())) {
    _sub = _repo.stream.listen((devices) {
      if (!isClosed) emit(TrustedDevicesState(devices: devices));
    });
  }

  final TrustedDevicesRepository _repo;
  StreamSubscription<List<TrustedDevice>>? _sub;

  Future<void> toggleTrustForPeer(PeerDevice peer) async {
    if (_repo.isTrusted(peer.deviceId)) {
      await _repo.removeTrusted(peer.deviceId);
    } else {
      await _repo.trustDevice(
        TrustedDevice(
          deviceId: peer.deviceId,
          alias: peer.alias,
          platform: peer.platform,
          fingerprint: peer.fingerprint,
          trustedAt: DateTime.now(),
          autoAccept: true,
        ),
      );
    }
  }

  Future<void> removeDevice(String deviceId) async {
    await _repo.removeTrusted(deviceId);
  }

  Future<void> setAutoAccept(String deviceId, bool autoAccept) async {
    await _repo.setAutoAccept(deviceId, autoAccept);
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
