import 'package:flutter/material.dart';

import '../api.dart';
import '../push.dart';
import '../theme.dart';
import 'chats.dart';
import 'discover.dart';
import 'my_profile.dart';
import 'notifications.dart';
import 'requests.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int tab = 0;

  @override
  void initState() {
    super.initState();
    enablePush();
    touchActivity();
    loadSavedIds();
    loadUnreadNotices();
  }

  void openTab(int index) {
    setState(() => tab = index);
    if (index != 3) loadUnreadNotices();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    // Each tab reloads its data when you open it.
    body: [
      const DiscoverScreen(),
      const RequestsScreen(),
      const ChatsScreen(),
      NotificationsScreen(openTab: openTab),
      const MyProfileScreen(),
    ][tab],
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: openTab,
      destinations: [
        const NavigationDestination(icon: Icon(Icons.explore_outlined), label: 'Discover'),
        const NavigationDestination(icon: Icon(Icons.person_add_outlined), label: 'Requests'),
        const NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: 'Chats'),
        NavigationDestination(
          icon: ValueListenableBuilder(
            valueListenable: unreadNotices,
            builder: (context, count, _) => Badge(
              isLabelVisible: count > 0,
              backgroundColor: pink,
              label: Text('$count'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          label: 'Alerts',
          tooltip: 'Notifications',
        ),
        const NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profile'),
      ],
    ),
  );
}
