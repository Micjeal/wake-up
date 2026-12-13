import 'dart:async';

import 'package:flutter/material.dart';

import '../models/laptop.dart';
import '../services/status_service.dart';
import '../main.dart' show WakeUpApp;

class HomeScreen extends StatefulWidget {
  final List<Laptop> laptops;
  final List<String> logs;
  final Future<void> Function(Laptop) onWake;

  const HomeScreen({
    super.key,
    required this.laptops,
    required this.logs,
    required this.onWake,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  Laptop? _selected;
  bool _checking = false;
  bool _waking = false;
  bool _pressed = false;
  Map<String, bool> _status = {};
  Timer? _pollTimer;
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void initState() {
    super.initState();
    _pollTimer = Timer.periodic(const Duration(seconds: 15), (_) => _refreshStatus());
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshStatus());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _refreshStatus() async {
    if (_checking || widget.laptops.isEmpty) return;
    setState(() => _checking = true);
    final results = <String, bool>{};
    for (final l in widget.laptops) {
      results[l.id] = await StatusService.isOnline(l.ip);
    }
    if (mounted) {
      setState(() {
        _status = results;
        _checking = false;
      });
    }
  }

  Future<void> _wake() async {
    if (_selected == null || _waking) return;
    setState(() => _waking = true);
    await widget.onWake(_selected!);
    for (var i = 0; i < 10; i++) {
      await Future.delayed(const Duration(seconds: 3));
      await _refreshStatus();
      if (_status[_selected!.id] == true) break;
    }
    if (mounted) setState(() => _waking = false);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.laptops.isEmpty) {
      return const _EmptyState();
    }

    _selected ??= widget.laptops.first;
    final sel = _selected!;
    final online = _status[sel.id];

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            const SizedBox(height: 28),

            // Wordmark
            Text(
              'WAKEUP',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 6,
                color: WakeUpApp.muted,
              ),
            ),
            const SizedBox(height: 28),

            // Laptop selector
            if (widget.laptops.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final l in widget.laptops)
                      _SelectorChip(
                        label: l.name,
                        selected: l.id == sel.id,
                        online: _status[l.id],
                        onTap: () => setState(() => _selected = l),
                      ),
                  ],
                ),
              ),

            // Status pill
            _StatusPill(
              state: _waking
                  ? _PillState.waking
                  : online == true
                      ? _PillState.online
                      : online == false
                          ? _PillState.offline
                          : _PillState.checking,
            ),
            const SizedBox(height: 20),

            // Device info
            Text(
              sel.name,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${sel.mac}   ·   ${sel.ip}:${sel.port}',
              style: const TextStyle(color: WakeUpApp.muted, fontSize: 13),
            ),
            Text(
              _modeLabel(sel.mode) +
                  (sel.lastWake != null ? '   ·   Last wake ${_fmt(sel.lastWake!)}' : ''),
              style: const TextStyle(color: WakeUpApp.muted, fontSize: 12),
            ),

            const SizedBox(height: 48),

            // POWER BUTTON
            GestureDetector(
              onTap: _wake,
              onTapDown: (_) => setState(() => _pressed = true),
              onTapUp: (_) => setState(() => _pressed = false),
              onTapCancel: () => setState(() => _pressed = false),
              child: AnimatedScale(
                scale: _pressed ? 0.93 : 1.0,
                duration: const Duration(milliseconds: 120),
                curve: Curves.easeOut,
                child: SizedBox(
                  width: 200,
                  height: 200,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // pulse rings
                      AnimatedBuilder(
                        animation: _pulse,
                        builder: (_, _) {
                          final t = _pulse.value;
                          return Stack(
                            alignment: Alignment.center,
                            children: [
                              for (var i = 0; i < 2; i++)
                                _PulseRing(
                                  progress: (t + i * 0.5) % 1.0,
                                  active: _waking,
                                ),
                            ],
                          );
                        },
                      ),
                      // outer hairline ring
                      Container(
                        width: 200,
                        height: 200,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: WakeUpApp.border,
                            width: 1,
                          ),
                        ),
                      ),
                      // inner dial
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        width: 148,
                        height: 148,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: _waking
                                ? [const Color(0xFFFFB020), const Color(0xFFFF6A3D)]
                                : [const Color(0xFFFF8A5C), WakeUpApp.accent],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: WakeUpApp.accent
                                  .withValues(alpha: _waking ? 0.55 : 0.35),
                              blurRadius: _waking ? 60 : 40,
                              spreadRadius: 6,
                            ),
                          ],
                        ),
                        child: Icon(
                          _waking
                              ? Icons.hourglass_top_rounded
                              : Icons.power_settings_new_rounded,
                          size: 64,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              _waking ? 'SENDING MAGIC PACKET' : 'TAP TO WAKE',
              style: TextStyle(
                color: _waking ? WakeUpApp.accent : WakeUpApp.muted,
                letterSpacing: 3,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 36),

            // Logs
            if (widget.logs.isNotEmpty) ...[
              _LogPanel(logs: widget.logs),
              const SizedBox(height: 24),
            ],
          ],
        ),
      ),
    );
  }

  String _modeLabel(WakeMode m) => switch (m) {
        WakeMode.lan => 'Same WiFi · LAN broadcast',
        WakeMode.tailscale => 'Remote · Tailscale',
        WakeMode.relay => 'Remote · relay server',
      };

  String _fmt(DateTime d) =>
      '${d.day}/${d.month} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

enum _PillState { online, offline, waking, checking }

class _StatusPill extends StatelessWidget {
  final _PillState state;
  const _StatusPill({required this.state});

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (state) {
      _PillState.online => (WakeUpApp.online, 'ONLINE'),
      _PillState.offline => (WakeUpApp.muted, 'OFFLINE'),
      _PillState.waking => (WakeUpApp.accent, 'WAKING'),
      _PillState.checking => (const Color(0xFF5B8DEF), 'CHECKING'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PulseDot(color: color, active: state == _PillState.waking),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.5,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  final Color color;
  final bool active;
  const _PulseDot({required this.color, required this.active});

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_PulseDot old) {
    super.didUpdateWidget(old);
    if (widget.active && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!widget.active && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: widget.color,
          boxShadow: widget.active
              ? [
                  BoxShadow(
                    color: widget.color.withValues(alpha: 0.4 + 0.6 * _c.value),
                    blurRadius: 8,
                    spreadRadius: 1 + 2 * _c.value,
                  ),
                ]
              : null,
        ),
      ),
    );
  }
}

class _PulseRing extends StatelessWidget {
  final double progress;
  final bool active;
  const _PulseRing({required this.progress, required this.active});

  @override
  Widget build(BuildContext context) {
    if (!active) return const SizedBox.shrink();
    final size = 148 + progress * 90;
    return Opacity(
      opacity: (1 - progress) * 0.5,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: WakeUpApp.accent, width: 1.5),
        ),
      ),
    );
  }
}

class _SelectorChip extends StatelessWidget {
  final String label;
  final bool selected;
  final bool? online;
  final VoidCallback onTap;
  const _SelectorChip({
    required this.label,
    required this.selected,
    required this.online,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? WakeUpApp.accent.withValues(alpha: 0.15) : WakeUpApp.surface,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: selected ? WakeUpApp.accent : WakeUpApp.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: online == true
                    ? WakeUpApp.online
                    : online == false
                        ? WakeUpApp.muted.withValues(alpha: 0.5)
                        : WakeUpApp.border,
              ),
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                color: selected ? WakeUpApp.accent : WakeUpApp.text,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LogPanel extends StatelessWidget {
  final List<String> logs;
  const _LogPanel({required this.logs});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: WakeUpApp.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: WakeUpApp.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ACTIVITY',
            style: TextStyle(
              color: WakeUpApp.muted,
              fontSize: 10,
              letterSpacing: 2,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          for (final line in logs.take(10))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                line,
                style: const TextStyle(
                  color: Color(0xFF6E747D),
                  fontSize: 11,
                  fontFamily: 'monospace',
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: WakeUpApp.border),
                ),
                child: const Icon(Icons.laptop_outlined,
                    size: 36, color: WakeUpApp.muted),
              ),
              const SizedBox(height: 24),
              const Text(
                'No devices yet',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                'Add your laptop in the Laptops tab to start waking it remotely.',
                textAlign: TextAlign.center,
                style: TextStyle(color: WakeUpApp.muted, fontSize: 14, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
