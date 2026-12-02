import 'package:flutter_test/flutter_test.dart';
import 'package:teamup/models.dart';
import 'package:teamup/onboarding.dart';
import 'package:teamup/screens/discover.dart';

void main() {
  test('filters and reasons', () {
    final filters = Filters()..skills.add('Sales');
    filters.industry = 'Health';
    expect(filters.count, 2);
    filters.clear();
    expect(filters.count, 0);
    expect(reasonText('city'), 'Same city');
    expect(reasonText('needs:AI / ML'), 'Needs your AI / ML skills');
    expect(reasonText('industry:Ed-tech'), 'Both in Ed-tech');
  });

  test('discover item from the database', () {
    final person = {
      'id': '1',
      'name': 'A',
      'city': 'Pune',
      'bio': '',
      'role': 'Founder',
      'commitment': 'Full-time',
      'solo_founder': true,
    };
    final startup = {
      'id': '2',
      'name': 'S',
      'one_liner': 'o',
      'description': '',
      'stage': 'Idea',
      'startup_roles': [],
    };
    final item = DiscoverItem.fromMap({
      'person': person,
      'startup': startup,
      'score': 70,
      'reasons': ['city'],
      'in_city': true,
    });
    expect(item.startup!.founder.isSoloFounder, true);
    expect(
      DiscoverItem.fromMap({'person': person, 'startup': null, 'score': 1, 'reasons': [], 'in_city': false})
          .startup,
      null,
    );
  });

  test('profile completeness', () {
    Profile make(Map<String, dynamic> more) => Profile.fromMap({
      'id': '1',
      'name': 'A',
      'city': 'Pune',
      'bio': '',
      'role': 'Founder',
      'commitment': 'Full-time',
      ...more,
    });
    expect(make({}).completeness, 0);
    expect(
      make({
        'bio': 'x',
        'skills': ['Sales'],
        'github_url': 'https://github.com/a',
      }).completeness,
      50,
    );
    expect(make({'role': 'Builder'}).checklist.length, 7); // "Open to" counts only for builders
    final full = {
      'photo_url': 'p',
      'bio': 'x',
      'skills': ['a'],
      'wants': ['b'],
      'languages': ['c'],
      'linkedin_url': 'l',
    };
    expect(make(full).completeness, 100);
  });

  test('answers from before login', () {
    final founder = Profile.fromMap({
      'id': '1',
      'name': 'A',
      'city': 'Pune',
      'bio': '',
      'role': 'Founder',
      'commitment': 'Full-time',
      'solo_founder': false,
    });
    expect(Answers.fromProfile(founder, roleKnown: true).toMap()['solo_founder'], false);
    expect(Answers.fromProfile(founder).toMap()['solo_founder'], true); // Q1 "Yes" is preselected
    expect(JoinAs.student.role, 'Builder');
  });

  test('question answers start from the profile', () {
    final answers = Answers.fromProfile(
      Profile.fromMap({
        'id': '1',
        'name': 'A',
        'city': 'Pune',
        'bio': '',
        'role': 'Both',
        'commitment': 'Full-time',
      }),
    )..ideaStage = 'Idea';
    expect(answers.lookingFor, {'Co-founder', 'A startup to join'});
    answers.chooseRole('Builder');
    expect(answers.ideaStage, null);
    expect(answers.lookingFor, {'A startup to join'});
    expect(answers.toMap()['solo_founder'], false);
    answers.chooseRole('Founder');
    expect(answers.toMap()['solo_founder'], true);
  });
}
