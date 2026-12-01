import 'package:flutter_test/flutter_test.dart';
import 'package:money_companion/features/settings/profile_photo_sync_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('a download miss (400 with the JSON body as message) is "absent"', () {
    // What storage_client builds for a byte download of a missing object.
    const miss = StorageException(
        '{"statusCode":"404","error":"not_found","message":"Object not found"}',
        statusCode: '400');
    expect(isMissingObject(miss), isTrue);
  });

  test('a decoded not-found is "absent"', () {
    expect(
        isMissingObject(const StorageException('Object not found',
            statusCode: '404', error: 'not_found')),
        isTrue);
  });

  test('other failures are not "absent"', () {
    for (final e in const [
      StorageException(
          '{"statusCode":"403","error":"Unauthorized","message":"jwt expired"}',
          statusCode: '400'),
      StorageException('Bad Request', statusCode: '400'),
      StorageException('boom', statusCode: '500'),
      StorageException('SocketException', statusCode: 'SocketException'),
    ]) {
      expect(isMissingObject(e), isFalse, reason: e.message);
    }
  });
}
