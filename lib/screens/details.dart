import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../models.dart';
import '../widgets.dart';
import 'chats.dart';
import 'notifications.dart';
import 'saved.dart';

class StartupScreen extends StatelessWidget {
  const StartupScreen(this.startup, this.score, {super.key});

  final Startup startup;
  final int? score;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(startup.name),
      actions: [SaveButton.startup(startup.id), PersonMenu(startup.founder)],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (score != null) ...[
            Align(alignment: Alignment.centerLeft, child: MatchBadge(score!)),
            const SizedBox(height: 8),
          ],
          Text(startup.oneLiner, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text('Stage: ${startup.stage}'),
          if (startup.description.isNotEmpty) ...[const SectionTitle('About'), Text(startup.description)],
          const SectionTitle('Open roles'),
          if (startup.roles.isEmpty) const Text('No open roles listed.'),
          for (final role in startup.roles) ...[
            Text('${role.title} · ${role.roleType}', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            Tags(role.skills),
            const SizedBox(height: 12),
          ],
          const SectionTitle('Founder'),
          RecordView(startup.founder.id),
          ProfileBody(startup.founder),
          const SizedBox(height: 24),
          InterestedButton(person: startup.founder, startupId: startup.id),
        ],
      ),
    ),
  );
}

class PersonScreen extends StatelessWidget {
  const PersonScreen(this.person, {super.key, this.score, this.myStartup, this.showInterested = true});

  final Profile person;
  final int? score;
  final Startup? myStartup;
  final bool showInterested;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(person.name),
      actions: [if (person.isBuilder) SaveButton.builder(person.id), PersonMenu(person)],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (score != null) ...[
            Align(alignment: Alignment.centerLeft, child: MatchBadge(score!)),
            const SizedBox(height: 8),
          ],
          RecordView(person.id),
          ProfileBody(person),
          const SizedBox(height: 24),
          if (showInterested)
            myStartup == null
                ? Text(
                    myProfile.value!.isFounder
                        ? 'Post your startup in the Profile tab first.'
                        : 'This founder has not posted a startup yet.',
                    textAlign: TextAlign.center,
                  )
                : InterestedButton(person: person, startupId: myStartup!.id),
        ],
      ),
    ),
  );
}

/// Everything in a profile except buttons.
class ProfileBody extends StatelessWidget {
  const ProfileBody(this.person, {super.key});

  final Profile person;

  Future<void> open(BuildContext context, String url) async {
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      // Shown below.
    }
    if (!opened && context.mounted) showMessage(context, 'Could not open this link.');
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Avatar(person.name, person.photoUrl, radius: 36),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(person.name, style: Theme.of(context).textTheme.titleLarge),
                Text('${person.role} · ${person.city} · ${person.commitment}'),
              ],
            ),
          ),
        ],
      ),
      if (person.bio.isNotEmpty) ...[const SizedBox(height: 12), Text(person.bio)],
      for (final (title, tags) in [
        ('Skills', person.skills),
        ('Wants', person.wants),
        if (person.isBuilder) ('Open to', person.openTo),
        ('Languages', person.languages),
      ])
        if (tags.isNotEmpty) ...[SectionTitle(title), Tags(tags)],
      for (final (label, url) in [('LinkedIn', person.linkedinUrl), ('GitHub', person.githubUrl)])
        if (url != null)
          TextButton.icon(
            onPressed: () => open(context, url),
            icon: const Icon(Icons.open_in_new, size: 16),
            label: Text(label),
          ),
    ],
  );
}

/// Shows "Interested", or the current state if a request already exists.
class InterestedButton extends StatefulWidget {
  const InterestedButton({super.key, required this.person, required this.startupId});

  final Profile person;
  final String startupId;

  @override
  State<InterestedButton> createState() => _InterestedButtonState();
}

class _InterestedButtonState extends State<InterestedButton> {
  late Future<Connection?> connection = fetchConnectionWith(widget.person.id);

  void reload() => setState(() {
    connection = fetchConnectionWith(widget.person.id);
  });

  Future<void> send() async {
    await sendInterest(widget.person.id, widget.startupId);
    if (!mounted) return;
    showMessage(context, 'Request sent');
    reload();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: connection,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return TextButton(onPressed: reload, child: const Text('Could not load. Try again'));
      }
      final existing = snapshot.data;
      if (existing == null) return AsyncButton(label: 'Interested', onPressed: send);
      return switch (existing.status) {
        'accepted' => FilledButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(existing))),
          child: const Text('Open chat'),
        ),
        'declined' => const FilledButton(onPressed: null, child: Text('Request declined')),
        _ => FilledButton(
          onPressed: null,
          child: Text(existing.sentByMe ? 'Request sent' : 'Answer in the Requests tab'),
        ),
      };
    },
  );
}

/// Report and block menu.
class PersonMenu extends StatelessWidget {
  const PersonMenu(this.person, {super.key});

  final Profile person;

  Future<void> report(BuildContext context) async {
    // Messages can be attached only if the two people have a chat.
    var hasChat = false;
    try {
      hasChat = (await fetchConnectionWith(person.id))?.status == 'accepted';
    } catch (_) {
      // The report can still be sent without messages.
    }
    if (!context.mounted) return;
    final answer = await showDialog<(String, bool)>(
      context: context,
      builder: (_) => ReportDialog(hasChat: hasChat),
    );
    if (answer == null || !context.mounted) return;
    final (reason, attach) = answer;
    if (reason.isEmpty) return showMessage(context, 'Please say what is wrong.');
    try {
      await reportUser(person.id, reason, attachMessages: attach);
      if (context.mounted) showMessage(context, 'Thank you. Report sent.');
    } catch (error) {
      if (context.mounted) showError(context, error);
    }
  }

  Future<void> block(BuildContext context) async {
    final navigator = Navigator.of(context);
    final yes = await confirm(
      context,
      'Block ${person.name}?',
      'You will no longer see each other or be able to chat.',
      'Block',
    );
    if (!yes) return;
    try {
      await blockUser(person.id);
      navigator.pop(true); // true = the list behind should reload
    } catch (error) {
      if (context.mounted) showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    onSelected: (value) => value == 'report' ? report(context) : block(context),
    itemBuilder: (_) => const [
      PopupMenuItem(value: 'report', child: Text('Report')),
      PopupMenuItem(value: 'block', child: Text('Block')),
    ],
  );
}

class ReportDialog extends StatefulWidget {
  const ReportDialog({super.key, required this.hasChat});

  final bool hasChat;

  @override
  State<ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<ReportDialog> {
  final reason = TextEditingController();
  bool attach = false;

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Report'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: reason,
            maxLength: 1000,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'What is wrong?'),
          ),
          if (widget.hasChat)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: attach,
              onChanged: (value) => setState(() => attach = value!),
              title: const Text('Attach our last 20 messages'),
              subtitle: const Text('The TeamUp team can read them to review this report.'),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      TextButton(
        onPressed: () => Navigator.pop(context, (reason.text.trim(), attach)),
        child: const Text('Send'),
      ),
    ],
  );
}
