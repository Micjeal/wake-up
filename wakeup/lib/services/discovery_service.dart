import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Auto-discovery: finds laptops running wol_agent.py on the LAN and
/// returns their WoL info (name/mac/ip) ready to prefill the add form.
class DiscoveryService {
  static const agentPort = 8765;

  /// Scan the local /24 subnet(s) for devices serving /info on port 8765.
  /// Returns a list of maps: {name, mac, ip, port}.
  static Future<List<Map<String, dynamic>>> discover({
    void Function(String)? onProgress,
    Duration timeout = const Duration(milliseconds: 1200),
  }) async {
    final prefixes = await _subnetPrefixes();
    final candidates = <String>[];
    for (final prefix in prefixes) {
      for (var i = 1; i < 255; i++) {
        candidates.add('$prefix.$i');
      }
    }
    onProgress?.call('Scanning ${candidates.length} addresses...');

    // Probe port 8765 concurrently in chunks.
    final live = <String>[];
    const chunk = 80;
    for (var i = 0; i < candidates.length; i += chunk) {
      final slice = candidates.sublist(
          i, i + chunk > candidates.length ? candidates.length : i + chunk);
      final results = await Future.wait(slice.map((ip) => _probe(ip, timeout)));
      for (var j = 0; j < slice.length; j++) {
        if (results[j]) live.add(slice[j]);
      }
    }
    onProgress?.call('Found ${live.length} agent(s), fetching info...');

    // Fetch /info from each live host.
    final devices = <Map<String, dynamic>>[];
    await Future.wait(live.map((ip) async {
      try {
        final res = await http
            .get(Uri.parse('http://$ip:$agentPort/info'))
            .timeout(const Duration(seconds: 3));
        if (res.statusCode == 200) {
          final j = jsonDecode(res.body) as Map<String, dynamic>;
          j['ip'] ??= ip;
          devices.add(j);
        }
      } catch (_) {}
    }));
    return devices;
  }

  static Future<bool> _probe(String ip, Duration timeout) async {
    try {
      final socket = await Socket.connect(
          InternetAddress(ip), agentPort, timeout: timeout);
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<List<String>> _subnetPrefixes() async {
    final ifaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLinkLocal: false,
    );
    final prefixes = <String>{};
    for (final iface in ifaces) {
      for (final addr in iface.addresses) {
        final parts = addr.address.split('.').map(int.parse).toList();
        if (parts.length == 4) prefixes.add('${parts[0]}.${parts[1]}.${parts[2]}');
      }
    }
    return prefixes.toList();
  }
}
