import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../constants.dart';
import '../onboarding.dart';
import '../theme.dart';
import '../widgets.dart';

/// First-time profile setup, and editing later. Three short steps.
class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({super.key, this.startStep = 0});

  final int startStep;

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  static const titles = ['About you', 'What you do', 'What you want'];

  final old = myProfile.value;
  late final name = TextEditingController(text: old?.name);
  late final bio = TextEditingController(text: old?.bio);
  late final linkedin = TextEditingController(text: old?.linkedinUrl);
  late final github = TextEditingController(text: old?.githubUrl);
  late String? city = old?.city;
  late String? role = old?.role;
  late String? commitment = old?.commitment;
  late final skills = {...?old?.skills};
  late final wants = {...?old?.wants};
  late final languages = {...?old?.languages};
  late final openTo = {...?old?.openTo};
  Uint8List? newPhoto;
  String newPhotoType = 'image/jpeg';
  late int step = widget.startStep;

  /// Chosen before logging in; used only for a new profile.
  JoinAs? joinAs;

  @override
  void initState() {
    super.initState();
    if (old == null) {
      loadJoinAs().then((choice) {
        if (!mounted || choice == null) return;
        setState(() {
          joinAs = choice;
          role ??= choice.role;
        });
      });
    }
  }

  @override
  void dispose() {
    for (final controller in [name, bio, linkedin, github]) {
      controller.dispose();
    }
    super.dispose();
  }

  void refresh() => setState(() {});

  Future<void> pickPhoto() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        imageQuality: 80,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final path = file.path.toLowerCase();
      if (!mounted) return;
      setState(() {
        newPhoto = bytes;
        newPhotoType = path.endsWith('.png')
            ? 'image/png'
            : path.endsWith('.webp')
            ? 'image/webp'
            : 'image/jpeg';
      });
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  /// Empty -> null; "linkedin.com/in/me" -> "https://linkedin.com/in/me".
  String? cleanLink(String text) {
    final link = text.trim().replaceFirst(RegExp(r'^https?://', caseSensitive: false), '');
    return link.isEmpty ? null : 'https://$link';
  }

  void next() {
    if (step == 0 && (name.text.trim().isEmpty || city == null)) {
      return showMessage(context, 'Please add your name and city.');
    }
    if (step == 1 && (role == null || commitment == null)) {
      return showMessage(context, 'Please choose your role and time commitment.');
    }
    FocusScope.of(context).unfocus();
    setState(() => step++);
  }

  Future<void> save() async {
    final navigator = Navigator.of(context);
    final photoUrl = newPhoto == null ? old?.photoUrl : await uploadPhoto(newPhoto!, newPhotoType);
    final choice = joinAs;
    if (choice != null) await markRoleKnown(myId);
    await saveMyProfile({
      if (choice != null) 'solo_founder': choice == JoinAs.solo && role == 'Founder',
      if (choice == JoinAs.student) 'experience': 'Student',
      'name': name.text.trim(),
      'photo_url': photoUrl,
      'city': city,
      'bio': bio.text.trim(),
      'role': role,
      'skills': skills.toList(),
      'commitment': commitment,
      'wants': wants.toList(),
      'languages': languages.toList(),
      'open_to': openTo.toList(),
      'linkedin_url': cleanLink(linkedin.text),
      'github_url': cleanLink(github.text),
    });
    if (old == null) await saveJoinAs(null);
    if (old != null) navigator.pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: step == 0 || step == widget.startStep,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) setState(() => step--);
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(old == null ? 'Create your profile' : 'Edit profile'),
        actions: [
          if (old == null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: rice),
              onPressed: () => supabase.auth.signOut(),
              child: const Text('Log out'),
            ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
            decoration: const BoxDecoration(
              color: night,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: Row(
              children: [
                Expanded(child: Text(titles[step], style: heading(20, gold))),
                _StepDots(step: step, count: titles.length),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              key: ValueKey(step), // each step starts at the top
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: switch (step) {
                  0 => aboutStep(),
                  1 => workStep(),
                  _ => wantStep(),
                },
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Row(
            children: [
              if (step > 0) ...[
                Expanded(
                  child: OutlinedButton(onPressed: () => setState(() => step--), child: const Text('Back')),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                flex: 2,
                child: step < titles.length - 1
                    ? FilledButton(onPressed: next, child: const Text('Next'))
                    : AsyncButton(label: 'Save profile', onPressed: save),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  List<Widget> aboutStep() => [
    Center(
      child: Semantics(
        button: true,
        label: 'Choose photo',
        child: GestureDetector(
          onTap: pickPhoto,
          child: Stack(
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: newPhoto != null
                    ? CircleAvatar(radius: 60, backgroundImage: MemoryImage(newPhoto!))
                    : old != null
                    ? Avatar(old!.name, old!.photoUrl, radius: 60)
                    : const CircleAvatar(
                        radius: 60,
                        backgroundColor: Color(0xFFFFE3AC),
                        child: Icon(Icons.person, size: 64, color: night),
                      ),
              ),
              const Positioned(
                right: 2,
                bottom: 2,
                child: CircleAvatar(
                  radius: 20,
                  backgroundColor: pink,
                  child: Icon(Icons.photo_camera, size: 20, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    const SizedBox(height: 10),
    const Text('Profiles with a photo feel more trustworthy.', textAlign: TextAlign.center),
    const SizedBox(height: 22),
    TextField(
      controller: name,
      maxLength: 80,
      textCapitalization: TextCapitalization.words,
      decoration: const InputDecoration(
        labelText: 'Full name *',
        counterText: '',
        prefixIcon: Icon(Icons.badge_outlined),
      ),
    ),
    const SizedBox(height: 14),
    DropdownButtonFormField<String>(
      initialValue: city,
      menuMaxHeight: 400,
      decoration: const InputDecoration(labelText: 'City *', prefixIcon: Icon(Icons.location_on_outlined)),
      items: [for (final c in cities) DropdownMenuItem(value: c, child: Text(c))],
      onChanged: (value) => city = value,
    ),
    const SizedBox(height: 14),
    TextField(
      controller: bio,
      maxLength: 500,
      maxLines: 4,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        labelText: 'Short bio',
        hintText: 'What have you built? What excites you?',
        alignLabelWithHint: true,
      ),
    ),
  ];

  List<Widget> workStep() => [
    Text('I am a *', style: heading(18)),
    const SizedBox(height: 10),
    for (final (value, icon, text) in const [
      ('Founder', Icons.lightbulb_outline, 'I have an idea and need a team'),
      ('Builder', Icons.handyman_outlined, 'I want to join a startup'),
      ('Both', Icons.all_inclusive, 'I am open to either'),
    ])
      AnswerCard(
        title: value,
        icon: icon,
        text: text,
        selected: role == value,
        onTap: () => setState(() => role = value),
      ),
    const SectionTitle('Time commitment *'),
    SinglePicker(commitments, commitment, (value) => setState(() => commitment = value)),
    SectionTitle(skills.isEmpty ? 'Skills' : 'Skills · ${skills.length} chosen'),
    TagPicker(skillOptions, skills, refresh),
  ];

  List<Widget> wantStep() => [
    Text('I want', style: heading(18)),
    const SizedBox(height: 8),
    TagPicker(wantOptions, wants, refresh),
    if (role != 'Founder') ...[const SectionTitle('Open to'), TagPicker(roleTypes, openTo, refresh)],
    const SectionTitle('Languages I speak'),
    TagPicker(languageOptions, languages, refresh),
    const SectionTitle('Links'),
    TextField(
      controller: linkedin,
      keyboardType: TextInputType.url,
      decoration: const InputDecoration(labelText: 'LinkedIn link', prefixIcon: Icon(Icons.link)),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: github,
      keyboardType: TextInputType.url,
      decoration: const InputDecoration(labelText: 'GitHub link', prefixIcon: Icon(Icons.code)),
    ),
  ];
}

/// Progress as dots being joined by a line, like the kolam.
class _StepDots extends StatelessWidget {
  const _StepDots({required this.step, required this.count});

  final int step, count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Step ${step + 1} of $count',
    child: Row(
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) Container(width: 22, height: 3, color: i <= step ? gold : const Color(0xFF3B6472)),
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i <= step ? gold : const Color(0xFF3B6472),
            ),
          ),
        ],
      ],
    ),
  );
}
