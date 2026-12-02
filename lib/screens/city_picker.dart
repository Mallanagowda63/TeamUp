import 'package:flutter/material.dart';

import '../constants.dart';
import '../theme.dart';

/// What was picked. A null city means All India.
class CityChoice {
  const CityChoice(this.city);

  final String? city;
}

class CityPickerScreen extends StatefulWidget {
  const CityPickerScreen(this.selected, {super.key});

  final String? selected;

  @override
  State<CityPickerScreen> createState() => _CityPickerScreenState();
}

class _CityPickerScreenState extends State<CityPickerScreen> {
  String search = '';

  Widget tile(String label, String? city, IconData icon) => ListTile(
    leading: Icon(icon, color: night),
    title: Text(label),
    trailing: widget.selected == city ? const Icon(Icons.check_circle, color: pink) : null,
    onTap: () => Navigator.pop(context, CityChoice(city)),
  );

  @override
  Widget build(BuildContext context) {
    final text = search.trim().toLowerCase();
    final found = [
      for (final city in cities)
        if (city != 'Other' && city.toLowerCase().contains(text)) city,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Choose city')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                onChanged: (value) => setState(() => search = value),
                decoration: const InputDecoration(hintText: 'Search city', prefixIcon: Icon(Icons.search)),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  if ('all india'.contains(text)) tile('All India', null, Icons.public),
                  for (final city in found) tile(city, city, Icons.location_on_outlined),
                  if (found.isEmpty && !'all india'.contains(text))
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No city found.', textAlign: TextAlign.center),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
