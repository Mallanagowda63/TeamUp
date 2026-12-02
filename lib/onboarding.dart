import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Answers to the short questions asked in Discover.
class Answers {
  /// Starts from what the profile already says, so nobody answers twice.
  /// [roleKnown] = they already said who they are before logging in.
  Answers.fromProfile(Profile profile, {this.roleKnown = false})
    : role = profile.role,
      solo = roleKnown ? profile.soloFounder : profile.role == 'Founder',
      experienceKnown = profile.experience != null,
      lookingFor = {...profile.lookingFor},
      industries = {...profile.industries},
      ideaStage = profile.ideaStage,
      experience = profile.experience,
      startWhen = profile.startWhen {
    if (lookingFor.isEmpty) _suggest();
  }

  final bool roleKnown, experienceKnown;
  String role;
  bool solo;
  String? ideaStage, experience, startWhen;
  Set<String> lookingFor, industries;

  /// Q1 sets the role and suggests answers for Q2.
  void chooseRole(String value) {
    if (role == value) return;
    role = value;
    solo = value == 'Founder';
    _suggest();
    if (value == 'Builder') ideaStage = null;
  }

  void _suggest() => lookingFor = switch (role) {
    'Founder' => {'Co-founder', 'Team members'},
    'Builder' => {'A startup to join'},
    _ => {'Co-founder', 'A startup to join'},
  };

  /// Profile columns.
  Map<String, dynamic> toMap() => {
    'role': role,
    'solo_founder': solo && role == 'Founder',
    'looking_for': lookingFor.toList(),
    'industries': industries.toList(),
    'idea_stage': ideaStage,
    'experience': experience,
    'start_when': startWhen,
  };
}

String _key(String userId) => 'questions_skipped_$userId';

/// "Skip for now" is remembered on this phone. The Profile tab still offers the questions.
Future<bool> skippedQuestions(String userId) async =>
    (await SharedPreferences.getInstance()).getBool(_key(userId)) ?? false;

Future<void> skipQuestions(String userId) async =>
    (await SharedPreferences.getInstance()).setBool(_key(userId), true);

/// What someone says they are before entering their number.
enum JoinAs {
  solo('Founder'),
  founder('Founder'),
  builder('Builder'),
  student('Builder');

  const JoinAs(this.role);

  final String role;
}

/// Kept on this phone until a new profile is created.
Future<JoinAs?> loadJoinAs() async =>
    JoinAs.values.asNameMap()[(await SharedPreferences.getInstance()).getString('join_as')];

Future<void> saveJoinAs(JoinAs? choice) async {
  final store = await SharedPreferences.getInstance();
  choice == null ? await store.remove('join_as') : await store.setString('join_as', choice.name);
}

String _roleKey(String userId) => 'role_known_$userId';

/// Remembers that this person already answered "who are you", so the question card skips it.
Future<void> markRoleKnown(String userId) async =>
    (await SharedPreferences.getInstance()).setBool(_roleKey(userId), true);

Future<bool> isRoleKnown(String userId) async =>
    (await SharedPreferences.getInstance()).getBool(_roleKey(userId)) ?? false;
