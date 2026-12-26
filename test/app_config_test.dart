import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nija/core/config/app_features.dart';

void main() {
  test('in-app version matches pubspec', () {
    final version = RegExp(
      r'^version:\s*(\S+)',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(AppFeatures.appVersion, version);
  });

  testWidgets('every font variant the app uses is bundled', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    final styles =
        <String, (TextStyle Function({FontWeight? fontWeight}), Set<int>)>{
          'inter': (GoogleFonts.inter, <int>{}),
          'robotoMono': (GoogleFonts.robotoMono, <int>{}),
          'jetBrainsMono': (GoogleFonts.jetBrainsMono, <int>{}),
          'notoSansDevanagari': (GoogleFonts.notoSansDevanagari, <int>{}),
        };
    // Theme text styles and the technicalMonospace callers.
    styles['inter']!.$2.addAll(<int>{400, 500});
    styles['jetBrainsMono']!.$2.addAll(<int>{400, 600});

    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final source = entity.readAsStringSync();
      for (final call in RegExp(
        r'GoogleFonts\.(\w+)\(([^;]*);',
      ).allMatches(source)) {
        final family = call.group(1)!;
        if (family == 'interTextTheme') continue;
        expect(styles, contains(family), reason: 'New family in $entity');
        for (final weight in RegExp(
          r'FontWeight\.w(\d+)',
        ).allMatches(call.group(2)!)) {
          styles[family]!.$2.add(int.parse(weight.group(1)!));
        }
      }
    }

    await tester.runAsync(() async {
      for (final (style, weights) in styles.values) {
        expect(weights, isNotEmpty);
        for (final weight in weights) {
          style(fontWeight: FontWeight.values[weight ~/ 100 - 1]);
        }
      }
      // Throws when a variant is missing, because fetching is disabled.
      await GoogleFonts.pendingFonts();
    });
  });
}
