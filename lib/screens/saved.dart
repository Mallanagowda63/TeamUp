import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'details.dart';

/// Bookmark button for a startup or a builder.
class SaveButton extends StatefulWidget {
  const SaveButton.startup(this.id, {super.key}) : isStartup = true;
  const SaveButton.builder(this.id, {super.key}) : isStartup = false;

  final String id;
  final bool isStartup;

  @override
  State<SaveButton> createState() => _SaveButtonState();
}

class _SaveButtonState extends State<SaveButton> {
  bool busy = false;

  Future<void> toggle(bool save) async {
    setState(() => busy = true);
    try {
      await setSaved(widget.id, isStartup: widget.isStartup, save: save);
    } catch (error) {
      if (mounted) showError(context, error);
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: savedIds,
    builder: (context, ids, _) {
      final saved = ids.contains(widget.id);
      return IconButton(
        tooltip: saved ? 'Remove from saved' : 'Save',
        isSelected: saved,
        onPressed: busy ? null : () => toggle(!saved),
        icon: const Icon(Icons.bookmark_border),
        selectedIcon: const Icon(Icons.bookmark, color: pink),
      );
    },
  );
}

class SavedScreen extends StatelessWidget {
  const SavedScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Saved')),
    body: SafeArea(
      child: Loader(
        load: () async => (await fetchSaved(), await fetchMyStartup()),
        builder: (context, data, reload) {
          final (saved, myStartup) = data;
          Future<void> open(Widget screen) async {
            final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => screen));
            if (changed == true) reload();
          }

          Widget tile(Profile person, String title, String subtitle, Widget button, Widget screen) => Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
              leading: Avatar(person.name, person.photoUrl),
              title: Text(title, style: heading(17)),
              subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: button,
              onTap: () => open(screen),
            ),
          );

          return [
            if (saved.startups.isEmpty && saved.builders.isEmpty)
              const EmptyText('Tap the bookmark on a startup or builder.', title: 'Nothing saved yet'),
            if (saved.startups.isNotEmpty) const SectionTitle('Startups'),
            for (final startup in saved.startups)
              tile(
                startup.founder,
                startup.name,
                startup.oneLiner,
                SaveButton.startup(startup.id),
                StartupScreen(startup, null),
              ),
            if (saved.builders.isNotEmpty) const SectionTitle('Builders'),
            for (final person in saved.builders)
              tile(
                person,
                person.name,
                '${person.city} · ${person.commitment}',
                SaveButton.builder(person.id),
                PersonScreen(person, myStartup: myStartup),
              ),
          ];
        },
      ),
    ),
  );
}
