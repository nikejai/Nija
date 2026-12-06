import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../../core/platform/nija_browser_bridge.dart';
import 'google_drive_vault_portability.dart';
import 'streaming_vault_container.dart';
import 'vault_portability_base.dart';
import 'vault_portability_model.dart';

class VaultPortabilityAdapterImpl implements VaultPortabilityAdapter {
  const VaultPortabilityAdapterImpl();

  static const _googleDrive = GoogleDriveVaultPortability();
  static const _v2Prefix = '__nija_v2_b64__:';

  @override
  Future<ImportedVaultFile?> importVaultFromLocal() async {
    final file = await nijaPickTextFile('.nija,.json,.txt');
    if (file == null) return null;
    var content = file.content;
    if (content.startsWith(_v2Prefix)) {
      final bytes = Uint8List.fromList(
        base64Decode(content.substring(_v2Prefix.length)),
      );
      content = StreamingVaultContainer.containerBytesToJsonSnapshot(bytes);
    }
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    return ImportedVaultFile(
      storageId: 'web_imported_${timestamp}_${file.name}',
      label: _importLabel(file.name, content),
      content: content,
      sourceDescription: file.name,
    );
  }

  String _importLabel(String fileName, String content) {
    try {
      final decoded = jsonDecode(content);
      if (decoded is Map) {
        final vaultName = decoded['vaultName']?.toString().trim() ?? '';
        if (vaultName.isNotEmpty) return vaultName;
      }
    } catch (_) {
      // Fall back to the selected file name.
    }
    final withoutExtension = fileName.toLowerCase().endsWith('.nija')
        ? fileName.substring(0, fileName.length - 5)
        : fileName;
    final humanized = withoutExtension
        .replaceAll(RegExp(r'[_-]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return humanized.isEmpty ? fileName : humanized;
  }

  @override
  Future<String?> exportVaultToLocal({
    required String suggestedName,
    required String content,
    Future<bool> Function(String destinationPath)? streamWriter,
  }) async {
    try {
      final downloaded = nijaDownloadTextFile(
        fileName: suggestedName,
        content: content,
        mimeType: 'application/json',
      );
      return downloaded ? '__web_download__' : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> backupVaultToCloud({
    required String vaultId,
    required String suggestedName,
    required String content,
    bool forceAccountChooser = true,
    void Function(int bytesSent, int totalBytes)? onProgress,
  }) {
    return _googleDrive.backupVaultToCloud(
      vaultId: vaultId,
      suggestedName: suggestedName,
      content: content,
      forceAccountChooser: forceAccountChooser,
      onProgress: onProgress,
    );
  }

  @override
  Future<bool> backupVaultStreamToCloud({
    required String vaultId,
    required String suggestedName,
    required Stream<List<int>> stream,
    required int lengthBytes,
    String mimeType = 'application/octet-stream',
    Map<String, String>? extraProperties,
    bool forceAccountChooser = false,
    bool allowInteractive = true,
    void Function(int bytesSent, int totalBytes)? onProgress,
  }) {
    return _googleDrive.backupVaultStreamToCloud(
      allowInteractive: allowInteractive,
      vaultId: vaultId,
      suggestedName: suggestedName,
      stream: stream,
      lengthBytes: lengthBytes,
      mimeType: mimeType,
      extraProperties: extraProperties,
      forceAccountChooser: forceAccountChooser,
      onProgress: onProgress,
    );
  }

  @override
  Future<bool> downloadCloudBackupToSink(
    String driveFileId,
    EventSink<List<int>> sink, {
    bool forceAccountChooser = false,
  }) {
    return _googleDrive.downloadCloudBackupToSink(
      driveFileId,
      sink,
      forceAccountChooser: forceAccountChooser,
    );
  }

  @override
  Future<List<CloudVaultBackupFile>> listCloudBackups({
    bool forceAccountChooser = false,
  }) {
    return _googleDrive.listCloudBackups(
      forceAccountChooser: forceAccountChooser,
    );
  }

  @override
  Future<CloudVaultBackupFile> hydrateCloudBackupContent(
    CloudVaultBackupFile listing, {
    bool forceAccountChooser = false,
  }) {
    return _googleDrive.hydrateCloudBackupContent(
      listing,
      forceAccountChooser: forceAccountChooser,
    );
  }

  @override
  Future<CloudVaultBackupFile?> readCloudBackup({
    required String vaultId,
    bool forceAccountChooser = true,
  }) {
    return _googleDrive.readCloudBackup(
      vaultId: vaultId,
      forceAccountChooser: forceAccountChooser,
    );
  }

  @override
  Future<String?> getCloudBackupAccountLabel() {
    return _googleDrive.getCloudBackupAccountLabel();
  }

  @override
  Future<bool> changeCloudBackupAccount() {
    return _googleDrive.changeCloudBackupAccount();
  }

  @override
  Future<bool> ensureCloudBackupAccountSelected({
    bool forceAccountChooser = false,
  }) {
    return _googleDrive.ensureCloudBackupAccountSelected(
      forceAccountChooser: forceAccountChooser,
    );
  }
}
