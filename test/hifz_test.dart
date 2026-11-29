import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:assuffah_lms/data/app_state.dart';
import 'package:assuffah_lms/data/quran.dart';
import 'package:assuffah_lms/main.dart';
import 'package:assuffah_lms/models/models.dart';
import 'package:assuffah_lms/screens/hifz_screens.dart';

void main() {
  test('Quran facts add up', () {
    expect(surahNames.length, 114);
    expect(ayahCounts.length, 114);
    expect(totalAyahs, 6236);
    expect(paraOf(1, 1), 1);
    expect(paraOf(2, 141), 1);
    expect(paraOf(2, 142), 2);
    expect(paraOf(78, 1), 30);
    expect(paraOf(114, 6), 30);
    var sum = 0;
    for (var p = 1; p <= 30; p++) {
      sum += paraLength(p);
    }
    expect(sum, totalAyahs);
  });

  test('only accepted new portions count as memorised', () {
    final state = AppState();
    // Umar: An-Naba 1-40 and An-Naziat 1-46 (27-46 once marked "repeat",
    // then accepted the next day). Sabqi and manzil do not add to it.
    expect(state.memorisedAyahs('s3').length, 40 + 46);

    state.addHifzRecord(
        studentId: 's3', date: DateTime.now(), kind: HifzKind.sabaq,
        surah: 80, fromAyah: 1, toAyah: 10, grade: HifzGrade.repeat);
    expect(state.memorisedAyahs('s3').length, 86);

    state.addHifzRecord(
        studentId: 's3', date: DateTime.now(), kind: HifzKind.sabaq,
        surah: 80, fromAyah: 1, toAyah: 10, grade: HifzGrade.good);
    expect(state.memorisedAyahs('s3').length, 96);
    expect(state.hifzOf('s3').first.surah, 80);
  });

  test('summary counts complete surahs and the streak', () {
    final state = AppState();
    final s = HifzSummary(state, 's1');
    expect(s.completeSurahs, 7); // the last seven surahs
    expect(s.completeParas, 0);
    final umar = HifzSummary(state, 's3');
    expect(umar.streak, greaterThanOrEqualTo(6));
    expect(umar.paraFraction(30), closeTo(86 / paraLength(30), 1e-9));
  });

  testWidgets('teacher opens hifz, sees a student, and writes a recitation', (tester) async {
    final state = AppState();
    await tester.pumpWidget(AssuffahApp(state: state));
    state.signInAs(state.userById('t1'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('হিফজের অগ্রগতি'));
    await tester.pumpAndSettle();
    expect(find.text('উমর (নমুনা ছাত্র)'), findsOneWidget);

    await tester.tap(find.text('উমর (নমুনা ছাত্র)'));
    await tester.pumpAndSettle();
    expect(find.text('পারা অনুযায়ী'), findsOneWidget);

    await tester.tap(find.text('আজকের পড়া লিখুন'));
    await tester.pumpAndSettle();
    final before = state.hifzOf('s3').length;
    await tester.scrollUntilVisible(find.text('সংরক্ষণ করুন'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('সংরক্ষণ করুন'));
    await tester.pumpAndSettle();
    expect(state.hifzOf('s3').length, before + 1);
  });

  testWidgets('student sees their hifz card on the home tab', (tester) async {
    final state = AppState();
    await tester.pumpWidget(AssuffahApp(state: state));
    state.signInAs(state.userById('s1'));
    await tester.pumpAndSettle();
    expect(find.text('হিফজের অগ্রগতি'), findsOneWidget);
    await tester.tap(find.text('হিফজের অগ্রগতি'));
    await tester.pumpAndSettle();
    expect(find.text('আমার হিফজ'), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
  });
}
