import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../push.dart';
import '../theme.dart';
import '../widgets.dart';
import 'details.dart';
import 'onboarding.dart';
import 'profile_edit.dart';
import 'saved.dart';
import 'startup_edit.dart';

class MyProfileScreen extends StatelessWidget {
  const MyProfileScreen({super.key});

  Future<void> logOut(BuildContext context) async {
    try {
      await disablePush();
      await supabase.auth.signOut();
    } catch (error) {
      if (context.mounted) showError(context, error);
    }
  }

  Future<void> delete(BuildContext context) async {
    final yes = await confirm(
      context,
      'Delete account?',
      'This permanently deletes your profile, startup, requests and chats.',
      'Delete forever',
    );
    if (!yes) return;
    try {
      await deleteAccount();
    } catch (error) {
      if (context.mounted) showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Profile')),
    body: ValueListenableBuilder(
      valueListenable: myProfile,
      builder: (context, me, _) => me == null
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                CompletenessMeter(me),
                const SizedBox(height: 4),
                ProfileBody(me),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () =>
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileEditScreen())),
                  child: const Text('Edit profile'),
                ),
                if (!me.answeredOnboarding) ...[
                  const SizedBox(height: 12),
                  AnswerCard(
                    title: 'Answer a few questions',
                    text: 'Get better matches',
                    icon: Icons.auto_awesome_outlined,
                    selected: false,
                    onTap: () => askQuestions(context),
                  ),
                ],
                const SizedBox(height: 12),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: const Icon(Icons.bookmark_border),
                    title: const Text('Saved'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () =>
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const SavedScreen())),
                  ),
                ),
                if (me.isFounder) const _MyStartup(),
                const Divider(height: 48),
                TextButton(onPressed: () => logOut(context), child: const Text('Log out')),
                TextButton(
                  onPressed: () => delete(context),
                  child: Text(
                    'Delete account',
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              ],
            ),
    ),
  );
}

/// How complete my profile is. Tapping a missing item opens that part of Edit profile.
class CompletenessMeter extends StatelessWidget {
  const CompletenessMeter(this.me, {super.key});

  final Profile me;

  @override
  Widget build(BuildContext context) {
    final percent = me.completeness;
    final missing = me.checklist.where((item) => !item.$2);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              missing.isEmpty ? 'Your profile is complete 🎉' : 'Profile $percent% complete',
              style: heading(18),
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: percent / 100,
              minHeight: 10,
              borderRadius: BorderRadius.circular(5),
              color: missing.isEmpty ? const Color(0xFF3BAA7B) : gold,
              backgroundColor: mist,
              semanticsLabel: 'Profile completeness',
            ),
            if (missing.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  for (final (label, _, step) in missing)
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 18, color: night),
                      label: Text(label),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => ProfileEditScreen(startStep: step)),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MyStartup extends StatefulWidget {
  const _MyStartup();

  @override
  State<_MyStartup> createState() => _MyStartupState();
}

class _MyStartupState extends State<_MyStartup> {
  late Future<Startup?> startup = fetchMyStartup();

  void reload() => setState(() {
    startup = fetchMyStartup();
  });

  Future<void> edit(Startup? current) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => StartupEditScreen(current)),
    );
    if (changed == true && mounted) reload();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionTitle('My startup'),
      FutureBuilder(
        future: startup,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return TextButton(onPressed: reload, child: const Text('Could not load. Try again'));
          }
          final current = snapshot.data;
          if (current == null) {
            return FilledButton(onPressed: () => edit(null), child: const Text('Post your startup'));
          }
          return Card(
            child: ListTile(
              title: Text(current.name),
              subtitle: Text('${current.oneLiner}\n${current.stage} · ${current.roles.length} open roles'),
              isThreeLine: true,
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => edit(current),
            ),
          );
        },
      ),
    ],
  );
}
