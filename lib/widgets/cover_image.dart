import 'package:flutter/material.dart';

import '../services/store.dart';

class CoverImage extends StatelessWidget {
  const CoverImage({
    super.key,
    required this.cover,
    required this.coverPath,
    this.width = 48,
    this.height = 68,
  });

  final String cover;
  final String coverPath;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(Icons.menu_book,
          size: 32, color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        width: width,
        height: height,
        child: FutureBuilder<String?>(
          future: store.coverUrl(cover, coverPath),
          builder: (context, snap) {
            final url = snap.data;
            if (url == null) return placeholder;
            return Image.network(
              url,
              fit: BoxFit.cover,
              webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
              errorBuilder: (_, __, ___) => placeholder,
            );
          },
        ),
      ),
    );
  }
}
