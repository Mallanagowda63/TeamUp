import 'package:flutter/material.dart';

import '../api.dart';
import '../constants.dart';
import '../models.dart';
import '../widgets.dart';

class StartupEditScreen extends StatefulWidget {
  const StartupEditScreen(this.startup, {super.key});

  final Startup? startup;

  @override
  State<StartupEditScreen> createState() => _StartupEditScreenState();
}

class _StartupEditScreenState extends State<StartupEditScreen> {
  late final name = TextEditingController(text: widget.startup?.name);
  late final oneLiner = TextEditingController(text: widget.startup?.oneLiner);
  late final description = TextEditingController(text: widget.startup?.description);
  late String stage = widget.startup?.stage ?? myProfile.value?.ideaStage ?? stages.first;
  late final openRoles = [...?widget.startup?.roles];

  @override
  void dispose() {
    for (final controller in [name, oneLiner, description]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> addRole() async {
    final role = await Navigator.push<StartupRole>(
      context,
      MaterialPageRoute(builder: (_) => const _RoleScreen()),
    );
    if (role != null && mounted) setState(() => openRoles.add(role));
  }

  Future<void> save() async {
    if (name.text.trim().isEmpty || oneLiner.text.trim().isEmpty) {
      return showMessage(context, 'Please fill in the startup name and one-line idea.');
    }
    final navigator = Navigator.of(context);
    await saveStartup({
      'name': name.text.trim(),
      'one_liner': oneLiner.text.trim(),
      'description': description.text.trim(),
      'stage': stage,
    }, openRoles);
    navigator.pop(true);
  }

  Future<void> delete() async {
    final navigator = Navigator.of(context);
    final yes = await confirm(
      context,
      'Delete startup?',
      'This removes your startup post and its open roles.',
      'Delete',
    );
    if (!yes) return;
    try {
      await deleteMyStartup();
      navigator.pop(true);
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.startup == null ? 'Post your startup' : 'Edit startup'),
      actions: [
        if (widget.startup != null)
          IconButton(onPressed: delete, icon: const Icon(Icons.delete_outline), tooltip: 'Delete'),
      ],
    ),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: name,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Startup name *'),
            ),
            TextField(
              controller: oneLiner,
              maxLength: 140,
              decoration: const InputDecoration(labelText: 'One-line idea *'),
            ),
            TextField(
              controller: description,
              maxLength: 2000,
              maxLines: 5,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SectionTitle('Stage'),
            SinglePicker(stages, stage, (value) => setState(() => stage = value!)),
            const SectionTitle('Open roles'),
            for (final role in openRoles)
              Card(
                child: ListTile(
                  title: Text('${role.title} · ${role.roleType}'),
                  subtitle: role.skills.isEmpty ? null : Text(role.skills.join(', ')),
                  trailing: IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Remove role',
                    onPressed: () => setState(() => openRoles.remove(role)),
                  ),
                ),
              ),
            OutlinedButton.icon(
              onPressed: addRole,
              icon: const Icon(Icons.add),
              label: const Text('Add role'),
            ),
            const SizedBox(height: 24),
            AsyncButton(label: 'Save', onPressed: save),
          ],
        ),
      ),
    ),
  );
}

class _RoleScreen extends StatefulWidget {
  const _RoleScreen();

  @override
  State<_RoleScreen> createState() => _RoleScreenState();
}

class _RoleScreenState extends State<_RoleScreen> {
  final title = TextEditingController();
  final skills = <String>{};
  String roleType = roleTypes.first;

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  void done() {
    final text = title.text.trim();
    if (text.isEmpty) return showMessage(context, 'Please enter a role title.');
    Navigator.pop(context, StartupRole(title: text, roleType: roleType, skills: skills.toList()));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Add role')),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: title,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Role title *', hintText: 'e.g. App developer'),
            ),
            const SectionTitle('Role type'),
            SinglePicker(roleTypes, roleType, (value) => setState(() => roleType = value!)),
            const SectionTitle('Skills needed'),
            TagPicker(skillOptions, skills, () => setState(() {})),
            const SizedBox(height: 24),
            FilledButton(onPressed: done, child: const Text('Add')),
          ],
        ),
      ),
    ),
  );
}
