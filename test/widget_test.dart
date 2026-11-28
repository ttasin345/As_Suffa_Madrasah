import 'package:flutter_test/flutter_test.dart';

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
}
