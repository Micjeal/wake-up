import 'package:flutter/material.dart';

import '../main.dart' show WakeUpApp;

class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  Widget _section(String title, List<String> steps) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
      child: ExpansionTile(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < steps.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 11,
                          backgroundColor: WakeUpApp.accent,
                          child: Text('${i + 1}',
                              style: const TextStyle(fontSize: 11, color: Colors.white)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(steps[i],
                              style: const TextStyle(color: WakeUpApp.muted, fontSize: 13, height: 1.4)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Laptop Setup Guide',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          const Text('Do these ONCE on your HP laptop (Windows 11).',
              style: TextStyle(color: WakeUpApp.muted)),
          const SizedBox(height: 16),

          _section('1. Enable Wake-on-LAN in BIOS', [
            'Shut down the laptop completely (not sleep).',
            'Power on and tap F10 repeatedly to enter BIOS Setup.',
            'Go to Advanced → Power-On Options (or "Wake on LAN").',
            'Enable "Wake on LAN" (sometimes called "PME Event Wake Up" or "Wake on Magic Packet").',
            'If you see "Wake on Wireless LAN" / "WoWLAN", enable that too if you use WiFi.',
            'Press F10 → Yes to save and exit. Laptop reboots.',
          ]),

          _section('2. Enable WoL in Windows Device Manager', [
            'Right-click Start → Device Manager.',
            'Expand "Network adapters".',
            'Right-click your WiFi adapter (e.g. "Intel(R) Wi-Fi 6E AX211" or "Realtek ...") → Properties.',
            'Go to the "Power Management" tab.',
            'Check "Allow the computer to turn off this device to save power".',
            'Check "Only allow a magic packet to wake the computer".',
            'Check "Wake on Magic Packet" / "Wake on pattern match" if shown.',
            'Go to the "Advanced" tab → find "Wake on Magic Packet", "Wake on LAN", or "PME" → set to Enabled.',
            'Click OK. Repeat for Ethernet adapter if you use cable.',
          ]),

          _section('3. Disable Fast Startup (CRITICAL)', [
            'Fast Startup makes "shutdown" a hybrid sleep — WoL will NOT work.',
            'Control Panel → Power Options → "Choose what the power buttons do" (left side).',
            'Click "Change settings that are currently unavailable".',
            'UNCHECK "Turn on fast startup".',
            'Save changes. Now real shutdowns will allow WoL wake.',
          ]),

          _section('4. Find MAC, IP and set a static IP', [
            'Open Command Prompt and run: ipconfig /all',
            'Find your WiFi adapter → "Physical Address" is the MAC (AA-BB-CC-...),',
            'and "IPv4 Address" is the IP (e.g. 192.168.1.42).',
            'IMPORTANT: use the WiFi adapter MAC if you wake over WiFi.',
            'To keep the IP fixed: router admin page (usually 192.168.1.1 or 192.168.0.1) → DHCP/Address Reservation → reserve the laptop\'s MAC to its current IP.',
          ]),

          _section('5. Remote wake — pick one', [
            'OPTION A — Tailscale (simplest):',
            '  • Install Tailscale on laptop AND phone, log into same account.',
            '  • Laptop gets a 100.x.y.z IP — use that as the "Tailscale IP" in the app.',
            '  • Works best when laptop is in sleep/Modern Standby.',
            '',
            'OPTION B — Relay server (works even from full shutdown):',
            '  • Run relay/wol_relay.py on ANY always-on home device',
            '    (old phone, Raspberry Pi, router with Python, cheap VPS).',
            '  • In the app, choose "Remote — Relay server" and enter the relay URL + token.',
            '  • See relay/README or the main README for setup.',
          ]),

          _section('6. Test it', [
            '1. Put laptop to Sleep (Start → Power → Sleep).',
            '2. Open WakeUp on your phone → tap the big power button.',
            '3. Laptop should power on within 5–15 seconds.',
            '4. Test from Shutdown too (with charger plugged in).',
            '5. Check the in-app log to confirm packets were sent.',
          ]),

          _section('Troubleshooting: packet sent but no wake', [
            '• Laptop must be plugged in for WoL-from-shutdown on most laptops.',
            '• BIOS WoL setting must be ON (recheck F10 setup).',
            '• Fast Startup must be OFF or shutdown is fake.',
            '• On WiFi, some laptops only support "Wake on Wireless LAN" — enable it in BIOS.',
            '• Ethernet WoL is more reliable than WiFi WoL.',
            '• Phone and laptop must be on the same subnet for LAN mode.',
            '• Some routers/APs block broadcast (255.255.255.255) — the app also sends to the subnet broadcast (e.g. 192.168.1.255) and the laptop IP directly.',
            '• Check Device Manager → adapter → Events tab for "wake" events.',
            '• Try the "Send test" approach: keep laptop awake, verify status shows ONLINE in the app first.',
          ]),

          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
