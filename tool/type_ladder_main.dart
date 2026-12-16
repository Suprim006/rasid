// Debug-only screenshot target for the variable-weight gate:
// flutter build apk --debug -t tool/type_ladder_main.dart
import 'package:flutter/material.dart';
import 'package:rasid/ui/design/licenses.dart';
import 'package:rasid/ui/design/type.dart';
import 'package:rasid/ui/theme.dart';

void main() {
  registerFontLicenses();
  runApp(
    MaterialApp(
      theme: rasidTheme(Brightness.light),
      home: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(pagePadding),
            children: [
              for (final w in <double>[400, 500, 600, 700, 800]) ...[
                Text(
                  'Rasid ${w.toInt()}  Rs 1,50,000',
                  style: rs(24, w, numbers: true),
                ),
                Text('डेमो किराना पसल Rs 1,50,000', style: rs(24, w)),
                const SizedBox(height: 12),
              ],
              Text('Rs 38,828', style: RasidText.theme().displayLarge),
            ],
          ),
        ),
      ),
    ),
  );
}
