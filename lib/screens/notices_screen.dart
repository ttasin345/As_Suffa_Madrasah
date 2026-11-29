import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../widgets/common.dart';

/// Write a notice and see recent ones. Teachers post to their own batches;
/// the office can post to everyone or to any one batch.
class NoticesTab extends StatefulWidget {
  const NoticesTab({super.key});

  @override
  State<NoticesTab> createState() => _NoticesTabState();
}

/// Who a notice goes to: a batch id, [_everyone] (office only) or
/// [_allMine] (each of the teacher's batches).
const _everyone = '*everyone';
const _allMine = '*mine';

class _NoticesTabState extends State<NoticesTab> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  String? _audience;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.currentUser!;
    final isOffice = me.role == UserRole.admin;
    final batches = state.batchesFor(me);
    final options = <String, String>{
      if (isOffice) _everyone: 'সবাই (সব শিক্ষার্থী ও শিক্ষক)',
      if (!isOffice && batches.length > 1) _allMine: 'আমার সব ব্যাচ',
      for (final b in batches) b.id: b.name,
    };
    if (_audience == null || !options.containsKey(_audience)) {
      _audience = options.isEmpty ? null : options.keys.first;
    }

    Future<void> send() async {
      final title = _title.text.trim();
      if (title.isEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('নোটিশের শিরোনাম দিন')));
        return;
      }
      final targets = switch (_audience) {
        _everyone => <String?>[null],
        _allMine => [for (final b in batches) b.id],
        final id => <String?>[id],
      };
      final ok = await state.postNotice(targets, title, _body.text.trim());
      if (!ok || !context.mounted) return;
      _title.clear();
      _body.clear();
      FocusScope.of(context).unfocus();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('নোটিশ পাঠানো হয়েছে')));
    }

    final recent = isOffice
        ? ([...state.announcements]
            ..sort((a, b) => b.postedAt.compareTo(a.postedAt)))
        : state.announcementsFor(me);

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              if (options.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text('নোটিশ পাঠাতে আগে একটি ব্যাচ লাগবে'),
                )
              else
                DropdownButtonFormField<String>(
                  key: ValueKey(_audience),
                  initialValue: _audience,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'কাকে পাঠাবেন',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final e in options.entries)
                      DropdownMenuItem(
                        value: e.key,
                        child: Text(e.value, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _audience = v),
                ),
              const SizedBox(height: 8),
              TextField(
                controller: _title,
                decoration: const InputDecoration(
                  labelText: 'নোটিশের শিরোনাম',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _body,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'বিস্তারিত',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.send),
                  label: const Text('নোটিশ পাঠান'),
                  onPressed: options.isEmpty || state.loading ? null : send,
                ),
              ),
            ],
          ),
        ),
        const SectionTitle('সাম্প্রতিক নোটিশ'),
        if (recent.isEmpty) const EmptyNote('এখনো কোনো নোটিশ নেই'),
        for (final a in recent)
          AnnouncementCard(announcement: a, showAudience: true),
      ],
    );
  }
}
