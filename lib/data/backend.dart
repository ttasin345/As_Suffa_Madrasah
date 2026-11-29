import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';
import '../config.dart';
import 'achievements.dart';
import 'push.dart';

/// Everything the app reads from and writes to Supabase.
///
/// What each person can see is decided by the database access rules
/// (supabase/migrations/0001_init.sql), so this class simply asks for
/// "everything" and gets back only that person's share.
class Backend {
  Backend(this.client, {this.push});

  final SupabaseClient client;

  /// Phone notifications, when Firebase is set up on this device.
  final PushNotifications? push;

  String? get userId => client.auth.currentUser?.id;

  // ---------- sign in ----------

  Future<void> sendCode(String phone) =>
      client.auth.signInWithOtp(phone: '+$phone');

  Future<void> verifyCode(String phone, String code) =>
      client.auth.verifyOTP(phone: '+$phone', token: code, type: OtpType.sms);

  /// Sends a one-time code to [email]. A new email gets an account too, but it
  /// only becomes a madrasah account if the office added that email.
  Future<void> sendEmailCode(String email) =>
      client.auth.signInWithOtp(email: email, shouldCreateUser: true);

  Future<void> verifyEmailCode(String email, String code) =>
      client.auth.verifyOTP(email: email, token: code, type: OtpType.email);

  /// Opens Google's account chooser in the browser. Google then opens the app
  /// again and [signedIn] fires.
  Future<void> signInWithGoogle() => client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: Config.authRedirect,
        authScreenLaunchMode: LaunchMode.externalApplication,
      );

  /// Fires when someone finishes signing in outside the app (Google).
  Stream<void> get signedIn =>
      client.auth.onAuthStateChange.where((s) => s.event == AuthChangeEvent.signedIn);

  /// Why a signed-in person has no account: 'taken' when their email or number
  /// already belongs to an account opened another way, otherwise 'unknown'.
  Future<String> signInProblem() async {
    try {
      return await client.rpc('my_sign_in_problem') as String? ?? 'unknown';
    } catch (_) {
      return 'unknown'; // database update 0007 not run yet
    }
  }

  Future<void> signOut() async {
    await push?.unregister(client);
    await client.auth.signOut();
  }

  /// Lets the server send phone notifications to the signed-in person.
  Future<void> registerPush() async => push?.register(client);

  // ---------- reading ----------

  Future<List<Course>> loadCourses() async {
    final rows = await client
        .from('courses')
        .select('*, semesters(*, lessons(*))')
        .order('sort');
    return [
      for (final c in rows)
        Course(
          id: c['id'] as String,
          title: c['title'] as String,
          description: c['description'] as String? ?? '',
          admissionFee: c['admission_fee'] as int?,
          monthlyFee: c['monthly_fee'] as int?,
          semesters: [
            for (final s in _sorted(c['semesters'] as List))
              Semester(
                id: s['id'] as String,
                title: s['title'] as String,
                lessons: [
                  for (final l in _sorted(s['lessons'] as List? ?? const []))
                    Lesson(
                      id: l['id'] as String,
                      title: l['title'] as String,
                      recordingUrl: l['recording_key'] as String?,
                      notesUrl: l['notes_key'] as String?,
                    ),
                ],
              ),
          ],
        ),
    ];
  }

  /// Loads everything the signed-in person may see.
  Future<Snapshot> loadAll() async {
    final results = await Future.wait([
      client.from('profiles').select(),
      client.from('batches').select(),
      client.from('batch_members').select(),
      client.from('class_sessions').select(),
      client.from('homework').select(),
      client.from('submissions').select(),
      client.from('quizzes').select('*, quiz_answers(correct_indexes)'),
      client.from('quiz_attempts').select(),
      client.from('announcements').select('*, author:profiles(name)'),
      client.from('messages').select(),
      client.from('fee_payments').select().order('created_at'),
      client.from('admission_requests').select(),
      client.from('attendance').select(),
      client.from('allowed_people').select().order('created_at'),
      _hifzRows(),
    ]);
    final [profiles, batches, members, sessions, homework, submissions, quizzes, attempts,
        announcements, messages, payments, admissions, attendance, allowed, hifz] = results;

    final batchList = [
      for (final b in batches)
        Batch(
          id: b['id'] as String,
          name: b['name'] as String,
          courseId: b['course_id'] as String,
          gender: b['gender'] == 'sisters' ? BatchGender.sisters : BatchGender.brothers,
          teacherId: b['teacher_id'] as String? ?? '',
        ),
    ];

    final users = [
      for (final p in profiles)
        AppUser(
          id: p['id'] as String,
          name: p['name'] as String,
          phone: p['phone'] as String,
          email: p['email'] as String?,
          role: UserRole.values.byName(p['role'] as String),
          batchIds: {
            for (final m in members)
              if (m['student_id'] == p['id']) m['batch_id'] as String,
            for (final b in batchList)
              if (b.teacherId == p['id']) b.id,
          }.toList(),
        ),
    ];

    final presence = <String, Set<String>>{};
    for (final a in attendance) {
      if (a['present'] == true) {
        presence.putIfAbsent(a['session_id'] as String, () => {}).add(a['student_id'] as String);
      } else {
        presence.putIfAbsent(a['session_id'] as String, () => {});
      }
    }

    return Snapshot(
      users: users,
      batches: batchList,
      sessions: [
        for (final s in sessions)
          ClassSession(
            id: s['id'] as String,
            batchId: s['batch_id'] as String,
            title: s['title'] as String,
            start: DateTime.parse(s['starts_at'] as String).toLocal(),
            duration: Duration(minutes: s['duration_minutes'] as int),
            meetingUrl: s['meeting_url'] as String? ?? '',
          ),
      ],
      homework: [
        for (final h in homework)
          Homework(
            id: h['id'] as String,
            batchId: h['batch_id'] as String,
            title: h['title'] as String,
            instructions: h['instructions'] as String? ?? '',
            kind: h['kind'] == 'recitation' ? HomeworkKind.recitation : HomeworkKind.written,
            due: DateTime.parse(h['due_at'] as String).toLocal(),
            maxMarks: h['max_marks'] as int,
          ),
      ],
      submissions: [
        for (final s in submissions)
          Submission(
            homeworkId: s['homework_id'] as String,
            studentId: s['student_id'] as String,
            submittedAt: DateTime.parse(s['submitted_at'] as String).toLocal(),
            content: s['content'] as String,
            marks: s['marks'] as int?,
            feedback: s['feedback'] as String?,
          ),
      ],
      quizzes: [
        for (final q in quizzes) _quiz(q),
      ],
      quizAttempts: [
        for (final a in attempts)
          QuizAttempt(
            quizId: a['quiz_id'] as String,
            studentId: a['student_id'] as String,
            score: a['score'] as int,
            total: a['total'] as int,
          ),
      ],
      announcements: [
        for (final a in announcements)
          Announcement(
            id: a['id'] as String,
            batchId: a['batch_id'] as String?,
            title: a['title'] as String,
            body: a['body'] as String? ?? '',
            postedAt: DateTime.parse(a['posted_at'] as String).toLocal(),
            authorName: (a['author'] as Map?)?['name'] as String? ?? '',
          ),
      ],
      messages: [
        for (final m in messages)
          Message(
            fromId: m['from_id'] as String,
            toId: m['to_id'] as String,
            text: m['text'] as String,
            sentAt: DateTime.parse(m['sent_at'] as String).toLocal(),
          ),
      ],
      payments: [
        for (final p in payments)
          FeePayment(
            id: p['id'] as String,
            studentId: p['student_id'] as String,
            month: p['month'] as String,
            amount: p['amount'] as int,
            // An unknown method (from a newer app) is shown as cash rather than failing the whole load.
            method: PaymentMethod.values.asNameMap()[p['method']] ?? PaymentMethod.cash,
            transactionId: p['transaction_id'] as String,
            status: PaymentStatus.values.byName(p['status'] as String),
          ),
      ],
      admissions: [
        for (final r in admissions)
          AdmissionRequest(
            id: r['id'] as String,
            name: r['name'] as String,
            phone: r['phone'] as String,
            email: r['email'] as String?,
            courseId: r['course_id'] as String,
            gender: r['gender'] == 'sisters' ? BatchGender.sisters : BatchGender.brothers,
            requestedAt: DateTime.parse(r['requested_at'] as String).toLocal(),
            status: AdmissionStatus.values.byName(r['status'] as String),
          ),
      ],
      attendance: presence,
      allowedPeople: [
        for (final a in allowed)
          AllowedPerson(
            phone: a['phone'] as String,
            email: a['email'] as String?,
            name: a['name'] as String,
            role: UserRole.values.byName(a['role'] as String),
            batchId: a['batch_id'] as String?,
          ),
      ],
      hifzRecords: [
        for (final r in hifz)
          HifzRecord(
            id: r['id'] as String,
            studentId: r['student_id'] as String,
            date: DateTime.parse(r['recorded_on'] as String),
            kind: HifzKind.values.byName(r['kind'] as String),
            surah: r['surah'] as int,
            fromAyah: r['from_ayah'] as int,
            toAyah: r['to_ayah'] as int,
            grade: HifzGrade.values.byName(r['grade'] as String),
            mistakes: r['mistakes'] as int? ?? 0,
            note: r['note'] as String? ?? '',
            recordedById: r['recorded_by'] as String?,
          ),
      ],
    );
  }

  /// Hifz records, or none if the hifz table has not been created yet, so
  /// the rest of the app keeps working on an older database.
  Future<List<Map<String, dynamic>>> _hifzRows() async {
    try {
      return await client.from('hifz_records').select().order('recorded_on');
    } on PostgrestException {
      return const [];
    }
  }

  Quiz _quiz(Map<String, dynamic> q) {
    // Students cannot read quiz_answers, so for them this is empty and
    // the quiz is marked on the server instead.
    final answers = q['quiz_answers'];
    final correct = answers is Map
        ? (answers['correct_indexes'] as List).cast<int>()
        : answers is List && answers.isNotEmpty
            ? ((answers.first as Map)['correct_indexes'] as List).cast<int>()
            : const <int>[];
    final questions = q['questions'] as List;
    return Quiz(
      id: q['id'] as String,
      batchId: q['batch_id'] as String,
      title: q['title'] as String,
      questions: [
        for (var i = 0; i < questions.length; i++)
          QuizQuestion(
            question: questions[i]['question'] as String,
            options: (questions[i]['options'] as List).cast<String>(),
            correctIndex: i < correct.length ? correct[i] : null,
          ),
      ],
    );
  }

  static List<Map<String, dynamic>> _sorted(List rows) =>
      rows.cast<Map<String, dynamic>>().toList()
        ..sort((a, b) => (a['sort'] as int? ?? 0).compareTo(b['sort'] as int? ?? 0));

  // ---------- writing ----------

  Future<void> requestAdmission(String name, String phone, String courseId, BatchGender gender, {String? email}) =>
      client.from('admission_requests').insert({
        'name': name,
        'phone': phone,
        'course_id': courseId,
        'gender': gender.name,
        // Left out when empty, so the form keeps working before database update 0007.
        'email': ?email,
      });

  Future<void> submitHomework(String homeworkId, String content) =>
      client.from('submissions').upsert({
        'homework_id': homeworkId,
        'student_id': userId,
        'content': content,
        'submitted_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'homework_id,student_id');

  Future<int> submitQuiz(String quizId, List<int> answers) async {
    final score = await client.rpc('submit_quiz', params: {'target_quiz': quizId, 'answers': answers});
    return score as int;
  }

  Future<void> reportPayment(String month, int amount, PaymentMethod method, String transactionId) =>
      client.from('fee_payments').insert({
        'student_id': userId,
        'month': month,
        'amount': amount,
        'method': method.name,
        'transaction_id': transactionId,
      });

  Future<void> sendMessage(String toId, String text) =>
      client.from('messages').insert({'from_id': userId, 'to_id': toId, 'text': text});

  Future<void> gradeSubmission(String homeworkId, String studentId, int marks, String? feedback) =>
      client
          .from('submissions')
          .update({'marks': marks, 'feedback': feedback})
          .eq('homework_id', homeworkId)
          .eq('student_id', studentId);

  Future<void> setAttendance(String sessionId, String studentId, bool present) =>
      client.from('attendance').upsert(
          {'session_id': sessionId, 'student_id': studentId, 'present': present},
          onConflict: 'session_id,student_id');

  /// One request for the whole class: student id -> present.
  Future<void> saveAttendance(String sessionId, Map<String, bool> present) =>
      client.from('attendance').upsert([
        for (final e in present.entries)
          {'session_id': sessionId, 'student_id': e.key, 'present': e.value},
      ], onConflict: 'session_id,student_id');

  Future<void> updateMeetingLink(String sessionId, String url) =>
      client.from('class_sessions').update({'meeting_url': url}).eq('id', sessionId);

  Future<void> addHomework(String batchId, String title, String instructions, HomeworkKind kind,
          DateTime due, int maxMarks) =>
      client.from('homework').insert({
        'batch_id': batchId,
        'title': title,
        'instructions': instructions,
        'kind': kind.name,
        'due_at': due.toUtc().toIso8601String(),
        'max_marks': maxMarks,
      });

  Future<void> deleteHomework(String id) => client.from('homework').delete().eq('id', id);

  Future<void> deleteQuiz(String id) => client.from('quizzes').delete().eq('id', id);

  Future<void> postAnnouncement(String? batchId, String title, String body) =>
      client.from('announcements').insert({
        'batch_id': batchId,
        'title': title,
        'body': body,
        'author_id': userId,
      });

  /// The office takes a fee in cash: saved as already confirmed.
  Future<void> recordCashPayment(String studentId, String month, int amount, String receipt) =>
      client.from('fee_payments').insert({
        'student_id': studentId,
        'month': month,
        'amount': amount,
        'method': 'cash',
        'transaction_id': receipt,
        'status': 'confirmed',
      });

  Future<void> setPaymentStatus(String paymentId, PaymentStatus status) =>
      client.from('fee_payments').update({'status': status.name}).eq('id', paymentId);

  Future<void> approveAdmission(String requestId, String batchId) =>
      client.rpc('approve_admission', params: {'request_id': requestId, 'target_batch': batchId});

  Future<void> rejectAdmission(String requestId) =>
      client.from('admission_requests').update({'status': 'rejected'}).eq('id', requestId);

  // ---------- office: people, batches ----------

  /// An empty [email] leaves any email already saved for that number as it is.
  Future<void> addAllowedPerson(String phone, String name, UserRole role, {String? email}) =>
      client.from('allowed_people').upsert({'phone': phone, 'name': name, 'role': role.name, 'email': ?email});

  /// Lets a new student sign in; they join [batchId] at their first sign-in.
  Future<void> allowStudent(String phone, String name, String batchId, {String? email}) => client
      .from('allowed_people')
      .upsert({'phone': phone, 'name': name, 'role': 'student', 'batch_id': batchId, 'email': ?email});

  Future<void> addToBatch(String studentId, String batchId) => client
      .from('batch_members')
      .upsert({'batch_id': batchId, 'student_id': studentId}, onConflict: 'batch_id,student_id');

  Future<void> removeFromBatch(String studentId, String batchId) =>
      client.from('batch_members').delete().eq('batch_id', batchId).eq('student_id', studentId);

  Future<void> removeAllowedPerson(String phone) =>
      client.from('allowed_people').delete().eq('phone', phone);

  Future<void> createBatch(String name, String courseId, BatchGender gender, String? teacherId) =>
      client.from('batches').insert({
        'name': name,
        'course_id': courseId,
        'gender': gender.name,
        'teacher_id': teacherId,
      });

  Future<void> setBatchTeacher(String batchId, String? teacherId) =>
      client.from('batches').update({'teacher_id': teacherId}).eq('id', batchId);

  // ---------- live updates ----------

  /// Fires whenever a row this person can see is added, changed or removed.
  Stream<void> changes() {
    late final RealtimeChannel channel;
    final controller = StreamController<void>(
      onCancel: () => client.removeChannel(channel),
    );
    channel = client
        .channel('db-changes')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          callback: (_) => controller.add(null),
        )
        .subscribe();
    return controller.stream;
  }

  // ---------- hifz ----------

  Future<List<LeaderRow>> hifzLeaderboard(String batchId) async {
    final rows = await client.rpc('hifz_leaderboard', params: {'target_batch': batchId}) as List;
    return [
      for (final r in rows)
        LeaderRow(
          studentId: r['student_id'] as String,
          name: r['name'] as String,
          weekAyahs: (r['week_ayahs'] as num).toInt(),
          totalAyahs: (r['total_ayahs'] as num).toInt(),
        ),
    ];
  }

  Future<void> addHifzRecord(String studentId, DateTime date, HifzKind kind, int surah,
          int fromAyah, int toAyah, HifzGrade grade, int mistakes, String note) =>
      client.from('hifz_records').insert({
        'student_id': studentId,
        'recorded_on': '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
        'kind': kind.name,
        'surah': surah,
        'from_ayah': fromAyah,
        'to_ayah': toAyah,
        'grade': grade.name,
        'mistakes': mistakes,
        'note': note,
      });

  Future<void> deleteHifzRecord(String id) => client.from('hifz_records').delete().eq('id', id);

  // ---------- classes, quizzes, lessons ----------

  Future<void> addClassSession(String batchId, String title, DateTime start, int minutes, String url) =>
      client.from('class_sessions').insert({
        'batch_id': batchId,
        'title': title,
        'starts_at': start.toUtc().toIso8601String(),
        'duration_minutes': minutes,
        'meeting_url': url,
      });

  Future<void> deleteClassSession(String sessionId) =>
      client.from('class_sessions').delete().eq('id', sessionId);

  Future<void> addQuiz(String batchId, String title, List<QuizQuestion> questions) async {
    final row = await client
        .from('quizzes')
        .insert({
          'batch_id': batchId,
          'title': title,
          'questions': [
            for (final q in questions) {'question': q.question, 'options': q.options},
          ],
        })
        .select('id')
        .single();
    await client.from('quiz_answers').insert({
      'quiz_id': row['id'],
      'correct_indexes': [for (final q in questions) q.correctIndex ?? 0],
    });
  }

  Future<void> addLesson(String semesterId, String title, int sort) =>
      client.from('lessons').insert({'semester_id': semesterId, 'title': title, 'sort': sort});

  /// [column] is `recording_key` or `notes_key`.
  Future<void> setLessonFile(String lessonId, String column, String key) =>
      client.from('lessons').update({column: key}).eq('id', lessonId);

  // ---------- files in Cloudflare R2 ----------

  /// Uploads [bytes] to R2 under [key] through a short-lived link.
  Future<void> uploadFile(String key, Uint8List bytes, String contentType) async {
    final res = await client.functions.invoke('files',
        body: {'action': 'upload', 'key': key, 'contentType': contentType});
    final url = (res.data as Map)['url'] as String;
    final put = await http.put(Uri.parse(url), headers: {'Content-Type': contentType}, body: bytes);
    if (put.statusCode >= 300) {
      throw Exception('upload failed (${put.statusCode})');
    }
  }

  /// A short-lived link to a file in Cloudflare R2, made by the `files`
  /// Edge Function.
  Future<String> fileUrl(String key) async {
    final res = await client.functions.invoke('files', body: {'action': 'download', 'key': key});
    return (res.data as Map)['url'] as String;
  }
}

/// One full load of the signed-in person's data.
class Snapshot {
  Snapshot({
    required this.users,
    required this.batches,
    required this.sessions,
    required this.homework,
    required this.submissions,
    required this.quizzes,
    required this.quizAttempts,
    required this.announcements,
    required this.messages,
    required this.payments,
    required this.admissions,
    required this.attendance,
    required this.allowedPeople,
    this.hifzRecords = const [],
  });

  final List<AppUser> users;
  final List<Batch> batches;
  final List<ClassSession> sessions;
  final List<Homework> homework;
  final List<Submission> submissions;
  final List<Quiz> quizzes;
  final List<QuizAttempt> quizAttempts;
  final List<Announcement> announcements;
  final List<Message> messages;
  final List<FeePayment> payments;
  final List<AdmissionRequest> admissions;
  final Map<String, Set<String>> attendance;
  final List<AllowedPerson> allowedPeople;
  final List<HifzRecord> hifzRecords;
}
