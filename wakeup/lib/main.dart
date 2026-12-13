import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'screens/laptops_screen.dart';
import 'screens/guide_screen.dart';
import 'models/laptop.dart';
import 'services/store.dart';
import 'services/wol_service.dart';

void main() => runApp(const WakeUpApp());

class WakeUpApp extends StatelessWidget {
  const WakeUpApp({super.key});

  static const bg = Color(0xFF0A0B0D);
  static const surface = Color(0xFF14171B);
  static const border = Color(0xFF262B31);
  static const text = Color(0xFFF2F0EA);
  static const muted = Color(0xFF8B9098);
  static const accent = Color(0xFFFF6A3D);
  static const online = Color(0xFF3DDC97);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WakeUp',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.dark,
          surface: surface,
        ),
        useMaterial3: true,
        textTheme: const TextTheme(
          bodyMedium: TextStyle(color: text),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: accent, width: 1.5),
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
        cardTheme: CardThemeData(
          color: surface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: border),
          ),
          margin: EdgeInsets.zero,
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: surface,
          indicatorColor: accent.withValues(alpha: 0.15),
          labelTextStyle: WidgetStatePropertyAll(
              const TextStyle(fontSize: 11, letterSpacing: 0.5)),
        ),
      ),
      home: const RootPage(),
    );
  }
}

class RootPage extends StatefulWidget {
  const RootPage({super.key});

  @override
  State<RootPage> createState() => _RootPageState();
}

class _RootPageState extends State<RootPage> {
  int _tab = 0;
  List<Laptop> _laptops = [];
  final List<String> _logs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final laptops = await LaptopStore.load();
    if (mounted) setState(() => _laptops = laptops);
  }

  Future<void> addLog(String msg) async {
    final line = '[${TimeOfDay.now().format(context)}] $msg';
    setState(() => _logs.insert(0, line));
    if (_logs.length > 100) _logs.removeRange(100, _logs.length);
  }

  Future<void> wakeLaptop(Laptop laptop) async {
    await addLog('Waking ${laptop.name} (${laptop.mac})...');
    try {
      final logs = laptop.mode == WakeMode.relay
          ? await WolService.sendViaRelay(laptop)
          : await WolService.sendMagicPacket(laptop);
      for (final l in logs) {
        await addLog(l);
      }
      laptop.lastWake = DateTime.now();
      await LaptopStore.save(_laptops);
      await addLog('Done. Laptop should boot in 5-15 seconds.');
    } catch (e) {
      await addLog('ERROR: $e');
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          HomeScreen(
            laptops: _laptops,
            logs: _logs,
            onWake: wakeLaptop,
          ),
          LaptopsScreen(
            laptops: _laptops,
            onChanged: () async {
              await _load();
              setState(() {});
            },
          ),
          const GuideScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.power_settings_new_outlined),
              selectedIcon: Icon(Icons.power_settings_new),
              label: 'Wake'),
          NavigationDestination(
              icon: Icon(Icons.laptop_outlined),
              selectedIcon: Icon(Icons.laptop),
              label: 'Laptops'),
          NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book),
              label: 'Guide'),
        ],
      ),
    );
  }
}
