import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:assuffah_lms/data/app_state.dart';
import 'package:assuffah_lms/main.dart';
import 'package:assuffah_lms/models/models.dart';

void main() {
  group('classes and attendance', () {
    test('a class stays "upcoming" until it ends, then moves to recent', () {
      final state = AppState();
      final teacher = state.userById('t1');
      final start = DateTime(2026, 1, 1, 20, 0);
      state.sessions.add(ClassSession(
          id: 'long', batchId: 'b1', title: 'দীর্ঘ ক্লাস', start: start,
          duration: const Duration(minutes: 120), meetingUrl: ''));

      // 90 minutes in, a two-hour class is still on.
      final during = start.add(const Duration(minutes: 90));
      expect(state.upcomingSessionsFor(teacher, now: during).map((s) => s.id), contains('long'));
      expect(state.recentSessionsFor(teacher, now: during).map((s) => s.id), isNot(contains('long')));

      // Once it ends it is only in the recent list.
      final after = start.add(const Duration(minutes: 121));
      expect(state.upcomingSessionsFor(teacher, now: after).map((s) => s.id), isNot(contains('long')));
      expect(state.recentSessionsFor(teacher, now: after).first.id, 'long');

      // After two weeks it drops off.
      final later = start.add(const Duration(days: 15));
      expect(state.recentSessionsFor(teacher, now: later).map((s) => s.id), isNot(contains('long')));
    });

    test('recent classes are only the teacher\'s own batches', () {
      final state = AppState();
      expect(state.recentSessionsFor(state.userById('t1')).map((s) => s.id), ['c6', 'c5']);
      expect(state.recentSessionsFor(state.userById('t2')), isEmpty);
    });

    test('attendance is saved for the whole class at once', () async {
      final state = AppState();
      expect(state.attendanceTaken('c6'), isFalse);
      await state.saveAttendance('c6', ['s1', 's3'], {'s3'});
      expect(state.attendanceTaken('c6'), isTrue);
      expect(state.attendance['c6'], {'s3'});
      expect(state.presentCount(state.sessions.firstWhere((s) => s.id == 'c6')), 1);

      // Correcting it later replaces the old marks.
      await state.saveAttendance('c6', ['s1', 's3'], {'s1', 's3'});
      expect(state.attendance['c6'], {'s1', 's3'});
    });

    testWidgets('teacher takes attendance for a class that already ended', (tester) async {
      final state = AppState();
      await tester.pumpWidget(AssuffahApp(state: state));
      state.signInAs(state.userById('t1'));
      await tester.pumpAndSettle();
      expect(find.text('১টি ক্লাসের হাজিরা নেওয়া বাকি'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('তানভীন ও সুকুন'), 200);
      await tester.tap(find.text('তানভীন ও সুকুন'));
      await tester.pumpAndSettle();
      // Everyone starts ticked; untick one absentee and save.
      expect(find.textContaining('এখনো সংরক্ষণ হয়নি • উপস্থিত ২/২'), findsOneWidget);
      await tester.tap(find.text('আব্দুর রহমান (নমুনা ছাত্র)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('উপস্থিত ১/২'), findsOneWidget);
      await tester.tap(find.text('সংরক্ষণ'));
      await tester.pumpAndSettle();

      expect(state.attendance['c6'], {'s3'});
      expect(find.text('১টি ক্লাসের হাজিরা নেওয়া বাকি'), findsNothing);
    });

    testWidgets('leaving attendance unsaved asks first', (tester) async {
      final state = AppState();
      await tester.pumpWidget(AssuffahApp(state: state));
      state.signInAs(state.userById('t1'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('তানভীন ও সুকুন'), 200);
      await tester.tap(find.text('তানভীন ও সুকুন'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('সবাই অনুপস্থিত'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('হাজিরা সংরক্ষণ হয়নি'), findsOneWidget);
      await tester.tap(find.text('বের হোন'));
      await tester.pumpAndSettle();
      expect(state.attendanceTaken('c6'), isFalse);
      expect(find.text('আমার ক্লাস'), findsOneWidget);
    });
  });

  group('messages', () {
    test('each role can start a conversation with the right people', () {
      final state = AppState();
      ids(String userId) => state.contactsOf(state.userById(userId)).map((u) => u.id).toSet();

      // Student: their teacher and the office, never another student.
      expect(ids('s3'), {'t1', 'ad1'});
      // Teacher: the students of their batches and the office.
      expect(ids('t1'), {'s1', 's3', 'ad1'});
      expect(ids('t2'), {'s2', 'ad1'});
      // Office: everyone except themselves.
      expect(ids('ad1'), {'s1', 's2', 's3', 't1', 't2'});
    });

    test('people you talked to most recently come first', () {
      final state = AppState();
      expect(state.contactsOf(state.userById('t1')).first.id, 's1');
      state.messages.add(Message(fromId: 's3', toId: 't1', text: 'সালাম', sentAt: DateTime.now()));
      expect(state.contactsOf(state.userById('t1')).first.id, 's3');
    });

    testWidgets('the office opens Messages and writes to a teacher', (tester) async {
      final state = AppState();
      await tester.pumpWidget(AssuffahApp(state: state));
      state.signInAs(state.userById('ad1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('বার্তা'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('উস্তাদ (নমুনা শিক্ষক)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'আগামীকাল মিটিং আছে');
      await tester.tap(find.byTooltip('পাঠান'));
      await tester.pumpAndSettle();
      expect(state.conversation('ad1', 't1').single.text, 'আগামীকাল মিটিং আছে');
      expect(find.text('আগামীকাল মিটিং আছে'), findsOneWidget);
    });
  });

  group('notices', () {
    testWidgets('the office sends a notice to everyone and a student sees it', (tester) async {
      final state = AppState();
      await tester.pumpWidget(AssuffahApp(state: state));
      state.signInAs(state.userById('ad1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('নোটিশ'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'নোটিশের শিরোনাম'), 'ঈদের ছুটি');
      await tester.enterText(find.widgetWithText(TextField, 'বিস্তারিত'), 'আগামী সপ্তাহ ক্লাস বন্ধ');
      await tester.tap(find.text('নোটিশ পাঠান'));
      await tester.pumpAndSettle();
      final notice = state.announcements.firstWhere((a) => a.title == 'ঈদের ছুটি');
      expect(notice.batchId, isNull);

      for (final student in ['s1', 's2']) {
        expect(state.announcementsFor(state.userById(student)).map((a) => a.title), contains('ঈদের ছুটি'));
      }
    });

    test('a teacher\'s notice to "all my batches" goes to each batch once', () async {
      final state = AppState();
      state.signInAs(state.userById('t1'));
      await state.createBatch('দ্বিতীয় ব্যাচ', 'quran', BatchGender.brothers, 't1');
      state.currentUser = state.userById('t1');
      final mine = state.batchesFor(state.currentUser!).map((b) => b.id).toList();
      expect(mine.length, 2);
      final before = state.announcements.length;
      expect(await state.postNotice(mine, 'পরীক্ষা', ''), isTrue);
      expect(state.announcements.length, before + 2);
      expect(state.announcements.skip(before).map((a) => a.batchId).toSet(), mine.toSet());
    });
  });

  group('homework and quizzes', () {
    test('homework keeps its full marks and due time, and can be deleted with its answers', () async {
      final state = AppState();
      state.signInAs(state.userById('t1'));
      final due = DateTime.now().add(const Duration(days: 2));
      await state.addHomework(
          batchId: 'b1', title: 'তাজবীদ প্রশ্ন', instructions: '', kind: HomeworkKind.written, due: due, maxMarks: 20);
      final h = state.homework.last;
      expect(h.maxMarks, 20);
      expect(h.due, due);

      final h1 = state.homework.firstWhere((x) => x.id == 'h1');
      expect(state.submissionOf('h1', 's3'), isNotNull);
      await state.deleteHomework(h1);
      expect(state.homework.any((x) => x.id == 'h1'), isFalse);
      expect(state.submissionOf('h1', 's3'), isNull);
    });

    test('deleting a quiz removes its results', () async {
      final state = AppState();
      state.signInAs(state.userById('s1'));
      final quiz = state.quizzes.firstWhere((q) => q.id == 'qz1');
      await state.submitQuiz(quiz, [1, 0, 2]);
      await state.deleteQuiz(quiz);
      expect(state.quizzes.any((q) => q.id == 'qz1'), isFalse);
      expect(state.attemptOf('qz1', 's1'), isNull);
    });

    testWidgets('a quiz already taken shows the result instead of a new attempt', (tester) async {
      final state = AppState();
      await tester.pumpWidget(AssuffahApp(state: state));
      state.signInAs(state.userById('s1'));
      await tester.pumpAndSettle();
      await state.submitQuiz(state.quizzes.firstWhere((q) => q.id == 'qz1'), [1, 0, 0]);
      await tester.tap(find.text('কাজ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('হরফ চেনা কুইজ'));
      await tester.pumpAndSettle();
      expect(find.text('আপনার নম্বর: ২/৩'), findsOneWidget);
      expect(find.text('জমা দিন'), findsNothing);
    });

    testWidgets('marked homework cannot be handed in again', (tester) async {
      final state = AppState();
      await tester.pumpWidget(AssuffahApp(state: state));
      state.signInAs(state.userById('s3'));
      await tester.pumpAndSettle();
      await state.gradeSubmission(state.submissionOf('h1', 's3')!, 9, 'মাশাআল্লাহ');
      await tester.tap(find.text('কাজ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('সূরা ফাতিহা তিলাওয়াত রেকর্ড'));
      await tester.pumpAndSettle();
      expect(find.textContaining('নম্বর: ৯/১০'), findsOneWidget);
      expect(find.text('জমা দিন'), findsNothing);
    });

    testWidgets('overdue homework is marked late for the student', (tester) async {
      final state = AppState();
      state.homework.add(Homework(
          id: 'old', batchId: 'b1', title: 'পুরনো কাজ', instructions: '', kind: HomeworkKind.written,
          due: DateTime.now().subtract(const Duration(days: 1))));
      await tester.pumpWidget(AssuffahApp(state: state));
      state.signInAs(state.userById('s1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('কাজ'));
      await tester.pumpAndSettle();
      expect(find.text('সময় শেষ'), findsOneWidget);
    });
  });

  testWidgets('a lesson with a recording and a PDF offers both', (tester) async {
    final state = AppState();
    await tester.pumpWidget(AssuffahApp(state: state));
    state.signInAs(state.userById('s1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('কোর্স'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('কুরআন শিক্ষা কোর্স'));
    await tester.pumpAndSettle();
    // "আরবি হরফ পরিচিতি" has both files.
    expect(find.text('রেকর্ডিং দেখুন'), findsNWidgets(2));
    expect(find.text('পিডিএফ নোট'), findsNWidgets(2));
    await tester.tap(find.text('পিডিএফ নোট').first);
    await tester.pumpAndSettle();
    expect(find.text('ডেমোতে রেকর্ডিং ও নোট খোলে না'), findsOneWidget);
  });

  testWidgets('new screens fit on a small phone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 690));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = AppState();
    await tester.pumpWidget(AssuffahApp(state: state));

    state.signInAs(state.userById('t1'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('তানভীন ও সুকুন'), 200);
    await tester.tap(find.text('তানভীন ও সুকুন'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('সংরক্ষণ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('কাজ'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('মাখরাজ লিখিত প্রশ্ন'), 200);
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -200)); // past the + button
    await tester.pumpAndSettle();
    await tester.tap(find.text('মাখরাজ লিখিত প্রশ্ন'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('নতুন কাজ / কুইজ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('বাড়ির কাজ (তিলাওয়াত বা লিখিত)'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('নতুন কাজ / কুইজ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('কুইজ'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('ক্লাস'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('নতুন ক্লাস'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('নোটিশ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('বার্তা'));
    await tester.pumpAndSettle();

    state.signInAs(state.userById('ad1'));
    await tester.pumpAndSettle();
    for (final tab in ['শিক্ষার্থী', 'ব্যাচ', 'ফি', 'বার্তা', 'হোম']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byTooltip('নোটিশ'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('ব্যাচ').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('নতুন ব্যাচ'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('আরও'));
    await tester.pumpAndSettle();
    expect(find.text('হিফজের অগ্রগতি'), findsOneWidget);
    await tester.tap(find.text('হিফজের অগ্রগতি'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    state.signInAs(state.userById('s1'));
    await tester.pumpAndSettle();
    for (final tab in ['কোর্স', 'কাজ', 'ফলাফল', 'বার্তা', 'হোম']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });
}
