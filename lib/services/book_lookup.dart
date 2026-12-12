import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../models/book.dart';

class LookupResult {
  LookupResult(this.books, {this.unreachable = false});
  final List<Book> books;

  /// True when every source failed (no internet, quota, server error).
  final bool unreachable;
}

class BookLookup {
  static String cleanIsbn(String s) =>
      s.replaceAll(RegExp(r'[^0-9Xx]'), '').toUpperCase();

  static bool looksLikeIsbn(String s) {
    final c = cleanIsbn(s);
    return c.length == 10 || c.length == 13;
  }

  static const _langNames = {
    'ar': 'العربية',
    'fr': 'Français',
    'en': 'English',
    'es': 'Español',
    'de': 'Deutsch',
    'it': 'Italiano',
    'tr': 'Türkçe',
    'pt': 'Português',
    'ru': 'Русский',
  };

  static const _iso3to2 = {
    'ara': 'ar',
    'fre': 'fr',
    'fra': 'fr',
    'eng': 'en',
    'spa': 'es',
    'ger': 'de',
    'deu': 'de',
    'ita': 'it',
    'tur': 'tr',
    'por': 'pt',
    'rus': 'ru',
  };

  static const _openLibraryLang = {'ar': 'ara', 'fr': 'fre', 'en': 'eng'};

  /// Turns a language code (fr, fre, en...) into a readable name.
  static String langName(String code) {
    final c = code.trim().toLowerCase();
    if (c.isEmpty) return '';
    final two = _iso3to2[c] ?? c;
    return _langNames[two] ?? code;
  }

  /// Searches by ISBN or free text through the server-side `book-search`
  /// function (Open Library + French national library + Google when
  /// available). Falls back to direct calls if the function is unreachable.
  /// Only returns data the catalogs provide; nothing is invented.
  static Future<LookupResult> search(String query, {String? lang}) async {
    final q = query.trim();
    if (q.isEmpty) return LookupResult([]);
    try {
      final res = await Supabase.instance.client.functions
          .invoke('book-search', body: {'q': q, if (lang != null) 'lang': lang})
          .timeout(const Duration(seconds: 40));
      final data = res.data;
      if (data is Map && data['results'] is List) {
        final out = <Book>[];
        for (final r in data['results'] as List) {
          if (r is Map) {
            final b = _fromRemote(r);
            if (b.title.isNotEmpty) out.add(b);
          }
        }
        if (out.isNotEmpty) return LookupResult(out);
      }
    } catch (_) {
      // fall through to the direct lookup below
    }
    return _searchDirect(q, lang: lang);
  }

  static Book _fromRemote(Map r) {
    String s(dynamic v) => v == null ? '' : v.toString();
    final b = Book();
    b.title = s(r['title']);
    b.authors = s(r['authors']);
    b.translator = s(r['translator']);
    b.editor = s(r['editor']);
    b.publisher = s(r['publisher']);
    b.publisherPlace = s(r['publisher_place']);
    b.year = s(r['year']);
    b.isbn = s(r['isbn']);
    final pg = r['pages'];
    b.pages = pg is int ? pg : int.tryParse(s(pg));
    b.lang = s(r['lang']);
    b.cover = s(r['cover']);
    b.description = s(r['description']);
    b.category = s(r['category']);
    b.source = s(r['source']);
    b.romanized = r['romanized'] == true;
    final cv = r['covers'];
    if (cv is List) {
      b.coverCandidates = cv.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
    }
    return b;
  }

  static Future<LookupResult> _searchDirect(String q, {String? lang}) async {
    final isbn = looksLikeIsbn(q) ? cleanIsbn(q) : null;

    var failures = 0;
    var g = <Book>[];
    var o = <Book>[];

    try {
      g = await _google(isbn != null ? 'isbn:$isbn' : q, isbn == null ? lang : null);
    } catch (_) {
      failures++;
    }
    try {
      if (isbn != null) {
        final b = await _openLibraryIsbn(isbn);
        o = b == null ? [] : [b];
      } else {
        o = await _openLibrarySearch(q, lang);
      }
    } catch (_) {
      failures++;
    }

    final out = <Book>[];
    if (isbn != null) {
      if (g.isEmpty) {
        out.addAll(o);
      } else {
        if (o.isNotEmpty) fill(g.first, o.first);
        out.addAll(g);
      }
      for (final b in out) {
        if (b.isbn.isEmpty) b.isbn = isbn;
      }
    } else {
      out.addAll(g);
      for (final x in o) {
        final dup = out.any((y) =>
            y.title.toLowerCase() == x.title.toLowerCase() &&
            y.authors.toLowerCase() == x.authors.toLowerCase());
        if (!dup) out.add(x);
      }
    }
    return LookupResult(out, unreachable: out.isEmpty && failures == 2);
  }

  static Future<List<Book>> _google(String q, String? lang) async {
    final params = {
      'q': q,
      'maxResults': '10',
      'printType': 'books',
      if (lang != null) 'langRestrict': lang,
    };
    final uri = Uri.https('www.googleapis.com', '/books/v1/volumes', params);
    final r = await http.get(uri).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw Exception('google ${r.statusCode}');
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
      b.cover = (links['thumbnail'] ?? links['smallThumbnail'] ?? '')
          .toString()
          .replaceFirst('http://', 'https://');
      String i13 = '', i10 = '';
      for (final x in (v['industryIdentifiers'] as List?) ?? []) {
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

  static Future<Book?> _openLibraryIsbn(String isbn) async {
    final uri = Uri.https('openlibrary.org', '/api/books',
        {'bibkeys': 'ISBN:$isbn', 'format': 'json', 'jscmd': 'data'});
    final r = await http.get(uri).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw Exception('openlibrary ${r.statusCode}');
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
    if (cover is Map) {
      b.cover = (cover['medium'] ?? cover['large'] ?? '').toString();
    }
    b.isbn = isbn;
    return b.title.isEmpty ? null : b;
  }

  static Future<List<Book>> _openLibrarySearch(String q, String? lang) async {
    final params = {
      'q': q,
      'limit': '10',
      'fields':
          'title,author_name,first_publish_year,publisher,isbn,number_of_pages_median,language,cover_i',
      if (lang != null && _openLibraryLang.containsKey(lang))
        'language': _openLibraryLang[lang]!,
    };
    final uri = Uri.https('openlibrary.org', '/search.json', params);
    final r = await http.get(uri).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw Exception('openlibrary ${r.statusCode}');
    final data = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    final out = <Book>[];
    for (final d in (data['docs'] as List?) ?? []) {
      final m = d as Map;
      final b = Book();
      b.title = (m['title'] ?? '').toString();
      b.authors = ((m['author_name'] as List?) ?? []).take(3).join(', ');
      final pubs = (m['publisher'] as List?) ?? [];
      b.publisher = pubs.isEmpty ? '' : pubs.first.toString();
      b.year = (m['first_publish_year'] ?? '').toString();
      final pg = m['number_of_pages_median'];
      b.pages = pg is int ? pg : null;
      final isbns = ((m['isbn'] as List?) ?? []).map((e) => e.toString()).toList();
      b.isbn = isbns.firstWhere((e) => e.length == 13,
          orElse: () => isbns.isEmpty ? '' : isbns.first);
      final langs = (m['language'] as List?) ?? [];
      b.lang = langs.isEmpty ? '' : langs.first.toString();
      final cid = m['cover_i'];
      if (cid != null) b.cover = 'https://covers.openlibrary.org/b/id/$cid-M.jpg';
      if (b.title.isNotEmpty) out.add(b);
    }
    return out;
  }

  static void fill(Book t, Book s) {
    if (t.title.isEmpty) t.title = s.title;
    if (t.authors.isEmpty) t.authors = s.authors;
    if (t.publisher.isEmpty) t.publisher = s.publisher;
    if (t.publisherPlace.isEmpty) t.publisherPlace = s.publisherPlace;
    if (t.translator.isEmpty) t.translator = s.translator;
    if (t.editor.isEmpty) t.editor = s.editor;
    if (t.year.isEmpty) t.year = s.year;
    if (t.lang.isEmpty) t.lang = s.lang;
    if (t.category.isEmpty) t.category = s.category;
    if (t.isbn.isEmpty) t.isbn = s.isbn;
    for (final u in s.coverCandidates) {
      if (!t.coverCandidates.contains(u)) t.coverCandidates.add(u);
    }
    t.pages ??= s.pages;
    if (t.cover.isEmpty) t.cover = s.cover;
  }
}
