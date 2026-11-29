import '../models/models.dart';
import '../widgets/common.dart' show bnMonthYear;
import 'app_state.dart';

/// The fee months offered when a student reports a payment: two months back
/// to one month ahead, newest first.
List<String> feeMonthChoices(DateTime now) => [
      for (var i = 1; i >= -2; i--) bnMonthYear(DateTime(now.year, now.month + i)),
    ];

/// What a payment for the admission fee is called.
const admissionFeeLabel = 'ভর্তি ফি';

/// How a student is doing: attendance, homework and quizzes.
class StudentReport {
  const StudentReport({
    required this.classesTaken,
    required this.classesPresent,
    required this.homeworkSet,
    required this.homeworkHandedIn,
    required this.homeworkMarked,
    required this.homeworkPercent,
    required this.quizzesTaken,
    required this.quizPercent,
  });

  /// Classes of the student's batches whose attendance was taken.
  final int classesTaken;
  final int classesPresent;

  /// Homework whose due time has passed or that the student handed in.
  final int homeworkSet;
  final int homeworkHandedIn;
  final int homeworkMarked;

  /// Average marks as a share of full marks, or null with nothing marked.
  final int? homeworkPercent;
  final int quizzesTaken;
  final int? quizPercent;

  int? get attendancePercent => classesTaken == 0 ? null : (classesPresent * 100 / classesTaken).round();
}

StudentReport studentReport(AppState s, AppUser student, {DateTime? now}) {
  final t = now ?? DateTime.now();
  final batchIds = student.batchIds.toSet();

  var taken = 0, present = 0;
  for (final c in s.sessions) {
    if (!batchIds.contains(c.batchId)) continue;
    final marks = s.attendance[c.id];
    if (marks == null) continue;
    taken++;
    if (marks.contains(student.id)) present++;
  }

  var set = 0, handedIn = 0, marked = 0, got = 0, outOf = 0;
  for (final h in s.homework) {
    if (!batchIds.contains(h.batchId)) continue;
    final sub = s.submissionOf(h.id, student.id);
    if (sub == null && h.due.isAfter(t)) continue; // still open: not counted against them
    set++;
    if (sub == null) continue;
    handedIn++;
    if (sub.marks != null) {
      marked++;
      got += sub.marks!;
      outOf += h.maxMarks;
    }
  }

  var quizzes = 0, score = 0, total = 0;
  final quizIds = {for (final q in s.quizzes) if (batchIds.contains(q.batchId)) q.id};
  for (final a in s.quizAttempts) {
    if (a.studentId != student.id || !quizIds.contains(a.quizId)) continue;
    quizzes++;
    score += a.score;
    total += a.total;
  }

  return StudentReport(
    classesTaken: taken,
    classesPresent: present,
    homeworkSet: set,
    homeworkHandedIn: handedIn,
    homeworkMarked: marked,
    homeworkPercent: outOf == 0 ? null : (got * 100 / outOf).round(),
    quizzesTaken: quizzes,
    quizPercent: total == 0 ? null : (score * 100 / total).round(),
  );
}

enum DueStatus { paid, waiting, partly, unpaid }

/// One student's monthly fee for one month.
class MonthDue {
  const MonthDue({required this.student, required this.expected, required this.confirmed, required this.pending});

  final AppUser student;

  /// The monthly fees of the student's courses added up.
  final int expected;

  /// Confirmed by the office.
  final int confirmed;

  /// Reported by the student, not checked yet.
  final int pending;

  int get owed => (expected - confirmed).clamp(0, expected);

  DueStatus get status => confirmed >= expected
      ? DueStatus.paid
      : confirmed + pending >= expected
          ? DueStatus.waiting
          : confirmed + pending > 0
              ? DueStatus.partly
              : DueStatus.unpaid;
}

/// The monthly fee a student owes: one fee per course with a monthly fee.
int monthlyFeeOf(AppState s, AppUser student) {
  final courseIds = {for (final b in s.batches) if (student.batchIds.contains(b.id)) b.courseId};
  var sum = 0;
  for (final c in s.courses) {
    if (courseIds.contains(c.id)) sum += c.monthlyFee ?? 0;
  }
  return sum;
}

/// Every student who owes a monthly fee, and what they paid for [month]
/// (a label from [bnMonthYear]). Those still owing come first.
List<MonthDue> monthDues(AppState s, String month) {
  final list = <MonthDue>[];
  for (final st in s.usersWithRole(UserRole.student)) {
    final expected = monthlyFeeOf(s, st);
    if (expected == 0) continue;
    var confirmed = 0, pending = 0;
    for (final p in s.payments) {
      if (p.studentId != st.id || p.month.trim() != month) continue;
      if (p.status == PaymentStatus.confirmed) confirmed += p.amount;
      if (p.status == PaymentStatus.pending) pending += p.amount;
    }
    list.add(MonthDue(student: st, expected: expected, confirmed: confirmed, pending: pending));
  }
  list.sort((a, b) {
    final c = b.status.index.compareTo(a.status.index); // unpaid first
    return c != 0 ? c : a.student.name.compareTo(b.student.name);
  });
  return list;
}
