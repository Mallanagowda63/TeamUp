import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String _date(DateTime date) => '${date.day} ${_months[date.month - 1]} ${date.year}';

/// All trial projects between me and one connected person.
class TrialsScreen extends StatelessWidget {
  const TrialsScreen(this.connection, {super.key});

  final Connection connection;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Trial projects')),
    body: SafeArea(
      child: Loader(
        load: () => fetchTrials(connection.id),
        builder: (context, trials, reload) => [
          if (trials.isEmpty)
            EmptyText(
              'Work on one small task with ${connection.other.name} before you commit.',
              title: 'Try working together',
            ),
          for (final trial in trials) TrialCard(trial, connection.other.name, reload),
          if (!trials.any((trial) => trial.isActive))
            FilledButton(
              onPressed: () async {
                final added = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => ProposeTrialScreen(connection.id)),
                );
                if (added == true) reload();
              },
              child: const Text('Propose a trial'),
            ),
        ],
      ),
    ),
  );
}

class TrialCard extends StatelessWidget {
  const TrialCard(this.trial, this.otherName, this.reload, {super.key});

  final Trial trial;
  final String otherName;
  final VoidCallback reload;

  Future<void> run(Future<void> Function() action) async {
    await action();
    reload();
  }

  Future<void> cancel(BuildContext context) async {
    final yes = await confirm(context, 'Stop this trial?', 'This cannot be undone.', 'Stop trial');
    if (!yes) return;
    try {
      await run(() => cancelTrial(trial.id));
    } catch (error) {
      if (context.mounted) showError(context, error);
    }
  }

  Future<void> review(BuildContext context) async {
    final answer = await showDialog<(int, String)>(context: context, builder: (_) => const _ReviewDialog());
    if (answer == null) return;
    try {
      await run(() => reviewTrial(trial.id, answer.$1, answer.$2));
    } catch (error) {
      if (context.mounted) showError(context, error);
    }
  }

  String get status => switch (trial.status) {
    'proposed' => trial.proposedByMe ? 'Waiting for $otherName to accept' : '$otherName proposed this',
    'accepted' when trial.myDone => 'Waiting for $otherName to mark it complete',
    'accepted' when trial.otherDone => '$otherName marked it complete',
    'accepted' => 'In progress',
    'completed' => 'Completed',
    _ => 'Stopped',
  };

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(trial.title, style: heading(20)),
          const SizedBox(height: 4),
          Text(
            status,
            style: const TextStyle(color: pink, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Text(trial.description),
          const SizedBox(height: 10),
          Text('Deadline: ${_date(trial.deadline)}', style: Theme.of(context).textTheme.bodySmall),
          if (trial.status == 'proposed' && !trial.proposedByMe) ...[
            const SizedBox(height: 12),
            AsyncButton(label: 'Accept', onPressed: () => run(() => acceptTrial(trial.id))),
          ],
          if (trial.status == 'accepted' && !trial.myDone) ...[
            const SizedBox(height: 12),
            AsyncButton(label: 'Mark complete', onPressed: () => run(() => completeTrial(trial.id))),
          ],
          if (trial.isActive)
            TextButton(
              onPressed: () => cancel(context),
              child: Text(
                trial.status == 'accepted'
                    ? 'Stop trial'
                    : trial.proposedByMe
                    ? 'Withdraw'
                    : 'Decline',
              ),
            ),
          if (trial.status == 'completed') ...[
            for (final item in trial.reviews) ...[
              const Divider(height: 24),
              Row(
                children: [
                  Expanded(child: Text(item.mine ? 'Your rating' : "$otherName's rating")),
                  Stars(item.stars),
                ],
              ),
              if (item.comment.isNotEmpty) Text(item.comment),
            ],
            if (!trial.reviews.any((item) => item.mine)) ...[
              const SizedBox(height: 12),
              FilledButton(onPressed: () => review(context), child: const Text('Leave a rating')),
            ],
          ],
        ],
      ),
    ),
  );
}

class Stars extends StatelessWidget {
  const Stars(this.count, {super.key, this.onTap});

  final int count;
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) => onTap == null
      ? Semantics(
          label: '$count out of 5 stars',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 1; i <= 5; i++)
                Icon(i <= count ? Icons.star : Icons.star_border, color: gold, size: 20),
            ],
          ),
        )
      : Wrap(
          alignment: WrapAlignment.center,
          children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                tooltip: '$i of 5 stars',
                onPressed: () => onTap!(i),
                icon: Icon(i <= count ? Icons.star : Icons.star_border, color: gold, size: 32),
              ),
          ],
        );
}

class _ReviewDialog extends StatefulWidget {
  const _ReviewDialog();

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  final comment = TextEditingController();
  int stars = 0;

  @override
  void dispose() {
    comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('How was it?'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stars(stars, onTap: (value) => setState(() => stars = value)),
          const SizedBox(height: 12),
          TextField(
            controller: comment,
            maxLength: 300,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Short comment (optional)'),
          ),
          const Text('Only the two of you can see this.'),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      TextButton(
        onPressed: stars == 0 ? null : () => Navigator.pop(context, (stars, comment.text.trim())),
        child: const Text('Send'),
      ),
    ],
  );
}

class ProposeTrialScreen extends StatefulWidget {
  const ProposeTrialScreen(this.connectionId, {super.key});

  final String connectionId;

  @override
  State<ProposeTrialScreen> createState() => _ProposeTrialScreenState();
}

class _ProposeTrialScreenState extends State<ProposeTrialScreen> {
  final title = TextEditingController();
  final description = TextEditingController();
  DateTime? deadline;

  /// Today in India, the same day the database uses.
  static DateTime get today {
    final india = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    return DateTime(india.year, india.month, india.day);
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    super.dispose();
  }

  Future<void> pickDeadline() async {
    final day = today;
    final first = DateTime(day.year, day.month, day.day + 7);
    final picked = await showDatePicker(
      context: context,
      initialDate: deadline ?? first,
      firstDate: first,
      lastDate: DateTime(day.year, day.month, day.day + 14),
    );
    if (picked != null && mounted) setState(() => deadline = picked);
  }

  Future<void> send() async {
    if (title.text.trim().isEmpty || description.text.trim().isEmpty || deadline == null) {
      return showMessage(context, 'Please add a title, description and deadline.');
    }
    final navigator = Navigator.of(context);
    await proposeTrial(widget.connectionId, title.text.trim(), description.text.trim(), deadline!);
    navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Propose a trial')),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Pick one small task you can finish together in 1–2 weeks.'),
            const SizedBox(height: 16),
            TextField(
              controller: title,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: 'Title *',
                hintText: 'e.g. Build a landing page',
              ),
            ),
            TextField(
              controller: description,
              maxLength: 1000,
              maxLines: 5,
              decoration: const InputDecoration(labelText: 'What will you do? *', alignLabelWithHint: true),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: pickDeadline,
              icon: const Icon(Icons.event_outlined),
              label: Text(deadline == null ? 'Choose deadline *' : 'Deadline: ${_date(deadline!)}'),
            ),
            const SizedBox(height: 24),
            AsyncButton(label: 'Send proposal', onPressed: send),
          ],
        ),
      ),
    ),
  );
}
