import 'package:flutter/material.dart';

import '../strings.dart';

Future<Color?> pickColor(BuildContext context, Color initial) {
  return showDialog<Color>(
    context: context,
    builder: (_) => _PickerDialog(initial: initial),
  );
}

class _PickerDialog extends StatefulWidget {
  const _PickerDialog({required this.initial});
  final Color initial;

  @override
  State<_PickerDialog> createState() => _PickerDialogState();
}

class _PickerDialogState extends State<_PickerDialog> {
  late double _r = ((widget.initial.toARGB32() >> 16) & 0xFF).toDouble();
  late double _g = ((widget.initial.toARGB32() >> 8) & 0xFF).toDouble();
  late double _b = (widget.initial.toARGB32() & 0xFF).toDouble();
  late final TextEditingController _hex = TextEditingController(text: _hexText());

  static const _presets = <Color>[
    Color(0xFF000000), Color(0xFFFFFFFF), Color(0xFF424242), Color(0xFFBDBDBD),
    Color(0xFFE53935), Color(0xFFD81B60), Color(0xFF8E24AA), Color(0xFF5E35B1),
    Color(0xFF3949AB), Color(0xFF1E88E5), Color(0xFF00ACC1), Color(0xFF00897B),
    Color(0xFF43A047), Color(0xFF7CB342), Color(0xFFFDD835), Color(0xFFFFB300),
    Color(0xFFFB8C00), Color(0xFFF4511E), Color(0xFF6D4C41), Color(0xFF2E6F6B),
    Color(0xFFBBDEFB), Color(0xFFC8E6C9), Color(0xFFF8BBD0), Color(0xFFFFE0B2),
  ];

  Color get _color =>
      Color.fromARGB(255, _r.round(), _g.round(), _b.round());

  String _hexText() {
    String h(double v) => v.round().toRadixString(16).padLeft(2, '0');
    return (h(_r) + h(_g) + h(_b)).toUpperCase();
  }

  void _setColor(Color c) {
    final v = c.toARGB32();
    setState(() {
      _r = ((v >> 16) & 0xFF).toDouble();
      _g = ((v >> 8) & 0xFF).toDouble();
      _b = (v & 0xFF).toDouble();
      _hex.text = _hexText();
    });
  }

  Widget _slider(String label, double value, Color color,
      void Function(double) onChanged) {
    return Row(children: [
      SizedBox(width: 18, child: Text(label)),
      Expanded(
        child: Slider(
          min: 0,
          max: 255,
          value: value,
          activeColor: color,
          onChanged: (v) {
            setState(() {
              onChanged(v);
              _hex.text = _hexText();
            });
          },
        ),
      ),
      SizedBox(width: 32, child: Text('${value.round()}')),
    ]);
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr(context, 'pick_color')),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              height: 56,
              decoration: BoxDecoration(
                color: _color,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey),
              ),
            ),
            const SizedBox(height: 8),
            _slider('R', _r, Colors.red, (v) => _r = v),
            _slider('G', _g, Colors.green, (v) => _g = v),
            _slider('B', _b, Colors.blue, (v) => _b = v),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                controller: _hex,
                maxLength: 6,
                decoration: const InputDecoration(
                  prefixText: '#',
                  labelText: 'HEX',
                  counterText: '',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (v) {
                  if (RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(v)) {
                    final n = int.parse(v, radix: 16);
                    setState(() {
                      _r = ((n >> 16) & 0xFF).toDouble();
                      _g = ((n >> 8) & 0xFF).toDouble();
                      _b = (n & 0xFF).toDouble();
                    });
                  }
                },
              ),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final p in _presets)
                InkWell(
                  onTap: () => _setColor(p),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: p,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.grey),
                    ),
                  ),
                ),
            ]),
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr(context, 'cancel'))),
        FilledButton(
            onPressed: () => Navigator.pop(context, _color),
            child: Text(tr(context, 'ok'))),
      ],
    );
  }
}
