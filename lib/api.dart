import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

SupabaseClient get supabase => Supabase.instance.client;

String get myId => supabase.auth.currentUser!.id;

/// The logged-in user's profile. Null until they finish profile setup.
final myProfile = ValueNotifier<Profile?>(null);

const _startupFields = '*, founder:profiles!startups_founder_id_fkey(*), startup_roles(*)';
const _connectionFields =
    'id, status, sender_id, '
    'sender:profiles!connections_sender_id_fkey(*), '
    'receiver:profiles!connections_receiver_id_fkey(*), '
    'startup:startups!connections_startup_id_fkey(name)';

// ---------- Profiles ----------

Future<void> loadMyProfile() async {
  final id = myId;
  final row = await supabase.from('profiles').select().eq('id', id).maybeSingle();
  if (supabase.auth.currentUser?.id != id) return; // logged out or switched account meanwhile
  myProfile.value = row == null ? null : Profile.fromMap(row);
}

Future<void> saveMyProfile(Map<String, dynamic> values) async {
  final row = await supabase.from('profiles').upsert({'id': myId, ...values}).select().single();
  myProfile.value = Profile.fromMap(row);
}

/// Changes some fields of an existing profile.
Future<void> updateMyProfile(Map<String, dynamic> values) async {
  final row = await supabase.from('profiles').update(values).eq('id', myId).select().single();
  myProfile.value = Profile.fromMap(row);
}

Future<String> uploadPhoto(Uint8List bytes, String mimeType) async {
  final path = '$myId/avatar';
  final bucket = supabase.storage.from('avatars');
  await bucket.uploadBinary(path, bytes, fileOptions: FileOptions(upsert: true, contentType: mimeType));
  // The number at the end makes phones load the new photo instead of a saved old one.
  return '${bucket.getPublicUrl(path)}?v=${DateTime.now().millisecondsSinceEpoch}';
}

Future<void> deleteAccount() async {
  await supabase.storage.from('avatars').remove(['$myId/avatar']);
  await supabase.rpc('delete_account');
  await supabase.auth.signOut(scope: SignOutScope.local);
}

// ---------- Startups ----------

Future<Startup?> fetchMyStartup() async {
  final row = await supabase.from('startups').select(_startupFields).eq('founder_id', myId).maybeSingle();
  return row == null ? null : Startup.fromMap(row);
}

Future<void> saveStartup(Map<String, dynamic> values, List<StartupRole> roles) async {
  final row = await supabase
      .from('startups')
      .upsert({'founder_id': myId, ...values}, onConflict: 'founder_id')
      .select('id')
      .single();
  await supabase.from('startup_roles').delete().eq('startup_id', row['id']);
  if (roles.isEmpty) return;
  await supabase.from('startup_roles').insert([
    for (final role in roles)
      {'startup_id': row['id'], 'title': role.title, 'role_type': role.roleType, 'skills': role.skills},
  ]);
}

Future<void> deleteMyStartup() => supabase.from('startups').delete().eq('founder_id', myId);

// ---------- Discover ----------

/// Up to 20 people or startups, best match first. A null city means All India.
Future<List<DiscoverItem>> fetchDiscover({
  required String kind,
  required String? city,
  required Set<String> skills,
  required String? commitment,
  required String? roleType,
  required String? industry,
  required int start,
}) async {
  final List rows = await supabase.rpc(
    'discover',
    params: {
      'kind': kind,
      'city': city,
      'skills': skills.toList(),
      'commitment': commitment,
      'role_type': roleType,
      'industry': industry,
      'page_start': start,
    },
  );
  return [for (final row in rows) DiscoverItem.fromMap(row)];
}

/// Top 5 founders in a city, or in India when the city is null.
Future<List<DiscoverItem>> fetchLikeMinded(String? city) async {
  final List rows = await supabase.rpc('like_minded', params: {'city': city});
  return [for (final row in rows) DiscoverItem.fromMap(row)];
}

/// Remembers that this user opened the app today.
Future<void> touchActivity() async {
  try {
    await supabase.rpc('touch_activity');
  } catch (_) {
    // Only affects one bonus point; never bother the user.
  }
}

// ---------- Connections ----------

Future<List<Connection>> fetchConnections() async {
  final rows = await supabase
      .from('connections')
      .select(_connectionFields)
      .order('created_at', ascending: false);
  return [for (final row in rows) Connection.fromMap(row, myId)];
}

Future<Connection?> fetchConnectionWith(String personId) async {
  for (final connection in await fetchConnections()) {
    if (connection.other.id == personId) return connection;
  }
  return null;
}

Future<void> sendInterest(String personId, String startupId) => supabase.from('connections').insert({
  'sender_id': myId,
  'receiver_id': personId,
  'startup_id': startupId,
});

Future<void> answerRequest(String connectionId, bool accept) => supabase
    .from('connections')
    .update({'status': accept ? 'accepted' : 'declined'})
    .eq('id', connectionId);

Future<void> blockUser(String personId) =>
    supabase.from('blocks').insert({'blocker_id': myId, 'blocked_id': personId});

/// With [attachMessages], the database adds our last 20 chat messages to the report.
Future<void> reportUser(String personId, String reason, {required bool attachMessages}) => supabase.rpc(
  'report_user',
  params: {'person': personId, 'reason': reason, 'attach_messages': attachMessages},
);

// ---------- Chat ----------

/// Newest 200 messages (newest first), updated live.
Stream<List<Map<String, dynamic>>> messageStream(String connectionId) => supabase
    .from('messages')
    .stream(primaryKey: ['id'])
    .eq('connection_id', connectionId)
    .order('created_at')
    .limit(200);

Future<void> sendMessage(String connectionId, String body) =>
    supabase.from('messages').insert({'connection_id': connectionId, 'sender_id': myId, 'body': body});

// ---------- Trial projects ----------

Future<List<Trial>> fetchTrials(String connectionId) async {
  final rows = await supabase
      .from('trials')
      .select('*, trial_reviews(*)')
      .eq('connection_id', connectionId)
      .order('created_at', ascending: false);
  return [for (final row in rows) Trial.fromMap(row, myId)];
}

Future<void> proposeTrial(String connectionId, String title, String description, DateTime deadline) =>
    supabase.from('trials').insert({
      'connection_id': connectionId,
      'proposer_id': myId,
      'title': title,
      'description': description,
      'deadline': deadline.toIso8601String().substring(0, 10),
    });

Future<void> acceptTrial(String id) => supabase.rpc('accept_trial', params: {'trial': id});

Future<void> cancelTrial(String id) => supabase.rpc('cancel_trial', params: {'trial': id});

Future<void> completeTrial(String id) => supabase.rpc('complete_trial', params: {'trial': id});

Future<void> reviewTrial(String id, int stars, String comment) => supabase.from('trial_reviews').insert({
  'trial_id': id,
  'reviewer_id': myId,
  'stars': stars,
  'comment': comment,
});

// ---------- Saved ----------

/// Ids of the startups and builders I saved. Used by the bookmark buttons.
final savedIds = ValueNotifier<Set<String>>({});

Future<void> loadSavedIds() async {
  savedIds.value = {};
  final id = myId;
  try {
    final rows = await supabase.from('saved').select('startup_id, profile_id');
    if (supabase.auth.currentUser?.id != id) return; // logged out or switched account meanwhile
    savedIds.value = {for (final row in rows) row['startup_id'] ?? row['profile_id']};
  } catch (_) {
    // Bookmarks show as empty until the next start; saving still works.
  }
}

Future<void> setSaved(String id, {required bool isStartup, required bool save}) async {
  final column = isStartup ? 'startup_id' : 'profile_id';
  if (save) {
    try {
      await supabase.from('saved').insert({'user_id': myId, column: id});
    } on PostgrestException catch (error) {
      if (error.code != '23505') rethrow; // 23505 = already saved
    }
    savedIds.value = {...savedIds.value, id};
  } else {
    await supabase.from('saved').delete().eq(column, id);
    savedIds.value = {...savedIds.value}..remove(id);
  }
}

/// Newest first. Deleted or blocked people are left out.
Future<({List<Startup> startups, List<Profile> builders})> fetchSaved() async {
  final rows = await supabase
      .from('saved')
      .select(
        'startup:startups!saved_startup_id_fkey($_startupFields), profile:profiles!saved_profile_id_fkey(*)',
      )
      .order('created_at', ascending: false);
  return (
    startups: [
      for (final row in rows)
        if (row['startup'] != null) Startup.fromMap(row['startup']),
    ],
    builders: [
      for (final row in rows)
        if (row['profile'] != null) Profile.fromMap(row['profile']),
    ],
  );
}

// ---------- Notifications ----------

/// Number shown on the Notifications tab.
final unreadNotices = ValueNotifier<int>(0);

Future<void> loadUnreadNotices() async {
  try {
    unreadNotices.value = await supabase.from('notifications').count().isFilter('read_at', null);
  } catch (_) {
    unreadNotices.value = 0;
  }
}

Future<List<Notice>> fetchNotices() async {
  final rows = await supabase
      .from('notifications')
      .select('*, person:profiles!notifications_person_id_fkey(name, photo_url)')
      .order('created_at', ascending: false)
      .limit(100);
  return rows.map(Notice.fromMap).toList();
}

Future<void> markNoticesRead() async {
  await supabase
      .from('notifications')
      .update({'read_at': DateTime.now().toUtc().toIso8601String()})
      .eq('user_id', myId)
      .isFilter('read_at', null);
  unreadNotices.value = 0;
}

Future<Profile?> fetchProfile(String id) async {
  final row = await supabase.from('profiles').select().eq('id', id).maybeSingle();
  return row == null ? null : Profile.fromMap(row);
}

Future<Startup?> fetchStartup(String id) async {
  final row = await supabase.from('startups').select(_startupFields).eq('id', id).maybeSingle();
  return row == null ? null : Startup.fromMap(row);
}

/// Tells the database that I opened this profile.
Future<void> recordView(String personId) async {
  try {
    await supabase.rpc('record_view', params: {'person': personId});
  } catch (_) {
    // Counting views must never get in the way of reading a profile.
  }
}
