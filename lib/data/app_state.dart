import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'sample_data.dart';

/// Holds all app data in memory.
///
/// For now it is filled with sample data so the screens can be tried out.
/// Later this class will read and write the same data through the online
/// backend (Supabase), and the screens will not need to change.
class AppState extends ChangeNotifier {
  AppState() {
    SampleData.load(this);
  }

  final List<AppUser> users = [];
  final List<Course> courses = [];
  final List<Batch> batches = [];
  final List<ClassSession> sessions = [];
  final List<Homework> homework = [];
  final List<Submission> submissions = [];
  final List<Quiz> quizzes = [];
  final List<QuizAttempt> quizAttempts = [];
  final List<Announcement> announcements = [];
  final List<Message> messages = [];
  final List<FeePayment> payments = [];
  final List<AdmissionRequest> admissions = [];

  /// Attendance: session id -> ids of students marked present.
  final Map<String, Set<String>> attendance = {};

  AppUser? currentUser;

  // ---------- sign in ----------

  void signInAs(AppUser user) {
    currentUser = user;
    notifyListeners();
  }

  void signOut() {
    currentUser = null;
    notifyListeners();
  }

  // ---------- lookups ----------

  AppUser userById(String id) => users.firstWhere((u) => u.id == id);
  Course courseById(String id) => courses.firstWhere((c) => c.id == id);
  Batch batchById(String id) => batches.firstWhere((b) => b.id == id);

  List<AppUser> usersWithRole(UserRole role) =>
      users.where((u) => u.role == role).toList();

  List<Batch> batchesFor(AppUser user) =>
      batches.where((b) => user.batchIds.contains(b.id)).toList();

  List<AppUser> studentsIn(String batchId) => users
      .where((u) => u.role == UserRole.student && u.batchIds.contains(batchId))
      .toList();

  List<ClassSession> upcomingSessionsFor(AppUser user) {
    final now = DateTime.now().subtract(const Duration(hours: 1));
    final list = sessions
        .where((s) => user.batchIds.contains(s.batchId) && s.start.isAfter(now))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    return list;
  }

  List<Homework> homeworkFor(AppUser user) =>
      homework.where((h) => user.batchIds.contains(h.batchId)).toList()
        ..sort((a, b) => a.due.compareTo(b.due));

  List<Quiz> quizzesFor(AppUser user) =>
      quizzes.where((q) => user.batchIds.contains(q.batchId)).toList();

  List<Announcement> announcementsFor(AppUser user) => announcements
      .where((a) => a.batchId == null || user.batchIds.contains(a.batchId))
      .toList()
    ..sort((a, b) => b.postedAt.compareTo(a.postedAt));

  Submission? submissionOf(String homeworkId, String studentId) {
    for (final s in submissions) {
      if (s.homeworkId == homeworkId && s.studentId == studentId) return s;
    }
    return null;
  }

  QuizAttempt? attemptOf(String quizId, String studentId) {
    for (final a in quizAttempts) {
      if (a.quizId == quizId && a.studentId == studentId) return a;
    }
    return null;
  }

  List<FeePayment> paymentsOf(String studentId) =>
      payments.where((p) => p.studentId == studentId).toList();

  List<Message> conversation(String a, String b) => messages
      .where((m) =>
          (m.fromId == a && m.toId == b) || (m.fromId == b && m.toId == a))
      .toList()
    ..sort((x, y) => x.sentAt.compareTo(y.sentAt));

  /// The teacher(s) a student can message: the teachers of their batches.
  List<AppUser> teachersOf(AppUser student) {
    final ids = batchesFor(student).map((b) => b.teacherId).toSet();
    return users.where((u) => ids.contains(u.id)).toList();
  }

  /// Everyone who has written to or been written to by [user].
  List<AppUser> contactsOf(AppUser user) {
    final ids = <String>{};
    for (final m in messages) {
      if (m.fromId == user.id) ids.add(m.toId);
      if (m.toId == user.id) ids.add(m.fromId);
    }
    if (user.role == UserRole.student) {
      ids.addAll(teachersOf(user).map((t) => t.id));
    }
    return users.where((u) => ids.contains(u.id)).toList();
  }

  // ---------- student actions ----------

  void submitHomework(String homeworkId, String content) {
    final me = currentUser!;
    submissions.removeWhere(
        (s) => s.homeworkId == homeworkId && s.studentId == me.id);
    submissions.add(Submission(
      homeworkId: homeworkId,
      studentId: me.id,
      submittedAt: DateTime.now(),
      content: content,
    ));
    notifyListeners();
  }

  void recordQuizAttempt(String quizId, int score, int total) {
    final me = currentUser!;
    quizAttempts.removeWhere((a) => a.quizId == quizId && a.studentId == me.id);
    quizAttempts.add(QuizAttempt(
        quizId: quizId, studentId: me.id, score: score, total: total));
    notifyListeners();
  }

  void reportPayment({
    required String month,
    required int amount,
    required PaymentMethod method,
    required String transactionId,
  }) {
    payments.add(FeePayment(
      id: 'p${payments.length + 1}',
      studentId: currentUser!.id,
      month: month,
      amount: amount,
      method: method,
      transactionId: transactionId,
    ));
    notifyListeners();
  }

  void sendMessage(String toId, String text) {
    messages.add(Message(
      fromId: currentUser!.id,
      toId: toId,
      text: text,
      sentAt: DateTime.now(),
    ));
    notifyListeners();
  }

  void requestAdmission({
    required String name,
    required String phone,
    required String courseId,
    required BatchGender gender,
  }) {
    admissions.add(AdmissionRequest(
      id: 'ad${admissions.length + 1}',
      name: name,
      phone: phone,
      courseId: courseId,
      gender: gender,
      requestedAt: DateTime.now(),
    ));
    notifyListeners();
  }

  // ---------- teacher actions ----------

  void gradeSubmission(Submission s, int marks, String feedback) {
    s.marks = marks;
    s.feedback = feedback.isEmpty ? null : feedback;
    notifyListeners();
  }

  void setAttendance(String sessionId, String studentId, bool present) {
    final set = attendance.putIfAbsent(sessionId, () => <String>{});
    present ? set.add(studentId) : set.remove(studentId);
    notifyListeners();
  }

  void updateMeetingLink(ClassSession session, String url) {
    session.meetingUrl = url;
    notifyListeners();
  }

  void addHomework({
    required String batchId,
    required String title,
    required String instructions,
    required HomeworkKind kind,
    required DateTime due,
  }) {
    homework.add(Homework(
      id: 'h${homework.length + 1}',
      batchId: batchId,
      title: title,
      instructions: instructions,
      kind: kind,
      due: due,
    ));
    notifyListeners();
  }

  void postAnnouncement(String? batchId, String title, String body) {
    announcements.add(Announcement(
      id: 'an${announcements.length + 1}',
      batchId: batchId,
      title: title,
      body: body,
      postedAt: DateTime.now(),
      authorName: currentUser!.name,
    ));
    notifyListeners();
  }

  // ---------- admin actions ----------

  void setPaymentStatus(FeePayment p, PaymentStatus status) {
    p.status = status;
    notifyListeners();
  }

  /// Approves an admission and puts the new student into a batch.
  void approveAdmission(AdmissionRequest r, String batchId) {
    r.status = AdmissionStatus.approved;
    users.add(AppUser(
      id: 's${users.length + 1}',
      name: r.name,
      phone: r.phone,
      role: UserRole.student,
      batchIds: [batchId],
    ));
    notifyListeners();
  }

  void rejectAdmission(AdmissionRequest r) {
    r.status = AdmissionStatus.rejected;
    notifyListeners();
  }
}
