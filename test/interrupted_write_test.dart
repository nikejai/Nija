import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nija/application/services/default_vault_service.dart';
import 'package:nija/core/config/guardian_profiles.dart';
import 'package:nija/domain/models/vault_payload.dart';
import 'package:nija/domain/models/vault_transfer_result.dart';
import 'package:nija/infrastructure/adapters/file_vault_storage_adapter.dart';
import 'package:nija/infrastructure/adapters/private_vault_store.dart';
import 'package:nija/infrastructure/adapters/secure_crypto_adapter.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('nija_interrupted_');
  });
  tearDown(() => tempDir.delete(recursive: true));

  test('vault exports and saves despite leftover temp files', () async {
    const password = 'StrongPass123';
    final vaultPath = '${tempDir.path}/vault.nija';
    final service = DefaultVaultService(
      storageAdapter: const FileVaultStorageAdapter(),
      cryptoAdapter: SecureCryptoAdapter(),
      privateVaultStore: FilePrivateVaultStore(baseDirectory: tempDir),
    );
    await service.createVault(
      filePath: vaultPath,
      vaultId: 'vault-id',
      vaultName: 'Vault',
      guardianProfileId: GuardianProfiles.owl.id,
      password: password,
      recoveryPhrase:
          'amber anchor apple arrow autumn bamboo beach breeze candle canyon cedar cloud',
    );
    final storeDir = tempDir
        .listSync(recursive: true)
        .whereType<File>()
        .firstWhere((file) => file.path.endsWith('header.json'))
        .parent;
    final fresh = File('${storeDir.path}/document_a.enc.tmp')
      ..writeAsBytesSync([1, 2, 3]);
    final stale = File('${storeDir.path}/document_b.enc.stream.tmp')
      ..writeAsBytesSync([1, 2, 3])
      ..setLastModifiedSync(DateTime.now().subtract(const Duration(days: 1)));

    Future<ExportStatus> export(String name) async =>
        (await service.exportVault(
          vaultId: 'vault-id',
          destinationPath: '${tempDir.path}/$name',
        )).status;

    expect(await export('one.nija'), ExportStatus.exported);
    await service.persistVaultPayload(
      filePath: vaultPath,
      password: password,
      payload: const VaultPayload(
        schemaVersion: 1,
        items: [
          {'id': 'login', 'type': 'Passwords', 'title': 'Kept'},
        ],
        notes: [],
        tags: [],
        settings: {},
        audit: [],
      ),
    );
    expect(await export('two.nija'), ExportStatus.exported);

    expect(stale.existsSync(), isFalse, reason: 'stale temp is cleaned up');
    expect(fresh.existsSync(), isTrue, reason: 'may be a running write');
  });

  test('section writes replace existing content and leave no temp', () async {
    final store = FilePrivateVaultStore(baseDirectory: tempDir);
    await store.writeSection('v', 'a.enc', Uint8List.fromList([1]));
    await store.writeSection('v', 'a.enc', Uint8List.fromList([2, 2]));
    expect(await store.readSection('v', 'a.enc'), [2, 2]);
    await store.writeSectionStream('v', 'a.enc', Stream.value([3, 3, 3]));
    expect(await store.readSection('v', 'a.enc'), [3, 3, 3]);
    expect(Directory('${tempDir.path}/vaults/v').listSync(), hasLength(1));

    await expectLater(
      store.writeSectionStream('v', 'a.enc', Stream.error(StateError('cut'))),
      throwsStateError,
    );
    expect(await store.readSection('v', 'a.enc'), [3, 3, 3]);
  });

  test('snapshot writes overlap safely and clear only stale temps', () async {
    const adapter = FileVaultStorageAdapter();
    final path = '${tempDir.path}/vault.nija';
    final stale = File('$path.1_0.tmp')
      ..writeAsStringSync('old')
      ..setLastModifiedSync(DateTime.now().subtract(const Duration(days: 1)));
    final unrelated = File('$path.notes.tmp')
      ..writeAsStringSync('mine')
      ..setLastModifiedSync(DateTime.now().subtract(const Duration(days: 1)));

    final contents = List.generate(8, (i) => '$i' * 200000);
    await Future.wait(
      contents.map((c) => adapter.write(filePath: path, content: c)),
    );

    expect(contents, contains(await adapter.read(filePath: path)));
    expect(stale.existsSync(), isFalse);
    expect(unrelated.existsSync(), isTrue);
    expect(tempDir.listSync(), hasLength(2));
  });

  test(
    'snapshot write falls back when the folder is not writable',
    () async {
      const adapter = FileVaultStorageAdapter();
      final dir = Directory('${tempDir.path}/locked')..createSync();
      final path = '${dir.path}/vault.nija';
      await adapter.write(filePath: path, content: 'old');
      Process.runSync('chmod', ['555', dir.path]);
      try {
        await adapter.write(filePath: path, content: 'new');
        expect(await adapter.read(filePath: path), 'new');
      } finally {
        Process.runSync('chmod', ['755', dir.path]);
      }
    },
    skip: Platform.isWindows,
  );
}
