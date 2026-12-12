import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../models/book.dart';
import '../services/book_lookup.dart';
import '../services/open.dart';
import '../services/pdf_picker.dart';
import '../services/store.dart';
import '../strings.dart';
import '../widgets/cover_image.dart';

class BookFormScreen extends StatefulWidget {
  const BookFormScreen(
      {super.key, this.book, this.isbn, this.pdf, this.autoScan = false});
  final Book? book;
  final String? isbn;
  final XFile? pdf;
  final bool autoScan;

  @override
  State<BookFormScreen> createState() => _BookFormScreenState();
}

class _BookFormScreenState extends State<BookFormScreen> {
  static const _textKeys = [
    'title',
    'original_title',
    'authors',
    'publisher',
    'publisher_place',
    'year',
    'isbn',
    'pages',
    'lang',
    'translator',
    'editor',
    'edition',
    'category',
    'keywords',
    'description',
    'room',
    'cabinet',
    'shelf',
    'position',
    'notes',
    'current_page',
    'reading_minutes',
    'reader_notes',
    'quotes_text',
  ];

  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _c = {};
  late final Book _orig = widget.book ?? Book();
  late String _ownership = _orig.ownership;
  late String _status = _orig.readingStatus;
  late String _format = _orig.format;
  late String _cover = _orig.cover;
  late String _coverPath = _orig.coverPath;
  late String _filePath = _orig.filePath;
  late String _fileName = _orig.fileName;
  late List<Map<String, String>> _links =
      _orig.links.map((e) => Map<String, String>.from(e)).toList();
  Uint8List? _pdfBytes;
  String? _searchLang;
  String? _acquired, _started, _finished;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final m = _orig.toMap();
    for (final k in _textKeys) {
      final v = m[k];
      _c[k] = TextEditingController(text: v == null ? '' : v.toString());
    }
    if (widget.book == null) {
      for (final k in ['current_page', 'reading_minutes']) {
        _c[k]!.text = '';
      }
    }
    _acquired = _orig.acquiredAt;
    _started = _orig.startedAt;
    _finished = _orig.finishedAt;
    if (widget.isbn != null) {
      _c['isbn']!.text = widget.isbn!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _lookup(auto: true));
    }
    if (widget.autoScan) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scanCover());
    }
    if (widget.pdf != null) {
      _format = 'digital';
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _attach(widget.pdf!));
    }
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ---------------------------------------------------------- online search
  Future<void> _lookup({bool auto = false}) async {
    final isbn = _c['isbn']!.text.trim();
    final q = isbn.isNotEmpty ? isbn : _c['title']!.text.trim();
    if (q.isEmpty) {
      _snack(tr(context, 'enter_query'));
      return;
    }
    setState(() => _busy = true);
    LookupResult res;
    try {
      res = await BookLookup.search(q, lang: _searchLang);
    } catch (_) {
      res = LookupResult([], unreachable: true);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (res.books.isEmpty) {
      _snack(tr(context, res.unreachable ? 'no_connection' : 'no_results'));
      return;
    }
    // always let the user choose the right edition
    final pick = await _chooseCandidate(res.books);
    if (pick == null || !mounted) return;
    setState(() => _busy = true);
    // a text-search hit often lacks publisher/translator: complete it
    // through its ISBN (empty fields only).
    if (!BookLookup.looksLikeIsbn(q) &&
        pick.isbn.isNotEmpty &&
        (pick.publisher.isEmpty || pick.translator.isEmpty || pick.pages == null)) {
      try {
        final more = await BookLookup.search(pick.isbn, lang: _searchLang);
        if (more.books.isNotEmpty) BookLookup.fill(pick, more.books.first);
      } catch (_) {}
    }
    if (!mounted) return;
    _apply(pick);
    await _fetchBestCover(pick);
    if (!mounted) return;
    setState(() => _busy = false);
    _snack(tr(context, 'review_info'));
  }

  Widget _thumb(Book r) {
    final url = r.cover.isNotEmpty
        ? r.cover
        : (r.coverCandidates.isNotEmpty ? r.coverCandidates.last : '');
    const icon = Icon(Icons.menu_book);
    return SizedBox(
      width: 40,
      height: 56,
      child: url.isEmpty
          ? icon
          : Image.network(
              url,
              fit: BoxFit.cover,
              webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
              errorBuilder: (_, __, ___) => icon,
            ),
    );
  }

  Future<Book?> _chooseCandidate(List<Book> list) {
    return showDialog<Book>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr(c, 'pick_result')),
        content: SizedBox(
          width: 520,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final r in list)
                Card(
                  child: ListTile(
                    leading: _thumb(r),
                    title: Text(r.title,
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      [r.authors, r.publisher, r.year]
                          .where((x) => x.isNotEmpty)
                          .join(' · '),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: r.romanized
                        ? Tooltip(
                            message: tr(c, 'romanized'),
                            child: const Icon(Icons.warning_amber_rounded),
                          )
                        : null,
                    onTap: () => Navigator.pop(c, r),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: _googleSearch,
            icon: const Icon(Icons.open_in_new),
            label: Text(tr(c, 'search_google')),
          ),
          TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(tr(c, 'cancel'))),
        ],
      ),
    );
  }

  Future<void> _googleSearch() async {
    final t = _c['title']!.text.trim();
    final a = _c['authors']!.text.trim();
    final q = t.isNotEmpty ? '$t $a'.trim() : _c['isbn']!.text.trim();
    if (q.isEmpty) {
      _snack(tr(context, 'enter_query'));
      return;
    }
    await openUrl('https://www.google.com/search?q=${Uri.encodeQueryComponent(q)}');
  }

  /// Fetches the highest-quality cover among the candidates on the server and
  /// keeps it in the user's own storage (needs an account); otherwise falls
  /// back to the best direct link.
  Future<void> _fetchBestCover(Book pick) async {
    final cands = <String>[...pick.coverCandidates];
    if (pick.cover.isNotEmpty && !cands.contains(pick.cover)) {
      cands.add(pick.cover);
    }
    if (cands.isEmpty) return;
    if (store.user == null) {
      if (mounted) {
        setState(() {
          _cover = pick.cover.isNotEmpty ? pick.cover : cands.first;
          _coverPath = '';
        });
      }
      return;
    }
    try {
      final res = await Supabase.instance.client.functions
          .invoke('book-cover', body: {
            'book_id': _orig.id,
            'candidates': cands.take(8).toList(),
          })
          .timeout(const Duration(seconds: 60));
      final d = res.data;
      if (d is Map && d['path'] is String) {
        store.forgetCoverUrl(d['path'] as String);
        if (mounted) {
          setState(() {
            _coverPath = d['path'] as String;
            _cover = '';
          });
        }
      } else if (pick.cover.isNotEmpty && mounted) {
        setState(() => _cover = pick.cover);
      }
    } catch (_) {
      if (pick.cover.isNotEmpty && mounted) setState(() => _cover = pick.cover);
    }
  }

  void _apply(Book r) {
    void put(String k, String v) {
      if (v.isNotEmpty) _c[k]!.text = v;
    }

    put('title', r.title);
    put('authors', r.authors);
    put('publisher', r.publisher);
    put('publisher_place', r.publisherPlace);
    put('translator', r.translator);
    put('editor', r.editor);
    put('year', r.year);
    put('isbn', r.isbn);
    put('lang', BookLookup.langName(r.lang));
    put('category', r.category);
    put('description', r.description);
    if (r.pages != null) _c['pages']!.text = '${r.pages}';
    setState(() {});
  }

  // ------------------------------------------------------------------ cover
  Future<void> _pickCover() async {
    if (store.user == null) {
      _snack(tr(context, 'need_login_photo'));
      return;
    }
    ImageSource src = ImageSource.gallery;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final chosen = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (c) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: Text(tr(c, 'camera')),
              onTap: () => Navigator.pop(c, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: Text(tr(c, 'gallery')),
              onTap: () => Navigator.pop(c, ImageSource.gallery),
            ),
          ]),
        ),
      );
      if (chosen == null) return;
      src = chosen;
    }
    try {
      final x = await ImagePicker()
          .pickImage(source: src, maxWidth: 900, imageQuality: 75);
      if (x == null) return;
      setState(() => _busy = true);
      final bytes = await x.readAsBytes();
      final path = await store.uploadCover(_orig.id, bytes);
      if (path != null) _coverPath = path;
    } catch (e) {
      if (mounted) _snack(e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ------------------------------------------------- cover photo recognition
  Future<ImageSource?> _chooseSource() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return ImageSource.gallery;
    }
    return showModalBottomSheet<ImageSource>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera),
            title: Text(tr(c, 'camera')),
            onTap: () => Navigator.pop(c, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library),
            title: Text(tr(c, 'gallery')),
            onTap: () => Navigator.pop(c, ImageSource.gallery),
          ),
        ]),
      ),
    );
  }

  Future<Uint8List> _shrink(Uint8List b) async {
    if (b.length < 1500 * 1024) return b;
    try {
      final codec = await ui.instantiateImageCodec(b, targetWidth: 1100);
      final f = await codec.getNextFrame();
      final bd = await f.image.toByteData(format: ui.ImageByteFormat.png);
      if (bd != null) return bd.buffer.asUint8List();
    } catch (_) {}
    return b;
  }

  bool _similar(String a, String b) {
    String n(String x) => x.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();
    final x = n(a), y = n(b);
    if (x.isEmpty || y.isEmpty) return false;
    return x.contains(y) || y.contains(x);
  }

  void _fillEmpty(Book m) {
    void put(String k, String v) {
      if (v.isNotEmpty && _c[k]!.text.trim().isEmpty) _c[k]!.text = v;
    }

    put('title', m.title);
    put('authors', m.authors);
    put('publisher', m.publisher);
    put('publisher_place', m.publisherPlace);
    put('translator', m.translator);
    put('editor', m.editor);
    put('year', m.year);
    put('isbn', m.isbn);
    put('lang', BookLookup.langName(m.lang));
    put('category', m.category);
    put('description', m.description);
    if (m.pages != null && _c['pages']!.text.trim().isEmpty) {
      _c['pages']!.text = '${m.pages}';
    }
    if (_cover.isEmpty && _coverPath.isEmpty && m.cover.isNotEmpty) {
      _cover = m.cover;
    }
  }

  Future<void> _scanCover() async {
    if (store.user == null) {
      _snack(tr(context, 'scan_need_login'));
      return;
    }
    final src = await _chooseSource();
    if (src == null || !mounted) return;
    try {
      final x = await ImagePicker()
          .pickImage(source: src, maxWidth: 1600, imageQuality: 82);
      if (x == null || !mounted) return;
      setState(() => _busy = true);
      _snack(tr(context, 'scan_working'));
      var bytes = await x.readAsBytes();
      bytes = await _shrink(bytes);
      final isPng = bytes.length > 4 &&
          bytes[0] == 0x89 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x4E;
      final res = await Supabase.instance.client.functions
          .invoke('book-scan', body: {
            'image': base64Encode(bytes),
            'mime': isPng ? 'image/png' : 'image/jpeg',
          })
          .timeout(const Duration(seconds: 75));
      if (!mounted) return;
      final data = res.data;
      if (data is! Map) {
        _snack(tr(context, 'scan_failed'));
        return;
      }
      final err = data['error'];
      if (err == 'no_key') {
        _snack(tr(context, 'scan_no_key'));
        return;
      }
      if (err != null) {
        final st = data['status'] != null ? ' ${data['status']}' : '';
        _snack('${tr(context, 'scan_failed')} ($err$st)');
        return;
      }
      final r = Map<String, dynamic>.from(data['result'] as Map);
      String v(String k) => (r[k] ?? '').toString().trim();
      void put(String k, String val) {
        if (val.isNotEmpty) _c[k]!.text = val;
      }

      put('title', v('title'));
      put('original_title', v('original_title'));
      put('authors', v('authors'));
      put('translator', v('translator'));
      put('editor', v('editor'));
      put('publisher', v('publisher'));
      put('publisher_place', v('publisher_place'));
      put('year', v('year'));
      put('isbn', v('isbn'));
      put('edition', v('edition'));
      put('lang', BookLookup.langName(v('lang')));

      // keep the photo as the book's cover
      try {
        final path = await store.uploadCover(_orig.id, bytes);
        if (path != null) {
          _coverPath = path;
          _cover = '';
        }
      } catch (_) {}
      if (mounted) setState(() {});

      // complete the remaining fields from the catalogs
      final isbn = BookLookup.cleanIsbn(v('isbn'));
      final title = v('title');
      if (isbn.length >= 10 || title.isNotEmpty) {
        final firstAuthor = v('authors').split(RegExp(r'[,،]')).first.trim();
        final q = BookLookup.looksLikeIsbn(isbn) ? isbn : '$title $firstAuthor'.trim();
        final lang = ['ar', 'fr', 'en'].contains(v('lang')) ? v('lang') : null;
        final lr = await BookLookup.search(q, lang: _searchLang ?? lang);
        if (lr.books.isNotEmpty) {
          final m = lr.books.first;
          if (BookLookup.looksLikeIsbn(isbn) || _similar(title, m.title)) {
            _fillEmpty(m);
          }
        }
      }
      if (mounted) {
        setState(() {});
        _snack(tr(context, 'scan_done'));
      }
    } catch (e) {
      if (mounted) _snack('${tr(context, 'scan_failed')} ($e)');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // -------------------------------------------------------------------- PDF
  Future<void> _choosePdf() async {
    if (store.user == null) {
      _snack(tr(context, 'pdf_need_login'));
      return;
    }
    final f = await pickPdf();
    if (f == null || !mounted) return;
    await _attach(f);
  }

  Future<void> _attach(XFile f) async {
    final bytes = await f.readAsBytes();
    if (!mounted) return;
    if (bytes.length > 50 * 1024 * 1024) {
      _snack(tr(context, 'pdf_too_big'));
      return;
    }
    setState(() {
      _pdfBytes = bytes;
      _fileName = f.name;
      if (_c['title']!.text.trim().isEmpty) {
        _c['title']!.text = f.name
            .replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '')
            .replaceAll(RegExp(r'[_]+'), ' ')
            .trim();
      }
    });
  }

  Future<void> _openPdf() async {
    await openBookPdf(context, _collectForOpen());
  }

  Book _collectForOpen() {
    final b = Book(id: _orig.id);
    b.filePath = _filePath;
    return b;
  }

  void _removePdf() {
    setState(() {
      _pdfBytes = null;
      _filePath = '';
      _fileName = '';
    });
  }

  // ------------------------------------------------------------------ links
  Future<void> _addLink() async {
    final title = TextEditingController();
    final url = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr(c, 'add_link')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: title,
            decoration: InputDecoration(
                labelText: tr(c, 'link_title'),
                border: const OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
              controller: url,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                  labelText: tr(c, 'link_url'),
                  hintText: 'https://www.youtube.com/...',
                  border: const OutlineInputBorder()),
            ),
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(tr(c, 'cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(tr(c, 'ok'))),
        ],
      ),
    );
    final t = title.text.trim();
    final u = url.text.trim();
    title.dispose();
    url.dispose();
    if (ok == true && u.isNotEmpty) {
      setState(() => _links.add({'title': t, 'url': u}));
    }
  }

  // ------------------------------------------------------------------- save
  Book _collect() {
    final m = _orig.toMap();
    for (final k in _textKeys) {
      m[k] = _c[k]!.text.trim();
    }
    m['pages'] = int.tryParse(_c['pages']!.text.trim());
    m['position'] = int.tryParse(_c['position']!.text.trim());
    m['current_page'] = int.tryParse(_c['current_page']!.text.trim()) ?? 0;
    m['reading_minutes'] =
        int.tryParse(_c['reading_minutes']!.text.trim()) ?? 0;
    m['ownership'] = _ownership;
    m['reading_status'] = _status;
    m['format'] = _format;
    m['acquired_at'] = _acquired;
    m['started_at'] = _started;
    m['finished_at'] = _finished;
    m['cover'] = _cover;
    m['cover_path'] = _coverPath;
    m['links'] = _links;
    m['file_path'] = _filePath;
    m['file_name'] = _fileName;
    m['deleted'] = false;
    return Book.fromMap(m);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    // upload the PDF first (needs an account)
    if (_pdfBytes != null) {
      setState(() => _busy = true);
      try {
        final p = await store.uploadPdf(_orig.id, _pdfBytes!);
        if (p != null) {
          _filePath = p;
        } else {
          _fileName = _orig.fileName;
          if (mounted) _snack(tr(context, 'pdf_need_login'));
        }
      } catch (_) {
        _filePath = _orig.filePath;
        _fileName = _orig.fileName;
        if (mounted) _snack(tr(context, 'pdf_failed'));
      }
      if (mounted) setState(() => _busy = false);
    }

    final b = _collect();
    if (widget.book == null && b.isbn.isNotEmpty) {
      final key = BookLookup.cleanIsbn(b.isbn);
      final dup = store.books.any(
          (x) => x.id != b.id && BookLookup.cleanIsbn(x.isbn) == key);
      if (dup && mounted) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(tr(c, 'duplicate_title')),
            content: Text(tr(c, 'duplicate_msg')),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: Text(tr(c, 'cancel'))),
              FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: Text(tr(c, 'add_copy'))),
            ],
          ),
        );
        if (ok != true) return;
      }
    }
    if (_orig.filePath.isNotEmpty && _filePath.isEmpty) {
      await store.deletePdf(_orig.filePath);
    }
    await store.save(b);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr(c, 'confirm_delete')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(tr(c, 'cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(tr(c, 'delete'))),
        ],
      ),
    );
    if (ok != true) return;
    await store.remove(_orig);
    if (mounted) Navigator.pop(context);
  }

  // ---------------------------------------------------------------- widgets
  Widget _tf(String key,
      {int lines = 1, bool number = false, bool required = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: _c[key],
        minLines: lines,
        maxLines: lines == 1 ? 1 : lines + 3,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        onChanged: (_) {
          if (key == 'current_page' || key == 'pages') setState(() {});
        },
        validator: required
            ? (v) => (v == null || v.trim().isEmpty)
                ? tr(context, 'required')
                : null
            : null,
        decoration: InputDecoration(
          labelText: tr(context, key),
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _drop(String label, String value, List<String> options,
      void Function(String) onChanged) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InputDecorator(
        decoration: InputDecoration(
            labelText: label, border: const OutlineInputBorder()),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: value,
            isExpanded: true,
            items: [
              for (final o in options)
                DropdownMenuItem(value: o, child: Text(tr(context, o))),
            ],
            onChanged: (v) {
              if (v != null) setState(() => onChanged(v));
            },
          ),
        ),
      ),
    );
  }

  Widget _date(String labelKey, String? value, void Function(String?) set) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () async {
          final now = DateTime.now();
          final d = await showDatePicker(
            context: context,
            initialDate: DateTime.tryParse(value ?? '') ?? now,
            firstDate: DateTime(1900),
            lastDate: DateTime(now.year + 1),
          );
          if (d != null) {
            final s = '${d.year.toString().padLeft(4, '0')}-'
                '${d.month.toString().padLeft(2, '0')}-'
                '${d.day.toString().padLeft(2, '0')}';
            setState(() => set(s));
          }
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: tr(context, labelKey),
            border: const OutlineInputBorder(),
            suffixIcon: value == null
                ? const Icon(Icons.calendar_today)
                : IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() => set(null)),
                  ),
          ),
          child: Text(value ?? ''),
        ),
      ),
    );
  }

  Widget _section(String key) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 12),
        child: Text(tr(context, key),
            style: Theme.of(context).textTheme.titleMedium),
      );

  Widget _searchLangDrop() {
    return SizedBox(
      width: 190,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: tr(context, 'search_lang'),
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String?>(
            value: _searchLang,
            isExpanded: true,
            isDense: true,
            items: [
              DropdownMenuItem<String?>(
                  value: null, child: Text(tr(context, 'lang_any'))),
              DropdownMenuItem<String?>(
                  value: 'ar', child: Text(tr(context, 'lang_ar'))),
              DropdownMenuItem<String?>(
                  value: 'fr', child: Text(tr(context, 'lang_fr'))),
              DropdownMenuItem<String?>(
                  value: 'en', child: Text(tr(context, 'lang_en'))),
            ],
            onChanged: (v) => setState(() => _searchLang = v),
          ),
        ),
      ),
    );
  }

  Widget _pdfSection() {
    final hasFile = _fileName.isNotEmpty || _filePath.isNotEmpty;
    final canOpen = _filePath.isNotEmpty && _pdfBytes == null;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.picture_as_pdf),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hasFile
                      ? '${_fileName.isEmpty ? 'PDF' : _fileName}'
                          '${_pdfBytes != null ? '  (${tr(context, 'pdf_pending')})' : ''}'
                      : tr(context, 'no_file'),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : _choosePdf,
                icon: const Icon(Icons.attach_file),
                label: Text(tr(context, hasFile ? 'replace_pdf' : 'attach_pdf')),
              ),
              if (canOpen)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _openPdf,
                  icon: const Icon(Icons.open_in_new),
                  label: Text(tr(context, 'open_pdf')),
                ),
              if (hasFile)
                TextButton.icon(
                  onPressed: _busy ? null : _removePdf,
                  icon: const Icon(Icons.close),
                  label: Text(tr(context, 'remove_pdf')),
                ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _linksSection() {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_links.isEmpty) Text(tr(context, 'no_links')),
            for (var i = 0; i < _links.length; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(_links[i]['url']!.contains('youtu')
                    ? Icons.smart_display
                    : Icons.link),
                title: Text(
                  (_links[i]['title'] ?? '').isEmpty
                      ? _links[i]['url']!
                      : _links[i]['title']!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: (_links[i]['title'] ?? '').isEmpty
                    ? null
                    : Text(_links[i]['url']!,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () => openUrl(_links[i]['url']!),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() => _links.removeAt(i)),
                ),
              ),
            const SizedBox(height: 4),
            OutlinedButton.icon(
              onPressed: _addLink,
              icon: const Icon(Icons.add_link),
              label: Text(tr(context, 'add_link')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = int.tryParse(_c['pages']!.text.trim());
    final cur = int.tryParse(_c['current_page']!.text.trim()) ?? 0;
    final progress =
        (pages == null || pages <= 0) ? 0.0 : (cur / pages).clamp(0.0, 1.0);

    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, widget.book == null ? 'add_book' : 'edit_book')),
        actions: [
          if (widget.book != null)
            IconButton(
              tooltip: tr(context, 'delete'),
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
          IconButton(
            tooltip: tr(context, 'save'),
            icon: const Icon(Icons.check),
            onPressed: _busy ? null : _save,
          ),
        ],
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(3),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: Form(
        key: _formKey,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CoverImage(
                    cover: _cover,
                    coverPath: _coverPath,
                    width: 90,
                    height: 128,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      _searchLangDrop(),
                      FilledButton.icon(
                        onPressed: _busy ? null : () => _lookup(),
                        icon: const Icon(Icons.travel_explore),
                        label: Text(tr(context, 'search_online')),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _busy ? null : _scanCover,
                        icon: const Icon(Icons.document_scanner),
                        label: Text(tr(context, 'scan_cover')),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _googleSearch,
                        icon: const Icon(Icons.language),
                        label: Text(tr(context, 'search_google')),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _pickCover,
                        icon: const Icon(Icons.photo_camera),
                        label: Text(tr(context, 'cover_photo')),
                      ),
                    ]),
                  ),
                ]),
                const SizedBox(height: 16),
                _tf('title', required: true),
                _tf('original_title'),
                _tf('authors'),
                _tf('publisher'),
                _tf('publisher_place'),
                _tf('year', number: true),
                _tf('isbn'),
                _tf('pages', number: true),
                _tf('lang'),
                _tf('translator'),
                _tf('editor'),
                _tf('edition'),
                _tf('category'),
                _tf('keywords'),
                _tf('description', lines: 3),
                _drop(tr(context, 'ownership'), _ownership,
                    ['owned', 'wishlist', 'not_owned'], (v) => _ownership = v),
                _drop(tr(context, 'format'), _format,
                    ['audiobook', 'digital', 'hardcover', 'paperback'],
                    (v) => _format = v),
                _section('pdf_file'),
                _pdfSection(),
                _section('quotes_text'),
                _tf('quotes_text', lines: 5),
                _section('links'),
                _linksSection(),
                _section('location'),
                _tf('room'),
                _tf('cabinet'),
                _tf('shelf'),
                _tf('position', number: true),
                _date('acquired_at', _acquired, (v) => _acquired = v),
                _tf('notes', lines: 2),
                _section('reading_progress'),
                _drop(tr(context, 'reading_status'), _status,
                    ['unread', 'to_read', 'reading', 'read', 'not_finished'],
                    (v) => _status = v),
                _tf('current_page', number: true),
                LinearProgressIndicator(value: progress, minHeight: 8),
                const SizedBox(height: 16),
                _date('started_at', _started, (v) => _started = v),
                _date('finished_at', _finished, (v) => _finished = v),
                _tf('reading_minutes', number: true),
                _tf('reader_notes', lines: 2),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : _save,
                  child: Text(tr(context, 'save')),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
