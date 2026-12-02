import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'details.dart';

class RequestsScreen extends StatefulWidget {
  const RequestsScreen({super.key});

  @override
  State<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsScreen> {
  bool showReceived = true;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Requests')),
    body: Loader(
      load: fetchConnections,
      builder: (context, connections, reload) {
        final received = connections.where((c) => !c.sentByMe && c.status == 'pending').toList();
        final sent = connections.where((c) => c.sentByMe && c.status != 'accepted').toList();

        Future<void> open(Connection connection) async {
          final changed = await Navigator.push<bool>(
            context,
            MaterialPageRoute(builder: (_) => PersonScreen(connection.other, showInterested: false)),
          );
          if (changed == true) reload();
        }

        Future<void> answer(Connection connection, bool accept) async {
          await answerRequest(connection.id, accept);
          if (context.mounted) {
            showMessage(
              context,
              accept ? 'You can now chat with ${connection.other.name}.' : 'Request declined.',
            );
          }
          reload();
        }

        return [
          PillSwitch(
            left: 'Received${received.isEmpty ? '' : ' · ${received.length}'}',
            right: 'Sent${sent.isEmpty ? '' : ' · ${sent.length}'}',
            leftSelected: showReceived,
            onChanged: (value) => setState(() => showReceived = value),
            background: Colors.white,
            textColor: night,
          ),
          const SizedBox(height: 16),
          if (showReceived) ...[
            if (received.isEmpty)
              const EmptyText('When someone is interested, they appear here.', title: 'No new requests'),
            for (final connection in received)
              RequestCard(
                connection,
                onTap: () => open(connection),
                onAnswer: (accept) => answer(connection, accept),
              ),
          ] else ...[
            if (sent.isEmpty)
              const EmptyText(
                'Tap Interested on a startup or builder in Discover.',
                title: 'Nothing sent yet',
              ),
            for (final connection in sent) RequestCard(connection, onTap: () => open(connection)),
          ],
        ];
      },
    ),
  );
}

/// One request. With [onAnswer] it shows Accept and Decline, otherwise its status.
class RequestCard extends StatelessWidget {
  const RequestCard(this.connection, {super.key, required this.onTap, this.onAnswer});

  final Connection connection;
  final VoidCallback onTap;
  final Future<void> Function(bool accept)? onAnswer;

  @override
  Widget build(BuildContext context) {
    final person = connection.other;
    final waiting = connection.status == 'pending';
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Ink(
                  color: colorFor(person.name),
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        child: Avatar(person.name, person.photoUrl, radius: 28),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              person.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: heading(21),
                            ),
                            Text(
                              '${person.role} · ${person.city}',
                              style: const TextStyle(color: night, fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right, color: night),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (connection.startupName != null)
                        Row(
                          children: [
                            const Icon(Icons.rocket_launch_outlined, size: 18, color: pink),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                connection.startupName!,
                                style: const TextStyle(
                                  color: pink,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      if (person.bio.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(person.bio, maxLines: 2, overflow: TextOverflow.ellipsis),
                      ],
                      if (person.skills.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Tags(person.skills.take(3)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: onAnswer == null
                ? Row(
                    children: [
                      Icon(waiting ? Icons.hourglass_top : Icons.block, size: 18, color: night),
                      const SizedBox(width: 6),
                      Text(
                        waiting ? 'Waiting for an answer' : 'Declined',
                        style: const TextStyle(color: night, fontWeight: FontWeight.w600),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                          onPressed: () async {
                            try {
                              await onAnswer!(false);
                            } catch (error) {
                              if (context.mounted) showError(context, error);
                            }
                          },
                          child: const Text('Decline'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: AsyncButton(label: 'Accept', onPressed: () => onAnswer!(true)),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
