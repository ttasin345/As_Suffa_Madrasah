import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/activity.dart';
import '../models/models.dart';
import '../screens/achievements_screen.dart';
import '../screens/hifz_screens.dart';
import '../screens/messages_screen.dart';
import 'common.dart';

/// Rebuilds [builder] every [every], so countdowns stay current.
class LiveTicker extends StatefulWidget {
  const LiveTicker({super.key, required this.builder, this.every = const Duration(seconds: 30)});
  final Widget Function(BuildContext context, DateTime now) builder;
  final Duration every;

  @override
  State<LiveTicker> createState() => _LiveTickerState();
}

class _LiveTickerState extends State<LiveTicker> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(widget.every, (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, DateTime.now());
}

bool isLive(ClassSession s, DateTime now) =>
    !now.isBefore(s.start.subtract(const Duration(minutes: 5))) && now.isBefore(s.start.add(s.duration));

/// "এখন চলছে", "১২ মিনিট পর", "২ ঘণ্টা পর", or null when it is further away.
String? classCountdown(ClassSession s, DateTime now) {
  if (isLive(s, now)) return 'এখন চলছে';
  if (!now.isBefore(s.start)) return null;
  final left = s.start.difference(now);
  final minutes = (left.inSeconds + 59) ~/ 60;
  if (minutes <= 60) return '${bn(minutes)} মিনিট পর';
  if (left.inHours < 12) return '${bn(left.inHours)} ঘণ্টা পর';
  return null;
}

/// A red "live" pill, or a quieter countdown pill.
class ClassStatusChip extends StatelessWidget {
  const ClassStatusChip({super.key, required this.session});
  final ClassSession session;

  @override
  Widget build(BuildContext context) => LiveTicker(builder: (context, now) {
        final text = classCountdown(session, now);
        if (text == null) return const SizedBox.shrink();
        final live = isLive(session, now);
        return StatusChip(live ? '● $text' : '⏱ $text', color: live ? Colors.red.shade700 : null);
      });
}

/// A banner at the top of the student's home when one of their classes is on now.
class LiveNowBanner extends StatelessWidget {
  const LiveNowBanner({super.key, required this.sessions});
  final List<ClassSession> sessions;

  @override
  Widget build(BuildContext context) => LiveTicker(builder: (context, now) {
        final live = sessions.where((s) => isLive(s, now)).toList();
        if (live.isEmpty) return const SizedBox.shrink();
        final s = live.first;
        return Card(
          color: Colors.red.shade700,
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: ListTile(
            leading: const Icon(Icons.sensors, color: Colors.white),
            title: Text('লাইভ ক্লাস চলছে: ${s.title}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            subtitle: const Text('এখনই যুক্ত হোন', style: TextStyle(color: Colors.white70)),
            trailing: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.red.shade700),
              onPressed: () => openLink(context, s.meetingUrl),
              child: const Text('যুক্ত হোন'),
            ),
          ),
        );
      });
}

// ---------- notification bell ----------

class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    final count = AppScope.of(context).unreadCount;
    return IconButton(
      tooltip: 'নোটিফিকেশন',
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text(bn(count > 99 ? '99+' : count)),
        child: Icon(count > 0 ? Icons.notifications_active : Icons.notifications_none),
      ),
      onPressed: () => Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const NotificationsScreen())),
    );
  }
}

IconData activityIcon(ActivityKind k) => switch (k) {
      ActivityKind.notice => Icons.campaign_outlined,
      ActivityKind.message => Icons.chat_outlined,
      ActivityKind.homework => Icons.assignment_outlined,
      ActivityKind.quiz => Icons.quiz_outlined,
      ActivityKind.grade => Icons.grade_outlined,
      ActivityKind.payment => Icons.payments_outlined,
      ActivityKind.hifz => Icons.auto_stories_outlined,
      ActivityKind.badge => Icons.emoji_events_outlined,
      ActivityKind.submission => Icons.inbox_outlined,
      ActivityKind.admission => Icons.how_to_reg_outlined,
    };

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  /// What was unread when the screen opened, so it stays highlighted.
  Set<String>? _wasUnread;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_wasUnread != null) return;
    final state = AppScope.of(context);
    _wasUnread = state.unreadActivity.map((a) => a.key).toSet();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) state.markAllSeen();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final items = state.activity.take(100).toList();
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('নোটিফিকেশন')),
      body: items.isEmpty
          ? const EmptyNote('এখনো কিছু নেই')
          : ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final a = items[i];
                final fresh = _wasUnread!.contains(a.key);
                return ListTile(
                  tileColor: fresh ? scheme.primaryContainer.withValues(alpha: 0.35) : null,
                  leading: CircleAvatar(child: Icon(activityIcon(a.kind), size: 20)),
                  title: Text(a.title,
                      style: TextStyle(fontWeight: fresh ? FontWeight.bold : FontWeight.normal)),
                  subtitle: Text([
                    if (a.body.isNotEmpty) a.body,
                    if (a.time != null) bnDateTime(a.time!),
                  ].join('\n'), maxLines: 3, overflow: TextOverflow.ellipsis),
                  trailing: fresh ? Icon(Icons.circle, size: 10, color: scheme.primary) : null,
                  onTap: () => _open(context, a),
                );
              },
            ),
    );
  }

  void _open(BuildContext context, ActivityItem a) {
    final state = AppScope.of(context);
    final me = state.currentUser!;
    final Widget? page = switch (a.kind) {
      ActivityKind.message => ChatScreen(other: state.userById(a.personId!)),
      ActivityKind.badge => AchievementsScreen(studentId: me.id),
      ActivityKind.hifz => HifzProgressScreen(studentId: me.id),
      _ => null,
    };
    if (page != null) Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }
}

// ---------- celebration ----------

/// A short, cheerful pop-up for a new badge or full marks.
Future<void> showCelebration(BuildContext context, {required String emoji, required String title, String? subtitle}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'বন্ধ করুন',
    transitionDuration: const Duration(milliseconds: 450),
    pageBuilder: (ctx, _, _) => Center(
      child: Card(
        margin: const EdgeInsets.all(32),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(emoji, style: const TextStyle(fontSize: 64)),
            const SizedBox(height: 12),
            Text('মাশাআল্লাহ!', style: Theme.of(ctx).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(title, textAlign: TextAlign.center, style: Theme.of(ctx).textTheme.titleMedium),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(subtitle, textAlign: TextAlign.center),
            ],
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('জাযাকাল্লাহ')),
          ]),
        ),
      ),
    ),
    transitionBuilder: (ctx, anim, _, child) => ScaleTransition(
      scale: CurvedAnimation(parent: anim, curve: Curves.elasticOut),
      child: FadeTransition(opacity: anim, child: child),
    ),
  );
}
