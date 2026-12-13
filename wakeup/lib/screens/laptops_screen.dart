import 'package:flutter/material.dart';

import '../main.dart' show WakeUpApp;
import '../models/laptop.dart';
import '../services/store.dart';
import 'add_laptop_screen.dart';

class LaptopsScreen extends StatelessWidget {
  final List<Laptop> laptops;
  final VoidCallback onChanged;

  const LaptopsScreen({super.key, required this.laptops, required this.onChanged});

  Future<void> _delete(BuildContext context, Laptop l) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete laptop?'),
        content: Text('Remove "${l.name}" (${l.mac})?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed == true) {
      laptops.remove(l);
      await LaptopStore.save(laptops);
      onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('My Laptops',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                IconButton.filled(
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AddLaptopScreen()),
                    );
                    onChanged();
                  },
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ),
          Expanded(
            child: laptops.isEmpty
                ? const Center(
                    child: Text('Tap + to add your first laptop',
                        style: TextStyle(color: WakeUpApp.muted)))
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: laptops.length,
                    itemBuilder: (ctx, i) {
                      final l = laptops[i];
                      return Card(
                        color: Colors.white.withValues(alpha: 0.05),
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: WakeUpApp.accent.withValues(alpha: 0.18),
                            child: Text(
                              l.name.isNotEmpty ? l.name[0].toUpperCase() : 'L',
                              style: const TextStyle(color: WakeUpApp.accent),
                            ),
                          ),
                          title: Text(l.name,
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            '${l.mac}\n${l.ip}:${l.port}  ·  ${l.mode.name.toUpperCase()}'
                            '${l.lastWake != null ? '\nLast wake: ${l.lastWake}' : ''}',
                            style: const TextStyle(
                                color: WakeUpApp.muted, fontSize: 12, height: 1.4),
                          ),
                          isThreeLine: true,
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) async {
                              if (v == 'edit') {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => AddLaptopScreen(existing: l)),
                                );
                                onChanged();
                              } else if (v == 'delete') {
                                await _delete(context, l);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Edit')),
                              PopupMenuItem(value: 'delete', child: Text('Delete')),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
