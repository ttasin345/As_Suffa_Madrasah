import 'package:material_ui/material_ui.dart';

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
          Builder(builder: (context) {
            final convo = state.conversation(me.id, c.id);
            return ListTile(
              leading: CircleAvatar(child: Text(c.name.characters.first)),
              title: Text(c.name),
              subtitle: Text(
                convo.isEmpty ? roleLabel(c.role) : convo.last.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => ChatScreen(other: c),
              )),
            );
          }),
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

    return Scaffold(
      appBar: AppBar(title: Text(widget.other.name)),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final m in convo)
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
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: const InputDecoration(hintText: 'বার্তা লিখুন...', border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  icon: const Icon(Icons.send),
                  tooltip: 'পাঠান',
                  onPressed: () {
                    final text = _controller.text.trim();
                    if (text.isEmpty) return;
                    state.sendMessage(widget.other.id, text);
                    _controller.clear();
                  },
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}
