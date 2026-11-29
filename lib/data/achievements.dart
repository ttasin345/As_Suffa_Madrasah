import 'app_state.dart';
import 'hifz_summary.dart';
import 'quran.dart';

/// A badge a student earns for their hifz, attendance or work.
class Achievement {
  const Achievement({
    required this.id,
    required this.emoji,
    required this.title,
    required this.howTo,
    required this.earned,
    this.progress = 0,
  });

  final String id;
  final String emoji;
  final String title;

  /// What the student has to do to earn it.
  final String howTo;
  final bool earned;

  /// 0 to 1, how close the student is.
  final double progress;
}

List<Achievement> achievementsOf(AppState state, String studentId) {
  final student = state.userById(studentId);
  final hifz = HifzSummary(state, studentId);
  final sabaqCount = hifz.records.where((r) => r.countsAsMemorised).length;
  final mySessions = state.sessions.where((s) => student.batchIds.contains(s.batchId));
  final attended =
      mySessions.where((s) => state.attendance[s.id]?.contains(studentId) ?? false).length;
  final handedIn = state.submissions.where((s) => s.studentId == studentId).length;
  final fullQuiz = state.quizAttempts
      .any((a) => a.studentId == studentId && a.total > 0 && a.score == a.total);
  final streak = hifz.streak;
  final surahs = hifz.completeSurahs;
  final paras = hifz.completeParas;
  final amma = hifz.paraFraction(30);

  double upTo(num value, num goal) => (value / goal).clamp(0, 1).toDouble();

  return [
    Achievement(
        id: 'first_sabaq', emoji: '🌱', title: 'প্রথম সবক',
        howTo: 'উস্তাদকে প্রথম নতুন সবক শোনান',
        earned: sabaqCount > 0, progress: upTo(sabaqCount, 1)),
    Achievement(
        id: 'streak7', emoji: '🔥', title: '৭ দিন টানা',
        howTo: 'টানা ৭ দিন পড়া শোনান',
        earned: streak >= 7, progress: upTo(streak, 7)),
    Achievement(
        id: 'streak30', emoji: '🌙', title: '৩০ দিন টানা',
        howTo: 'টানা ৩০ দিন পড়া শোনান',
        earned: streak >= 30, progress: upTo(streak, 30)),
    Achievement(
        id: 'surah1', emoji: '📗', title: 'প্রথম পূর্ণ সূরা',
        howTo: 'একটি সূরা পুরো মুখস্থ করুন',
        earned: surahs >= 1, progress: upTo(surahs, 1)),
    Achievement(
        id: 'surah10', emoji: '📚', title: '১০টি সূরা',
        howTo: '১০টি সূরা পুরো মুখস্থ করুন',
        earned: surahs >= 10, progress: upTo(surahs, 10)),
    Achievement(
        id: 'amma', emoji: '⭐', title: 'আমপারা সম্পূর্ণ',
        howTo: '৩০তম পারা (আমপারা) পুরো মুখস্থ করুন',
        earned: amma >= 1, progress: amma),
    Achievement(
        id: 'para1', emoji: '🏅', title: 'এক পারা হাফেজ',
        howTo: 'যেকোনো একটি পারা পুরো মুখস্থ করুন',
        earned: paras >= 1, progress: paras >= 1 ? 1 : [for (var p = 1; p <= 30; p++) hifz.paraFraction(p)].reduce((a, b) => a > b ? a : b)),
    Achievement(
        id: 'hafiz', emoji: '👑', title: 'হাফেজে কুরআন',
        howTo: 'পুরো কুরআন (৬২৩৬ আয়াত) মুখস্থ করুন',
        earned: hifz.memorised.length >= totalAyahs, progress: hifz.fraction),
    Achievement(
        id: 'quiz_full', emoji: '🎯', title: 'কুইজে পূর্ণ নম্বর',
        howTo: 'যেকোনো কুইজে সব উত্তর সঠিক দিন',
        earned: fullQuiz, progress: fullQuiz ? 1 : 0),
    Achievement(
        id: 'attend10', emoji: '🎓', title: 'নিয়মিত শিক্ষার্থী',
        howTo: '১০টি লাইভ ক্লাসে উপস্থিত থাকুন',
        earned: attended >= 10, progress: upTo(attended, 10)),
    Achievement(
        id: 'homework5', emoji: '✍️', title: 'পরিশ্রমী',
        howTo: '৫টি বাড়ির কাজ জমা দিন',
        earned: handedIn >= 5, progress: upTo(handedIn, 5)),
  ];
}

/// One line of a batch's weekly hifz leaderboard.
class LeaderRow {
  const LeaderRow({
    required this.studentId,
    required this.name,
    required this.weekAyahs,
    required this.totalAyahs,
  });

  final String studentId;
  final String name;
  final int weekAyahs;
  final int totalAyahs;
}

/// Works out the leaderboard from the hifz records this device can see
/// (teachers, the office, and demo mode). Students get it from the server.
List<LeaderRow> localLeaderboard(AppState state, String batchId) {
  final since = DateTime.now().subtract(const Duration(days: 7));
  final rows = [
    for (final st in state.studentsIn(batchId))
      () {
        final week = <int>{};
        for (final r in state.hifzOf(st.id)) {
          if (!r.countsAsMemorised || !r.date.isAfter(since)) continue;
          for (var a = r.fromAyah; a <= r.toAyah; a++) {
            week.add(ayahIndex(r.surah, a));
          }
        }
        return LeaderRow(
          studentId: st.id,
          name: st.name,
          weekAyahs: week.length,
          totalAyahs: state.memorisedAyahs(st.id).length,
        );
      }(),
  ];
  return sortLeaderboard(rows);
}

List<LeaderRow> sortLeaderboard(List<LeaderRow> rows) => rows
  ..sort((a, b) {
    final w = b.weekAyahs.compareTo(a.weekAyahs);
    return w != 0 ? w : b.totalAyahs.compareTo(a.totalAyahs);
  });
