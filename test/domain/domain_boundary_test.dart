import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lib/domain/ contains only pure-Dart files with zero forbidden imports', () {
    final domainDir = Directory('lib/domain');
    expect(
      domainDir.existsSync(),
      isTrue,
      reason: 'Expected lib/domain directory to exist',
    );

    final dartFiles = domainDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();

    expect(
      dartFiles.length,
      greaterThanOrEqualTo(6),
      reason: 'Expected all domain Dart files to be scanned',
    );

    const forbiddenImports = [
      'package:flutter',
      'package:material_ui',
      'package:drift',
      'package:flutter_riverpod',
      'package:go_router',
      'package:flutter_secure_storage',
      'dart:ui',
    ];

    final importDirectivePattern = RegExp(
      r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    );

    final violations = <String>[];
    for (final file in dartFiles) {
      final contents = file.readAsStringSync();
      for (final match in importDirectivePattern.allMatches(contents)) {
        final uri = match.group(1)!;
        for (final forbidden in forbiddenImports) {
          if (uri.startsWith(forbidden)) {
            violations.add('${file.path} imports forbidden URI "$uri"');
          }
        }
      }
    }

    expect(
      violations,
      isEmpty,
      reason: 'Pure-Dart boundary violations found:\n${violations.join('\n')}',
    );
  });
}
