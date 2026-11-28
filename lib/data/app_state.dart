import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'backend.dart';
import 'sample_data.dart';

/// Holds the app's data and the actions people can take.
///
/// With no [backend] it runs in demo mode on sample data held in memory.
/// With a backend, every action is saved to Supabase and the data is then
/// reloaded, so the screens always show what the server has.
class AppState extends ChangeNotifier {
  AppState({this.backend}) {
    if (backend == null) SampleData.load(this);
  }

  final Backend? backend;
  bool get isDemo => backend == null;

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
  bool loading = false;

  /// The last error from the server, shown to the person, then cleared.
  String? error;

  // ---------- start up, sign in, reload ----------

  /// Loads the course list, and the person's data if they are already signed in.
  Future<void> start() async {
    final b = backend;
    if (b == null) return;
    await _guard(() async {
      courses
        ..clear()
        ..addAll(await b.loadCourses());
      if (b.userId != null) await _reload();
    });
  }

  Future<void> refresh() => _guard(_reload);

  Future<void> _reload() async {
    final b = backend!;
    final snap = await b.loadAll();
    courses
      ..clear()
      ..addAll(await b.loadCourses());
    users
      ..clear()
      ..addAll(snap.users);
    batches
      ..clear()
      ..addAll(snap.batches);
    sessions
      ..clear()
      ..addAll(snap.sessions);
    homework
      ..clear()
      ..addAll(snap.homework);
    submissions
      ..clear()
      ..addAll(snap.submissions);
    quizzes
      ..clear()
      ..addAll(snap.quizzes);
    quizAttempts
      ..clear()
      ..addAll(snap.quizAttempts);
    announcements
      ..clear()
      ..addAll(snap.announcements);
    messages
      ..clear()
      ..addAll(snap.messages);
    payments
      ..clear()
      ..addAll(snap.payments);
    admissions
      ..clear()
      ..addAll(snap.admissions);
    attendance
      ..clear()
      ..addAll(snap.attendance);
    final me = users.where((u) => u.id == b.userId);
    currentUser = me.isEmpty ? null : me.first;
  }

  /// Runs a server call, keeps [loading] and [error] up to date.
  Future<bool> _guard(Future<void> Function() action) async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      await action();
      return true;
    } catch (e) {
      error = _friendly(e);
      return false;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  String _friendly(Object e) {
    final text = e.toString();
    if (text.contains('SocketException') || text.contains('Failed host lookup')) {
      return 'ইন্টারনেট সংযোগ নেই';
    }
    if (text.contains('duplicate key') && text.contains('transaction_id')) {
      return 'এই ট্রানজেকশন আইডি আগেই জমা হয়েছে';
    }
    if (text.contains('Token has expired') || text.contains('invalid')) {
      return 'কোডটি সঠিক নয় বা মেয়াদ শেষ';
    }
    return 'সমস্যা হয়েছে: $text';
  }

  void clearError() => error = null;

  /// Demo mode only: pick any sample person.
  void signInAs(AppUser user) {
    currentUser = user;
    notifyListeners();
  }

  Future<bool> sendCode(String phone) => _guard(() => backend!.sendCode(phone));

  /// Returns true when the person is signed in and has an approved profile.
  Future<bool> verifyCode(String phone, String code) async {
    final ok = await _guard(() async {
      await backend!.verifyCode(phone, code);
      await _reload();
    });
    if (ok && currentUser == null) {
      error = 'এই নম্বরটি এখনো অনুমোদিত হয়নি। ভর্তির আবেদন করুন বা অফিসে যোগাযোগ করুন।';
      await backend!.signOut();
      notifyListeners();
      return false;
    }
    return ok;
  }

  Future<void> signOut() async {
    if (backend != null) await _guard(backend!.signOut);
    currentUser = null;
    if (backend != null) {
      for (final list in <List>[users, batches, sessions, homework, submissions, quizzes,
          quizAttempts, announcements, messages, payments, admissions]) {
        list.clear();
      }
      attendance.clear();
    }
    notifyListeners();
  }

  /// Saves to the server and reloads, or just tells listeners in demo mode.
  Future<bool> _save(Future<void> Function(Backend b) call) async {
    final b = backend;
    if (b == null) {
      notifyListeners();
      return true;
    }
    return _guard(() async {
      await call(b);
      await _reload();
    });
  }

  // ---------- lookups ----------

  AppUser userById(String id) => users.firstWhere((u) => u.id == id,
      orElse: () => AppUser(id: id, name: '—', phone: '', role: UserRole.student));
  Course courseById(String id) => courses.firstWhere((c) => c.id == id);
  Batch batchById(String id) => batches.firstWhere((b) => b.id == id);

  List<AppUser> usersWithRole(UserRole role) =>
      users.where((u) => u.role == role).toList();

  List<Batch> batchesFor(AppUser user) => user.role == UserRole.admin
      ? batches
      : batches.where((b) => user.batchIds.contains(b.id)).toList();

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

  /// A link to open a lesson recording or PDF stored in Cloudflare R2.
  Future<String?> fileUrl(String key) async {
    if (backend == null) return null;
    String? url;
    await _guard(() async => url = await backend!.fileUrl(key));
    return url;
  }

  // ---------- student actions ----------

  Future<bool> submitHomework(String homeworkId, String content) {
    if (isDemo) {
      final me = currentUser!;
      submissions.removeWhere((s) => s.homeworkId == homeworkId && s.studentId == me.id);
      submissions.add(Submission(
        homeworkId: homeworkId,
        studentId: me.id,
        submittedAt: DateTime.now(),
        content: content,
      ));
    }
    return _save((b) => b.submitHomework(homeworkId, content));
  }

  /// Marks a quiz and saves the result. Returns the score, or null on error.
  Future<int?> submitQuiz(Quiz quiz, List<int> answers) async {
    final me = currentUser!;
    if (isDemo) {
      var score = 0;
      for (var i = 0; i < quiz.questions.length; i++) {
        if (answers[i] == quiz.questions[i].correctIndex) score++;
      }
      quizAttempts.removeWhere((a) => a.quizId == quiz.id && a.studentId == me.id);
      quizAttempts.add(QuizAttempt(
          quizId: quiz.id, studentId: me.id, score: score, total: quiz.questions.length));
      notifyListeners();
      return score;
    }
    int? score;
    await _save((b) async => score = await b.submitQuiz(quiz.id, answers));
    return score;
  }

  Future<bool> reportPayment({
    required String month,
    required int amount,
    required PaymentMethod method,
    required String transactionId,
  }) {
    if (isDemo) {
      payments.add(FeePayment(
        id: 'p${payments.length + 1}',
        studentId: currentUser!.id,
        month: month,
        amount: amount,
        method: method,
        transactionId: transactionId,
      ));
    }
    return _save((b) => b.reportPayment(month, amount, method, transactionId));
  }

  Future<bool> sendMessage(String toId, String text) {
    if (isDemo) {
      messages.add(Message(
        fromId: currentUser!.id,
        toId: toId,
        text: text,
        sentAt: DateTime.now(),
      ));
    }
    return _save((b) => b.sendMessage(toId, text));
  }

  /// Anyone can apply, even before they have an account.
  Future<bool> requestAdmission({
    required String name,
    required String phone,
    required String courseId,
    required BatchGender gender,
  }) {
    if (isDemo) {
      admissions.add(AdmissionRequest(
        id: 'ad${admissions.length + 1}',
        name: name,
        phone: phone,
        courseId: courseId,
        gender: gender,
        requestedAt: DateTime.now(),
      ));
      notifyListeners();
      return Future.value(true);
    }
    // No reload: the applicant is not signed in and cannot read anything back.
    return _guard(() => backend!.requestAdmission(name, phone, courseId, gender));
  }

  // ---------- teacher actions ----------

  Future<bool> gradeSubmission(Submission s, int marks, String feedback) {
    if (isDemo) {
      s.marks = marks;
      s.feedback = feedback.isEmpty ? null : feedback;
    }
    return _save((b) => b.gradeSubmission(
        s.homeworkId, s.studentId, marks, feedback.isEmpty ? null : feedback));
  }

  Future<bool> setAttendance(String sessionId, String studentId, bool present) {
    if (isDemo) {
      final set = attendance.putIfAbsent(sessionId, () => <String>{});
      present ? set.add(studentId) : set.remove(studentId);
    }
    return _save((b) => b.setAttendance(sessionId, studentId, present));
  }

  Future<bool> updateMeetingLink(ClassSession session, String url) {
    if (isDemo) session.meetingUrl = url;
    return _save((b) => b.updateMeetingLink(session.id, url));
  }

  Future<bool> addHomework({
    required String batchId,
    required String title,
    required String instructions,
    required HomeworkKind kind,
    required DateTime due,
  }) {
    if (isDemo) {
      homework.add(Homework(
        id: 'h${homework.length + 1}',
        batchId: batchId,
        title: title,
        instructions: instructions,
        kind: kind,
        due: due,
      ));
    }
    return _save((b) => b.addHomework(batchId, title, instructions, kind, due));
  }

  Future<bool> postAnnouncement(String? batchId, String title, String body) {
    if (isDemo) {
      announcements.add(Announcement(
        id: 'an${announcements.length + 1}',
        batchId: batchId,
        title: title,
        body: body,
        postedAt: DateTime.now(),
        authorName: currentUser!.name,
      ));
    }
    return _save((b) => b.postAnnouncement(batchId, title, body));
  }

  // ---------- admin actions ----------

  Future<bool> setPaymentStatus(FeePayment p, PaymentStatus status) {
    if (isDemo) p.status = status;
    return _save((b) => b.setPaymentStatus(p.id, status));
  }

  /// Approves an admission and puts the new student into a batch.
  /// Online, the student appears in the batch after their first sign-in.
  Future<bool> approveAdmission(AdmissionRequest r, String batchId) {
    if (isDemo) {
      r.status = AdmissionStatus.approved;
      users.add(AppUser(
        id: 's${users.length + 1}',
        name: r.name,
        phone: r.phone,
        role: UserRole.student,
        batchIds: [batchId],
      ));
    }
    return _save((b) => b.approveAdmission(r.id, batchId));
  }

  Future<bool> rejectAdmission(AdmissionRequest r) {
    if (isDemo) r.status = AdmissionStatus.rejected;
    return _save((b) => b.rejectAdmission(r.id));
  }
}
