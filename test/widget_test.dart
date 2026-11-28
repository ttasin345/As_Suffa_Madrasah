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
    expect(find.text('ভর্তির আবেদন'), findsWidgets);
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

  test('app is in demo mode without server settings', () {
    expect(Config.hasBackend, isFalse);
    expect(AppState().isDemo, isTrue);
  });
}
