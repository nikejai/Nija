import 'dart:io';

import 'vault_storage_adapter.dart';

class FileVaultStorageAdapter implements VaultStorageAdapter {
  const FileVaultStorageAdapter();

  static int _tempCounter = 0;

  @override
  Future<String> read({required String filePath}) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw StateError('Vault file not found at path: $filePath');
    }
    return file.readAsString();
  }

  @override
  Future<void> write({
    required String filePath,
    required String content,
  }) async {
    final file = File(filePath);
    await file.parent.create(recursive: true);
    // Write beside the target, then rename over it, so an interruption cannot
    // leave a half-written vault. The unique name keeps overlapping writes apart.
    final temp = File(
      '$filePath.${DateTime.now().microsecondsSinceEpoch}_${_tempCounter++}.tmp',
    );
    try {
      await temp.writeAsString(content, flush: true);
      await temp.rename(filePath);
    } on PathAccessException {
      // Some platforms grant access to a chosen file but not to its folder.
      await _deleteQuietly(temp);
      await file.writeAsString(content, flush: true);
    } catch (_) {
      await _deleteQuietly(temp);
      rethrow;
    }
    await _deleteStaleTemps(file);
  }

  /// Removes temp files for [file] left behind by a write that was killed.
  Future<void> _deleteStaleTemps(File file) async {
    final prefix = '${file.uri.pathSegments.last}.';
    try {
      await for (final entity in file.parent.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (!name.startsWith(prefix) ||
            !RegExp(r'^\d+_\d+\.tmp$').hasMatch(name.substring(prefix.length))) {
          continue;
        }
        final age = DateTime.now().difference((await entity.stat()).modified);
        if (age > const Duration(hours: 1)) await _deleteQuietly(entity);
      }
    } on FileSystemException {
      // Cleanup is best effort; the vault itself is already saved.
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Best effort.
    }
  }
}
