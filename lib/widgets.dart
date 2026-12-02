import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'theme.dart';

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

void showError(BuildContext context, Object error) {
  showMessage(context, switch (error) {
    AuthException(:final message) => message,
    PostgrestException(:final message) => message,
    StorageException(:final message) => message,
    _ => 'Something went wrong. Please check your internet and try again.',
  });
}

Future<bool> confirm(BuildContext context, String title, String text, String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

/// Full-width button that shows a spinner and reports errors while it works.
class AsyncButton extends StatefulWidget {
  const AsyncButton({super.key, required this.label, required this.onPressed});

  final String label;
  final Future<void> Function() onPressed;

  @override
  State<AsyncButton> createState() => _AsyncButtonState();
}

class _AsyncButtonState extends State<AsyncButton> {
  bool busy = false;

  Future<void> run() async {
    setState(() => busy = true);
    try {
      await widget.onPressed();
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy ? null : run,
    child: busy
        ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
        : Text(widget.label),
  );
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, this.photoUrl, {super.key, this.radius = 24});

  final String name;
  final String? photoUrl;
  final double radius;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: radius,
    backgroundColor: colorFor(name),
    foregroundImage: photoUrl == null ? null : NetworkImage(photoUrl!),
    child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(), style: heading(radius * .85)),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

/// Pick one option. Tapping the selected one clears it when [canClear] is true.
class SinglePicker extends StatelessWidget {
  const SinglePicker(this.options, this.selected, this.onChanged, {super.key, this.canClear = false});

  final List<String> options;
  final String? selected;
  final ValueChanged<String?> onChanged;
  final bool canClear;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final option in options)
        ChoiceChip(
          label: Text(option),
          selected: option == selected,
          onSelected: (on) {
            if (on) {
              onChanged(option);
            } else if (canClear) {
              onChanged(null);
            }
          },
        ),
    ],
  );
}

/// Pick many options. Edits [selected] directly, then calls [onChanged].
class TagPicker extends StatelessWidget {
  const TagPicker(this.options, this.selected, this.onChanged, {super.key});

  final List<String> options;
  final Set<String> selected;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final option in options)
        FilterChip(
          label: Text(option),
          selected: selected.contains(option),
          onSelected: (on) {
            on ? selected.add(option) : selected.remove(option);
            onChanged();
          },
        ),
    ],
  );
}

/// Read-only tags.
class Tags extends StatelessWidget {
  const Tags(this.tags, {super.key});

  final Iterable<String> tags;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final tag in tags)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.secondaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(tag, style: Theme.of(context).textTheme.bodySmall),
        ),
    ],
  );
}

class MatchBadge extends StatelessWidget {
  const MatchBadge(this.score, {super.key});

  final int score;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$score percent match',
    excludeSemantics: true,
    child: SizedBox.square(
      dimension: 54,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.square(
            dimension: 48,
            child: CircularProgressIndicator(
              value: score / 100,
              strokeWidth: 5,
              strokeCap: StrokeCap.round,
              color: pink,
              backgroundColor: mist,
            ),
          ),
          Text('$score%', style: heading(14)),
        ],
      ),
    ),
  );
}

/// Loads data, with spinner, error + retry, and pull-to-refresh.
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder});

  final Future<T> Function() load;
  final List<Widget> Function(BuildContext context, T data, VoidCallback reload) builder;

  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  late Future<T> future = widget.load();

  Future<void> reload() async {
    if (!mounted) return;
    final next = widget.load();
    setState(() => future = next);
    try {
      await next;
    } catch (_) {
      // FutureBuilder below shows the error.
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load. Please check your internet.'),
              TextButton(onPressed: reload, child: const Text('Try again')),
            ],
          ),
        );
      }
      return RefreshIndicator(
        onRefresh: reload,
        child: ListView(
          padding: const EdgeInsets.all(16),
          physics: const AlwaysScrollableScrollPhysics(),
          children: widget.builder(context, snapshot.data as T, reload),
        ),
      );
    },
  );
}

class EmptyText extends StatelessWidget {
  const EmptyText(this.text, {super.key, this.title, this.action});

  final String text;
  final String? title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Column(
      children: [
        Image.asset('assets/images/empty.png', width: 280, excludeFromSemantics: true),
        const SizedBox(height: 16),
        if (title != null) ...[
          Text(title!, textAlign: TextAlign.center, style: heading(24)),
          const SizedBox(height: 6),
        ],
        Text(text, textAlign: TextAlign.center),
        if (action != null) ...[const SizedBox(height: 16), action!],
      ],
    ),
  );
}

/// Big tap-to-select card.
class AnswerCard extends StatelessWidget {
  const AnswerCard({
    super.key,
    required this.title,
    required this.icon,
    this.text,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String? text;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected ? const Color(0xFFFFE3AC) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: selected ? gold : const Color(0xFFDCE6E8), width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: selected ? gold : mist,
                  child: Icon(icon, color: night),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: heading(18)),
                      if (text != null) Text(text!),
                    ],
                  ),
                ),
                if (selected) const Icon(Icons.check_circle, color: night),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Two-way switch with a gold selected side.
class PillSwitch extends StatelessWidget {
  const PillSwitch({
    super.key,
    required this.left,
    required this.right,
    required this.leftSelected,
    required this.onChanged,
    this.background = const Color(0xFF255666),
    this.textColor = rice,
  });

  final String left, right;
  final bool leftSelected;
  final ValueChanged<bool> onChanged;
  final Color background, textColor;

  Widget side(String label, bool value) {
    final selected = leftSelected == value;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? gold : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => onChanged(value),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: heading(17, selected ? night : textColor),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(18)),
    child: Row(children: [side(left, true), side(right, false)]),
  );
}
