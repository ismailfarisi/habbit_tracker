import '../models.dart';

/// Compare explicit entries only. A missing status never becomes a missed
/// prayer. Suppress small samples and never infer a cause from correlation.
List<String> recordedPatterns(List<DayLog> logs, int wakeTarget) {
  final out = <String>[];
  final observed = logs.where((l) => l.wakeAt != null).toList();
  bool late(DayLog log) =>
      log.wakeAt!.hour * 60 + log.wakeAt!.minute > wakeTarget;
  final later = observed.where(late).length;
  if (observed.length >= 5 && later >= 3 && later * 2 >= observed.length) {
    out.add(
      'Wake time was later than the current target on $later of ${observed.length} logged mornings.',
    );
  }
  for (final prayer in prayerNames) {
    final entries = logs
        .where(
          (l) =>
              l.prayers.contains(prayer) &&
              prayerStatuses.contains(l.prayerStatus[prayer]),
        )
        .toList();
    final delayed = entries
        .where(
          (l) =>
              l.prayerStatus[prayer] == prayerLate ||
              l.prayerStatus[prayer] == prayerQada,
        )
        .length;
    if (entries.length >= 5 && delayed >= 3 && delayed * 2 >= entries.length) {
      out.add(
        '$prayer was marked late or qada in $delayed of ${entries.length} recorded statuses.',
      );
    }
    if (prayer != 'Fajr') continue;
    final paired = entries.where((l) => l.wakeAt != null);
    final early = paired.where((l) => !late(l)).toList();
    final after = paired.where(late).toList();
    if (early.length < 5 || after.length < 5) continue;
    int onTime(List<DayLog> group) =>
        group.where((l) => l.prayerStatus[prayer] == prayerOnTime).length;
    if ((onTime(early) / early.length - onTime(after) / after.length).abs() >=
        0.25) {
      out.add(
        'On-time Fajr with both records present: ${onTime(early)}/${early.length} when awake by the current target, ${onTime(after)}/${after.length} when later. Association only.',
      );
    }
  }
  return out;
}
