import 'package:uuid/uuid.dart';

String _s(dynamic v) => v == null ? '' : v.toString();

int? _i(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  return int.tryParse(v.toString());
}

String? _d(dynamic v) {
  if (v == null) return null;
  final s = v.toString();
  if (s.isEmpty) return null;
  return s.length >= 10 ? s.substring(0, 10) : s;
}

List<Map<String, String>> _links(dynamic v) {
  if (v is! List) return [];
  final out = <Map<String, String>>[];
  for (final e in v) {
    if (e is Map) {
      final url = _s(e['url']);
      if (url.isNotEmpty) out.add({'title': _s(e['title']), 'url': url});
    }
  }
  return out;
}

class Book {
  Book({String? id}) : id = id ?? const Uuid().v4();

  Book.fromMap(Map<String, dynamic> m) : id = _s(m['id']) {
    title = _s(m['title']);
    originalTitle = _s(m['original_title']);
    authors = _s(m['authors']);
    publisher = _s(m['publisher']);
    publisherPlace = _s(m['publisher_place']);
    year = _s(m['year']);
    isbn = _s(m['isbn']);
    pages = _i(m['pages']);
    lang = _s(m['lang']);
    translator = _s(m['translator']);
    editor = _s(m['editor']);
    edition = _s(m['edition']);
    category = _s(m['category']);
    keywords = _s(m['keywords']);
    description = _s(m['description']);
    room = _s(m['room']);
    cabinet = _s(m['cabinet']);
    shelf = _s(m['shelf']);
    position = _i(m['position']);
    acquiredAt = _d(m['acquired_at']);
    notes = _s(m['notes']);
    ownership = _s(m['ownership']).isEmpty ? 'owned' : _s(m['ownership']);
    readingStatus =
        _s(m['reading_status']).isEmpty ? 'unread' : _s(m['reading_status']);
    format = _s(m['format']).isEmpty ? 'paperback' : _s(m['format']);
    currentPage = _i(m['current_page']) ?? 0;
    startedAt = _d(m['started_at']);
    finishedAt = _d(m['finished_at']);
    readingMinutes = _i(m['reading_minutes']) ?? 0;
    readerNotes = _s(m['reader_notes']);
    quotesText = _s(m['quotes_text']);
    links = _links(m['links']);
    filePath = _s(m['file_path']);
    fileName = _s(m['file_name']);
    cover = _s(m['cover']);
    coverPath = _s(m['cover_path']);
    deleted = m['deleted'] == true;
    updatedAt = DateTime.tryParse(_s(m['updated_at']))?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }

  final String id;
  String title = '';
  String originalTitle = '';
  String authors = '';
  String publisher = '';
  String publisherPlace = '';
  String year = '';
  String isbn = '';
  int? pages;
  String lang = '';
  String translator = '';
  String editor = '';
  String edition = '';
  String category = '';
  String keywords = '';
  String description = '';
  String room = '';
  String cabinet = '';
  String shelf = '';
  int? position;
  String? acquiredAt;
  String notes = '';
  String ownership = 'owned';
  String readingStatus = 'unread';
  String format = 'paperback';
  int currentPage = 0;
  String? startedAt;
  String? finishedAt;
  int readingMinutes = 0;
  String readerNotes = '';
  String quotesText = '';
  List<Map<String, String>> links = [];
  String filePath = '';
  String fileName = '';
  String cover = '';
  String coverPath = '';
  bool deleted = false;
  DateTime updatedAt = DateTime.now().toUtc();

  // Search-result helpers (not saved with the book)
  List<String> coverCandidates = [];
  bool romanized = false;
  String source = '';

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'original_title': originalTitle,
        'authors': authors,
        'publisher': publisher,
        'publisher_place': publisherPlace,
        'year': year,
        'isbn': isbn,
        'pages': pages,
        'lang': lang,
        'translator': translator,
        'editor': editor,
        'edition': edition,
        'category': category,
        'keywords': keywords,
        'description': description,
        'room': room,
        'cabinet': cabinet,
        'shelf': shelf,
        'position': position,
        'acquired_at': acquiredAt,
        'notes': notes,
        'ownership': ownership,
        'reading_status': readingStatus,
        'format': format,
        'current_page': currentPage,
        'started_at': startedAt,
        'finished_at': finishedAt,
        'reading_minutes': readingMinutes,
        'reader_notes': readerNotes,
        'quotes_text': quotesText,
        'links': links,
        'file_path': filePath,
        'file_name': fileName,
        'cover': cover,
        'cover_path': coverPath,
        'deleted': deleted,
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };
}
