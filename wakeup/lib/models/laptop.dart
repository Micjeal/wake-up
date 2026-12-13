enum WakeMode { lan, tailscale, relay }

class Laptop {
  final String id;
  String name;
  String mac; // AA:BB:CC:DD:EE:FF
  String ip; // LAN IP or Tailscale IP depending on mode
  int port;
  WakeMode mode;
  // Relay mode only
  String relayUrl; // e.g. http://100.x.y.z:8787
  String relayToken;

  DateTime? lastWake;

  Laptop({
    required this.id,
    required this.name,
    required this.mac,
    required this.ip,
    this.port = 9,
    this.mode = WakeMode.lan,
    this.relayUrl = '',
    this.relayToken = '',
    this.lastWake,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'mac': mac,
        'ip': ip,
        'port': port,
        'mode': mode.name,
        'relayUrl': relayUrl,
        'relayToken': relayToken,
        'lastWake': lastWake?.toIso8601String(),
      };

  factory Laptop.fromJson(Map<String, dynamic> j) => Laptop(
        id: j['id'] as String,
        name: j['name'] as String? ?? 'Laptop',
        mac: j['mac'] as String? ?? '',
        ip: j['ip'] as String? ?? '',
        port: j['port'] as int? ?? 9,
        mode: WakeMode.values.firstWhere(
          (m) => m.name == j['mode'],
          orElse: () => WakeMode.lan,
        ),
        relayUrl: j['relayUrl'] as String? ?? '',
        relayToken: j['relayToken'] as String? ?? '',
        lastWake: j['lastWake'] != null
            ? DateTime.tryParse(j['lastWake'] as String)
            : null,
      );
}
