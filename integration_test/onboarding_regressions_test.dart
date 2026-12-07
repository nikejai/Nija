import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nija/application/services/default_vault_service.dart';
import 'package:nija/domain/models/vault_reference.dart';
import 'package:nija/features/onboarding/presentation/onboarding_flow.dart';
import 'package:nija/infrastructure/adapters/in_memory_vault_storage_adapter.dart';
import 'package:nija/infrastructure/adapters/prototype_crypto_adapter.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('unlock shows wrong password message after vault exists', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingFlow(
          languageMode: 'en',
          onLanguageModeChanged: (_) {},
          vaultService: DefaultVaultService(
            storageAdapter: InMemoryVaultStorageAdapter(),
            cryptoAdapter: PrototypeCryptoAdapter(),
          ),
          vaultFilePath: 'integration-regression.nija',
          firstInstallWalkthroughCompletedOverride: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _goToUnlockScreen(tester);
    await tester.enterText(find.byType(TextField).first, 'WrongPass123');
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.text('Wrong vault password.'), findsOneWidget);
  });

  testWidgets('known vault selection opens a page before the unlock flow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingFlow(
          languageMode: 'en',
          onLanguageModeChanged: (_) {},
          vaultService: DefaultVaultService(
            storageAdapter: InMemoryVaultStorageAdapter(),
            cryptoAdapter: PrototypeCryptoAdapter(),
          ),
          vaultFilePath: 'integration-regression.nija',
          firstInstallWalkthroughCompletedOverride: true,
          initialKnownVaults: [
            VaultReference(
              id: 'v1.nija',
              label: 'Vault 1',
              addedAtEpochMs: 1,
            ),
            VaultReference(
              id: 'v2.nija',
              label: 'Vault 2',
              addedAtEpochMs: 2,
            ),
            VaultReference(
              id: 'v3.nija',
              label: 'Vault 3',
              addedAtEpochMs: 3,
            ),
            VaultReference(
              id: 'v4.nija',
              label: 'Vault 4',
              addedAtEpochMs: 4,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const ValueKey('entry-recent-vaults-view-all')),
    );
    await tester.tap(
      find.byKey(const ValueKey('entry-recent-vaults-view-all')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('known-vault-selection-screen')),
      findsOneWidget,
    );
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('Select different vault file'), findsOneWidget);
  });
}

Future<void> _goToUnlockScreen(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Create vault'));
  await tester.tap(find.text('Create vault'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextField, 'Master password'),
    'StrongPass123',
  );
  await tester.enterText(
    find.widgetWithText(TextField, 'Confirm password'),
    'StrongPass123',
  );
  await tester.pumpAndSettle();
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
  await tester.drag(find.byType(ListView).last, const Offset(0, -350));
  await tester.pumpAndSettle();
  final createEncryptedVaultButton = find.byKey(
    const ValueKey('create-encrypted-vault-button'),
  );
  await tester.ensureVisible(createEncryptedVaultButton);
  await tester.tap(createEncryptedVaultButton);
  await tester.pumpAndSettle();
  await tester.tap(find.text('I saved my phrase'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Open vault'));
  await tester.pumpAndSettle();
  if (find.text('Enable biometric unlock?').evaluate().isNotEmpty) {
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
  }
  if (find.byTooltip('Lock vault').evaluate().isNotEmpty) {
    await tester.tap(find.byTooltip('Lock vault'));
    await tester.pumpAndSettle();
  } else if (find.text('Lock vault').evaluate().isNotEmpty) {
    await tester.tap(find.text('Lock vault'));
    await tester.pumpAndSettle();
  }
  final knownCard = find.byKey(
    const ValueKey('known-vault-card-integration-regression.nija'),
  );
  if (knownCard.evaluate().isNotEmpty) {
    await tester.tap(knownCard);
    await tester.pumpAndSettle();
  }
  expect(find.text('Unlock vault'), findsOneWidget);
}
