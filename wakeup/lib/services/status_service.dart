import 'dart:io';

/// Checks whether a host is reachable. Tries ICM-ish approaches via TCP
/// connect to ports Windows machines commonly expose. No root needed.
class StatusService {
  static const _probePorts = [445, 3389, 80, 22, 8080];

  static Future<bool> isOnline(String host, {int timeoutMs = 1500}) async {
    final address = InternetAddress.tryParse(host);
    if (address == null) return false;
    for (final port in _probePorts) {
      try {
        final socket = await Socket.connect(address, port,
            timeout: Duration(milliseconds: timeoutMs));
        socket.destroy();
        return true;
      } catch (_) {
        // try next port
      }
    }
    return false;
  }

  /// Scan a /24 subnet for live hosts (TCP probe on common ports).
  /// Returns a sorted list of reachable IPs. Runs concurrently.
  static Future<List<String>> scanSubnet({int timeoutMs = 800}) async {
    final ifaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLinkLocal: false,
    );
    final found = <String>{};
    final futures = <Future<void>>[];

    for (final iface in ifaces) {
      for (final addr in iface.addresses) {
        final parts = addr.address.split('.').map(int.parse).toList();
        if (parts.length != 4) continue;
        final prefix = '${parts[0]}.${parts[1]}.${parts[2]}';
        for (var i = 1; i < 255; i++) {
          final ip = '$prefix.$i';
          futures.add(_probe(ip, timeoutMs).then((ok) {
            if (ok) found.add(ip);
          }));
        }
      }
    }
    // Run in chunks to avoid opening 254 sockets at once per interface.
    const chunk = 64;
    for (var i = 0; i < futures.length; i += chunk) {
      await Future.wait(futures.sublist(
          i, i + chunk > futures.length ? futures.length : i + chunk));
    }
    final list = found.toList()..sort(
        (a, b) => a.split('.').last.padLeft(3).compareTo(b.split('.').last.padLeft(3)));
    return list;
  }

  static Future<bool> _probe(String host, int timeoutMs) async {
    final address = InternetAddress(host);
    for (final port in [445, 80, 22]) {
      try {
        final socket =
            await Socket.connect(address, port, timeout: Duration(milliseconds: timeoutMs));
        socket.destroy();
        return true;
      } catch (_) {}
    }
    return false;
  }
}
