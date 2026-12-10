import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/book.dart';
import '../strings.dart';
import 'store.dart';

/// Opens a web link in the browser. [sameTab] is used for links obtained
/// after an await, which Safari would otherwise block as a popup.
Future<bool> openUrl(String url, {bool sameTab = false}) async {
  var u = url.trim();
  if (u.isEmpty) return false;
  if (!u.startsWith('http://') && !u.startsWith('https://')) u = 'https://$u';
  final uri = Uri.tryParse(u);
  if (uri == null) return false;
  try {
    return await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: sameTab ? '_self' : '_blank',
    );
  } catch (_) {
    return false;
  }
}

Future<void> openBookPdf(BuildContext context, Book b) async {
  if (b.filePath.isEmpty) return;
  final messenger = ScaffoldMessenger.of(context);
  final failed = tr(context, 'pdf_failed');
  try {
    final url = await store.pdfUrl(b.filePath);
    if (url == null) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
      return;
    }
    await openUrl(url, sameTab: kIsWeb);
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(failed)));
  }
}

void showLinksSheet(BuildContext context, Book b) {
  showModalBottomSheet<void>(
    context: context,
    builder: (c) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title: Text(tr(c, 'links'),
                style: Theme.of(c).textTheme.titleMedium),
          ),
          if (b.links.isEmpty)
            ListTile(title: Text(tr(c, 'no_links')))
          else
            for (final l in b.links)
              ListTile(
                leading: Icon(l['url']!.contains('youtu')
                    ? Icons.smart_display
                    : Icons.link),
                title: Text(
                    (l['title'] ?? '').isEmpty ? l['url']! : l['title']!),
                subtitle: (l['title'] ?? '').isEmpty ? null : Text(l['url']!),
                onTap: () => openUrl(l['url']!),
              ),
        ],
      ),
    ),
  );
}
