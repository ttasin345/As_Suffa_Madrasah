import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:assuffah_lms/data/achievements.dart';
import 'package:assuffah_lms/data/app_state.dart';
import 'package:assuffah_lms/main.dart';
import 'package:assuffah_lms/models/models.dart';
import 'package:assuffah_lms/widgets/live.dart';

void main() {
  test('first sign-in starts with nothing unread, then new things count', () {
    final state = AppState();
    state.signInAs(state.userById('s1'));
    expect(state.unreadCount, 0);

    state.messages.add(Message(fromId: 't1', toId: 's1', text: 'আজ পড়া শোনাবে', sentAt: DateTime.now()));
    expect(state.unreadMessages, 1);
    expect(state.unreadFrom('t1'), 1);

    state.markAllSeen();
    expect(state.unreadCount, 0);
  });

  test('the office is told about new admissions', () {
    final state = AppState();
    state.signInAs(state.userById('ad1'));
    state.requestAdmission(name: 'নতুন', phone: '01600000010', courseId: 'quran', gender: BatchGender.brothers);
    expect(state.unreadActivity.single.title, contains('নতুন'));
  });

  test('badges follow the hifz records', () {
    final state = AppState();
    final umar = {for (final a in achievementsOf(state, 's3')) a.id: a};
    expect(umar['first_sabaq']!.earned, isTrue);
    expect(umar['hafiz']!.earned, isFalse);
    final rahman = {for (final a in achievementsOf(state, 's1')) a.id: a};
    expect(rahman['surah1']!.earned, isTrue);
  });

  test('leaderboard ranks by new ayahs this week', () async {
    final state = AppState();
    state.signInAs(state.userById('t1'));
    final rows = await state.hifzLeaderboard('b1');
    expect(rows.map((r) => r.studentId), ['s3', 's1']);
    expect(rows.first.weekAyahs, 86);
  });

  test('class countdown', () {
    final now = DateTime(2026, 1, 1, 20, 0);
    ClassSession at(DateTime t) =>
        ClassSession(id: 'x', batchId: 'b1', title: 't', start: t, duration: const Duration(hours: 1), meetingUrl: '');
    expect(classCountdown(at(DateTime(2026, 1, 1, 20, 30)), now), '৩০ মিনিট পর');
    expect(classCountdown(at(DateTime(2026, 1, 1, 19, 30)), now), 'এখন চলছে');
    expect(classCountdown(at(DateTime(2026, 1, 1, 18, 0)), now), isNull);
    expect(classCountdown(at(DateTime(2026, 1, 3, 20, 0)), now), isNull);
  });

  testWidgets('bell shows a count, and opening it clears it', (tester) async {
    final state = AppState();
    await tester.pumpWidget(AssuffahApp(state: state));
    state.signInAs(state.userById('s1'));
    await tester.pumpAndSettle();
    state.messages.add(Message(fromId: 't1', toId: 's1', text: 'নতুন বার্তা', sentAt: DateTime.now()));
    state.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.notifications_active), findsOneWidget);

    await tester.tap(find.byTooltip('নোটিফিকেশন'));
    await tester.pumpAndSettle();
    expect(find.textContaining('নতুন বার্তা'), findsOneWidget);
    expect(state.unreadCount, 0);
  });

  testWidgets('a newly earned badge is celebrated once', (tester) async {
    final state = AppState();
    await tester.pumpWidget(AssuffahApp(state: state));
    state.signInAs(state.userById('s2'));
    await tester.pumpAndSettle();
    expect(find.text('মাশাআল্লাহ!'), findsNothing);

    await state.addHifzRecord(
        studentId: 's2', date: DateTime.now(), kind: HifzKind.sabaq,
        surah: 112, fromAyah: 1, toAyah: 4, grade: HifzGrade.excellent);
    await tester.pumpAndSettle();
    expect(find.text('মাশাআল্লাহ!'), findsOneWidget);
    await tester.tap(find.text('জাযাকাল্লাহ'));
    await tester.pumpAndSettle();
    expect(state.newBadges, isEmpty);
  });
}
