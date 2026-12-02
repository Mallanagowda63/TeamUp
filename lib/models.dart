List<String> _list(dynamic value) => List<String>.from(value ?? const []);

class Profile {
  Profile.fromMap(Map<String, dynamic> map)
    : id = map['id'],
      name = map['name'],
      photoUrl = map['photo_url'],
      city = map['city'],
      bio = map['bio'],
      role = map['role'],
      skills = _list(map['skills']),
      commitment = map['commitment'],
      wants = _list(map['wants']),
      languages = _list(map['languages']),
      openTo = _list(map['open_to']),
      linkedinUrl = map['linkedin_url'],
      githubUrl = map['github_url'],
      soloFounder = map['solo_founder'] ?? false,
      lookingFor = _list(map['looking_for']),
      industries = _list(map['industries']),
      ideaStage = map['idea_stage'],
      experience = map['experience'],
      startWhen = map['start_when'];

  final String id, name, city, bio, role, commitment;
  final String? photoUrl, linkedinUrl, githubUrl, ideaStage, experience, startWhen;
  final List<String> skills, wants, languages, openTo, lookingFor, industries;
  final bool soloFounder;

  bool get isFounder => role != 'Builder';
  bool get isBuilder => role != 'Founder';

  /// Changing the role later removes the badge.
  bool get isSoloFounder => soloFounder && role == 'Founder';
  bool get answeredOnboarding => startWhen != null;

  /// What makes a profile complete: (name, filled in, step of profile setup).
  /// The same list gives the small match bonus in supabase/discover.sql.
  List<(String, bool, int)> get checklist => [
    ('Photo', photoUrl != null, 0),
    ('Bio', bio.isNotEmpty, 0),
    ('Skills', skills.isNotEmpty, 1),
    ('What you want', wants.isNotEmpty, 2),
    if (isBuilder) ('Open to', openTo.isNotEmpty, 2),
    ('Languages', languages.isNotEmpty, 2),
    ('LinkedIn or GitHub', linkedinUrl != null || githubUrl != null, 2),
  ];

  int get completeness => (100 * checklist.where((item) => item.$2).length / checklist.length).round();
}

class StartupRole {
  StartupRole({required this.title, required this.roleType, required this.skills});

  StartupRole.fromMap(Map<String, dynamic> map)
    : title = map['title'],
      roleType = map['role_type'],
      skills = _list(map['skills']);

  final String title, roleType;
  final List<String> skills;
}

class Startup {
  Startup.fromMap(Map<String, dynamic> map)
    : id = map['id'],
      name = map['name'],
      oneLiner = map['one_liner'],
      description = map['description'],
      stage = map['stage'],
      founder = Profile.fromMap(map['founder']),
      roles = [for (final role in map['startup_roles']) StartupRole.fromMap(role)];

  final String id, name, oneLiner, description, stage;
  final Profile founder;
  final List<StartupRole> roles;

  Set<String> get neededSkills => {for (final role in roles) ...role.skills};
}

class Connection {
  Connection.fromMap(Map<String, dynamic> map, String myId)
    : id = map['id'],
      status = map['status'],
      sentByMe = map['sender_id'] == myId,
      startupName = map['startup']?['name'],
      other = Profile.fromMap(map['sender_id'] == myId ? map['receiver'] : map['sender']);

  final String id, status;
  final bool sentByMe;
  final String? startupName;
  final Profile other;
}

/// One person (and their startup, if any) in Discover, scored by the database.
class DiscoverItem {
  DiscoverItem.fromMap(Map<String, dynamic> map)
    : person = Profile.fromMap(map['person']),
      startup = map['startup'] == null
          ? null
          : Startup.fromMap({...map['startup'], 'founder': map['person']}),
      score = map['score'],
      reasons = _list(map['reasons']),
      inCity = map['in_city'];

  final Profile person;
  final Startup? startup;
  final int score;
  final List<String> reasons;
  final bool inCity;
}

/// One row of the Notifications tab.
class Notice {
  Notice.fromMap(Map<String, dynamic> map)
    : kind = map['kind'],
      title = map['title'],
      body = map['body'],
      personId = map['person_id'],
      startupId = map['startup_id'],
      personName = map['person']?['name'],
      personPhoto = map['person']?['photo_url'],
      unread = map['read_at'] == null,
      createdAt = DateTime.parse(map['created_at']);

  final String kind, title, body;
  final String? personId, startupId, personName, personPhoto;
  final bool unread;
  final DateTime createdAt;
}

class TrialReview {
  TrialReview.fromMap(Map<String, dynamic> map, String myId)
    : mine = map['reviewer_id'] == myId,
      stars = map['stars'],
      comment = map['comment'];

  final bool mine;
  final int stars;
  final String comment;
}

class Trial {
  Trial.fromMap(Map<String, dynamic> map, String myId)
    : id = map['id'],
      title = map['title'],
      description = map['description'],
      status = map['status'],
      deadline = DateTime.parse(map['deadline']),
      proposedByMe = map['proposer_id'] == myId,
      myDone = map[map['proposer_id'] == myId ? 'proposer_done' : 'other_done'],
      otherDone = map[map['proposer_id'] == myId ? 'other_done' : 'proposer_done'],
      reviews = [for (final review in map['trial_reviews']) TrialReview.fromMap(review, myId)];

  final String id, title, description, status;
  final DateTime deadline;
  final bool proposedByMe, myDone, otherDone;
  final List<TrialReview> reviews;

  bool get isActive => status == 'proposed' || status == 'accepted';
}
