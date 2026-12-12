import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/book.dart';
import '../theme.dart';

/// Single shared instance used by the whole app.
final store = Store();

class Store extends ChangeNotifier {
  late Box _books;
  late Box _meta;
  List<Book>? _cache;
  final Map<String, String> _urlCache = {};
  bool syncing = false;
  String syncMessage = '';

  SupabaseClient get _sb => Supabase.instance.client;
  User? get user => _sb.auth.currentUser;

  Future<void> init() async {
    _books = await Hive.openBox('books');
    _meta = await Hive.openBox('meta');
    // Stay signed in: if the library lost its session, restore it from our
    // own saved refresh token (cleared only by an explicit sign-out).
    try {
      if (_sb.auth.currentSession == null) {
        final rt = _meta.get('rt') as String?;
        if (rt != null && rt.isNotEmpty) await _sb.auth.setSession(rt);
      }
    } catch (_) {}
    _sb.auth.onAuthStateChange.listen((s) {
      final sess = s.session;
      if (sess != null) {
        final rt = sess.refreshToken;
        if (rt != null && rt.isNotEmpty) _meta.put('rt', rt);
        unawaited(sync());
      }
    });
  }

  // ---- settings ----
  String get lang => (_meta.get('lang', defaultValue: 'ar') as String);
  String get theme => (_meta.get('theme', defaultValue: 'system') as String);
  bool get localOnly => (_meta.get('localOnly', defaultValue: false) as bool);

  ThemeMode get themeMode {
    switch (theme) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> setLang(String v) async {
    await _meta.put('lang', v);
    notifyListeners();
  }

  Future<void> setTheme(String v) async {
    await _meta.put('theme', v);
    notifyListeners();
  }

  Future<void> setLocalOnly(bool v) async {
    await _meta.put('localOnly', v);
    notifyListeners();
  }

  // ---- custom colors ----
  Map<String, int> get _customColors {
    final raw = _meta.get('colors', defaultValue: <dynamic, dynamic>{});
    final out = <String, int>{};
    if (raw is Map) {
      raw.forEach((k, v) {
        if (v is int) out[k.toString()] = v;
      });
    }
    return out;
  }

  bool hasCustomColor(String key) => _customColors.containsKey(key);

  Color color(String key, Brightness b) {
    final v = _customColors[key];
    if (v != null) return Color(v);
    final slot = colorSlots.firstWhere((s) => s.key == key);
    return b == Brightness.dark ? slot.dark : slot.light;
  }

  Future<void> setColor(String key, Color c) async {
    final m = _customColors;
    m[key] = c.toARGB32();
    await _meta.put('colors', m);
    notifyListeners();
  }

  Future<void> resetColor(String key) async {
    final m = _customColors;
    m.remove(key);
    await _meta.put('colors', m);
    notifyListeners();
  }

  Future<void> resetColors() async {
    await _meta.put('colors', <String, int>{});
    notifyListeners();
  }

  // ---- data ----
  List<Book> get books {
    return _cache ??= _books.values
        .map((v) => Book.fromMap(Map<String, dynamic>.from(v as Map)))
        .where((b) => !b.deleted)
        .toList();
  }

  Set<String> get _dirty =>
      ((_meta.get('dirty', defaultValue: <dynamic>[]) as List).cast<String>())
          .toSet();

  Future<void> _setDirty(Set<String> s) => _meta.put('dirty', s.toList());

  Future<void> save(Book b) async {
    b.updatedAt = DateTime.now().toUtc();
    await _books.put(b.id, b.toMap());
    final d = _dirty;
    d.add(b.id);
    await _setDirty(d);
    _cache = null;
    notifyListeners();
    unawaited(sync());
  }

  Future<void> remove(Book b) async {
    if (b.filePath.isNotEmpty) {
      await deletePdf(b.filePath);
      b.filePath = '';
      b.fileName = '';
    }
    b.deleted = true;
    await save(b);
  }

  // ---- covers ----
  Future<String?> coverUrl(String cover, String coverPath) async {
    if (coverPath.isEmpty) return cover.isEmpty ? null : cover;
    final cached = _urlCache[coverPath];
    if (cached != null) return cached;
    try {
      final url =
          await _sb.storage.from('covers').createSignedUrl(coverPath, 3600);
      _urlCache[coverPath] = url;
      return url;
    } catch (_) {
      return cover.isEmpty ? null : cover;
    }
  }

  Future<String?> uploadCover(String bookId, Uint8List bytes) async {
    final u = user;
    if (u == null) return null;
    final path = '${u.id}/$bookId.jpg';
    await _sb.storage.from('covers').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
        );
    _urlCache.remove(path);
    return path;
  }

  // ---- PDF files ----
  Future<String?> uploadPdf(String bookId, Uint8List bytes) async {
    final u = user;
    if (u == null) return null;
    final path = '${u.id}/$bookId.pdf';
    await _sb.storage.from('files').uploadBinary(
          path,
          bytes,
          fileOptions:
              const FileOptions(upsert: true, contentType: 'application/pdf'),
        );
    return path;
  }

  Future<String?> pdfUrl(String path) async {
    if (user == null) return null;
    return _sb.storage.from('files').createSignedUrl(path, 3600);
  }

  Future<void> deletePdf(String path) async {
    try {
      await _sb.storage.from('files').remove([path]);
    } catch (_) {}
  }

  // ---- sync (last write wins, soft deletes) ----
  Future<void> sync() async {
    final u = user;
    if (u == null || syncing) return;
    syncing = true;
    syncMessage = '';
    notifyListeners();
    try {
      if (_meta.get('markedFor') != u.id) {
        final all = _books.keys.cast<String>().toSet();
        await _setDirty({..._dirty, ...all});
        await _meta.put('markedFor', u.id);
        await _meta.delete('lastSync');
      }

      // push local changes
      final pushing = _dirty.toList();
      for (var i = 0; i < pushing.length; i += 200) {
        final chunk = pushing.sublist(i, min(i + 200, pushing.length));
        final rows = <Map<String, dynamic>>[];
        for (final id in chunk) {
          final m = _books.get(id);
          if (m == null) continue;
          rows.add({...Map<String, dynamic>.from(m as Map), 'user_id': u.id});
        }
        if (rows.isNotEmpty) {
          await _sb.from('books').upsert(rows, onConflict: 'user_id,id');
        }
      }
      await _setDirty(_dirty.difference(pushing.toSet()));

      // pull remote changes
      final last =
          (_meta.get('lastSync') as String?) ?? '1970-01-01T00:00:00Z';
      var maxSeen = DateTime.parse(last);
      var from = 0;
      while (true) {
        final res = await _sb
            .from('books')
            .select()
            .gt('updated_at', last)
            .order('updated_at')
            .order('id')
            .range(from, from + 999);
        final list = res as List;
        for (final r in list) {
          final m = Map<String, dynamic>.from(r as Map);
          final id = m['id'] as String;
          final remoteAt = DateTime.parse(m['updated_at'] as String);
          if (remoteAt.isAfter(maxSeen)) maxSeen = remoteAt;
          final local = _books.get(id);
          if (local != null) {
            final localAt =
                DateTime.parse((local as Map)['updated_at'] as String);
            if (!remoteAt.isAfter(localAt)) continue;
          }
          m.remove('user_id');
          m.remove('created_at');
          await _books.put(id, m);
        }
        if (list.length < 1000) break;
        from += 1000;
      }
      await _meta.put('lastSync', maxSeen.toUtc().toIso8601String());
      syncMessage = 'ok';
    } catch (e) {
      syncMessage = 'error: $e';
    } finally {
      syncing = false;
      _cache = null;
      notifyListeners();
    }
  }

  void forgetCoverUrl(String path) => _urlCache.remove(path);

  Future<void> signOut() async {
    try {
      await sync();
    } catch (_) {}
    await _meta.delete('rt');
    await _sb.auth.signOut();
    await _books.clear();
    await _meta.delete('dirty');
    await _meta.delete('lastSync');
    await _meta.delete('markedFor');
    await _meta.put('localOnly', false);
    _cache = null;
    notifyListeners();
  }
}
