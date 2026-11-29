import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:assuffah_lms/data/app_state.dart';
import 'package:assuffah_lms/data/reports.dart';
import 'package:assuffah_lms/main.dart';
import 'package:assuffah_lms/models/models.dart';
import 'package:assuffah_lms/screens/admin/dashboard.dart';
import 'package:assuffah_lms/widgets/common.dart';

void main() {
  final month = bnMonthYear(DateTime.now());

  FeePayment pay(String student, int amount, PaymentStatus status, {String? forMonth}) => FeePayment(
      id: 'p-$student-$amount-${status.name}', studentId: student, month: forMonth ?? month, amount: amount,
      method: PaymentMethod.bkash, transactionId: 'T$student$amount${status.name}', status: status);

  group('monthly fees', () {
    test('only students of courses with a monthly fee owe one', () {
      final state = AppState()..payments.clear();
      final dues = monthDues(state, month);
      // Only Fatima is in the Alema course (500 a month); the Quran course is free.
      expect(dues.map((d) => d.student.id), ['s2']);
      expect(dues.single.expected, 500);
      expect(dues.single.status, DueStatus.unpaid);
    });

    test('unpaid, waiting for the office, partly paid and paid', () {
      final state = AppState()..payments.clear();
      MonthDue due() => monthDues(state, month).single;

      state.payments.add(pay('s2', 200, PaymentStatus.pending));
      expect(due().status, DueStatus.partly);
      state.payments.add(pay('s2', 300, PaymentStatus.pending));
      expect(due().status, DueStatus.waiting);
      expect(due().owed, 500);

      for (final p in state.payments) {
        p.status = PaymentStatus.confirmed;
      }
      expect(due().status, DueStatus.paid);
      expect(due().owed, 0);
    });

    test('rejected payments and other months do not count', () {
      final state = AppState()..payments.clear();
      state.payments.add(pay('s2', 500, PaymentStatus.rejected));
      state.payments.add(pay('s2', 500, PaymentStatus.confirmed, forMonth: 'জানুয়ারি ২০০০'));
      expect(monthDues(state, month).single.status, DueStatus.unpaid);
    });

    test('month choices run from next month back two months', () {
      expect(feeMonthChoices(DateTime(2026, 12, 15)), ['জানুয়ারি ২০২৭', 'ডিসেম্বর ২০২৬', 'নভেম্বর ২০২৬', 'অক্টোবর ২০২৬']);
    });

    testWidgets('a student reports this month\'s fee with the amount filled in', (tester) async {
      final state = AppState()..payments.clear();
      await tester.pumpWidget(AssuffahApp(state: state));
      state.signInAs(state.userById('s2'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('আমার প্রোফাইল'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('ফি'), 200);
      await tester.ensureVisible(find.text('ফি'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ফি'));
      await tester.pumpAndSettle();
      expect(find.text('এই মাসের ফি এখনো বাকি'), findsOneWidget);
      expect(find.widgetWithText(TextField, '500'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'ট্রানজেকশন আইডি (TrxID)'), 'BK123');
      await tester.tap(find.text('জমা দিন'));
      await tester.pumpAndSettle();
      final p = state.payments.single;
      expect(p.month, month);
      expect(p.amount, 500);
      expect(find.text('এই মাসের ফি জমা দিয়েছেন, অফিস যাচাই করছে'), findsOneWidget);
    });
  });

  group('cash fees', () {
    test('the office records a cash fee and it counts as paid', () async {
      final state = AppState()..payments.clear();
      state.signInAs(state.userById('ad1'));
      expect(await state.recordCashPayment(state.userById('s2'), month, 500), isTrue);
      final p = state.payments.single;
      expect(p.method, PaymentMethod.cash);
      expect(p.status, PaymentStatus.confirmed);
      expect(p.transactionId, startsWith('CASH-'));
      expect(monthDues(state, month).single.status, DueStatus.paid);
    });

    test('students can only report mobile payments', () {
      expect(mobilePaymentMethods, isNot(contains(PaymentMethod.cash)));
    });

    testWidgets('the office takes cash from a student\'s page', (tester) async {
      final state = AppState()..payments.clear();
      await tester.pumpWidget(AssuffahApp(state: state));
      state.signInAs(state.userById('ad1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('শিক্ষার্থী').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('ফাতিমা (নমুনা ছাত্রী)'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('ক্যাশ ফি গ্রহণ'), 200);
      await tester.tap(find.text('ক্যাশ ফি গ্রহণ'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '500'), findsOneWidget);
      await tester.tap(find.text('গ্রহণ করুন'));
      await tester.pumpAndSettle();
      expect(state.payments.single.amount, 500);
      expect(find.text('পরিশোধিত'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('students', () {
    test('report counts attendance, homework and quizzes', () async {
      final state = AppState();
      // c5 (3 days ago): Abdur Rahman present, Umar absent.
      final rahman = studentReport(state, state.userById('s1'));
      expect(rahman.classesTaken, 1);
      expect(rahman.attendancePercent, 100);
      final umar = studentReport(state, state.userById('s3'));
      expect(umar.attendancePercent, 0);
      expect(umar.homeworkHandedIn, 1);

      await state.gradeSubmission(state.submissionOf('h1', 's3')!, 8, '');
      expect(studentReport(state, state.userById('s3')).homeworkPercent, 80);

      state.signInAs(state.userById('s1'));
      await state.submitQuiz(state.quizzes.firstWhere((q) => q.id == 'qz1'), [1, 0, 0]);
      expect(studentReport(state, state.userById('s1')).quizPercent, 67);
    });

    test('homework still open does not count against a student', () {
      final state = AppState();
      // h1 and h2 are due in the future and Abdur Rahman has not handed them in.
      expect(studentReport(state, state.userById('s1')).homeworkSet, 0);
    });

    test('the office adds a new student, or puts an existing one in another batch', () async {
      final state = AppState();
      expect(await state.addStudent(name: 'যায়েদ', phone: '01711111111', batchId: 'b1'), isTrue);
      expect(state.studentsIn('b1').map((s) => s.name), contains('যায়েদ'));

      // Abdur Rahman's number again: he joins b2 too, nobody new is made.
      final before = state.users.length;
      expect(await state.addStudent(name: 'x', phone: '+880 1700-000001', batchId: 'b2'), isTrue);
      expect(state.users.length, before);
      expect(state.userById('s1').batchIds, containsAll(['b1', 'b2']));
    });

    test('a teacher\'s number cannot be added as a student', () async {
      final state = AppState();
      expect(await state.addStudent(name: 'x', phone: '01800000001', batchId: 'b1'), isFalse);
      expect(state.error, contains('শিক্ষকের'));
      expect(state.userById('t1').role, UserRole.teacher);
    });

    test('moving a student and taking them out of a batch', () async {
      final state = AppState();
      await state.moveStudent(state.userById('s3'), 'b1', 'b2');
      expect(state.userById('s3').batchIds, ['b2']);
      expect(state.studentsIn('b1').map((s) => s.id), isNot(contains('s3')));
      await state.removeFromBatch(state.userById('s3'), 'b2');
      expect(state.userById('s3').batchIds, isEmpty);
    });

    testWidgets('the office adds a student from the Students tab', (tester) async {
      final state = AppState();
      await tester.pumpWidget(AssuffahApp(state: state));
      state.signInAs(state.userById('ad1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('শিক্ষার্থী').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('নতুন শিক্ষার্থী'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'নাম'), 'হাসান');
      await tester.enterText(find.widgetWithText(TextField, 'মোবাইল নম্বর (যেমন: 01712345678)'), '01722222222');
      await tester.tap(find.text('যোগ করুন'));
      await tester.pumpAndSettle();
      expect(find.text('হাসান'), findsOneWidget);
      expect(state.studentsIn('b1').map((s) => s.name), contains('হাসান'));
    });

    testWidgets('a wrong number is refused', (tester) async {
      final state = AppState();
      await tester.pumpWidget(AssuffahApp(state: state));
      state.signInAs(state.userById('ad1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('শিক্ষার্থী').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('নতুন শিক্ষার্থী'));
      await tester.pumpAndSettle();
      final before = state.users.length;
      await tester.enterText(find.widgetWithText(TextField, 'নাম'), 'হাসান');
      await tester.enterText(find.widgetWithText(TextField, 'মোবাইল নম্বর (যেমন: 01712345678)'), '12345');
      await tester.tap(find.text('যোগ করুন'));
      await tester.pumpAndSettle();
      expect(find.text('সঠিক মোবাইল নম্বর দিন'), findsOneWidget);
      expect(state.users.length, before);
    });

    testWidgets('the office opens a student and moves them to another batch', (tester) async {
      final state = AppState();
      await tester.pumpWidget(AssuffahApp(state: state));
      state.signInAs(state.userById('ad1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('শিক্ষার্থী').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('উমর (নমুনা ছাত্র)'));
      await tester.pumpAndSettle();
      expect(find.text('উপস্থিতি'), findsOneWidget);
      await tester.tap(find.byTooltip('ব্যাচ বদলান'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('অন্য ব্যাচে নিন'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('আলেমা কোর্স — বোনদের ব্যাচ'));
      await tester.pumpAndSettle();
      expect(state.userById('s3').batchIds, ['b2']);
    });

    testWidgets('a teacher opens a batch and a student\'s page', (tester) async {
      final state = AppState();
      await tester.pumpWidget(AssuffahApp(state: state));
      state.signInAs(state.userById('t1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('কুরআন শিক্ষা — ভাইদের ব্যাচ'));
      await tester.pumpAndSettle();
      expect(find.textContaining('উপস্থিতি ১০০%'), findsOneWidget);
      await tester.tap(find.text('আব্দুর রহমান (নমুনা ছাত্র)'));
      await tester.pumpAndSettle();
      expect(find.text('হিফজের পুরো হিসাব'), findsOneWidget);
      // Teachers don't see fees or batch changes.
      expect(find.byTooltip('ব্যাচ বদলান'), findsNothing);
      expect(find.text('আরেকটি ব্যাচে যোগ করুন'), findsNothing);
      await tester.tap(find.byTooltip('বার্তা পাঠান'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
    });
  });

  group('office home', () {
    test('missing attendance lists ended classes with students and no attendance', () {
      final state = AppState();
      expect(missingAttendance(state).map((s) => s.id), ['c6']);
    });

    testWidgets('shows what needs doing and opens it', (tester) async {
      final state = AppState();
      await tester.pumpWidget(AssuffahApp(state: state));
      state.signInAs(state.userById('ad1'));
      await tester.pumpAndSettle();
      expect(find.text('ভর্তির আবেদন: ১'), findsOneWidget);
      expect(find.text('ক্লাসের হাজিরা নেওয়া হয়নি: ১'), findsOneWidget);

      await tester.tap(find.text('ক্লাসের হাজিরা নেওয়া হয়নি: ১'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('তানভীন ও সুকুন'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('সংরক্ষণ'));
      await tester.pumpAndSettle();
      expect(find.text('সব ক্লাসের হাজিরা নেওয়া হয়েছে'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('ভর্তির আবেদন: ১'));
      await tester.pumpAndSettle();
      expect(find.text('আয়েশা (নমুনা)'), findsOneWidget);
    });

    testWidgets('fees tab shows who still owes this month', (tester) async {
      final state = AppState()..payments.clear();
      await tester.pumpWidget(AssuffahApp(state: state));
      state.signInAs(state.userById('ad1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ফি').last);
      await tester.pumpAndSettle();
      expect(find.text('ফাতিমা (নমুনা ছাত্রী)'), findsOneWidget);
      expect(find.text('বকেয়া'), findsOneWidget);
    });
  });

  testWidgets('office screens fit on a small phone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 690));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = AppState();
    await tester.pumpWidget(AssuffahApp(state: state));
    state.signInAs(state.userById('ad1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('শিক্ষার্থী').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ফাতিমা');
    await tester.pumpAndSettle();
    await tester.tap(find.text('ফাতিমা (নমুনা ছাত্রী)'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('বাড়ির কাজ').last, 200);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('নতুন শিক্ষার্থী'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'মোবাইল নম্বর (যেমন: 01712345678)'), '01800000001');
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('ফি').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('আরও'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('শিক্ষক ও অফিস'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    state.signInAs(state.userById('t1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('কুরআন শিক্ষা — ভাইদের ব্যাচ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('উমর (নমুনা ছাত্র)'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    state.signInAs(state.userById('s2'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('আমার প্রোফাইল'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('ফি'), 200);
    await tester.ensureVisible(find.text('ফি'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ফি'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
