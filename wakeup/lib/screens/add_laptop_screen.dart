import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart' show WakeUpApp;
import '../models/laptop.dart';
import '../services/discovery_service.dart';
import '../services/status_service.dart';
import '../services/store.dart';

class AddLaptopScreen extends StatefulWidget {
  final Laptop? existing;
  const AddLaptopScreen({super.key, this.existing});

  @override
  State<AddLaptopScreen> createState() => _AddLaptopScreenState();
}

class _AddLaptopScreenState extends State<AddLaptopScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _mac;
  late final TextEditingController _ip;
  late final TextEditingController _port;
  late final TextEditingController _relayUrl;
  late final TextEditingController _relayToken;
  WakeMode _mode = WakeMode.lan;
  bool _scanning = false;
  bool _discovering = false;
  String _discoverStatus = '';
  List<String> _scanResults = [];

  @override
  void initState() {
    super.initState();
    final l = widget.existing;
    _name = TextEditingController(text: l?.name ?? '');
    _mac = TextEditingController(text: l?.mac ?? '');
    _ip = TextEditingController(text: l?.ip ?? '');
    _port = TextEditingController(text: '${l?.port ?? 9}');
    _relayUrl = TextEditingController(text: l?.relayUrl ?? '');
    _relayToken = TextEditingController(text: l?.relayToken ?? '');
    _mode = l?.mode ?? WakeMode.lan;
  }

  bool _validMac(String v) {
    final clean = v.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    return clean.length == 12;
  }

  Future<void> _autoDetect() async {
    setState(() {
      _discovering = true;
      _discoverStatus = 'Scanning network...';
    });
    try {
      final devices = await DiscoveryService.discover(
        onProgress: (p) {
          if (mounted) setState(() => _discoverStatus = p);
        },
      );
      if (!mounted) return;
      if (devices.isEmpty) {
        setState(() {
          _discovering = false;
          _discoverStatus =
              'No WakeUp agent found. Run wol_agent.py on the laptop first.';
        });
        return;
      }
      Map<String, dynamic> picked = devices.first;
      if (devices.length > 1) {
        picked = await showDialog<Map<String, dynamic>>(
              context: context,
              builder: (ctx) => SimpleDialog(
                title: const Text('Devices found'),
                children: [
                  for (final d in devices)
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(ctx, d),
                      child: Text(
                          '${d['name']}  —  ${d['mac']}  (${d['ip']})'),
                    ),
                ],
              ),
            ) ??
            devices.first;
      }
      setState(() {
        _name.text = picked['name']?.toString() ?? '';
        _mac.text = picked['mac']?.toString() ?? '';
        _ip.text = picked['ip']?.toString() ?? '';
        _port.text = '${picked['port'] ?? 9}';
        _mode = WakeMode.lan;
        _discovering = false;
        _discoverStatus =
            'Found "${picked['name']}" — review and tap Save.';
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _discovering = false;
          _discoverStatus = 'Auto-detect failed: $e';
        });
      }
    }
  }

  Future<void> _scan() async {
    setState(() {
      _scanning = true;
      _scanResults = [];
    });
    final ips = await StatusService.scanSubnet();
    if (mounted) {
      setState(() {
        _scanning = false;
        _scanResults = ips;
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final laptops = await LaptopStore.load();
    final id = widget.existing?.id ?? DateTime.now().millisecondsSinceEpoch.toString();
    laptops.removeWhere((l) => l.id == id);
    laptops.add(Laptop(
      id: id,
      name: _name.text.trim().isEmpty ? 'Laptop' : _name.text.trim(),
      mac: _mac.text.trim().toUpperCase(),
      ip: _ip.text.trim(),
      port: int.tryParse(_port.text.trim()) ?? 9,
      mode: _mode,
      relayUrl: _relayUrl.text.trim(),
      relayToken: _relayToken.text.trim(),
      lastWake: widget.existing?.lastWake,
    ));
    await LaptopStore.save(laptops);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? 'Add Laptop' : 'Edit Laptop')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Name', hintText: 'My HP Laptop'),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _mac,
              decoration: const InputDecoration(
                labelText: 'MAC Address',
                hintText: 'AA:BB:CC:DD:EE:FF',
                helperText: 'The WiFi/Ethernet adapter MAC (not Bluetooth).',
              ),
              validator: (v) => _validMac(v ?? '') ? null : 'Enter a valid 12-digit MAC',
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9A-Fa-f:]')),
              ],
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<WakeMode>(
              initialValue: _mode,
              decoration: const InputDecoration(labelText: 'Wake mode'),
              items: const [
                DropdownMenuItem(value: WakeMode.lan, child: Text('Same WiFi (LAN)')),
                DropdownMenuItem(value: WakeMode.tailscale, child: Text('Remote — Tailscale IP')),
                DropdownMenuItem(value: WakeMode.relay, child: Text('Remote — Relay server')),
              ],
              onChanged: (v) => setState(() => _mode = v!),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _ip,
              decoration: InputDecoration(
                labelText: _mode == WakeMode.tailscale
                    ? 'Tailscale IP'
                    : _mode == WakeMode.relay
                        ? 'LAN IP (shown on laptop, informational)'
                        : 'Laptop IP address',
                hintText: _mode == WakeMode.tailscale ? '100.x.y.z' : '192.168.1.x',
              ),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'IP is required' : null,
              keyboardType: TextInputType.url,
            ),
            if (_mode != WakeMode.relay) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _port,
                decoration: const InputDecoration(labelText: 'UDP port', hintText: '9'),
                keyboardType: TextInputType.number,
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  return (n == null || n < 1 || n > 65535) ? 'Invalid port' : null;
                },
              ),
            ],
            if (_mode == WakeMode.tailscale) ...[
              const SizedBox(height: 12),
              const Text(
                'Tailscale mode sends the magic packet to the laptop\'s Tailscale IP. '
                'It works reliably only when the laptop is in Modern Standby with the '
                'network alive — for true power-off wake from anywhere, use Relay mode.',
                style: TextStyle(color: Colors.orangeAccent, fontSize: 12),
              ),
            ],
            if (_mode == WakeMode.relay) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _relayUrl,
                decoration: const InputDecoration(
                  labelText: 'Relay URL',
                  hintText: 'http://100.x.y.z:8787 or https://relay.example.com',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _relayToken,
                decoration: const InputDecoration(
                  labelText: 'Relay token (secret)',
                  hintText: 'Must match RELAY_TOKEN on the server',
                ),
                obscureText: true,
              ),
            ],
            const SizedBox(height: 20),

            // Network scan helper
            OutlinedButton.icon(
              onPressed: _scanning ? null : _scan,
              icon: _scanning
                  ? const SizedBox(
                      width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.wifi_find),
              label: Text(_scanning ? 'Scanning network...' : 'Scan network for devices'),
            ),
            if (_scanResults.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text('Found devices (tap to use as IP):',
                  style: TextStyle(color: WakeUpApp.muted, fontSize: 12)),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final ip in _scanResults)
                    ActionChip(
                      label: Text(ip, style: const TextStyle(fontSize: 12)),
                      onPressed: () => setState(() => _ip.text = ip),
                    ),
                ],
              ),
            ],

            const SizedBox(height: 24),

            // Auto-detect (preferred)
            FilledButton.icon(
              onPressed: _discovering ? null : _autoDetect,
              icon: _discovering
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.auto_fix_high),
              label: Text(_discovering ? _discoverStatus : 'Auto-detect on network'),
              style: FilledButton.styleFrom(
                backgroundColor: WakeUpApp.accent,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
            if (_discoverStatus.isNotEmpty && !_discovering)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_discoverStatus,
                    style: const TextStyle(
                        color: WakeUpApp.muted, fontSize: 12)),
              ),
            const SizedBox(height: 12),
            const Text('or fill in manually:',
                style: TextStyle(color: WakeUpApp.muted, fontSize: 12)),
            const SizedBox(height: 8),

            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save),
              label: const Text('Save Laptop'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
