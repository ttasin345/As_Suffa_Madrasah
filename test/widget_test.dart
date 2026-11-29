import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:assuffah_lms/config.dart';
import 'package:assuffah_lms/data/app_state.dart';
import 'package:assuffah_lms/main.dart';
import 'package:assuffah_lms/models/models.dart';

void main() {
  testWidgets('sign-in screen shows the academy name and demo users', (tester) async {
    await tester.pumpWidget(AssuffahApp(state: AppState()));
    expect(find.text('আস-সুফফাহ অনলাইন মাদ্রাসা'), findsOneWidget);
    expect(find.text('প্রবেশ করুন'), findsOneWidget);
  });

  testWidgets('student sees home, then courses', (tester) async {
    final state = AppState();
    await tester.pumpWidget(AssuffahApp(state: state));
    state.signInAs(state.userById('s1'));
    await tester.pumpAndSettle();
    expect(find.text('আসন্ন ক্লাস'), findsOneWidget);

    await tester.tap(find.text('কোর্স'));
    await tester.pumpAndSettle();
    expect(find.text('কুরআন শিক্ষা কোর্স'), findsOneWidget);
  });

  testWidgets('teacher and admin home screens open', (tester) async {
    final state = AppState();
    await tester.pumpWidget(AssuffahApp(state: state));
    state.signInAs(state.userById('t1'));
    await tester.pumpAndSettle();
    expect(find.text('আমার ক্লাস'), findsOneWidget);

    state.signInAs(state.userById('ad1'));
    await tester.pumpAndSettle();
    expect(find.text('আজকের অবস্থা'), findsOneWidget);
    expect(find.text('ভর্তির আবেদন: ১'), findsOneWidget);
  });

  testWidgets('student app offers only students and keeps staff out', (tester) async {
    final state = AppState(studentApp: true);
    await tester.pumpWidget(AssuffahApp(state: state));
    expect(find.text('শিক্ষার্থীদের অ্যাপ'), findsOneWidget);
    expect(find.text('শিক্ষক'), findsNothing);
    expect(find.text('প্রশাসক'), findsNothing);

    state.signInAs(state.userById('t1'));
    await tester.pumpAndSettle();
    expect(find.text('আমার ক্লাস'), findsNothing);
    expect(find.text(AppState.staffInStudentApp), findsOneWidget);
    await tester.tap(find.text('বের হোন'));
    await tester.pumpAndSettle();
    expect(state.currentUser, isNull);

    state.signInAs(state.userById('s1'));
    await tester.pumpAndSettle();
    expect(find.text('আসন্ন ক্লাস'), findsOneWidget);
  });

  testWidgets('student opens their profile', (tester) async {
    final state = AppState(studentApp: true);
    await tester.pumpWidget(AssuffahApp(state: state));
    state.signInAs(state.userById('s1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('আমার প্রোফাইল'));
    await tester.pumpAndSettle();
    expect(find.text('আমার ব্যাচ'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('বের হোন'), 200);
    await tester.tap(find.text('বের হোন'));
    await tester.pumpAndSettle();
    expect(state.currentUser, isNull);
    expect(find.text('কোড পাঠান').evaluate().isNotEmpty || find.text('প্রবেশ করুন').evaluate().isNotEmpty, isTrue);
  });

  test('approving an admission creates a student in the batch', () {
    final state = AppState();
    final request = state.admissions.first;
    final before = state.studentsIn('b2').length;
    state.approveAdmission(request, 'b2');
    expect(request.status, AdmissionStatus.approved);
    expect(state.studentsIn('b2').length, before + 1);
  });

  test('teacher marks are saved on the submission', () {
    final state = AppState();
    final sub = state.submissionOf('h1', 's3')!;
    state.gradeSubmission(sub, 8, 'মাশাআল্লাহ');
    expect(sub.isGraded, isTrue);
    expect(sub.marks, 8);
  });

  test('phone numbers are stored with the 880 country code', () {
    expect(normalizePhone('01712-345678'), '8801712345678');
    expect(normalizePhone('+880 1712 345678'), '8801712345678');
    expect(normalizePhone('008801712345678'), '8801712345678');
  });

  test('demo quiz is marked on the device', () async {
    final state = AppState();
    state.signInAs(state.userById('s1'));
    final quiz = state.quizzes.firstWhere((q) => q.id == 'qz1');
    final score = await state.submitQuiz(quiz, [1, 0, 0]);
    expect(score, 2);
    expect(state.attemptOf('qz1', 's1')!.score, 2);
  });

  test('app connects to the madrasah project by default; AppState without a backend is demo', () {
    expect(Config.hasBackend, isTrue);
    expect(Config.supabaseUrl, contains('ftywzpjdhhmupkgcyrap'));
    expect(AppState().isDemo, isTrue);
  });

  test('office creates a batch with a teacher, who then sees it', () async {
    final state = AppState();
    await state.createBatch('নতুন ব্যাচ', 'quran', BatchGender.sisters, 't2');
    final batch = state.batches.last;
    expect(state.batchesFor(state.userById('t2')).map((b) => b.id), contains(batch.id));
    expect(state.batchesFor(state.userById('t1')).map((b) => b.id), isNot(contains(batch.id)));
  });

  test('teacher schedules a class and creates a quiz', () async {
    final state = AppState();
    state.signInAs(state.userById('t1'));
    await state.addClassSession(
      batchId: 'b1',
      title: 'নতুন ক্লাস',
      start: DateTime.now().add(const Duration(days: 2)),
      minutes: 60,
      meetingUrl: 'https://meet.google.com/x',
    );
    expect(state.upcomingSessionsFor(state.userById('s1')).any((s) => s.title == 'নতুন ক্লাস'), isTrue);

    await state.addQuiz('b1', 'তাজবীদ কুইজ', const [
      QuizQuestion(question: 'প্রশ্ন', options: ['ক', 'খ'], correctIndex: 1),
    ]);
    expect(state.quizzesFor(state.userById('s1')).any((q) => q.title == 'তাজবীদ কুইজ'), isTrue);
  });

  test('a recitation is handed in under the student\'s own folder', () async {
    final state = AppState();
    state.signInAs(state.userById('s1'));
    await state.submitRecitation('h1', Uint8List.fromList([1, 2, 3]));
    expect(state.submissionOf('h1', 's1')!.content, startsWith('submissions/s1/h1-'));
  });

  testWidgets('teacher and admin management screens open', (tester) async {
    final state = AppState();
    await tester.pumpWidget(AssuffahApp(state: state));
    state.signInAs(state.userById('t1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('পাঠ'));
    await tester.pumpAndSettle();
    expect(find.text('কুরআন শিক্ষা কোর্স'), findsOneWidget);

    state.signInAs(state.userById('ad1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('আরও'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('শিক্ষক ও অফিস'));
    await tester.pumpAndSettle();
    expect(find.text('নতুন শিক্ষক (নমুনা)'), findsOneWidget);
  });
}
