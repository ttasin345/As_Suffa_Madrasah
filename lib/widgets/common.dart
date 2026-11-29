import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import 'live.dart';

/// Makes [AppState] available to every screen and rebuilds them on change.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

// ---------- Bangla formatting ----------

const _bnDigits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];

String bn(Object value) => value
    .toString()
    .split('')
    .map((c) {
      final d = int.tryParse(c);
      return d == null ? c : _bnDigits[d];
    })
    .join();

const _bnWeekdays = ['সোমবার', 'মঙ্গলবার', 'বুধবার', 'বৃহস্পতিবার', 'শুক্রবার', 'শনিবার', 'রবিবার'];
const _bnMonths = ['জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন', 'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর'];

String bnTime(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final period = t.hour < 5
      ? 'রাত'
      : t.hour < 12
          ? 'সকাল'
          : t.hour < 16
              ? 'দুপুর'
              : t.hour < 18
                  ? 'বিকাল'
                  : t.hour < 20
                      ? 'সন্ধ্যা'
                      : 'রাত';
  return '$period ${bn(h)}:${bn(t.minute.toString().padLeft(2, '0'))}';
}

String bnDate(DateTime t) {
  final today = DateTime.now();
  final d = DateTime(t.year, t.month, t.day);
  final diff = d.difference(DateTime(today.year, today.month, today.day)).inDays;
  if (diff == 0) return 'আজ';
  if (diff == 1) return 'আগামীকাল';
  if (diff == -1) return 'গতকাল';
  return '${_bnWeekdays[t.weekday - 1]}, ${bn(t.day)} ${_bnMonths[t.month - 1]}';
}

String bnDateTime(DateTime t) => '${bnDate(t)}, ${bnTime(t)}';

/// "নভেম্বর ২০২৬": how a month's fee is named, so payments and dues match.
String bnMonthYear(DateTime t) => '${_bnMonths[t.month - 1]} ${bn(t.year)}';

String roleLabel(UserRole r) => switch (r) {
      UserRole.student => 'শিক্ষার্থী',
      UserRole.teacher => 'শিক্ষক',
      UserRole.admin => 'প্রশাসক',
    };

String genderLabel(BatchGender g) =>
    g == BatchGender.brothers ? 'ভাইদের শাখা' : 'বোনদের শাখা';

String methodLabel(PaymentMethod m) => switch (m) {
      PaymentMethod.bkash => 'বিকাশ',
      PaymentMethod.nagad => 'নগদ',
      PaymentMethod.rocket => 'রকেট',
      PaymentMethod.cash => 'ক্যাশ (হাতে)',
    };

String paymentStatusLabel(PaymentStatus s) => switch (s) {
      PaymentStatus.pending => 'যাচাই বাকি',
      PaymentStatus.confirmed => 'নিশ্চিত',
      PaymentStatus.rejected => 'বাতিল',
    };

// ---------- small shared widgets ----------

Future<void> openLink(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('লিংকটি খোলা যায়নি')));
  }
}

/// Asks before something is deleted for good. True when the person agrees.
Future<bool> confirmDelete(BuildContext context, String title, String body) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('না')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('মুছুন'),
        ),
      ],
    ),
  );
  return ok == true;
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
      );
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Center(child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.outline))),
      );
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, this.color});
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/// A card for one live class, with a join button.
class ClassCard extends StatelessWidget {
  const ClassCard({super.key, required this.session, this.trailing});
  final ClassSession session;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final batch = state.batchById(session.batchId);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.videocam_outlined)),
        title: Text(session.title),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${bnDateTime(session.start)}\n${batch.name}'),
          ClassStatusChip(session: session),
        ]),
        isThreeLine: true,
        trailing: trailing ??
            FilledButton(
              onPressed: () => openLink(context, session.meetingUrl),
              child: const Text('যুক্ত হোন'),
            ),
      ),
    );
  }
}

class AnnouncementCard extends StatelessWidget {
  const AnnouncementCard({super.key, required this.announcement, this.showAudience = false});
  final Announcement announcement;

  /// Staff also see who the notice went to.
  final bool showAudience;

  @override
  Widget build(BuildContext context) {
    final a = announcement;
    String? audience;
    if (showAudience) {
      final match = AppScope.of(context).batches.where((b) => b.id == a.batchId);
      audience = a.batchId == null
          ? 'সবার জন্য'
          : match.isEmpty
              ? null
              : match.first.name;
    }
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: ListTile(
        leading: const Icon(Icons.campaign_outlined),
        title: Text(a.title),
        subtitle: Text([
          if (a.body.isNotEmpty) a.body,
          '— ${a.authorName}, ${bnDate(a.postedAt)}${audience == null ? '' : ' • $audience'}',
        ].join('\n')),
        isThreeLine: a.body.isNotEmpty,
      ),
    );
  }
}
