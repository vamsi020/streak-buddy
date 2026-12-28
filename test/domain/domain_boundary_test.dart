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
      greaterThanOrEqualTo(11),
      reason: 'Expected all domain Dart files (including lib/domain/sync/) to be scanned',
    );
    expect(
      dartFiles.any((f) => f.path.contains('sync${Platform.pathSeparator}')),
      isTrue,
      reason: 'Expected lib/domain/sync/ files to be scanned',
    );
    final canonicalPaths = dartFiles
        .map((file) => file.absolute.path)
        .toSet();

    const forbiddenImports = [
      'package:flutter',
      'package:material_ui',
      'package:drift',
      'package:flutter_riverpod',
      'package:go_router',
      'package:flutter_secure_storage',
      'package:supabase',
      'package:supabase_flutter',
      'dart:io',
      'dart:ffi',
      'dart:ui',
    ];

    final directivePattern = RegExp(
      r'''^\s*(import|export|part(?:\s+of)?)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    );

    final violations = <String>[];
    for (final file in dartFiles) {
      final contents = file.readAsStringSync();
      for (final match in directivePattern.allMatches(contents)) {
        final keyword = match.group(1)!;
        final uri = match.group(2)!;
        for (final forbidden in forbiddenImports) {
          if (uri.startsWith(forbidden)) {
            violations.add('${file.path} imports forbidden URI "$uri"');
          }
        }
        if (keyword == 'part' || keyword.startsWith('part of')) {
          if (uri.startsWith('dart:') || uri.startsWith('package:')) {
            violations.add(
              '${file.path} uses "$keyword" with non-relative URI "$uri"',
            );
            continue;
          }
          final resolved = File(
            '${file.parent.path}${Platform.pathSeparator}$uri',
          ).absolute.path;
          if (!canonicalPaths.contains(resolved)) {
            violations.add(
              '${file.path} references unscanned part file "$uri"',
            );
          }
        }
      }
    }

    expect(
      violations,
      isEmpty,
      reason:
          'Pure-Dart boundary violations found:\n${violations.join('\n')}',
    );
  });
}
