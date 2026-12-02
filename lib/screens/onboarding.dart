import 'package:flutter/material.dart';

import '../api.dart';
import '../constants.dart';
import '../onboarding.dart';
import '../theme.dart';
import '../widgets.dart';

enum _Question { solo, lookingFor, industries, ideaStage, experience, start }

/// Opens the short question card. True when the answers were saved.
Future<bool> askQuestions(BuildContext context) async {
  final me = myProfile.value!;
  final roleKnown = await isRoleKnown(me.id);
  if (!context.mounted) return false;
  return await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true, // as tall as the question needs, never full screen
        useSafeArea: true,
        backgroundColor: mist,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .75),
        builder: (_) => QuestionCard(Answers.fromProfile(me, roleKnown: roleKnown)),
      ) ??
      false;
}

/// One short question at a time.
class QuestionCard extends StatefulWidget {
  const QuestionCard(this.answers, {super.key, this.save = updateMyProfile});

  final Answers answers;
  final Future<void> Function(Map<String, dynamic>) save;

  @override
  State<QuestionCard> createState() => _QuestionCardState();
}

class _QuestionCardState extends State<QuestionCard> {
  int index = 0;
  bool forward = true;

  Answers get answers => widget.answers;

  /// Skips what does not apply or was already answered.
  List<_Question> get questions => [
    for (final question in _Question.values)
      if (switch (question) {
        _Question.solo => !answers.roleKnown,
        _Question.ideaStage => answers.role != 'Builder',
        _Question.experience => !answers.experienceKnown,
        _ => true,
      })
        question,
  ];

  bool get atEnd => index >= questions.length;

  bool get answered => switch (questions[index]) {
    _Question.solo => true, // already known from the profile
    _Question.lookingFor => answers.lookingFor.isNotEmpty,
    _Question.industries => answers.industries.isNotEmpty,
    _Question.ideaStage => answers.ideaStage != null,
    _Question.experience => answers.experience != null,
    _Question.start => answers.startWhen != null,
  };

  void go(int change) => setState(() {
    forward = change > 0;
    index += change;
  });

  Future<void> finish() async {
    final navigator = Navigator.of(context);
    await widget.save(answers.toMap());
    navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 280);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFC9D7DB),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            if (!atEnd)
              Row(
                children: [
                  Text('Question ${index + 1} of ${questions.length}', style: heading(14, pink)),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Skip for now'),
                  ),
                ],
              )
            else
              const SizedBox(height: 16),
            LinearProgressIndicator(
              value: atEnd ? 1 : (index + 1) / questions.length,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
              color: gold,
              backgroundColor: const Color(0xFFDCE6E8),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: ClipRect(
                child: AnimatedSize(
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: AnimatedSwitcher(
                    duration: duration,
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeOutCubic,
                    transitionBuilder: (child, animation) {
                      final entering = child.key == ValueKey(index);
                      return SlideTransition(
                        position: Tween(
                          begin: Offset(entering == forward ? 1 : -1, 0),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      );
                    },
                    // Only the new question decides the height.
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.topCenter,
                      children: [
                        for (final old in previous) Positioned(left: 0, right: 0, top: 0, child: old),
                        ?current,
                      ],
                    ),
                    child: SingleChildScrollView(
                      key: ValueKey(index),
                      child: atEnd ? finalCard() : question(),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (atEnd)
              AsyncButton(label: 'Show my matches', onPressed: finish)
            else
              Row(
                children: [
                  if (index > 0) ...[
                    Expanded(
                      child: OutlinedButton(onPressed: () => go(-1), child: const Text('Back')),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: answered ? () => go(1) : null,
                      child: const Text('Next'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget block(String title, Widget answers, {String? hint}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: heading(22)),
      if (hint != null) Text(hint),
      const SizedBox(height: 12),
      answers,
    ],
  );

  /// Answers as (saved value, text shown, icon).
  Widget chips(
    Iterable<(String, String, IconData)> options,
    bool Function(String) isOn,
    ValueChanged<String> tap,
  ) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final (value, label, icon) in options)
        FilterChip(
          avatar: Icon(icon, color: night, size: 18),
          showCheckmark: false,
          label: Text(label),
          selected: isOn(value),
          onSelected: (_) => setState(() => tap(value)),
        ),
    ],
  );

  Widget many(Set<String> chosen, Iterable<(String, IconData)> options) => chips(
    [for (final (value, icon) in options) (value, value, icon)],
    chosen.contains,
    (value) => chosen.contains(value) ? chosen.remove(value) : chosen.add(value),
  );

  Widget question() => switch (questions[index]) {
    _Question.solo => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: night, borderRadius: BorderRadius.circular(22)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Image.asset(
                  'assets/images/solo.png',
                  height: 96,
                  semanticLabel: 'One person with five empty places around them',
                ),
              ),
              Text(
                'Are you a solo founder looking for like-minded people to build your startup with?',
                style: heading(23, rice),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final (value, label, icon) in const [
          ('Founder', "Yes, I'm a solo founder looking for my team", Icons.lightbulb_outline),
          ('Builder', "No, I want to join someone else's startup", Icons.handyman_outlined),
          ('Both', "Both – I have an idea but I'm also open to joining others", Icons.all_inclusive),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: answers.role == value ? const Color(0xFFFFE3AC) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                dense: true,
                leading: Icon(icon, color: night),
                title: Text(label, style: const TextStyle(color: night, fontSize: 14.5)),
                trailing: answers.role == value ? const Icon(Icons.check_circle, color: night) : null,
                selected: answers.role == value,
                onTap: () => setState(() => answers.chooseRole(value)),
              ),
            ),
          ),
      ],
    ),
    _Question.lookingFor => block(
      'Who are you looking for? 👋',
      hint: 'Pick as many as you like.',
      many(answers.lookingFor, const [
        ('Co-founder', Icons.people_outline),
        ('Team members', Icons.groups_outlined),
        ('Mentor', Icons.school_outlined),
        ('A startup to join', Icons.rocket_launch_outlined),
      ]),
    ),
    _Question.industries => block(
      'Which industries interest you? ✨',
      hint: 'Pick as many as you like.',
      many(answers.industries, [
        for (final (i, icon) in const [
          Icons.cloud_outlined,
          Icons.menu_book_outlined,
          Icons.currency_rupee,
          Icons.favorite_outline,
          Icons.agriculture_outlined,
          Icons.shopping_bag_outlined,
          Icons.volunteer_activism_outlined,
          Icons.more_horiz,
        ].indexed)
          (industryOptions[i], icon),
      ]),
    ),
    _Question.ideaStage => block(
      'What stage is your idea at? 💡',
      chips(
        const [
          ('Idea', 'Just an idea', Icons.tips_and_updates_outlined),
          ('Prototype', 'Building prototype', Icons.construction_outlined),
          ('Launched', 'Already launched', Icons.rocket_launch_outlined),
        ],
        (value) => answers.ideaStage == value,
        (value) => answers.ideaStage = value,
      ),
    ),
    _Question.experience => block(
      'How much experience do you have? 🎓',
      chips(
        const [
          ('Student', 'Student', Icons.school_outlined),
          ('0–2 years', '0–2 years', Icons.eco_outlined),
          ('3–5 years', '3–5 years', Icons.trending_up),
          ('5+ years', '5+ years', Icons.workspace_premium_outlined),
        ],
        (value) => answers.experience == value,
        (value) => answers.experience = value,
      ),
    ),
    _Question.start => block(
      'When do you want to start? 🚀',
      chips(
        const [
          ('Right now', 'Right now', Icons.flash_on_outlined),
          ('In 1–3 months', 'In 1–3 months', Icons.event_outlined),
          ('Just exploring', 'Just exploring', Icons.explore_outlined),
        ],
        (value) => answers.startWhen == value,
        (value) => answers.startWhen = value,
      ),
    ),
  };

  Widget finalCard() => Column(
    children: [
      Image.asset('assets/images/empty.png', height: 130, excludeFromSemantics: true),
      const SizedBox(height: 8),
      Text("You're all set! 🎉", style: heading(28)),
      const Text('Your matches are ready.', textAlign: TextAlign.center),
    ],
  );
}
