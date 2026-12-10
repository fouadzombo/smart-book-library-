import 'package:flutter/material.dart';

import '../models/book.dart';
import '../services/book_lookup.dart';
import '../services/open.dart';
import '../services/store.dart';
import '../strings.dart';
import '../theme.dart';
import 'cover_image.dart';

/// Book card: title on top (with a three-dots menu holding all other
/// information), cover in the middle, author below, and a bottom row with
/// publisher (right), year (center) and translator (left).
class BookCard extends StatelessWidget {
  const BookCard({super.key, required this.book, required this.onOpen});
  final Book book;
  final VoidCallback onOpen;

  PopupMenuItem<String> _info(BuildContext c, String label, String value) {
    return PopupMenuItem<String>(
      enabled: false,
      height: 36,
      child: Text.rich(
        TextSpan(children: [
          TextSpan(
              text: '$label: ',
              style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Theme.of(c).colorScheme.onSurface)),
          TextSpan(
              text: value,
              style: TextStyle(color: Theme.of(c).colorScheme.onSurface)),
        ]),
      ),
    );
  }

  List<PopupMenuEntry<String>> _items(BuildContext c) {
    final b = book;
    final items = <PopupMenuEntry<String>>[];
    void add(String key, String? v) {
      if (v != null && v.trim().isNotEmpty) items.add(_info(c, tr(c, key), v));
    }

    add('original_title', b.originalTitle);
    add('isbn', b.isbn);
    add('pages', b.pages?.toString());
    add('lang', BookLookup.langName(b.lang));
    add('category', b.category);
    add('edition', b.edition);
    add('editor', b.editor);
    add('publisher_place', b.publisherPlace);
    add('keywords', b.keywords);
    final loc = [b.room, b.cabinet, b.shelf, b.position?.toString() ?? '']
        .where((s) => s.isNotEmpty)
        .join(' / ');
    add('location', loc);
    add('ownership', tr(c, b.ownership));
    add('reading_status', tr(c, b.readingStatus));
    add('format', tr(c, b.format));
    if (b.pages != null && b.currentPage > 0) {
      add('current_page', '${b.currentPage} / ${b.pages}');
    }
    items.add(const PopupMenuDivider());
    items.add(PopupMenuItem(
        value: 'edit',
        child: ListTile(
            dense: true,
            leading: const Icon(Icons.edit),
            title: Text(tr(c, 'edit')))));
    if (b.filePath.isNotEmpty) {
      items.add(PopupMenuItem(
          value: 'pdf',
          child: ListTile(
              dense: true,
              leading: const Icon(Icons.picture_as_pdf),
              title: Text(tr(c, 'open_pdf')))));
    }
    if (b.links.isNotEmpty) {
      items.add(PopupMenuItem(
          value: 'links',
          child: ListTile(
              dense: true,
              leading: const Icon(Icons.link),
              title: Text(tr(c, 'links')))));
    }
    items.add(PopupMenuItem(
        value: 'delete',
        child: ListTile(
            dense: true,
            leading: const Icon(Icons.delete_outline),
            title: Text(tr(c, 'delete')))));
    return items;
  }

  Future<void> _onSelected(BuildContext c, String v) async {
    switch (v) {
      case 'edit':
        onOpen();
      case 'pdf':
        await openBookPdf(c, book);
      case 'links':
        showLinksSheet(c, book);
      case 'delete':
        final ok = await showDialog<bool>(
          context: c,
          builder: (d) => AlertDialog(
            title: Text(tr(d, 'confirm_delete')),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(d, false),
                  child: Text(tr(d, 'cancel'))),
              FilledButton(
                  onPressed: () => Navigator.pop(d, true),
                  child: Text(tr(d, 'delete'))),
            ],
          ),
        );
        if (ok == true) await store.remove(book);
    }
  }

  @override
  Widget build(BuildContext context) {
    final titleColor = uiColor(context, 'card_title');
    final authorColor = uiColor(context, 'card_author');
    final metaColor = uiColor(context, 'card_meta');
    final metaStyle = TextStyle(fontSize: 11, color: metaColor);

    Widget meta(IconData? icon, String text) {
      if (text.isEmpty) return const SizedBox.shrink();
      return Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[
          Icon(icon, size: 12, color: metaColor),
          const SizedBox(width: 3),
        ],
        Flexible(
            child: Text(text,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: metaStyle)),
      ]);
    }

    return Card(
      color: uiColor(context, 'card'),
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 4, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Expanded(
                  child: Text(
                    book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        height: 1.2,
                        color: titleColor),
                  ),
                ),
                PopupMenuButton<String>(
                  icon: Icon(Icons.more_vert, color: metaColor),
                  padding: EdgeInsets.zero,
                  itemBuilder: _items,
                  onSelected: (v) => _onSelected(context, v),
                ),
              ]),
              const SizedBox(height: 2),
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 0.68,
                    child: CoverImage(
                      cover: book.cover,
                      coverPath: book.coverPath,
                      width: double.infinity,
                      height: double.infinity,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  book.authors,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                      color: authorColor),
                ),
              ),
              const SizedBox(height: 4),
              // Physical positions as requested: publisher right, year
              // center, translator left (regardless of the app language).
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Row(children: [
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: meta(Icons.business, book.publisher),
                      ),
                    ),
                    meta(null, book.year),
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: meta(Icons.translate, book.translator),
                      ),
                    ),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
