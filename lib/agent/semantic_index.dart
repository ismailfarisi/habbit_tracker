import 'dart:typed_data';
import 'package:sqlite3/sqlite3.dart';
import 'local_encoder.dart';

/// Rebuildable, session-only index. Text stays in the calling store. SQL
/// ranks normalized dense vectors by inner product. No embeddings on disk.
class SemanticIndex {
  final Database _db = sqlite3.openInMemory();
  SemanticIndex(Iterable<String> messages) {
    _db.execute(
      'CREATE TABLE vectors(id INTEGER PRIMARY KEY, embedding BLOB NOT NULL)',
    );
    _db.createFunction(
      functionName: 'similarity',
      deterministic: true,
      function: (args) {
        Float32List floats(Object? bytes) =>
            Float32List.view(Uint8List.fromList(bytes as Uint8List).buffer);
        return LocalEncoder.cosine(floats(args[0]), floats(args[1]));
      },
    );
    final insert = _db.prepare('INSERT INTO vectors VALUES(?,?)');
    try {
      _db.execute('BEGIN');
      for (final (i, text) in messages.indexed) {
        final vector = LocalEncoder.encode(text);
        if (vector.any((v) => v != 0)) {
          insert.execute([i, vector.buffer.asUint8List()]);
        }
      }
      _db.execute('COMMIT');
    } finally {
      insert.dispose();
    }
  }

  List<int> nearest(String query, {int limit = 12}) {
    final vector = LocalEncoder.encode(query);
    if (!vector.any((v) => v != 0)) return [];
    return _db
        .select(
          'SELECT id, similarity(embedding, ?) AS score FROM vectors WHERE score>=0.69 ORDER BY score DESC, id ASC LIMIT ?',
          [vector.buffer.asUint8List(), limit],
        )
        .map((r) => r['id'] as int)
        .toList();
  }

  void dispose() => _db.dispose();
}
