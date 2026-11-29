import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import '../widgets/common.dart' show bn;
import 'achievements.dart';
import 'app_state.dart';
import 'quran.dart';

/// What an activity item is about, so the app can pick an icon and open
/// the right screen when it is tapped.
enum ActivityKind { notice, message, homework, quiz, grade, payment, hifz, badge, submission, admission }

/// One thing that happened that the signed-in person may want to know about.
class ActivityItem {
  const ActivityItem({
    required this.key,
    required this.kind,
    required this.title,
    this.body = '',
    this.time,
    this.personId,
  });

  /// Stable id, used to remember whether it was seen.
  final String key;
  final ActivityKind kind;
  final String title;
  final String body;
  final DateTime? time;

  /// For messages: who wrote it.
  final String? personId;
}

String _ms(DateTime t) => t.millisecondsSinceEpoch.toString();

/// Everything new for [me], newest first.
List<ActivityItem> activityFor(AppState s, AppUser me) {
  final items = <ActivityItem>[];

  for (final m in s.messages) {
    if (m.toId != me.id) continue;
    items.add(ActivityItem(
      key: 'msg:${m.fromId}:${_ms(m.sentAt)}',
      kind: ActivityKind.message,
      title: 'বার্তা: ${s.userById(m.fromId).name}',
      body: m.text,
      time: m.sentAt,
      personId: m.fromId,
    ));
  }

  for (final a in s.announcementsFor(me)) {
    if (a.authorName == me.name) continue;
    items.add(ActivityItem(
      key: 'an:${a.id}',
      kind: ActivityKind.notice,
      title: 'নোটিশ: ${a.title}',
      body: a.body,
      time: a.postedAt,
    ));
  }

  switch (me.role) {
    case UserRole.student:
      for (final h in s.homeworkFor(me)) {
        items.add(ActivityItem(key: 'hw:${h.id}', kind: ActivityKind.homework, title: 'নতুন বাড়ির কাজ: ${h.title}'));
        final sub = s.submissionOf(h.id, me.id);
        if (sub != null && sub.isGraded) {
          items.add(ActivityItem(
            key: 'grade:${h.id}:${sub.marks}',
            kind: ActivityKind.grade,
            title: 'নম্বর পেয়েছেন: ${h.title}',
            body: '${bn(sub.marks!)}/${bn(h.maxMarks)}${sub.feedback == null ? '' : ' • ${sub.feedback}'}',
            time: sub.submittedAt,
          ));
        }
      }
      for (final q in s.quizzesFor(me)) {
        items.add(ActivityItem(key: 'qz:${q.id}', kind: ActivityKind.quiz, title: 'নতুন কুইজ: ${q.title}'));
      }
      for (final p in s.paymentsOf(me.id)) {
        if (p.status == PaymentStatus.pending) continue;
        items.add(ActivityItem(
          key: 'pay:${p.id}:${p.status.name}',
          kind: ActivityKind.payment,
          title: p.status == PaymentStatus.confirmed ? 'ফি নিশ্চিত হয়েছে: ${p.month}' : 'ফি বাতিল হয়েছে: ${p.month}',
          body: 'TrxID ${p.transactionId}',
        ));
      }
      for (final r in s.hifzOf(me.id)) {
        items.add(ActivityItem(
          key: 'hz:${r.id}',
          kind: ActivityKind.hifz,
          title: 'হিফজ: সূরা ${surahNames[r.surah - 1]} ${bn(r.fromAyah)}–${bn(r.toAyah)}',
          body: r.note,
          time: r.date,
        ));
      }
      for (final b in achievementsOf(s, me.id)) {
        if (!b.earned) continue;
        items.add(ActivityItem(key: 'badge:${b.id}', kind: ActivityKind.badge, title: 'নতুন অর্জন: ${b.emoji} ${b.title}'));
      }
    case UserRole.teacher:
      final mine = s.batchesFor(me).map((b) => b.id).toSet();
      for (final sub in s.submissions) {
        if (sub.isGraded) continue;
        final hw = s.homework.where((h) => h.id == sub.homeworkId && mine.contains(h.batchId));
        if (hw.isEmpty) continue;
        items.add(ActivityItem(
          key: 'sub:${sub.homeworkId}:${sub.studentId}:${_ms(sub.submittedAt)}',
          kind: ActivityKind.submission,
          title: 'নতুন জমা: ${s.userById(sub.studentId).name}',
          body: hw.first.title,
          time: sub.submittedAt,
        ));
      }
    case UserRole.admin:
      for (final a in s.admissions) {
        if (a.status != AdmissionStatus.pending) continue;
        items.add(ActivityItem(
          key: 'adm:${a.id}',
          kind: ActivityKind.admission,
          title: 'ভর্তির আবেদন: ${a.name}',
          body: a.phone,
          time: a.requestedAt,
        ));
      }
      for (final p in s.payments) {
        if (p.status != PaymentStatus.pending) continue;
        items.add(ActivityItem(
          key: 'payq:${p.id}',
          kind: ActivityKind.payment,
          title: 'ফি যাচাই করুন: ${s.userById(p.studentId).name}',
          body: '${p.month} • ${bn(p.amount)} টাকা • ${p.transactionId}',
        ));
      }
  }

  final far = DateTime(2100);
  items.sort((a, b) => (b.time ?? far).compareTo(a.time ?? far));
  return items;
}

/// Remembers which activity each person has already seen.
abstract class SeenStore {
  /// Null the first time this person uses the app on this device.
  Set<String>? load(String userId);
  void save(String userId, Set<String> keys);
}

class MemorySeenStore implements SeenStore {
  final _data = <String, Set<String>>{};

  @override
  Set<String>? load(String userId) => _data[userId];

  @override
  void save(String userId, Set<String> keys) => _data[userId] = {...keys};
}

/// Keeps the seen list on the phone, so it survives restarts.
class PrefsSeenStore implements SeenStore {
  PrefsSeenStore(this.prefs);
  final SharedPreferences prefs;

  static Future<PrefsSeenStore> open() async => PrefsSeenStore(await SharedPreferences.getInstance());

  @override
  Set<String>? load(String userId) => prefs.getStringList('seen:$userId')?.toSet();

  @override
  void save(String userId, Set<String> keys) => prefs.setStringList('seen:$userId', keys.toList());
}
