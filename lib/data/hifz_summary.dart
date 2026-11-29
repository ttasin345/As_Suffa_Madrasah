import '../models/models.dart';
import 'app_state.dart';
import 'quran.dart';

/// A student's hifz progress, worked out from their records.
class HifzSummary {
  HifzSummary(AppState state, String studentId)
      : records = state.hifzOf(studentId),
        memorised = state.memorisedAyahs(studentId);

  final List<HifzRecord> records;
  final Set<int> memorised;

  double get fraction => memorised.length / totalAyahs;

  double paraFraction(int para) =>
      paraRange(para).where(memorised.contains).length / paraLength(para);

  int get completeParas => [for (var p = 1; p <= 30; p++) p].where((p) => paraFraction(p) >= 1).length;

  int get completeSurahs =>
      [for (var s = 1; s <= 114; s++) s].where((s) => surahRange(s).every(memorised.contains)).length;

  HifzRecord? get lastSabaq {
    for (final r in records) {
      if (r.kind == HifzKind.sabaq) return r;
    }
    return null;
  }

  /// New ayahs accepted in the last 7 days.
  int get ayahsThisWeek {
    final since = DateTime.now().subtract(const Duration(days: 7));
    return records
        .where((r) => r.countsAsMemorised && r.date.isAfter(since))
        .fold(0, (sum, r) => sum + r.ayahCount);
  }

  /// Days in a row, up to today or yesterday, with at least one recitation.
  int get streak {
    final days = {for (final r in records) DateTime(r.date.year, r.date.month, r.date.day)};
    final now = DateTime.now();
    var day = DateTime(now.year, now.month, now.day);
    if (!days.contains(day)) day = day.subtract(const Duration(days: 1));
    var count = 0;
    while (days.contains(day)) {
      count++;
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return count;
  }
}

