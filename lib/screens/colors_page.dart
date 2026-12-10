import 'package:flutter/material.dart';

import '../services/store.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets/color_picker.dart';

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

class ColorsPage extends StatelessWidget {
  const ColorsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final b = Theme.of(context).brightness;
        return Scaffold(
          appBar: AppBar(
            title: Text(tr(context, 'customize_colors')),
            actions: [
              IconButton(
                tooltip: tr(context, 'reset_all'),
                icon: const Icon(Icons.restart_alt),
                onPressed: store.resetColors,
              ),
            ],
          ),
          body: ListView(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(tr(context, 'customize_colors_hint')),
              ),
              for (final slot in colorSlots)
                Builder(builder: (context) {
                  final color = store.color(slot.key, b);
                  final custom = store.hasCustomColor(slot.key);
                  return ListTile(
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.grey),
                      ),
                    ),
                    title: Text(tr(context, 'c_${slot.key}')),
                    subtitle: Text(_hex(color)),
                    trailing: custom
                        ? IconButton(
                            tooltip: tr(context, 'reset'),
                            icon: const Icon(Icons.undo),
                            onPressed: () => store.resetColor(slot.key),
                          )
                        : null,
                    onTap: () async {
                      final c = await pickColor(context, color);
                      if (c != null) await store.setColor(slot.key, c);
                    },
                  );
                }),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }
}
