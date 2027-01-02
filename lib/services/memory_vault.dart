import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../agent/episode.dart';

/// SQLite only sees opaque authenticated records. The key stays in platform
/// storage. Keep the legacy copy until a committed migration can be read.
class MemoryVault {
  static const _secure = FlutterSecureStorage();
  static const _legacy = 'coach.episodes.v1';
  static const _key = 'coach.archive.key.v2';
  static final _cipher = AesGcm.with256bits();
  final String? path;
  MemoryVault({this.path});
  Future<void> _tail = Future.value();

  Future<T> _serial<T>(Future<T> Function() op) {
    final next = _tail.then((_) => op());
    _tail = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<String?> _file() async {
    if (path != null) return path;
    if (!Platform.isAndroid && !Platform.isIOS) return null;
    try {
      final dir = await getApplicationSupportDirectory();
      return '${dir.path}/coach_v2.sqlite';
    } on MissingPluginException {
      // Hosts without a filesystem plugin retain secure-storage behavior.
      return null;
    }
  }

  Future<SecretKey> _secret({required bool create}) async {
    final raw = await _secure.read(key: _key);
    if (raw != null) return SecretKey(base64Decode(raw));
    if (!create) throw StateError('Archive key unavailable');
    final key = await _cipher.newSecretKey();
    await _secure.write(
      key: _key,
      value: base64Encode(await key.extractBytes()),
    );
    return key;
  }

  Future<T> _using<T>(Future<T> Function(Database db) run) async {
    final db = sqlite3.open((await _file())!);
    try {
      db.execute(
        'CREATE TABLE IF NOT EXISTS episodes(id INTEGER PRIMARY KEY, sealed BLOB NOT NULL)',
      );
      return await run(db);
    } finally {
      db.dispose();
    }
  }

  Future<List<Episode>> _read(Database db) async {
    final rows = db.select('SELECT sealed FROM episodes ORDER BY id DESC');
    if (rows.isEmpty) return [];
    final key = await _secret(create: false);
    final items = <Episode>[];
    for (final row in rows) {
      final bytes = row['sealed'] as Uint8List;
      final box = SecretBox.fromConcatenation(
        bytes,
        nonceLength: 12,
        macLength: 16,
      );
      final plain = await _cipher.decrypt(box, secretKey: key);
      items.add(Episode.decode(utf8.decode(plain)).single);
    }
    return items;
  }

  Future<Uint8List> _seal(Episode item, SecretKey key) async {
    final box = await _cipher.encrypt(
      utf8.encode(Episode.encode([item])),
      secretKey: key,
    );
    return Uint8List.fromList(box.concatenation());
  }

  Future<void> _replace(Database db, List<Episode> entries) async {
    if (entries.length > Episode.limit) throw StateError('Archive full');
    final key = await _secret(create: true);
    final rows = [for (final item in entries.reversed) await _seal(item, key)];
    db.execute('BEGIN IMMEDIATE');
    try {
      db.execute('DELETE FROM episodes');
      for (final row in rows) {
        db.execute('INSERT INTO episodes(sealed) VALUES(?)', [row]);
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  Future<List<Episode>> _load() async {
    final legacy = await _secure.read(key: _legacy);
    final file = await _file();
    if (file == null) return Episode.decode(legacy);
    if (legacy == null && !await File(file).exists()) return [];
    return _using((db) async {
      if (legacy != null) {
        if (db.select('SELECT 1 FROM episodes LIMIT 1').isEmpty) {
          await _replace(db, Episode.decode(legacy));
        }
        final verified = await _read(db);
        if (Episode.encode(verified) !=
            Episode.encode(Episode.decode(legacy))) {
          throw StateError('Archive migration conflict');
        }
        await _secure.delete(key: _legacy);
        return verified;
      }
      return _read(db);
    });
  }

  Future<List<Episode>> load() => _serial(_load);

  Future<void> replace(List<Episode> entries) => _serial(() async {
    if (await _file() == null) {
      if (entries.isEmpty) {
        await _secure.delete(key: _legacy);
      } else {
        await _secure.write(key: _legacy, value: Episode.encode(entries));
      }
      return;
    }
    if (await _secure.read(key: _legacy) != null) await _load();
    await _using((db) => _replace(db, entries));
  });

  Future<void> append(List<Episode> additions) => _serial(() async {
    if (additions.isEmpty) return;
    if (await _file() == null) {
      final before = Episode.decode(await _secure.read(key: _legacy));
      await _secure.write(
        key: _legacy,
        value: Episode.encode([...additions, ...before]),
      );
      return;
    }
    if (await _secure.read(key: _legacy) != null) await _load();
    await _using((db) async {
      final count =
          db.select('SELECT COUNT(*) as n FROM episodes').single['n'] as int;
      if (count + additions.length > Episode.limit) {
        throw StateError('Archive full');
      }
      final key = await _secret(create: count == 0);
      final rows = [for (final e in additions.reversed) await _seal(e, key)];
      db.execute('BEGIN IMMEDIATE');
      try {
        for (final row in rows) {
          db.execute('INSERT INTO episodes(sealed) VALUES(?)', [row]);
        }
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
    });
  });

  Future<void> clear() => _serial(() async {
    await _secure.delete(key: _legacy);
    await _secure.delete(key: _key);
    final file = await _file();
    if (file == null) return;
    for (final suffix in ['', '-wal', '-shm', '-journal']) {
      final f = File('$file$suffix');
      if (await f.exists()) await f.delete();
    }
  });
}
