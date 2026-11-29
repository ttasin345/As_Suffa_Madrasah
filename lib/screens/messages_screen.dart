import 'package:material_ui/material_ui.dart';

import '../data/activity.dart';
import '../data/app_state.dart';
import '../models/models.dart';
import '../widgets/common.dart';

/// List of people the current user can talk to.
class MessagesScreen extends StatelessWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.currentUser!;
    final contacts = state.contactsOf(me);
    if (contacts.isEmpty) return const EmptyNote('এখনো কোনো বার্তা নেই');
    return ListView(
      children: [
        for (final c in contacts)
          Builder(
            builder: (context) {
              final convo = state.conversation(me.id, c.id);
              final unread = state.unreadFrom(c.id);
              return ListTile(
                leading: CircleAvatar(child: Text(c.name.characters.first)),
                title: Text(c.name),
                subtitle: Text(
                  convo.isEmpty ? roleLabel(c.role) : convo.last.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: unread > 0 ? const TextStyle(fontWeight: FontWeight.bold) : null,
                ),
                trailing: unread > 0
                    ? Badge(label: Text(bn(unread)), largeSize: 22)
                    : convo.isEmpty
                    ? null
                    : Text(bnTime(convo.last.sentAt), style: Theme.of(context).textTheme.bodySmall),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(other: c))),
              );
            },
          ),
      ],
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.other});
  final AppUser other;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();

  void _send(AppState state) {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    state.sendMessage(widget.other.id, text);
    _controller.clear();
  }

  /// Marks this person's messages as read once they are on screen.
  void _markRead(AppState state) {
    final keys = state.unreadActivity
        .where((a) => a.kind == ActivityKind.message && a.personId == widget.other.id)
        .map((a) => a.key)
        .toList();
    if (keys.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) state.markSeen(keys);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final me = state.currentUser!;
    final convo = state.conversation(me.id, widget.other.id);
    final scheme = Theme.of(context).colorScheme;
    _markRead(state);

    return Scaffold(
      appBar: AppBar(title: Text(widget.other.name)),
      body: Column(
        children: [
          Expanded(
            child: convo.isEmpty
                ? const EmptyNote('আসসালামু আলাইকুম দিয়ে কথা শুরু করুন')
                : ListView(
                    reverse: true,
                    padding: const EdgeInsets.all(12),
                    children: [
                      for (final m in convo.reversed)
                        Align(
                          alignment: m.fromId == me.id ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.all(12),
                            constraints: const BoxConstraints(maxWidth: 320),
                            decoration: BoxDecoration(
                              color: m.fromId == me.id ? scheme.primaryContainer : scheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(m.text),
                                const SizedBox(height: 4),
                                Text(bnDateTime(m.sentAt), style: TextStyle(fontSize: 11, color: scheme.outline)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(state),
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(hintText: 'বার্তা লিখুন...', border: OutlineInputBorder()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(icon: const Icon(Icons.send), tooltip: 'পাঠান', onPressed: () => _send(state)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
