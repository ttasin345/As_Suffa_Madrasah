import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import 'package:assuffah_lms/config.dart';
import 'package:assuffah_lms/data/app_state.dart';
import 'package:assuffah_lms/data/backend.dart';
import 'package:assuffah_lms/main.dart';
import 'package:assuffah_lms/models/models.dart';

/// Stands in for Supabase: who the server says is signed in, and their profile.
class FakeBackend extends Backend {
  FakeBackend() : super(SupabaseClient('http://localhost', 'test-key'));

  final events = StreamController<void>.broadcast();
  final calls = <String>[];

  /// The profile the database made for this sign-in, or null if the office never added them.
  AppUser? profile;
  String problem = 'unknown';
  String? signedInId;
  String rightCode = '123456';

  @override
  String? get userId => signedInId;

  @override
  Stream<void> get signedIn => events.stream;

  @override
  Future<void> sendEmailCode(String email) async => calls.add('send $email');

  @override
  Future<void> verifyEmailCode(String email, String code) async {
    calls.add('verify $email $code');
    if (code != rightCode) throw Exception('Token has expired or is invalid');
    signedInId = 'u1';
  }

  @override
  Future<void> signInWithGoogle() async => calls.add('google');

  @override
  Future<String> signInProblem() async => problem;

  @override
  Future<void> signOut() async {
    calls.add('sign out');
    signedInId = null;
  }

  @override
  Future<void> registerPush() async {}

  @override
  Stream<void> changes() => const Stream.empty();

  @override
  Future<List<Course>> loadCourses() async => const [];

  @override
  Future<Snapshot> loadAll() async => Snapshot(
        users: [if (profile != null && signedInId != null) profile!],
        batches: const [],
        sessions: const [],
        homework: const [],
        submissions: const [],
        quizzes: const [],
        quizAttempts: const [],
        announcements: const [],
        messages: const [],
        payments: const [],
        admissions: const [],
        attendance: const {},
        allowedPeople: const [],
      );
}

const student = AppUser(id: 'u1', name: 'Student', phone: '8801700000001', role: UserRole.student);
const teacher = AppUser(id: 'u1', name: 'Teacher', phone: '8801800000001', role: UserRole.teacher);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('emails', () {
    test('are compared in lower case without spaces', () {
      expect(normalizeEmail('  Ali@Gmail.COM '), 'ali@gmail.com');
      expect(isValidEmail('ali@gmail.com'), isTrue);
      expect(isValidEmail(' Ali@Gmail.com '), isTrue);
      expect(isValidEmail('ali@gmail'), isFalse);
      expect(isValidEmail('ali gmail.com'), isFalse);
      expect(isValidEmail('@gmail.com'), isFalse);
    });

    test('each app comes back from Google to its own address', () {
      // Tests run as the full app; the students' app uses assuffah-student://login.
      expect(Config.authRedirect, 'assuffah://login');
    });
  });

  group('email code sign-in', () {
    late FakeBackend b;
    late AppState state;
    setUp(() {
      b = FakeBackend();
      state = AppState(backend: b, studentApp: false);
    });
    tearDown(() => state.dispose());

    test('sends the code to the email in lower case', () async {
      expect(await state.sendEmailCode(' Ali@Gmail.com'), isTrue);
      expect(b.calls, ['send ali@gmail.com']);
    });

    test('a person the office added gets in', () async {
      b.profile = student;
      expect(await state.verifyEmailCode('ali@gmail.com', '123456'), isTrue);
      expect(state.currentUser?.id, 'u1');
      expect(state.turnedAway, isFalse);
    });

    test('a wrong code keeps them out and says so', () async {
      b.profile = student;
      expect(await state.verifyEmailCode('ali@gmail.com', '000000'), isFalse);
      expect(state.currentUser, isNull);
      expect(state.turnedAway, isFalse);
      expect(state.error, 'কোডটি সঠিক নয় বা মেয়াদ শেষ');
    });

    test('someone the office never added is signed out', () async {
      expect(await state.verifyEmailCode('who@gmail.com', '123456'), isFalse);
      expect(state.currentUser, isNull);
      expect(b.signedInId, isNull);
      expect(state.turnedAway, isTrue);
      expect(state.error, AppState.notApproved);
    });

    test('someone whose account was opened by phone is told to use that', () async {
      b.problem = 'taken';
      expect(await state.verifyEmailCode('both@gmail.com', '123456'), isFalse);
      expect(b.signedInId, isNull);
      expect(state.error, AppState.alreadyOpenedOtherWay);
    });
  });

  group('students app', () {
    test('turns away a teacher who signs in by email', () async {
      final b = FakeBackend()..profile = teacher;
      final state = AppState(backend: b, studentApp: true);
      expect(await state.verifyEmailCode('t@gmail.com', '123456'), isFalse);
      expect(state.currentUser, isNull);
      expect(b.signedInId, isNull);
      expect(state.error, AppState.staffInStudentApp);
      state.dispose();
    });

    test('turns away a teacher who signs in with Google', () async {
      final b = FakeBackend()..profile = teacher;
      final state = AppState(backend: b, studentApp: true);
      await state.start();
      await state.signInWithGoogle();
      b.signedInId = 'u1'; // Google opened the app again
      b.events.add(null);
      await pumpEventQueue();
      expect(state.currentUser, isNull);
      expect(b.signedInId, isNull);
      expect(state.error, AppState.staffInStudentApp);
      state.dispose();
    });
  });

  group('Google sign-in', () {
    test('finishes when Google opens the app again', () async {
      final b = FakeBackend()..profile = student;
      final state = AppState(backend: b, studentApp: false);
      await state.start();
      expect(await state.signInWithGoogle(), isTrue);
      expect(b.calls, ['google']);
      expect(state.currentUser, isNull);
      b.signedInId = 'u1';
      b.events.add(null);
      await pumpEventQueue();
      expect(state.currentUser?.name, 'Student');
      state.dispose();
    });

    test('someone the office never added is signed out', () async {
      final b = FakeBackend();
      final state = AppState(backend: b, studentApp: false);
      await state.start();
      b.signedInId = 'u9';
      b.events.add(null);
      await pumpEventQueue();
      expect(state.currentUser, isNull);
      expect(b.signedInId, isNull);
      expect(state.error, AppState.notApproved);
      state.dispose();
    });

    test('a sign-in that finished while the app was closed is checked too', () async {
      final b = FakeBackend()..signedInId = 'u9';
      final state = AppState(backend: b, studentApp: false);
      await state.start();
      expect(b.signedInId, isNull);
      expect(state.error, AppState.notApproved);
      state.dispose();
    });

    test('the event from an email code does not sign in twice', () async {
      final b = FakeBackend()..profile = student;
      final state = AppState(backend: b, studentApp: false);
      await state.start();
      final done = state.verifyEmailCode('a@gmail.com', '123456');
      b.events.add(null); // Supabase also reports the code sign-in
      expect(await done, isTrue);
      await pumpEventQueue();
      expect(b.calls.where((c) => c.startsWith('verify')).length, 1);
      expect(state.currentUser?.id, 'u1');
      state.dispose();
    });
  });

  group('office', () {
    test('saves an email with a new teacher, in lower case', () async {
      final state = AppState();
      expect(await state.addAllowedPerson('01811111111', 'New', UserRole.teacher, email: ' New@Gmail.com'), isTrue);
      expect(state.allowedPeople.last.email, 'new@gmail.com');
    });

    test('will not give one email to two people', () async {
      final state = AppState();
      // The sample teacher already has teacher@example.com.
      expect(await state.addAllowedPerson('01811111111', 'New', UserRole.teacher, email: 'teacher@example.com'), isFalse);
      expect(state.error, 'এই ইমেইলটি অন্য একজনকে দেওয়া আছে');
      expect(await state.addStudent(name: 'x', phone: '01711111119', batchId: 'b1', email: 'Teacher@example.com'), isFalse);
    });

    test('a new student can be given an email', () async {
      final state = AppState();
      expect(await state.addStudent(name: 'Zayd', phone: '01711111118', batchId: 'b1', email: 'zayd@gmail.com'), isTrue);
      expect(state.users.last.email, 'zayd@gmail.com');
    });

    test('an admission keeps its email', () async {
      final state = AppState();
      await state.requestAdmission(
          name: 'A', phone: '8801711111117', email: 'A@Gmail.com', courseId: 'quran', gender: BatchGender.brothers);
      expect(state.admissions.last.email, 'a@gmail.com');
      await state.requestAdmission(name: 'B', phone: '8801711111116', email: '', courseId: 'quran', gender: BatchGender.brothers);
      expect(state.admissions.last.email, isNull);
    });
  });

  group('sign-in screen (demo)', () {
    testWidgets('signs in by email, and email comes first', (tester) async {
      final state = AppState();
      await tester.pumpWidget(AssuffahApp(state: state));
      expect(find.byKey(const Key('email-field')), findsOneWidget);
      expect(find.byKey(const Key('google-sign-in')), findsNothing); // not in demo mode
      await tester.enterText(find.byKey(const Key('email-field')), 'Student@Example.com');
      await tester.tap(find.text('প্রবেশ করুন'));
      await tester.pump();
      expect(state.currentUser?.id, 's1');
    });

    testWidgets('can still sign in by phone', (tester) async {
      final state = AppState();
      await tester.pumpWidget(AssuffahApp(state: state));
      await tester.tap(find.text('মোবাইল'));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('phone-field')), '01800000001');
      await tester.tap(find.text('প্রবেশ করুন'));
      await tester.pump();
      expect(state.currentUser?.id, 't1');
    });

    testWidgets('students app refuses a teacher email', (tester) async {
      final state = AppState(studentApp: true);
      await tester.pumpWidget(AssuffahApp(state: state));
      await tester.enterText(find.byKey(const Key('email-field')), 'teacher@example.com');
      await tester.tap(find.text('প্রবেশ করুন'));
      await tester.pump();
      expect(state.currentUser, isNull);
      expect(find.text(AppState.staffInStudentApp), findsOneWidget);
    });
  });
}
