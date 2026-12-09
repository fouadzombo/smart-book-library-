import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/book.dart';

class BookLookup {
  static String cleanIsbn(String s) =>
      s.replaceAll(RegExp(r'[^0-9Xx]'), '').toUpperCase();

  static bool looksLikeIsbn(String s) {
    final c = cleanIsbn(s);
    return c.length == 10 || c.length == 13;
  }

  /// Searches by ISBN or free text. Only returns data the sources provide;
  /// nothing is invented.
  static Future<List<Book>> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    final isbn = looksLikeIsbn(q) ? cleanIsbn(q) : null;
    final out = <Book>[];
    try {
      out.addAll(await _google(isbn != null ? 'isbn:$isbn' : q));
    } catch (_) {}
    if (isbn != null) {
      try {
        final ol = await _openLibrary(isbn);
        if (ol != null) {
          if (out.isEmpty) {
            out.add(ol);
          } else {
            _fill(out.first, ol);
          }
        }
      } catch (_) {}
      for (final b in out) {
        if (b.isbn.isEmpty) b.isbn = isbn;
      }
    }
    return out;
  }

  static Future<List<Book>> _google(String q) async {
    final uri = Uri.https('www.googleapis.com', '/books/v1/volumes',
        {'q': q, 'maxResults': '8'});
    final r = await http.get(uri).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) return [];
    final data = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    final items = (data['items'] as List?) ?? [];
    final out = <Book>[];
    for (final it in items) {
      final v = ((it as Map)['volumeInfo'] ?? {}) as Map;
      final b = Book();
      b.title = (v['title'] ?? '').toString();
      b.authors = ((v['authors'] as List?) ?? []).join(', ');
      b.publisher = (v['publisher'] ?? '').toString();
      final date = (v['publishedDate'] ?? '').toString();
      b.year = date.length >= 4 ? date.substring(0, 4) : '';
      b.pages = v['pageCount'] is int ? v['pageCount'] as int : null;
      b.lang = (v['language'] ?? '').toString();
      b.description = (v['description'] ?? '').toString();
      final cats = (v['categories'] as List?) ?? [];
      b.category = cats.isEmpty ? '' : cats.first.toString();
      final links = (v['imageLinks'] ?? {}) as Map;
      final thumb = (links['thumbnail'] ?? links['smallThumbnail'] ?? '')
          .toString()
          .replaceFirst('http://', 'https://');
      b.cover = thumb;
      final ids = (v['industryIdentifiers'] as List?) ?? [];
      String i13 = '', i10 = '';
      for (final x in ids) {
        final t = (x as Map)['type'];
        final id = (x['identifier'] ?? '').toString();
        if (t == 'ISBN_13') i13 = id;
        if (t == 'ISBN_10') i10 = id;
      }
      b.isbn = i13.isNotEmpty ? i13 : i10;
      if (b.title.isNotEmpty) out.add(b);
    }
    return out;
  }

  static Future<Book?> _openLibrary(String isbn) async {
    final uri = Uri.https('openlibrary.org', '/api/books',
        {'bibkeys': 'ISBN:$isbn', 'format': 'json', 'jscmd': 'data'});
    final r = await http.get(uri).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) return null;
    final data = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    final v = data['ISBN:$isbn'];
    if (v is! Map) return null;
    final b = Book();
    b.title = (v['title'] ?? '').toString();
    b.authors = ((v['authors'] as List?) ?? [])
        .map((a) => (a as Map)['name'].toString())
        .join(', ');
    b.publisher = ((v['publishers'] as List?) ?? [])
        .map((a) => (a as Map)['name'].toString())
        .join(', ');
    b.publisherPlace = ((v['publish_places'] as List?) ?? [])
        .map((a) => (a as Map)['name'].toString())
        .join(', ');
    final m = RegExp(r'\d{4}').firstMatch((v['publish_date'] ?? '').toString());
    b.year = m?.group(0) ?? '';
    b.pages = v['number_of_pages'] is int ? v['number_of_pages'] as int : null;
    final cover = v['cover'];
    if (cover is Map) b.cover = (cover['medium'] ?? cover['large'] ?? '').toString();
    b.isbn = isbn;
    return b.title.isEmpty ? null : b;
  }

  static void _fill(Book t, Book s) {
    if (t.title.isEmpty) t.title = s.title;
    if (t.authors.isEmpty) t.authors = s.authors;
    if (t.publisher.isEmpty) t.publisher = s.publisher;
    if (t.publisherPlace.isEmpty) t.publisherPlace = s.publisherPlace;
    if (t.year.isEmpty) t.year = s.year;
    t.pages ??= s.pages;
    if (t.cover.isEmpty) t.cover = s.cover;
  }
}
