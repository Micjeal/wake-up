import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/laptop.dart';

class WolService {
  /// Builds the standard magic packet: 6x 0xFF + 16x MAC = 102 bytes.
  static Uint8List buildMagicPacket(String mac) {
    final macBytes = _parseMac(mac);
    final packet = Uint8List(102);
    for (var i = 0; i < 6; i++) {
      packet[i] = 0xFF;
    }
    for (var i = 0; i < 16; i++) {
      packet.setRange(6 + i * 6, 12 + i * 6, macBytes);
    }
    return packet;
  }

  static List<int> _parseMac(String mac) {
    final clean = mac.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    if (clean.length != 12) {
      throw FormatException('Invalid MAC address: $mac');
    }
    return [
      for (var i = 0; i < 12; i += 2) int.parse(clean.substring(i, i + 2), radix: 16),
    ];
  }

  /// Local network modes: LAN broadcast or Tailscale unicast.
  /// Returns log lines describing what was sent.
  static Future<List<String>> sendMagicPacket(Laptop laptop, {bool testOnly = false}) async {
    final packet = buildMagicPacket(laptop.mac);
    final logs = <String>[];

    if (laptop.mode == WakeMode.tailscale) {
      // Unicast magic packet to the Tailscale IP. NOTE: a sleeping machine's
      // NIC only sees link-local traffic, so this mainly works for machines
      // in Modern Standby with the network stack alive, or as a first try.
      await _sendUdp(packet, laptop.ip, laptop.port);
      logs.add('Sent magic packet (unicast) to ${laptop.ip}:${laptop.port}');
      logs.add('Target MAC: ${laptop.mac}');
      return logs;
    }

    // LAN mode: broadcast everywhere we can.
    final targets = <String>{
      '255.255.255.255',
      ...await _subnetBroadcasts(),
      laptop.ip, // directed unicast also wakes many NICs
    };
    for (final target in targets) {
      try {
        await _sendUdp(packet, target, laptop.port);
        logs.add('Sent magic packet to $target:${laptop.port}');
      } catch (e) {
        logs.add('Failed to send to $target: $e');
      }
    }
    // Also try port 7 (some NICs/routers listen there too).
    try {
      await _sendUdp(packet, '255.255.255.255', 7);
      logs.add('Sent magic packet to 255.255.255.255:7');
    } catch (_) {}
    logs.add('Target MAC: ${laptop.mac}');
    return logs;
  }

  /// Option B: ask the home relay to send the packet on the LAN.
  static Future<List<String>> sendViaRelay(Laptop laptop) async {
    final url = laptop.relayUrl.trim();
    final token = laptop.relayToken.trim();
    if (url.isEmpty || token.isEmpty) {
      throw StateError('Relay URL and token are required for relay mode.');
    }
    final uri = Uri.parse('${url.replaceAll(RegExp(r'/+$'), '')}/wake');
    final res = await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'token': token, 'mac': laptop.mac}),
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      throw HttpException('Relay returned ${res.statusCode}: ${res.body}');
    }
    return ['Relay ${uri.host} sent magic packet for ${laptop.mac}', ..._parseRelayLog(res.body)];
  }

  static List<String> _parseRelayLog(String body) {
    try {
      final j = jsonDecode(body);
      if (j is Map && j['log'] is List) {
        return (j['log'] as List).map((e) => e.toString()).toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<void> _sendUdp(Uint8List packet, String host, int port) async {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    try {
      socket.broadcastEnabled = true;
      socket.send(packet, InternetAddress(host), port);
    } finally {
      socket.close();
    }
  }

  /// Compute subnet-directed broadcast addresses from this device's IPv4
  /// interfaces (e.g. 192.168.1.255 for 192.168.1.0/24).
  static Future<Set<String>> _subnetBroadcasts() async {
    final result = <String>{};
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLinkLocal: false,
      );
      for (final iface in ifaces) {
        for (final addr in iface.addresses) {
          final parts = addr.address.split('.').map(int.parse).toList();
          if (parts.length != 4) continue;
          // Assume /24 — correct for virtually all home routers.
          result.add('${parts[0]}.${parts[1]}.${parts[2]}.255');
        }
      }
    } catch (_) {}
    return result;
  }
}
