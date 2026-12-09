import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/book_lookup.dart';
import '../strings.dart';

/// Android only. Returns the scanned ISBN (String) via Navigator.pop.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  bool _done = false;

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      final v = b.rawValue;
      if (v == null) continue;
      final c = BookLookup.cleanIsbn(v);
      final isIsbn = (c.length == 13 &&
              (c.startsWith('978') || c.startsWith('979'))) ||
          c.length == 10;
      if (isIsbn) {
        _done = true;
        Navigator.pop(context, c);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'scan_barcode'))),
      body: MobileScanner(onDetect: _onDetect),
    );
  }
}
