import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../config.dart';

import '../models/models.dart';
import 'achievements.dart';
import 'activity.dart';
import 'backend.dart';
import 'quran.dart';
import 'sample_data.dart';

/// Holds the app's data and the actions people can take.
///
/// With no [backend] it runs in demo mode on sample data held in memory.
/// With a backend, every action is saved to Supabase and the data is then
/// reloaded, so the screens always show what the server has.
class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState({this.backend, SeenStore? seenStore, bool? studentApp})
      : seenStore = seenStore ?? MemorySeenStore(),
        studentApp = studentApp ?? Config.studentApp {
    if (backend == null) SampleData.load(this);
  }

  final Backend? backend;

  /// True in the students' app: only students can sign in, and there are no
  /// teacher or office screens.
  final bool studentApp;

  /// Remembers which notifications each person has already seen.
  final SeenStore seenStore;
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
  final List<HifzRecord> hifzRecords = [];

  /// Phone numbers allowed to sign in (office only).
  final List<AllowedPerson> allowedPeople = [];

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
    _listenForSignIn();
    final ok = await _guard(() async {
      courses
        ..clear()
        ..addAll(await b.loadCourses());
      if (b.userId != null) await _reload();
    });
    // Signed in (e.g. Google finished while the app was closed) but no account:
    // sign out and say why, as a normal sign-in would.
    if (ok && b.userId != null && currentUser == null) {
      await _finishSignIn(null);
      return;
    }
    _afterSignIn();
  }

  Future<void> refresh() async {
    if (isDemo) return;
    await _guard(_reload);
  }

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
    allowedPeople
      ..clear()
      ..addAll(snap.allowedPeople);
    hifzRecords
      ..clear()
      ..addAll(snap.hifzRecords);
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
    if (text.contains('quiz already taken')) return 'এই কুইজটি আগেই দিয়েছেন';
    if (text.contains('fee_payments_method_check') || text.contains('row-level security policy for table "fee_payments"')) {
      return 'ক্যাশ ফি রাখতে ডাটাবেস আপডেট (0006_office.sql) চালু করতে হবে';
    }
    if (text.contains('allowed_people_email_key') || text.contains('profiles_email_key')) {
      return 'এই ইমেইলটি অন্য একজনকে দেওয়া আছে';
    }
    if (text.contains('email_lower')) return 'সঠিক ইমেইল দিন';
    if (text.contains("'email' column") || text.contains('column') && text.contains('email') && text.contains('does not exist')) {
      return 'ইমেইল রাখতে ডাটাবেস আপডেট (0007_email_login.sql) চালু করতে হবে';
    }
    if (text.contains('rate limit') || text.contains('over_email_send_rate_limit') || text.contains('For security purposes')) {
      return 'অনেকবার কোড চাওয়া হয়েছে। কিছুক্ষণ পরে আবার চেষ্টা করুন।';
    }
    if (text.contains('not authorized') && text.contains('mail')) {
      return 'ইমেইলে কোড পাঠানো এখনো চালু হয়নি। অফিসে জানান (SETUP.md: ইমেইল পাঠানো)।';
    }
    if (text.contains('provider is not enabled') || text.contains('Unsupported provider')) {
      return 'এই পদ্ধতিতে প্রবেশ এখনো চালু হয়নি। অফিসে জানান।';
    }
    if (text.contains('Signups not allowed')) {
      return 'নতুন প্রবেশ বন্ধ আছে। অফিসে জানান (Supabase: Allow new users to sign up)।';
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
    _afterSignIn();
    notifyListeners();
  }

  Future<bool> sendCode(String phone) => _guard(() => backend!.sendCode(phone));

  /// Returns true when the person is signed in and has an approved profile.
  Future<bool> verifyCode(String phone, String code) =>
      _finishSignIn(() => backend!.verifyCode(phone, code));

  Future<bool> sendEmailCode(String email) => _guard(() => backend!.sendEmailCode(normalizeEmail(email)));

  /// Returns true when the person is signed in and has an approved profile.
  Future<bool> verifyEmailCode(String email, String code) =>
      _finishSignIn(() => backend!.verifyEmailCode(normalizeEmail(email), code));

  /// Opens Google in the browser. The sign-in finishes when Google opens the
  /// app again (see [_listenForSignIn]).
  Future<bool> signInWithGoogle() => _guard(() => backend!.signInWithGoogle());

  bool _signingIn = false;

  /// True when the last sign-in got through (right code, or Google said yes)
  /// but was turned away: not added by the office, or staff in the students' app.
  bool turnedAway = false;
  StreamSubscription<void>? _signInEvents;

  /// Google sign-in finishes outside the app: catch it when the app reopens.
  void _listenForSignIn() {
    final b = backend;
    if (b == null || _signInEvents != null) return;
    _signInEvents = b.signedIn.listen((_) {
      if (currentUser == null && !_signingIn) unawaited(_finishSignIn(null));
    });
  }

  /// After a code is checked (or Google has said yes): loads the account and
  /// turns away anyone the office has not added, and staff in the students' app.
  Future<bool> _finishSignIn(Future<void> Function()? verify) async {
    if (_signingIn) return false;
    _signingIn = true;
    turnedAway = false;
    try {
      final ok = await _guard(() async {
        if (verify != null) await verify();
        await _reload();
      });
      if (!ok) return false;
      if (currentUser == null) {
        final problem = await backend!.signInProblem();
        await _guard(backend!.signOut);
        turnedAway = true;
        error = problem == 'taken' ? alreadyOpenedOtherWay : notApproved;
        notifyListeners();
        return false;
      }
      if (studentApp && currentUser!.role != UserRole.student) {
        await signOut();
        turnedAway = true;
        error = staffInStudentApp;
        notifyListeners();
        return false;
      }
      _afterSignIn();
      notifyListeners();
      return true;
    } finally {
      _signingIn = false;
    }
  }

  static const notApproved =
      'এই ইমেইল বা নম্বরটি এখনো অনুমোদিত হয়নি। ভর্তির আবেদন করুন বা অফিসে যোগাযোগ করুন।';

  static const alreadyOpenedOtherWay =
      'আপনার অ্যাকাউন্ট আগে অন্যভাবে (মোবাইল নম্বর বা অন্য ইমেইল দিয়ে) খোলা হয়েছে। সেভাবেই প্রবেশ করুন, অথবা অফিসে যোগাযোগ করুন।';

  static const staffInStudentApp =
      'এই অ্যাপটি শুধু শিক্ষার্থীদের জন্য। শিক্ষক ও অফিসের কাজের জন্য মূল আস-সুফফাহ অ্যাপটি ব্যবহার করুন।';

  Future<void> signOut() async {
    _stopLive();
    if (backend != null) await _guard(backend!.signOut);
    currentUser = null;
    if (backend != null) {
      for (final list in <List>[users, batches, sessions, homework, submissions, quizzes,
          quizAttempts, announcements, messages, payments, admissions, allowedPeople, hifzRecords]) {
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

  /// Classes that have not ended yet (including one that is on now), soonest first.
  List<ClassSession> upcomingSessionsFor(AppUser user, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final list = sessions
        .where((s) => user.batchIds.contains(s.batchId) && s.start.add(s.duration).isAfter(t))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    return list;
  }

  /// Classes that ended in the last [days] days, newest first, so the teacher
  /// can still take or correct attendance after the class.
  List<ClassSession> recentSessionsFor(AppUser user, {int days = 14, DateTime? now}) {
    final t = now ?? DateTime.now();
    final from = t.subtract(Duration(days: days));
    final list = sessions
        .where((s) =>
            user.batchIds.contains(s.batchId) &&
            !s.start.add(s.duration).isAfter(t) &&
            s.start.isAfter(from))
        .toList()
      ..sort((a, b) => b.start.compareTo(a.start));
    return list;
  }

  /// True once attendance has been saved for at least one student of the class.
  bool attendanceTaken(String sessionId) => attendance.containsKey(sessionId);

  /// How many of the batch's current students were marked present.
  int presentCount(ClassSession s) {
    final marked = attendance[s.id] ?? const <String>{};
    return studentsIn(s.batchId).where((st) => marked.contains(st.id)).length;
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

  /// Everyone [user] can write to, with the people they talked to most
  /// recently first, then the rest by name.
  ///
  /// This follows the database rule `can_message`: students write to their
  /// teachers and the office, teachers to the students of their batches and the
  /// office, and the office to everyone.
  List<AppUser> contactsOf(AppUser user) {
    final ids = <String>{};
    final last = <String, DateTime>{};
    for (final m in messages) {
      final other = m.fromId == user.id
          ? m.toId
          : m.toId == user.id
              ? m.fromId
              : null;
      if (other == null) continue;
      ids.add(other);
      final seen = last[other];
      if (seen == null || m.sentAt.isAfter(seen)) last[other] = m.sentAt;
    }
    switch (user.role) {
      case UserRole.student:
        ids.addAll(teachersOf(user).map((t) => t.id));
        ids.addAll(usersWithRole(UserRole.admin).map((a) => a.id));
      case UserRole.teacher:
        for (final b in batchesFor(user)) {
          ids.addAll(studentsIn(b.id).map((s) => s.id));
        }
        ids.addAll(usersWithRole(UserRole.admin).map((a) => a.id));
      case UserRole.admin:
        ids.addAll(users.map((u) => u.id));
    }
    ids.remove(user.id);
    final list = users.where((u) => ids.contains(u.id)).toList();
    list.sort((a, b) {
      final la = last[a.id], lb = last[b.id];
      if (la != null && lb != null) return lb.compareTo(la);
      if (la != null) return -1;
      if (lb != null) return 1;
      return a.name.compareTo(b.name);
    });
    return list;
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
    String? email,
  }) {
    final mail = email == null || email.trim().isEmpty ? null : normalizeEmail(email);
    if (isDemo) {
      admissions.add(AdmissionRequest(
        id: 'ad${admissions.length + 1}',
        name: name,
        phone: phone,
        email: mail,
        courseId: courseId,
        gender: gender,
        requestedAt: DateTime.now(),
      ));
      notifyListeners();
      return Future.value(true);
    }
    // No reload: the applicant is not signed in and cannot read anything back.
    return _guard(() => backend!.requestAdmission(name, phone, courseId, gender, email: mail));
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

  /// Saves attendance for the whole class at once: [presentIds] present,
  /// everyone else in [studentIds] absent.
  Future<bool> saveAttendance(String sessionId, List<String> studentIds, Set<String> presentIds) {
    if (studentIds.isEmpty) return Future.value(true);
    if (isDemo) {
      attendance[sessionId] = {
        for (final id in studentIds)
          if (presentIds.contains(id)) id,
      };
    }
    return _save((b) => b.saveAttendance(sessionId, {
          for (final id in studentIds) id: presentIds.contains(id),
        }));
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
    int maxMarks = 10,
  }) {
    if (isDemo) {
      homework.add(Homework(
        id: 'h${homework.length + 1}-${DateTime.now().microsecondsSinceEpoch}',
        batchId: batchId,
        title: title,
        instructions: instructions,
        kind: kind,
        due: due,
        maxMarks: maxMarks,
      ));
    }
    return _save((b) => b.addHomework(batchId, title, instructions, kind, due, maxMarks));
  }

  /// Removes a homework and everything students handed in for it.
  Future<bool> deleteHomework(Homework h) {
    if (isDemo) {
      homework.remove(h);
      submissions.removeWhere((s) => s.homeworkId == h.id);
    }
    return _save((b) => b.deleteHomework(h.id));
  }

  /// Removes a quiz and its results.
  Future<bool> deleteQuiz(Quiz q) {
    if (isDemo) {
      quizzes.remove(q);
      quizAttempts.removeWhere((a) => a.quizId == q.id);
    }
    return _save((b) => b.deleteQuiz(q.id));
  }

  /// Posts one notice to each of [batchIds]; a null id means everyone (the
  /// office only). Stops at the first failure.
  Future<bool> postNotice(List<String?> batchIds, String title, String body) async {
    for (final id in batchIds) {
      if (!await postAnnouncement(id, title, body)) return false;
    }
    return true;
  }

  Future<bool> postAnnouncement(String? batchId, String title, String body) {
    if (isDemo) {
      announcements.add(Announcement(
        id: 'an${announcements.length + 1}-${DateTime.now().microsecondsSinceEpoch}',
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

  /// The office records a fee paid in person. It is confirmed straight away
  /// and gets a receipt number like CASH-1764422400000.
  Future<bool> recordCashPayment(AppUser student, String month, int amount) {
    final receipt = 'CASH-${DateTime.now().millisecondsSinceEpoch}';
    if (isDemo) {
      payments.add(FeePayment(
        id: 'p${payments.length + 1}-$receipt',
        studentId: student.id,
        month: month,
        amount: amount,
        method: PaymentMethod.cash,
        transactionId: receipt,
        status: PaymentStatus.confirmed,
      ));
    }
    return _save((b) => b.recordCashPayment(student.id, month, amount, receipt));
  }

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
        email: r.email,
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

  // ---------- office: people and batches ----------

  /// [email] is optional: with it, the person can also sign in by email code or Google.
  Future<bool> addAllowedPerson(String phone, String name, UserRole role, {String? email}) {
    final mail = email == null || email.trim().isEmpty ? null : normalizeEmail(email);
    if (mail != null && !_emailFree(mail, phone)) return Future.value(false);
    if (isDemo) {
      allowedPeople.removeWhere((p) => p.phone == phone);
      allowedPeople.add(AllowedPerson(phone: phone, name: name, role: role, email: mail));
    }
    return _save((b) => b.addAllowedPerson(normalizePhone(phone), name, role, email: mail));
  }

  /// False (with a message) when [email] already belongs to someone with another number.
  bool _emailFree(String email, String phone) {
    final number = normalizePhone(phone);
    final taken = allowedPeople.any((p) => p.email == email && normalizePhone(p.phone) != number) ||
        users.any((u) => u.email == email && normalizePhone(u.phone) != number);
    if (!taken) return true;
    error = 'এই ইমেইলটি অন্য একজনকে দেওয়া আছে';
    notifyListeners();
    return false;
  }

  Future<bool> removeAllowedPerson(AllowedPerson p) {
    if (isDemo) allowedPeople.remove(p);
    return _save((b) => b.removeAllowedPerson(p.phone));
  }

  /// Puts a student in a batch: an existing student joins straight away; a new
  /// number may sign in and joins [batchId] at the first sign-in.
  Future<bool> addStudent({required String name, required String phone, required String batchId, String? email}) async {
    final number = normalizePhone(phone);
    final mail = email == null || email.trim().isEmpty ? null : normalizeEmail(email);
    final existing = users.where((u) => normalizePhone(u.phone) == number).toList();
    if (existing.isNotEmpty && existing.first.role != UserRole.student) {
      error = 'এই নম্বরটি একজন ${existing.first.role == UserRole.teacher ? 'শিক্ষকের' : 'অফিস সদস্যের'}। অন্য নম্বর দিন।';
      notifyListeners();
      return false;
    }
    if (existing.isNotEmpty) return addToBatch(existing.first, batchId);
    if (mail != null && !_emailFree(mail, number)) return false;
    if (isDemo) {
      users.add(AppUser(
        id: 's${users.length + 1}-${DateTime.now().microsecondsSinceEpoch}',
        name: name,
        phone: phone,
        email: mail,
        role: UserRole.student,
        batchIds: [batchId],
      ));
    }
    return _save((b) => b.allowStudent(number, name, batchId, email: mail));
  }

  Future<bool> addToBatch(AppUser student, String batchId) {
    if (isDemo) _demoSetBatches(student, {...student.batchIds, batchId}.toList());
    return _save((b) => b.addToBatch(student.id, batchId));
  }

  Future<bool> removeFromBatch(AppUser student, String batchId) {
    if (isDemo) _demoSetBatches(student, student.batchIds.where((id) => id != batchId).toList());
    return _save((b) => b.removeFromBatch(student.id, batchId));
  }

  /// Moves a student from one batch to another, joining the new one first so
  /// they are never left without a batch if the second step fails.
  Future<bool> moveStudent(AppUser student, String fromBatchId, String toBatchId) async {
    if (fromBatchId == toBatchId) return true;
    if (!await addToBatch(student, toBatchId)) return false;
    return removeFromBatch(userById(student.id), fromBatchId);
  }

  void _demoSetBatches(AppUser u, List<String> batchIds) {
    final i = users.indexWhere((x) => x.id == u.id);
    if (i < 0) return;
    users[i] = AppUser(id: u.id, name: u.name, phone: u.phone, email: u.email, role: u.role, batchIds: batchIds);
    if (currentUser?.id == u.id) currentUser = users[i];
  }

  Future<bool> createBatch(String name, String courseId, BatchGender gender, String? teacherId) {
    if (isDemo) {
      final id = 'b${batches.length + 1}';
      batches.add(Batch(id: id, name: name, courseId: courseId, gender: gender, teacherId: teacherId ?? ''));
      _demoLinkTeacher(teacherId, id);
    }
    return _save((b) => b.createBatch(name, courseId, gender, teacherId));
  }

  Future<bool> setBatchTeacher(Batch batch, String? teacherId) {
    if (isDemo) {
      final i = batches.indexOf(batch);
      batches[i] = Batch(id: batch.id, name: batch.name, courseId: batch.courseId, gender: batch.gender, teacherId: teacherId ?? '');
      _demoLinkTeacher(teacherId, batch.id);
    }
    return _save((b) => b.setBatchTeacher(batch.id, teacherId));
  }

  /// Demo mode keeps a teacher's batch list on the user; online it is worked out from batches.
  void _demoLinkTeacher(String? teacherId, String batchId) {
    for (var i = 0; i < users.length; i++) {
      final u = users[i];
      if (u.role != UserRole.teacher) continue;
      final ids = u.batchIds.where((id) => id != batchId).toList();
      if (u.id == teacherId) ids.add(batchId);
      users[i] = AppUser(id: u.id, name: u.name, phone: u.phone, email: u.email, role: u.role, batchIds: ids);
      if (currentUser?.id == u.id) currentUser = users[i];
    }
  }

  // ---------- live updates and notifications ----------

  Set<String> _seen = {};
  StreamSubscription<void>? _changes;
  Timer? _poll;
  Timer? _debounce;
  bool _refreshing = false;

  /// A short line about something new that just arrived, shown once as a
  /// pop-up message, then cleared.
  String? news;

  void clearNews() => news = null;

  void _afterSignIn() {
    final me = currentUser;
    if (me == null) return;
    final stored = seenStore.load(me.id);
    if (stored == null) {
      // First time on this device: don't flood the bell with old things.
      _seen = activityFor(this, me).map((a) => a.key).toSet();
      seenStore.save(me.id, _seen);
    } else {
      _seen = stored;
    }
    _startLive();
    final b = backend;
    if (b != null) unawaited(b.registerPush());
  }

  /// Everything for the signed-in person, newest first.
  List<ActivityItem> get activity => currentUser == null ? const [] : activityFor(this, currentUser!);

  bool isSeen(ActivityItem a) => _seen.contains(a.key);

  List<ActivityItem> get unreadActivity => activity.where((a) => !_seen.contains(a.key)).toList();

  int get unreadCount => unreadActivity.length;

  /// Unread messages from [personId].
  int unreadFrom(String personId) =>
      unreadActivity.where((a) => a.kind == ActivityKind.message && a.personId == personId).length;

  int get unreadMessages => unreadActivity.where((a) => a.kind == ActivityKind.message).length;

  /// Badges earned since the student last looked.
  List<ActivityItem> get newBadges => unreadActivity.where((a) => a.kind == ActivityKind.badge).toList();

  void markSeen(Iterable<String> keys) {
    final me = currentUser;
    if (me == null) return;
    // Keep only keys that still exist, so the list doesn't grow forever.
    final current = activity.map((a) => a.key).toSet();
    _seen = {..._seen.where(current.contains), ...keys};
    seenStore.save(me.id, _seen);
    notifyListeners();
  }

  void markAllSeen() => markSeen(activity.map((a) => a.key));

  void _startLive() {
    final b = backend;
    if (b == null || _poll != null) return;
    WidgetsBinding.instance.addObserver(this);
    _changes = b.changes().listen((_) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 800), silentRefresh);
    });
    // In case live updates are not switched on for a table, check now and then.
    _poll = Timer.periodic(const Duration(seconds: 45), (_) => silentRefresh());
  }

  void _stopLive() {
    if (_poll == null) return;
    WidgetsBinding.instance.removeObserver(this);
    _changes?.cancel();
    _poll?.cancel();
    _debounce?.cancel();
    _changes = null;
    _poll = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) silentRefresh();
  }

  /// Reloads in the background, without the progress bar, and tells the
  /// person about anything new.
  Future<void> silentRefresh() async {
    if (backend == null || currentUser == null || _refreshing) return;
    _refreshing = true;
    final before = unreadActivity.map((a) => a.key).toSet();
    try {
      await _reload();
      if (currentUser == null) return;
      final fresh = unreadActivity.where((a) => !before.contains(a.key)).toList();
      if (fresh.isNotEmpty) {
        news = fresh.length == 1 ? fresh.first.title : '${fresh.first.title} এবং আরও ${_bnCount(fresh.length - 1)}টি';
      }
      notifyListeners();
    } catch (_) {
      // Stay quiet; the next try or a manual refresh will catch up.
    } finally {
      _refreshing = false;
    }
  }

  String _bnCount(int n) => n.toString().split('').map((c) => '০১২৩৪৫৬৭৮৯'[int.parse(c)]).join();

  /// Weekly hifz leaderboard for a batch.
  Future<List<LeaderRow>> hifzLeaderboard(String batchId) async {
    final b = backend;
    if (b == null || currentUser?.role != UserRole.student) return localLeaderboard(this, batchId);
    try {
      return sortLeaderboard(await b.hifzLeaderboard(batchId));
    } catch (_) {
      return const [];
    }
  }

  @override
  void dispose() {
    _stopLive();
    unawaited(_signInEvents?.cancel());
    super.dispose();
  }

  // ---------- hifz (Quran memorisation) ----------

  /// A student's hifz records, newest first.
  List<HifzRecord> hifzOf(String studentId) =>
      hifzRecords.where((r) => r.studentId == studentId).toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  /// Positions (from 0) of every ayah the student has memorised: new
  /// portions (sabaq) the teacher accepted.
  Set<int> memorisedAyahs(String studentId) {
    final set = <int>{};
    for (final r in hifzRecords) {
      if (r.studentId != studentId || !r.countsAsMemorised) continue;
      final last = r.toAyah.clamp(1, ayahCounts[r.surah - 1]);
      for (var a = r.fromAyah; a <= last; a++) {
        set.add(ayahIndex(r.surah, a));
      }
    }
    return set;
  }

  /// Students a teacher can keep hifz records for (all students for the office).
  List<AppUser> hifzStudentsFor(AppUser user) {
    if (user.role == UserRole.admin) return usersWithRole(UserRole.student);
    final ids = <String>{};
    for (final b in batchesFor(user)) {
      ids.addAll(studentsIn(b.id).map((s) => s.id));
    }
    return users.where((u) => ids.contains(u.id)).toList();
  }

  Future<bool> addHifzRecord({
    required String studentId,
    required DateTime date,
    required HifzKind kind,
    required int surah,
    required int fromAyah,
    required int toAyah,
    required HifzGrade grade,
    int mistakes = 0,
    String note = '',
  }) {
    if (isDemo) {
      hifzRecords.add(HifzRecord(
        id: 'hz${DateTime.now().microsecondsSinceEpoch}',
        studentId: studentId,
        date: date,
        kind: kind,
        surah: surah,
        fromAyah: fromAyah,
        toAyah: toAyah,
        grade: grade,
        mistakes: mistakes,
        note: note,
        recordedById: currentUser?.id,
      ));
    }
    return _save((b) => b.addHifzRecord(
        studentId, date, kind, surah, fromAyah, toAyah, grade, mistakes, note));
  }

  Future<bool> deleteHifzRecord(HifzRecord r) {
    if (isDemo) hifzRecords.remove(r);
    return _save((b) => b.deleteHifzRecord(r.id));
  }

  // ---------- classes, quizzes, lessons ----------

  Future<bool> addClassSession({
    required String batchId,
    required String title,
    required DateTime start,
    required int minutes,
    required String meetingUrl,
  }) {
    if (isDemo) {
      sessions.add(ClassSession(
        id: 'c${sessions.length + 1}',
        batchId: batchId,
        title: title,
        start: start,
        duration: Duration(minutes: minutes),
        meetingUrl: meetingUrl,
      ));
    }
    return _save((b) => b.addClassSession(batchId, title, start, minutes, meetingUrl));
  }

  Future<bool> deleteClassSession(ClassSession s) {
    if (isDemo) sessions.remove(s);
    return _save((b) => b.deleteClassSession(s.id));
  }

  Future<bool> addQuiz(String batchId, String title, List<QuizQuestion> questions) {
    if (isDemo) {
      quizzes.add(Quiz(id: 'qz${quizzes.length + 1}', batchId: batchId, title: title, questions: questions));
    }
    return _save((b) => b.addQuiz(batchId, title, questions));
  }

  Future<bool> addLesson(Semester semester, String title) {
    if (isDemo) {
      semester.lessons.add(Lesson(id: 'l${DateTime.now().microsecondsSinceEpoch}', title: title));
    }
    return _save((b) => b.addLesson(semester.id, title, semester.lessons.length + 1));
  }

  /// Uploads a recording or PDF for a lesson to Cloudflare R2.
  Future<bool> uploadLessonFile(Lesson lesson, {required bool isRecording, required String fileName, required Uint8List bytes}) {
    final safe = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final key = 'lessons/${lesson.id}/${DateTime.now().millisecondsSinceEpoch}-$safe';
    if (isDemo) {
      isRecording ? lesson.recordingUrl = key : lesson.notesUrl = key;
    }
    return _save((b) async {
      await b.uploadFile(key, bytes, contentTypeFor(fileName));
      await b.setLessonFile(lesson.id, isRecording ? 'recording_key' : 'notes_key', key);
    });
  }

  /// Uploads a student's recitation and hands it in for [homeworkId].
  Future<bool> submitRecitation(String homeworkId, Uint8List bytes) {
    final me = currentUser!;
    final key = 'submissions/${me.id}/$homeworkId-${DateTime.now().millisecondsSinceEpoch}.m4a';
    if (isDemo) return submitHomework(homeworkId, key);
    return _guard(() async {
      await backend!.uploadFile(key, bytes, 'audio/mp4');
      await backend!.submitHomework(homeworkId, key);
      await _reload();
    });
  }
}

String contentTypeFor(String fileName) {
  final ext = fileName.split('.').last.toLowerCase();
  return switch (ext) {
    'pdf' => 'application/pdf',
    'mp4' => 'video/mp4',
    'webm' => 'video/webm',
    'mov' => 'video/quicktime',
    'm4a' || 'aac' => 'audio/mp4',
    'mp3' => 'audio/mpeg',
    'wav' => 'audio/wav',
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    _ => 'application/octet-stream',
  };
}
