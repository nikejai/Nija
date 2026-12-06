import 'package:flutter_test/flutter_test.dart';
import 'package:nija/infrastructure/services/background_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('runScheduledLocalSnapshot', () {
    test('does nothing when automated backup is switched off', () async {
      SharedPreferences.setMockInitialValues({
        BackgroundBackupKeys.automatedEnabled: false,
        BackgroundBackupKeys.activeVaultFilePath: '/tmp/v.nija',
        BackgroundBackupKeys.activeVaultId: 'vault-1',
        BackgroundBackupKeys.deviceId: 'device-1',
      });

      expect(await runScheduledLocalSnapshot(), isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(BackgroundBackupKeys.localLastAt), isNull);
    });

    test('does nothing for users without the paid feature', () async {
      // Free build with no cached purchase: secure storage is unavailable in
      // tests, which the job treats as "not entitled".
      SharedPreferences.setMockInitialValues({
        BackgroundBackupKeys.activeVaultFilePath: '/tmp/v.nija',
        BackgroundBackupKeys.activeVaultId: 'vault-1',
        BackgroundBackupKeys.deviceId: 'device-1',
      });

      expect(await runScheduledLocalSnapshot(), isTrue);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(BackgroundBackupKeys.localLastAt), isNull);
    });

    test('does nothing when no vault has been remembered yet', () async {
      SharedPreferences.setMockInitialValues({});

      expect(await runScheduledLocalSnapshot(), isTrue);
    });
  });
}
