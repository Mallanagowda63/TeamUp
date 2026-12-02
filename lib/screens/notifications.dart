import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../push.dart';
import '../theme.dart';
import '../widgets.dart';
import 'details.dart';

/// Requests, replies, new startups, new people and profile views.
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key, required this.openTab});

  /// Switches the bottom tab (1 = Requests, 2 = Chats).
  final ValueChanged<int> openTab;

  Future<void> open(BuildContext context, Notice notice) async {
    if (notice.kind == 'request') return openTab(1);
    if (notice.kind == 'answer') return openTab(notice.title.startsWith('Request accepted') ? 2 : 1);
    try {
      final Widget? screen;
      if (notice.kind == 'startup' && notice.startupId != null) {
        final startup = await fetchStartup(notice.startupId!);
        screen = startup == null ? null : StartupScreen(startup, null);
      } else if (notice.kind == 'joined' && notice.personId != null) {
        final (person, myStartup) = (await fetchProfile(notice.personId!), await fetchMyStartup());
        screen = person == null ? null : PersonScreen(person, myStartup: myStartup);
      } else {
        return; // profile views are anonymous, so there is nothing to open
      }
      if (!context.mounted) return;
      if (screen == null) return showMessage(context, 'This is no longer available.');
      final opened = screen;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => opened));
    } catch (error) {
      if (context.mounted) showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notifications')),
    body: Loader(
      load: () async {
        final notices = await fetchNotices();
        await markNoticesRead();
        return notices;
      },
      builder: (context, notices, reload) => [
        const AllowNotificationsCard(),
        if (notices.isEmpty)
          const EmptyText('Requests, replies and new startups appear here.', title: 'All quiet')
        else
          NoticeSummary(notices.where((notice) => notice.unread).length),
        for (final (index, notice) in notices.indexed) ...[
          // A heading whenever the day group changes.
          if (index == 0 || dayGroup(notice.createdAt) != dayGroup(notices[index - 1].createdAt))
            SectionTitle(dayGroup(notice.createdAt)),
          NoticeCard(notice, onTap: () => open(context, notice)),
        ],
      ],
    ),
  );
}

String dayGroup(DateTime time) {
  final now = DateTime.now();
  final local = time.toLocal();
  final days = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(local.year, local.month, local.day)).inDays;
  return days <= 0
      ? 'Today'
      : days == 1
      ? 'Yesterday'
      : days < 7
      ? 'This week'
      : 'Earlier';
}

class NoticeSummary extends StatelessWidget {
  const NoticeSummary(this.unread, {super.key});

  final int unread;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
    decoration: BoxDecoration(color: night, borderRadius: BorderRadius.circular(24)),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(unread == 0 ? "You're all caught up" : '$unread new for you', style: heading(22, rice)),
              const Text('Requests, replies and new people', style: TextStyle(color: rice, fontSize: 14)),
            ],
          ),
        ),
        Image.asset('assets/images/solo.png', height: 66, excludeFromSemantics: true),
      ],
    ),
  );
}

class NoticeCard extends StatelessWidget {
  const NoticeCard(this.notice, {super.key, required this.onTap});

  final Notice notice;
  final VoidCallback onTap;

  static String ago(DateTime time) {
    final passed = DateTime.now().difference(time);
    if (passed.inMinutes < 1) return 'now';
    if (passed.inHours < 1) return '${passed.inMinutes}m';
    if (passed.inDays < 1) return '${passed.inHours}h';
    return '${passed.inDays}d';
  }

  /// Icon, colour and what tapping does, for each kind.
  (IconData, Color, String?) get look => switch (notice.kind) {
    'request' => (Icons.person_add, const Color(0xFFE23D6D), 'Answer request'),
    'answer' when notice.title.startsWith('Request accepted') => (
      Icons.check_circle,
      const Color(0xFF2E8B62),
      'Open chats',
    ),
    'answer' => (Icons.mark_chat_read, const Color(0xFF4A5D64), 'See requests'),
    'startup' => (Icons.rocket_launch, const Color(0xFF7A5AC8), 'See startup'),
    'joined' => (Icons.waving_hand, const Color(0xFFB87400), 'See profile'),
    _ => (Icons.visibility, const Color(0xFF1F7A99), null),
  };

  @override
  Widget build(BuildContext context) {
    final (icon, color, action) = look;
    final name = notice.personName;
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: notice.unread ? gold : Colors.transparent, width: 2),
      ),
      child: InkWell(
        onTap: action == null ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 58,
                height: 58,
                child: Stack(
                  children: [
                    if (name != null)
                      Avatar(name, notice.personPhoto, radius: 26)
                    else
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: color.withValues(alpha: .15),
                        child: Icon(icon, color: color),
                      ),
                    if (name != null)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: CircleAvatar(
                          radius: 13,
                          backgroundColor: Colors.white,
                          child: CircleAvatar(
                            radius: 11,
                            backgroundColor: color,
                            child: Icon(icon, size: 13, color: Colors.white),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Text(notice.title, style: heading(18))),
                        const SizedBox(width: 8),
                        Text(ago(notice.createdAt), style: Theme.of(context).textTheme.bodySmall),
                        if (notice.unread)
                          const Padding(
                            padding: EdgeInsets.only(left: 6, top: 5),
                            child: CircleAvatar(radius: 4, backgroundColor: pink),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(notice.body),
                    if (action != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '$action →',
                          style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown only while the phone blocks TeamUp's notifications.
class AllowNotificationsCard extends StatefulWidget {
  const AllowNotificationsCard({super.key});

  @override
  State<AllowNotificationsCard> createState() => _AllowNotificationsCardState();
}

class _AllowNotificationsCardState extends State<AllowNotificationsCard> with WidgetsBindingObserver {
  bool allowed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Checks again after coming back from the phone's settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check();
  }

  Future<void> check() async {
    final now = await pushAllowed();
    if (mounted) setState(() => allowed = now);
  }

  Future<void> allow() async {
    await enablePush();
    await check();
    // After two refusals the phone no longer shows its own question.
    if (mounted && !allowed) {
      showMessage(context, 'Open phone Settings → Apps → TeamUp → Notifications, and turn them on.');
    }
  }

  @override
  Widget build(BuildContext context) => allowed
      ? const SizedBox.shrink()
      : Card(
          color: const Color(0xFFFFE3AC),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Turn on notifications', style: heading(19)),
                const Text('Get requests, replies and messages right away.'),
                const SizedBox(height: 12),
                AsyncButton(label: 'Allow notifications', onPressed: allow),
              ],
            ),
          ),
        );
}

/// Counts a profile view when a details screen opens. Shows nothing.
class RecordView extends StatefulWidget {
  const RecordView(this.personId, {super.key});

  final String personId;

  @override
  State<RecordView> createState() => _RecordViewState();
}

class _RecordViewState extends State<RecordView> {
  @override
  void initState() {
    super.initState();
    recordView(widget.personId);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
