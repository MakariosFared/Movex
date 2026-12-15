import 'dart:io';

/// Helpers for discovering local private LAN IPv4 addresses and broadcast targets.
abstract final class LanIpHelper {
  /// Returns the best non-loopback, non-link-local private IPv4 address if available.
  static Future<String?> getPrimaryLanIp() async {
    final ips = await getAllLanIps();
    return ips.isEmpty ? null : ips.first;
  }

  /// Returns all candidate private IPv4 addresses ordered by preference.
  static Future<List<String>> getAllLanIps() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      final preferred = <String>[];
      final fallback = <String>[];

      for (final iface in interfaces) {
        final nameLower = iface.name.toLowerCase();
        final isVirtual = nameLower.contains('virtual') ||
            nameLower.contains('vmware') ||
            nameLower.contains('vbox') ||
            nameLower.contains('docker') ||
            nameLower.contains('wsl') ||
            nameLower.contains('hyper-v') ||
            nameLower.contains('vethernet');

        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (ip.startsWith('169.254.') || ip.startsWith('127.')) continue;
          if (!isVirtual && _isPrivateIpv4(ip)) {
            preferred.add(ip);
          } else {
            fallback.add(ip);
          }
        }
      }
      return [...preferred, ...fallback];
    } catch (_) {
      return const [];
    }
  }

  /// Computes UDP broadcast targets including `255.255.255.255` and `/24` subnet broadcasts.
  static Future<List<InternetAddress>> getBroadcastTargets() async {
    final targets = <String>{'255.255.255.255'};
    final ips = await getAllLanIps();
    for (final ip in ips) {
      final parts = ip.split('.');
      if (parts.length == 4) {
        targets.add('${parts[0]}.${parts[1]}.${parts[2]}.255');
      }
    }
    return targets.map(InternetAddress.new).toList();
  }

  static bool _isPrivateIpv4(String ip) {
    if (ip.startsWith('192.168.') || ip.startsWith('10.')) return true;
    final parts = ip.split('.');
    if (parts.length == 4 && parts[0] == '172') {
      final second = int.tryParse(parts[1]) ?? -1;
      return second >= 16 && second <= 31;
    }
    return false;
  }
}
