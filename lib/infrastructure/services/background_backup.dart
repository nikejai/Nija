import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../../application/services/automated_backup_service.dart';
import '../../core/config/app_features.dart';
import '../../core/entitlements/entitlement_cache.dart';
import '../../application/services/default_vault_service.dart';
import '../../domain/models/vault_file.dart';
import '../../domain/models/vault_transfer_result.dart';
import '../adapters/file_vault_storage_adapter.dart';
import '../adapters/google_drive_vault_portability.dart';
import '../adapters/private_vault_store.dart';
import '../adapters/secure_crypto_adapter.dart';

/// Shared SharedPreferences keys. The foreground shell and the background job
/// both read these, so they must stay in sync.
class BackgroundBackupKeys {
  BackgroundBackupKeys._();

  static const cloudEnabled = 'nija_pref_cloud_backup_enabled_v1';
  static const cloudWifiOnly = 'nija_pref_cloud_backup_wifi_only_v1';
  static const cloudLastAt = 'nija_pref_cloud_backup_last_at_v1';
  static const cloudRevision = 'nija_pref_cloud_backup_revision_v1';
  static const cloudVersionId = 'nija_pref_cloud_backup_version_id_v1';
  static const cloudUpdatedAt = 'nija_pref_cloud_backup_updated_at_v1';
  static const cloudNeedsSignIn = 'nija_pref_cloud_backup_needs_sign_in_v1';
  static const automatedEnabled = 'nija_pref_automated_backup_enabled_v1';
  static const automatedHour = 'nija_pref_automated_backup_hour_v1';
  static const automatedMinute = 'nija_pref_automated_backup_minute_v1';
  static const localLastAt = 'nija_pref_local_backup_last_at_v1';
  static const activeVaultFilePath = 'nija_pref_active_vault_file_path_v1';
  static const activeVaultId = 'nija_pref_active_vault_id_v1';
  static const deviceId = 'nija_device_id_v1';
}

const String cloudBackupUniqueName = 'nija_daily_cloud_backup';
const String cloudBackupTaskName = 'nija.dailyCloudBackup';
const String localSnapshotUniqueName = 'nija_daily_local_snapshot';
const String localSnapshotTaskName = 'nija.dailyLocalSnapshot';
const String _notificationChannelId = 'nija_cloud_backup';
const String _notificationChannelName = 'Cloud backup';
const int _signInNotificationId = 4101;

/// Entry point the OS calls when the scheduled backup is due. Runs in a
/// headless Flutter engine, with no UI and no unlocked vault session.
@pragma('vm:entry-point')
void backgroundBackupDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    switch (taskName) {
      case cloudBackupTaskName:
        return runScheduledCloudBackup();
      case localSnapshotTaskName:
        return runScheduledLocalSnapshot();
      default:
        return true;
    }
  });
}

/// Uploads the encrypted vault container to Google Drive if today's backup is
/// still due. Returns false only for failures worth retrying with backoff.
Future<bool> runScheduledCloudBackup({DateTime? now}) async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  if (!(prefs.getBool(BackgroundBackupKeys.cloudEnabled) ?? false)) {
    return true;
  }

  final filePath =
      prefs.getString(BackgroundBackupKeys.activeVaultFilePath)?.trim() ??
      '';
  final savedVaultId =
      prefs.getString(BackgroundBackupKeys.activeVaultId)?.trim() ?? '';
  final deviceId =
      prefs.getString(BackgroundBackupKeys.deviceId)?.trim() ?? '';
  // Nothing has been unlocked on this device yet, so there is nothing to back up.
  if (filePath.isEmpty || savedVaultId.isEmpty || deviceId.isEmpty) {
    return true;
  }

  final hour = prefs.getInt(BackgroundBackupKeys.automatedHour) ?? 0;
  final minute = prefs.getInt(BackgroundBackupKeys.automatedMinute) ?? 0;
  final lastAtMs = prefs.getInt(BackgroundBackupKeys.cloudLastAt) ?? 0;
  final lastAt = lastAtMs > 0
      ? DateTime.fromMillisecondsSinceEpoch(lastAtMs)
      : null;
  if (!AutomatedBackupService.isBackupDueAtTime(lastAt, hour, minute, now)) {
    return true;
  }

  final vaultService = await _backgroundVaultService(deviceId);

  final tempDir = await getTemporaryDirectory();
  final stampMs = DateTime.now().millisecondsSinceEpoch;
  final tempFile = File('${tempDir.path}/scheduled_backup_$stampMs.nija');
  try {
    final header = await vaultService.readVaultHeader(filePath: filePath);
    final vaultId = header.vaultId.trim().isNotEmpty
        ? header.vaultId.trim()
        : savedVaultId;
    final exported = await vaultService.exportVault(
      vaultId: vaultId,
      destinationPath: tempFile.path,
    );
    if (exported.status != ExportStatus.exported) return false;

    final uploaded = await const GoogleDriveVaultPortability()
        .backupVaultStreamToCloud(
          vaultId: vaultId,
          suggestedName: 'backup_$stampMs.nija',
          stream: tempFile.openRead(),
          lengthBytes: await tempFile.length(),
          extraProperties: <String, String>{
            'revision': '${header.revision}',
            'vaultVersionId': header.vaultVersionId,
            'updatedAt': header.updatedAt,
          },
          // Never open a sign-in window from a background job.
          allowInteractive: false,
        );

    if (!uploaded) {
      // Google needs the user to sign in again. Record it for the next app open.
      await prefs.setBool(BackgroundBackupKeys.cloudNeedsSignIn, true);
      await _showSignInNotification();
      return true;
    }

    await _recordSuccessfulBackup(prefs, header);
    return true;
  } catch (error) {
    debugPrint('Scheduled cloud backup failed: $error');
    return false;
  } finally {
    if (await tempFile.exists()) {
      await tempFile.delete();
    }
  }
}

/// Writes today's rolling local snapshot if it is still due. Local snapshots
/// need no network, so this runs independently of the cloud upload job.
Future<bool> runScheduledLocalSnapshot({DateTime? now}) async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  if (!(prefs.getBool(BackgroundBackupKeys.automatedEnabled) ?? true)) {
    return true;
  }
  if (!await _automatedBackupEntitled()) return true;

  final filePath =
      prefs.getString(BackgroundBackupKeys.activeVaultFilePath)?.trim() ?? '';
  final vaultId =
      prefs.getString(BackgroundBackupKeys.activeVaultId)?.trim() ?? '';
  final deviceId = prefs.getString(BackgroundBackupKeys.deviceId)?.trim() ?? '';
  if (filePath.isEmpty || vaultId.isEmpty || deviceId.isEmpty) return true;

  final hour = prefs.getInt(BackgroundBackupKeys.automatedHour) ?? 0;
  final minute = prefs.getInt(BackgroundBackupKeys.automatedMinute) ?? 0;
  final lastAtMs = prefs.getInt(BackgroundBackupKeys.localLastAt) ?? 0;
  final lastAt = lastAtMs > 0
      ? DateTime.fromMillisecondsSinceEpoch(lastAtMs)
      : null;
  if (!AutomatedBackupService.isBackupDueAtTime(lastAt, hour, minute, now)) {
    return true;
  }

  try {
    final vaultService = await _backgroundVaultService(deviceId);
    final header = await vaultService.readVaultHeader(filePath: filePath);
    final exportId = header.vaultId.trim().isNotEmpty
        ? header.vaultId.trim()
        : vaultId;
    final snapshot = await AutomatedBackupService()
        .createLocalSnapshotFromFileWriter(
          // Same key the Settings screen uses to list snapshots.
          vaultId: vaultId,
          timestamp: DateTime.now(),
          writeToFile: (destinationPath) async {
            final result = await vaultService.exportVault(
              vaultId: exportId,
              destinationPath: destinationPath,
            );
            return result.status == ExportStatus.exported;
          },
        );
    if (snapshot == null) return false;
    await prefs.setInt(
      BackgroundBackupKeys.localLastAt,
      DateTime.now().millisecondsSinceEpoch,
    );
    return true;
  } catch (error) {
    debugPrint('Scheduled local snapshot failed: $error');
    return false;
  }
}

/// Automated backups are a paid feature: a paid build or a verified purchase.
Future<bool> _automatedBackupEntitled() async {
  if (AppFeatures.supportsAutomatedBackup) return true;
  final state = await SecureEntitlementCache().read();
  return state.expandedVaultStorage;
}

Future<DefaultVaultService> _backgroundVaultService(String deviceId) async {
  final docsDir = await getApplicationDocumentsDirectory();
  return DefaultVaultService(
    storageAdapter: const FileVaultStorageAdapter(),
    cryptoAdapter: SecureCryptoAdapter(),
    privateVaultStore: FilePrivateVaultStore(baseDirectory: docsDir),
    deviceId: deviceId,
  );
}

Future<void> _recordSuccessfulBackup(
  SharedPreferences prefs,
  VaultFile header,
) async {
  await prefs.setInt(
    BackgroundBackupKeys.cloudLastAt,
    DateTime.now().millisecondsSinceEpoch,
  );
  await prefs.setInt(BackgroundBackupKeys.cloudRevision, header.revision);
  await prefs.setString(
    BackgroundBackupKeys.cloudVersionId,
    header.vaultVersionId,
  );
  await prefs.setString(
    BackgroundBackupKeys.cloudUpdatedAt,
    header.updatedAt,
  );
  await prefs.setBool(BackgroundBackupKeys.cloudNeedsSignIn, false);
}

FlutterLocalNotificationsPlugin _notifications() =>
    FlutterLocalNotificationsPlugin();

const InitializationSettings _notificationSettings = InitializationSettings(
  android: AndroidInitializationSettings('@mipmap/ic_launcher'),
);

Future<void> _showSignInNotification() async {
  try {
    final plugin = _notifications();
    await plugin.initialize(_notificationSettings);
    await plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            _notificationChannelId,
            _notificationChannelName,
            importance: Importance.high,
          ),
        );
    await plugin.show(
      _signInNotificationId,
      'Cloud backup paused',
      'Open Nija and sign in to Google Drive to resume automatic backups.',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _notificationChannelId,
          _notificationChannelName,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  } catch (error) {
    debugPrint('Could not show cloud backup notification: $error');
  }
}

/// Schedules the daily cloud backup with WorkManager. Android only for now.
/// iOS and web keep the foreground catch-up behaviour.
class BackgroundBackupScheduler {
  BackgroundBackupScheduler._();

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> initialize() async {
    if (!isSupported) return;
    try {
      await Workmanager().initialize(backgroundBackupDispatcher);
    } catch (error) {
      debugPrint('WorkManager initialize failed: $error');
    }
  }

  /// Registers (or cancels) the daily jobs. WorkManager runs them when their
  /// constraints are met, even if the app is closed. The cloud job waits for a
  /// network (unmetered when [wifiOnly]); the local snapshot job needs none.
  static Future<void> sync({
    required bool cloudEnabled,
    required bool localEnabled,
    required int hour,
    required int minute,
    required bool wifiOnly,
  }) async {
    if (!isSupported) return;
    final initialDelay = AutomatedBackupService.durationUntilNextScheduledTime(
      hour,
      minute,
    );
    await _syncTask(
      enabled: cloudEnabled,
      uniqueName: cloudBackupUniqueName,
      taskName: cloudBackupTaskName,
      initialDelay: initialDelay,
      constraints: Constraints(
        networkType: wifiOnly ? NetworkType.unmetered : NetworkType.connected,
      ),
    );
    await _syncTask(
      enabled: localEnabled,
      uniqueName: localSnapshotUniqueName,
      taskName: localSnapshotTaskName,
      initialDelay: initialDelay,
      constraints: Constraints(requiresStorageNotLow: true),
    );
  }

  static Future<void> _syncTask({
    required bool enabled,
    required String uniqueName,
    required String taskName,
    required Duration initialDelay,
    required Constraints constraints,
  }) async {
    try {
      if (!enabled) {
        await Workmanager().cancelByUniqueName(uniqueName);
        return;
      }
      await Workmanager().registerPeriodicTask(
        uniqueName,
        taskName,
        frequency: const Duration(hours: 24),
        initialDelay: initialDelay,
        constraints: constraints,
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(minutes: 30),
      );
    } catch (error) {
      debugPrint('Could not schedule $taskName: $error');
    }
  }

  /// Android 13+ requires runtime permission before the sign-in alert can show.
  static Future<void> requestNotificationPermission() async {
    if (!isSupported) return;
    try {
      final plugin = _notifications();
      await plugin.initialize(_notificationSettings);
      await plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
    } catch (error) {
      debugPrint('Notification permission request failed: $error');
    }
  }

  /// Saves which vault the background job should back up.
  static Future<void> rememberActiveVault({
    required String filePath,
    required String vaultId,
  }) async {
    if (!isSupported) return;
    if (filePath.trim().isEmpty || vaultId.trim().isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        BackgroundBackupKeys.activeVaultFilePath,
        filePath,
      );
      await prefs.setString(BackgroundBackupKeys.activeVaultId, vaultId);
    } catch (_) {}
  }
}
