import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../constants.dart';
import '../models.dart';
import '../onboarding.dart';
import '../theme.dart';
import '../widgets.dart';
import 'city_picker.dart';
import 'details.dart';
import 'onboarding.dart';
import 'saved.dart';

class Filters {
  final skills = <String>{};
  String? commitment, roleType, industry;

  int get count =>
      (skills.isEmpty ? 0 : 1) + [commitment, roleType, industry].where((value) => value != null).length;

  void clear() {
    skills.clear();
    commitment = roleType = industry = null;
  }
}

/// Turns a reason code from the database into text.
String reasonText(String code) {
  final split = code.indexOf(':');
  final value = split < 0 ? '' : code.substring(split + 1);
  return switch (split < 0 ? code : code.substring(0, split)) {
    'city' => 'Same city',
    'needs' => 'Needs your $value skills',
    'has' => 'Has the $value skills you need',
    'industry' => 'Both in $value',
    'solo' => 'Both solo founders',
    'time' => value == 'Weekends' ? 'Both free on weekends' : 'Both ${value.toLowerCase()}',
    'start' => switch (value) {
      'Right now' => 'Both ready right now',
      'Just exploring' => 'Both just exploring',
      _ => 'Both starting in 1–3 months',
    },
    _ => value,
  };
}

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  // The chosen city is kept while moving between tabs. Null city = All India.
  static String? cityOwner, chosenCity;

  Profile get me => myProfile.value!;
  final filters = Filters();
  final scroll = ScrollController();
  late bool showStartups = me.isBuilder;

  List<DiscoverItem> items = [];
  List<DiscoverItem> likeMinded = [];
  Startup? myStartup;
  bool loading = false, finished = false, failed = false;
  int nextStart = 0;

  /// Increases on every fresh load, so late answers to old requests are ignored.
  int version = 0;

  @override
  void initState() {
    super.initState();
    if (cityOwner != me.id) {
      cityOwner = me.id;
      chosenCity = me.city == 'Other' ? null : me.city;
    }
    scroll.addListener(() {
      if (scroll.position.extentAfter < 500 && !failed) loadMore();
    });
    reload();
    WidgetsBinding.instance.addPostFrameCallback((_) => askOnce());
  }

  /// Shows the short questions the first time someone opens Discover.
  Future<void> askOnce() async {
    final id = me.id;
    if (me.answeredOnboarding || await skippedQuestions(id) || !mounted) return;
    // Let the page settle first, so the card feels friendly rather than sudden.
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted || myProfile.value?.id != id) return;
    final saved = await askQuestions(context);
    if (!saved) await skipQuestions(id);
    if (!saved || !mounted || myProfile.value == null) return;
    showStartups = me.isBuilder;
    reload();
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> reload() async {
    final current = ++version;
    setState(() {
      items = [];
      likeMinded = [];
      nextStart = 0;
      loading = finished = failed = false;
    });
    try {
      final (top, startup) = await (fetchLikeMinded(chosenCity), fetchMyStartup()).wait;
      if (!mounted || current != version) return;
      setState(() {
        likeMinded = top;
        myStartup = startup;
      });
    } catch (_) {
      if (!mounted || current != version) return;
      setState(() => failed = true);
      return;
    }
    await loadMore();
  }

  Future<void> loadMore() async {
    if (loading || finished) return;
    final current = version;
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final page = await fetchDiscover(
        kind: showStartups ? 'startups' : 'builders',
        city: chosenCity,
        skills: filters.skills,
        commitment: filters.commitment,
        roleType: filters.roleType,
        industry: filters.industry,
        start: nextStart,
      );
      if (!mounted || current != version) return;
      final known = {for (final item in items) item.person.id};
      setState(() {
        items = [...items, ...page.where((item) => !known.contains(item.person.id))];
        nextStart += page.length;
        finished = page.length < 20;
        loading = false;
      });
    } catch (_) {
      if (!mounted || current != version) return;
      setState(() {
        loading = false;
        failed = true;
      });
    }
  }

  Future<void> openFilters() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => FiltersScreen(filters)));
    if (mounted) reload();
  }

  Future<void> pickCity() async {
    final picked = await Navigator.push<CityChoice>(
      context,
      MaterialPageRoute(builder: (_) => CityPickerScreen(chosenCity)),
    );
    if (picked == null || !mounted) return;
    chosenCity = picked.city;
    reload();
  }

  Future<void> open(DiscoverItem item, {required bool asStartup}) async {
    final startup = item.startup;
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => asStartup && startup != null
            ? StartupScreen(startup, item.score)
            : PersonScreen(item.person, score: item.score, myStartup: myStartup),
      ),
    );
    if (changed == true && mounted) reload();
  }

  @override
  Widget build(BuildContext context) {
    final firstElsewhere = chosenCity == null ? -1 : items.indexWhere((item) => !item.inCity);
    return Scaffold(
      body: Column(
        children: [
          DiscoverHeader(
            name: me.name,
            city: chosenCity,
            showStartups: showStartups,
            canSwitch: me.role == 'Both' || me.isSoloFounder,
            filterCount: filters.count,
            onCity: pickCity,
            onSwitch: (value) {
              if (value == showStartups) return;
              showStartups = value;
              reload();
            },
            onFilters: openFilters,
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: reload,
              child: CustomScrollView(
                controller: scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  if (likeMinded.isNotEmpty)
                    SliverToBoxAdapter(
                      child: LikeMindedRow(chosenCity, likeMinded, (item) => open(item, asStartup: true)),
                    ),
                  if (!showStartups && myStartup == null && (finished || items.isNotEmpty))
                    const SliverToBoxAdapter(child: _PostStartupTip()),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    sliver: SliverList.builder(
                      itemCount: items.length,
                      itemBuilder: (context, index) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [if (index == firstElsewhere) const CityDivider(), card(items[index])],
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(child: footer()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget card(DiscoverItem item) {
    final person = item.person;
    final startup = showStartups ? item.startup : null;
    return ItemCard(
      title: startup?.name ?? person.name,
      subtitle: startup?.stage ?? person.commitment,
      badge: person.isSoloFounder ? 'Solo founder' : null,
      reasons: item.reasons.map(reasonText).join(' · '),
      text: startup?.oneLiner ?? person.bio,
      tags: startup?.roles.map((role) => '${role.title} · ${role.roleType}') ?? person.skills.take(5),
      footer: startup == null ? person.city : '${person.name} · ${person.city} · ${person.commitment}',
      score: item.score,
      avatar: Avatar(person.name, person.photoUrl, radius: 28),
      saveButton: startup == null ? SaveButton.builder(person.id) : SaveButton.startup(startup.id),
      onTap: () => open(item, asStartup: showStartups),
    );
  }

  Widget footer() {
    if (failed) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Text('Could not load. Please try again in a moment.'),
            TextButton(onPressed: items.isEmpty ? reload : loadMore, child: const Text('Try again')),
          ],
        ),
      );
    }
    if (finished && items.isEmpty) {
      final things = showStartups ? 'startups' : 'builders';
      return filters.count > 0
          ? EmptyText(
              'Try fewer filters to see more $things.',
              title: 'No match yet',
              action: OutlinedButton(
                onPressed: () {
                  filters.clear();
                  reload();
                },
                child: const Text('Clear filters'),
              ),
            )
          : EmptyText('New $things will appear here. Pull down to refresh.', title: 'No $things yet');
    }
    return finished
        ? const SizedBox(height: 16)
        : const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          );
  }
}

class _PostStartupTip extends StatelessWidget {
  const _PostStartupTip();

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: const Color(0xFFFFE3AC), borderRadius: BorderRadius.circular(18)),
    child: const Row(
      children: [
        Icon(Icons.rocket_launch_outlined, color: night),
        SizedBox(width: 12),
        Expanded(
          child: Text('Post your startup in the Profile tab to contact builders and see skill matches.'),
        ),
      ],
    ),
  );
}

class CityDivider extends StatelessWidget {
  const CityDivider({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text('More from other cities', style: heading(15)),
        ),
        const Expanded(child: Divider()),
      ],
    ),
  );
}

/// Top 5 founders, scrolling sideways.
class LikeMindedRow extends StatelessWidget {
  const LikeMindedRow(this.city, this.items, this.onTap, {super.key});

  final String? city;
  final List<DiscoverItem> items;
  final ValueChanged<DiscoverItem> onTap;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
        child: Text('Like-minded founders in ${city ?? 'India'}', style: heading(19)),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Material(
                  color: colorFor(item.person.name),
                  borderRadius: BorderRadius.circular(20),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onTap(item),
                    child: Container(
                      width: 148,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        children: [
                          Avatar(item.person.name, item.person.photoUrl, radius: 28),
                          const SizedBox(height: 8),
                          Text(
                            item.person.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: heading(17),
                          ),
                          Text(
                            item.startup?.name ?? item.person.city,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: night, fontSize: 13),
                          ),
                          const SizedBox(height: 8),
                          Text('${item.score}% match', style: heading(14)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

class DiscoverHeader extends StatelessWidget {
  const DiscoverHeader({
    super.key,
    required this.name,
    required this.city,
    required this.showStartups,
    required this.canSwitch,
    required this.filterCount,
    required this.onCity,
    required this.onSwitch,
    required this.onFilters,
  });

  final String name;
  final String? city;
  final bool showStartups, canSwitch;
  final int filterCount;
  final ValueChanged<bool> onSwitch;
  final VoidCallback onCity, onFilters;

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: SystemUiOverlayStyle.light,
    child: Container(
      decoration: const BoxDecoration(
        color: night,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hello, ${name.split(' ').first}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: rice, fontSize: 15),
                        ),
                        Text(
                          showStartups ? 'Find a startup to join' : 'Find your builders',
                          style: heading(26, rice),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filled(
                    onPressed: onFilters,
                    tooltip: 'Filters',
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFF255666),
                      foregroundColor: rice,
                      minimumSize: const Size.square(50),
                    ),
                    icon: Badge(
                      isLabelVisible: filterCount > 0,
                      backgroundColor: pink,
                      label: Text('$filterCount'),
                      child: const Icon(Icons.tune),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ActionChip(
                onPressed: onCity,
                tooltip: 'Change city',
                backgroundColor: const Color(0xFF255666),
                side: BorderSide.none,
                label: Text(
                  '📍 ${city ?? 'All India'} ▾',
                  style: const TextStyle(color: rice, fontSize: 14),
                ),
              ),
              if (canSwitch)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: PillSwitch(
                    left: 'Startups',
                    right: 'Builders',
                    leftSelected: showStartups,
                    onChanged: onSwitch,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class ItemCard extends StatelessWidget {
  const ItemCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.text,
    required this.tags,
    required this.footer,
    this.badge,
    required this.score,
    required this.avatar,
    this.reasons = '',
    this.saveButton,
    required this.onTap,
  });

  final String title, subtitle, text, footer, reasons;
  final String? badge;
  final Iterable<String> tags;
  final int score;
  final Widget avatar;
  final Widget? saveButton;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    margin: const EdgeInsets.only(bottom: 16),
    child: InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: colorFor(title),
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: avatar,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: heading(21)),
                      Text(subtitle, style: const TextStyle(color: night, fontSize: 14)),
                      if (badge != null)
                        Container(
                          margin: const EdgeInsets.only(top: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(color: night, borderRadius: BorderRadius.circular(10)),
                          child: Text(badge!, style: const TextStyle(color: rice, fontSize: 12)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: MatchBadge(score),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (reasons.isNotEmpty) ...[
                  Row(
                    children: [
                      const Icon(Icons.auto_awesome, size: 16, color: pink),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          reasons,
                          style: const TextStyle(color: pink, fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                if (text.isNotEmpty) ...[
                  Text(text, maxLines: 3, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 12),
                ],
                if (tags.isNotEmpty) ...[Tags(tags), const SizedBox(height: 12)],
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined, size: 16, color: Color(0xFF4A5D64)),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        footer,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    ?saveButton,
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class FiltersScreen extends StatefulWidget {
  const FiltersScreen(this.filters, {super.key});

  final Filters filters;

  @override
  State<FiltersScreen> createState() => _FiltersScreenState();
}

class _FiltersScreenState extends State<FiltersScreen> {
  @override
  Widget build(BuildContext context) {
    final filters = widget.filters;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Filters'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: rice),
            onPressed: () => setState(filters.clear),
            child: const Text('Clear'),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const SectionTitle('Industry'),
            SinglePicker(
              industryOptions,
              filters.industry,
              (value) => setState(() => filters.industry = value),
              canClear: true,
            ),
            const SectionTitle('Time commitment'),
            SinglePicker(
              commitments,
              filters.commitment,
              (value) => setState(() => filters.commitment = value),
              canClear: true,
            ),
            const SectionTitle('Role type'),
            SinglePicker(
              roleTypes,
              filters.roleType,
              (value) => setState(() => filters.roleType = value),
              canClear: true,
            ),
            const SectionTitle('Skills'),
            TagPicker(skillOptions, filters.skills, () => setState(() {})),
            const SizedBox(height: 24),
            FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Show results')),
          ],
        ),
      ),
    );
  }
}
