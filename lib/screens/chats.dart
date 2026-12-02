import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../widgets.dart';
import 'details.dart';
import 'trials.dart';

class ChatsScreen extends StatelessWidget {
  const ChatsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Chats')),
    body: Loader(
      load: fetchConnections,
      builder: (context, connections, reload) {
        final chats = connections.where((c) => c.status == 'accepted');
        if (chats.isEmpty) {
          return const [EmptyText('When a request is accepted, the chat appears here.')];
        }
        return [
          for (final chat in chats)
            ListTile(
              leading: Avatar(chat.other.name, chat.other.photoUrl),
              title: Text(chat.other.name),
              subtitle: chat.startupName == null ? null : Text(chat.startupName!),
              onTap: () async {
                final changed = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => ChatScreen(chat)),
                );
                if (changed == true) reload();
              },
            ),
        ];
      },
    ),
  );
}

class ChatScreen extends StatefulWidget {
  const ChatScreen(this.connection, {super.key});

  final Connection connection;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final messages = messageStream(widget.connection.id);
  final text = TextEditingController();
  bool sending = false;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final body = text.text.trim();
    if (body.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      await sendMessage(widget.connection.id, body);
      if (mounted) text.clear();
    } catch (error) {
      if (mounted) showError(context, error);
    }
    if (mounted) setState(() => sending = false);
  }

  Widget bubble(Map<String, dynamic> message) {
    final colors = Theme.of(context).colorScheme;
    final mine = message['sender_id'] != widget.connection.other.id;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .75),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: mine ? colors.primaryContainer : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(message['body']),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.connection.other.name),
      actions: [
        IconButton(
          tooltip: 'Trial projects',
          icon: const Icon(Icons.assignment_outlined),
          onPressed: () =>
              Navigator.push(context, MaterialPageRoute(builder: (_) => TrialsScreen(widget.connection))),
        ),
        PersonMenu(widget.connection.other),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: StreamBuilder(
              stream: messages,
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return Center(
                    child: snapshot.hasError
                        ? const Text('Could not load messages. Go back and try again.')
                        : const CircularProgressIndicator(),
                  );
                }
                return ListView(
                  reverse: true, // newest message at the bottom
                  padding: const EdgeInsets.all(12),
                  children: [for (final message in snapshot.data!) bubble(message)],
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: text,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 2000,
                    decoration: const InputDecoration(hintText: 'Message', counterText: ''),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: sending ? null : send,
                  icon: const Icon(Icons.send),
                  tooltip: 'Send',
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
