import 'dart:isolate';
import '../agent/episode.dart';
import '../agent/temporal_memory.dart';

typedef MemoryDigest = ({List<String> periods, List<FactEdge> changes});

MemoryDigest consolidate(List<Episode> entries, DateTime now) {
  final timeline = Timeline.fromEpisodes(entries);
  return (
    periods: timeline.summaries(entries, now),
    changes: timeline.edges.reversed.take(40).toList(),
  );
}

/// Foreground-triggered work in a background isolate. A superseded run
/// cannot republish a forgotten observation. No background network access.
class DigestCache {
  int _revision = 0;
  MemoryDigest? current;
  void invalidate() {
    _revision++;
    current = null;
  }

  Future<MemoryDigest?> refresh(List<Episode> entries, DateTime now) async {
    final ticket = ++_revision;
    final result = entries.length < 30
        ? consolidate(entries, now)
        : await Isolate.run(() => consolidate(entries, now));
    if (ticket != _revision) return null;
    return current = result;
  }
}
