import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:money_companion/engine/categorization/category.dart';

/// Every built-in category key the app can assign must exist in the server
/// catalog seeded by the migrations. Six keys were missing (2026-12-01) and
/// every transaction in them was refused on push.
Set<String> _serverCatalogKeys() {
  final keys = <String>{};
  final dir = Directory('../supabase/migrations');
  final jsonKey = RegExp(r'"key":\s*"([a-z_]+)"');
  final valuesKey = RegExp(r"^\s*\('([a-z_]+)',", multiLine: true);
  for (final file in dir.listSync().whereType<File>()) {
    if (!file.path.endsWith('.sql')) continue;
    final sql = file.readAsStringSync();
    final seed = RegExp(r'\$catalog_categories\$\[(.*?)\]\$catalog_categories\$',
            dotAll: true)
        .firstMatch(sql);
    if (seed != null) {
      keys.addAll(jsonKey.allMatches(seed.group(1)!).map((m) => m.group(1)!));
    }
    for (final insert in RegExp(
            r'INSERT INTO (?:public\.)?categories\s*\([^)]*\)\s*VALUES(.*?);',
            caseSensitive: false, dotAll: true)
        .allMatches(sql)) {
      keys.addAll(valuesKey.allMatches(insert.group(1)!).map((m) => m.group(1)!));
    }
  }
  return keys;
}

void main() {
  test('every app category key is in the server catalog', () {
    final server = _serverCatalogKeys();
    expect(server, contains('restaurants'), reason: 'catalog seed not found');
    final missing = [
      for (final c in Categories.all)
        if (!server.contains(c.key)) c.key,
    ];
    expect(missing, isEmpty,
        reason: 'Add these keys to public.categories in a migration: $missing');
  });
}
