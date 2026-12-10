import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/book.dart';
import '../services/pdf_picker.dart';
import '../services/store.dart';
import '../theme.dart';
import '../strings.dart';
import '../widgets/book_card.dart';
import 'book_form_screen.dart';
import 'scan_screen.dart';
import 'settings_page.dart';

class BookFilter {
  BookFilter({this.ownership, this.status, this.format});
  final String? ownership;
  final String? status;
  final String? format;
}

bool get canScanBarcode =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _index = 0;
  BookFilter _filter = BookFilter();
  Timer? _syncTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    store.sync();
    // keep devices in step: sync every minute and whenever the app returns
    _syncTimer =
        Timer.periodic(const Duration(seconds: 60), (_) => store.sync());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) store.sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _syncTimer?.cancel();
    super.dispose();
  }

  void _openFilter(BookFilter f) => setState(() {
        _filter = f;
        _index = 1;
      });

  Future<void> _add() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (canScanBarcode)
            ListTile(
              leading: const Icon(Icons.qr_code_scanner),
              title: Text(tr(c, 'scan_barcode')),
              onTap: () => Navigator.pop(c, 'scan'),
            ),
          ListTile(
            leading: const Icon(Icons.document_scanner),
            title: Text(tr(c, 'add_from_photo')),
            onTap: () => Navigator.pop(c, 'photo'),
          ),
          ListTile(
            leading: const Icon(Icons.edit),
            title: Text(tr(c, 'add_manual')),
            onTap: () => Navigator.pop(c, 'manual'),
          ),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf),
            title: Text(tr(c, 'add_from_pdf')),
            onTap: () => Navigator.pop(c, 'pdf'),
          ),
        ]),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'scan') {
      final isbn = await Navigator.push<String>(
          context, MaterialPageRoute(builder: (_) => const ScanScreen()));
      if (!mounted || isbn == null) return;
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => BookFormScreen(isbn: isbn)));
    } else if (choice == 'photo') {
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => const BookFormScreen(autoScan: true)));
    } else if (choice == 'pdf') {
      if (store.user == null) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr(context, 'pdf_need_login'))));
        return;
      }
      final f = await pickPdf();
      if (!mounted || f == null) return;
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => BookFormScreen(pdf: f)));
    } else {
      Navigator.push(
          context, MaterialPageRoute(builder: (_) => const BookFormScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      DashboardPage(onFilter: _openFilter),
      BooksPage(key: ValueKey(_filter), initial: _filter),
      const SettingsPage(),
    ];
    final labels = [
      tr(context, 'dashboard'),
      tr(context, 'books'),
      tr(context, 'settings'),
    ];
    const icons = [Icons.dashboard, Icons.menu_book, Icons.settings];
    final wide = MediaQuery.of(context).size.width >= 800;

    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'app_title'))),
      floatingActionButton: _index == 2
          ? null
          : FloatingActionButton.extended(
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: Text(tr(context, 'add_book')),
            ),
      body: wide
          ? Row(children: [
              NavigationRail(
                selectedIndex: _index,
                labelType: NavigationRailLabelType.all,
                onDestinationSelected: (i) => setState(() => _index = i),
                destinations: [
                  for (var i = 0; i < 3; i++)
                    NavigationRailDestination(
                        icon: Icon(icons[i]), label: Text(labels[i])),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: pages[_index]),
            ])
          : pages[_index],
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: [
                for (var i = 0; i < 3; i++)
                  NavigationDestination(icon: Icon(icons[i]), label: labels[i]),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------- Dashboard

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key, required this.onFilter});
  final void Function(BookFilter) onFilter;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final books = store.books;
        int n(bool Function(Book) f) => books.where(f).length;

        final dashText = uiColor(context, 'dash_text');
        Widget card(IconData icon, String label, int count, String colorKey,
            BookFilter filter) {
          return Card(
            color: uiColor(context, colorKey),
            surfaceTintColor: Colors.transparent,
            child: InkWell(
              onTap: () => onFilter(filter),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 36, color: dashText),
                    const SizedBox(height: 8),
                    Text('$count',
                        style: Theme.of(context)
                            .textTheme
                            .headlineMedium
                            ?.copyWith(color: dashText)),
                    Text(label,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: dashText)),
                  ],
                ),
              ),
            ),
          );
        }

        final statuses = ['unread', 'to_read', 'reading', 'read', 'not_finished'];
        final formats = ['audiobook', 'digital', 'hardcover', 'paperback'];

        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            GridView.extent(
              maxCrossAxisExtent: 220,
              childAspectRatio: 1.2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                card(Icons.library_books, tr(context, 'all_books'),
                    books.length, 'dash_all', BookFilter()),
                card(Icons.home_work, tr(context, 'my_library'),
                    n((b) => b.ownership == 'owned'), 'dash_owned',
                    BookFilter(ownership: 'owned')),
                card(Icons.favorite, tr(context, 'wishlist'),
                    n((b) => b.ownership == 'wishlist'),
                    'dash_wishlist', BookFilter(ownership: 'wishlist')),
                card(Icons.bookmark_border, tr(context, 'not_owned'),
                    n((b) => b.ownership == 'not_owned'),
                    'dash_not_owned', BookFilter(ownership: 'not_owned')),
              ],
            ),
            const SizedBox(height: 16),
            Text(tr(context, 'reading_status'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in statuses)
                ActionChip(
                  label: Text('${tr(context, s)}: ${n((b) => b.readingStatus == s)}'),
                  onPressed: () => onFilter(BookFilter(status: s)),
                ),
            ]),
            const SizedBox(height: 16),
            Text(tr(context, 'format'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in formats)
                ActionChip(
                  label: Text('${tr(context, f)}: ${n((b) => b.format == f)}'),
                  onPressed: () => onFilter(BookFilter(format: f)),
                ),
            ]),
            const SizedBox(height: 80),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------- Books list

class BooksPage extends StatefulWidget {
  const BooksPage({super.key, required this.initial});
  final BookFilter initial;

  @override
  State<BooksPage> createState() => _BooksPageState();
}

class _BooksPageState extends State<BooksPage> {
  late String? _own = widget.initial.ownership;
  late String? _st = widget.initial.status;
  late String? _fmt = widget.initial.format;
  String _q = '';
  String _sort = 'title';

  List<Book> _filtered() {
    final q = _q.trim().toLowerCase();
    final list = store.books.where((b) {
      if (_own != null && b.ownership != _own) return false;
      if (_st != null && b.readingStatus != _st) return false;
      if (_fmt != null && b.format != _fmt) return false;
      if (q.isEmpty) return true;
      return [
        b.title,
        b.originalTitle,
        b.authors,
        b.publisher,
        b.isbn,
        b.year,
        b.category,
        b.keywords,
        b.lang
      ].any((s) => s.toLowerCase().contains(q));
    }).toList();
    int cmp(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
    switch (_sort) {
      case 'title':
        list.sort((a, b) => cmp(a.title, b.title));
      case 'authors':
        list.sort((a, b) => cmp(a.authors, b.authors));
      case 'added':
        list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      case 'year':
        list.sort((a, b) => cmp(b.year, a.year));
    }
    return list;
  }

  Widget _dd(String label, String? value, List<String> options,
      void Function(String?) onChanged) {
    return SizedBox(
      width: 160,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String?>(
            value: value,
            isExpanded: true,
            isDense: true,
            items: [
              DropdownMenuItem<String?>(
                  value: null, child: Text(tr(context, 'all'))),
              for (final o in options)
                DropdownMenuItem<String?>(
                    value: o, child: Text(tr(context, o))),
            ],
            onChanged: (v) => setState(() => onChanged(v)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final list = _filtered();
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: tr(context, 'search_hint'),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              _dd(tr(context, 'ownership'), _own,
                  ['owned', 'wishlist', 'not_owned'], (v) => _own = v),
              _dd(tr(context, 'reading_status'), _st,
                  ['unread', 'to_read', 'reading', 'read', 'not_finished'],
                  (v) => _st = v),
              _dd(tr(context, 'format'), _fmt,
                  ['audiobook', 'digital', 'hardcover', 'paperback'],
                  (v) => _fmt = v),
              SizedBox(
                width: 160,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: '↕',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _sort,
                      isExpanded: true,
                      isDense: true,
                      items: [
                        DropdownMenuItem(
                            value: 'title',
                            child: Text(tr(context, 'sort_title'))),
                        DropdownMenuItem(
                            value: 'authors',
                            child: Text(tr(context, 'sort_authors'))),
                        DropdownMenuItem(
                            value: 'year',
                            child: Text(tr(context, 'sort_year'))),
                        DropdownMenuItem(
                            value: 'added',
                            child: Text(tr(context, 'sort_added'))),
                      ],
                      onChanged: (v) => setState(() => _sort = v ?? 'title'),
                    ),
                  ),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text('${list.length} ${tr(context, 'books_count')}'),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(child: Text(tr(context, 'no_books')))
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 240,
                      childAspectRatio: 0.54,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                    ),
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final b = list[i];
                      return BookCard(
                        key: ValueKey(b.id),
                        book: b,
                        onOpen: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => BookFormScreen(book: b)),
                        ),
                      );
                    },
                  ),
          ),
        ]);
      },
    );
  }
}
