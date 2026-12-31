import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:connected_notebook/features/backup/services/cloud_sync_service.dart';
import 'package:connected_notebook/features/backup/services/markdown_backup_utils.dart';

/// The Drive restore path must not accept a legacy v1 archive implicitly: the
/// cloud wrapper forwards the consent flag to the shared backup primitives so
/// the UI can gate the downgrade.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final service = CloudSyncService(pbkdf2Iterations: 2000);
  final plainZip = utf8.encode('drive zip payload');
  const password = 'BulutParola1!';

  test('v2 payload round-trips through the cloud wrapper without consent', () async {
    final payload = await service.encryptBackupPayload(plainZip, password);

    final decrypted = await service.decryptBackupPayload(payload, password);

    expect(decrypted, equals(plainZip));
  });

  test('v1 payload is rejected by the cloud wrapper without consent', () async {
    final legacyPayload = CloudSyncService.createLegacyV1PayloadForTest(
      plainZip,
      password,
    );

    await expectLater(
      service.decryptBackupPayload(legacyPayload, password),
      throwsA(
        isA<LegacyBackupFormatException>()
            .having((e) => e.consentRequired, 'consentRequired', isTrue),
      ),
    );
  });

  test('v1 payload restores through the cloud wrapper after consent', () async {
    final legacyPayload = CloudSyncService.createLegacyV1PayloadForTest(
      plainZip,
      password,
    );

    final decrypted = await service.decryptBackupPayload(
      legacyPayload,
      password,
      allowLegacyV1: true,
    );

    expect(decrypted, equals(plainZip));
  });

  test('cloud wrapper honours the retirement date', () async {
    final legacyPayload = CloudSyncService.createLegacyV1PayloadForTest(
      plainZip,
      password,
    );
    final afterRetirement =
        MarkdownBackupUtils.legacyV1RetirementDate.add(const Duration(days: 1));

    await expectLater(
      service.decryptBackupPayload(
        legacyPayload,
        password,
        allowLegacyV1: true,
        now: afterRetirement,
      ),
      throwsA(
        isA<LegacyBackupFormatException>()
            .having((e) => e.consentRequired, 'consentRequired', isFalse),
      ),
    );
  });
}
