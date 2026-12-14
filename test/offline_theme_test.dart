import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zenit/core/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('both themes select the bundled font families', () {
    for (final theme in [AppTheme.premiumLight, AppTheme.premiumDark]) {
      expect(theme.textTheme.bodyMedium?.fontFamily, 'Inter');
      expect(theme.textTheme.headlineLarge?.fontFamily, 'Outfit');
      expect(theme.textTheme.displayLarge?.fontFamily, 'Outfit');
    }
  });

  test(
    'both families include their local font weights and OFL licenses',
    () async {
      final manifest =
          jsonDecode(await rootBundle.loadString('FontManifest.json'))
              as List<dynamic>;
      for (final family in ['Inter', 'Outfit']) {
        final entry = manifest.cast<Map<String, dynamic>>().singleWhere(
          (font) => font['family'] == family,
        );
        final fonts = (entry['fonts'] as List<dynamic>)
            .cast<Map<String, dynamic>>();
        expect(
          fonts.map((font) => font['weight'] ?? 400),
          unorderedEquals([400, 500, 600, 700]),
        );
        for (final font in fonts) {
          final bytes = await rootBundle.load(font['asset'] as String);
          expect(
            bytes.getUint32(0),
            0x00010000,
            reason: font['asset'] as String,
          );
        }
        final license = await rootBundle.loadString(
          'assets/fonts/$family-OFL.txt',
        );
        expect(license, contains('SIL OPEN FONT LICENSE'));
      }
    },
  );
}
