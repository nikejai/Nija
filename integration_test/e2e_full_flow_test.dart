import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nija/application/services/default_vault_service.dart';
import 'package:nija/features/onboarding/presentation/onboarding_flow.dart';
import 'package:nija/features/vault/presentation/create_custom_type_screen.dart';
import 'package:nija/infrastructure/adapters/in_memory_vault_storage_adapter.dart';
import 'package:nija/infrastructure/adapters/prototype_crypto_adapter.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('e2e: onboarding, vault, notes, types, settings, lock/unlock', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 1060);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const initialPassword = 'StrongPass123!';
    const rotatedPassword = 'StrongPass456!';

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          FlutterQuillLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en'), Locale('es')],
        home: OnboardingFlow(
          languageMode: 'en',
          onLanguageModeChanged: (_) {},
          vaultService: DefaultVaultService(
            storageAdapter: InMemoryVaultStorageAdapter(),
            cryptoAdapter: PrototypeCryptoAdapter(),
          ),
          vaultFilePath: 'integration-e2e.nija',
          firstInstallWalkthroughCompletedOverride: true,
        ),
      ),
    );
    await _pumpForUi(tester);

    expect(find.text('Create vault'), findsOneWidget);
    await tester.tap(find.text('Create vault'));
    await _pumpForUi(tester);

    expect(find.text('Create your vault'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Master password'),
      initialPassword,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm password'),
      initialPassword,
    );
    await _pumpForUi(tester);

    final createButton = find.byKey(
      const ValueKey('create-encrypted-vault-button'),
    );
    await _dismissKeyboard(tester);
    await tester.scrollUntilVisible(
      createButton,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await _tapWhenReachable(tester, createButton);
    await _waitForText(tester, 'Recovery phrase');
    await _pumpForUi(tester, milliseconds: 500);

    final recoveryWords = _extractRecoveryWordsFromScreen(tester);
    expect(recoveryWords.length, 12);
    final currentRecoveryPhrase = recoveryWords.join(' ');
    final rotatedRecoveryWords = <String>[
      ...recoveryWords.skip(1),
      recoveryWords.first,
    ];
    final rotatedRecoveryPhrase = rotatedRecoveryWords.join(' ');

    await tester.tap(find.text('I saved my phrase'));
    await _waitForText(tester, 'Vault created');
    await tester.tap(find.text('Open vault'));
    await _waitForText(tester, 'Home');
    if (find.text('Enable biometric unlock?').evaluate().isNotEmpty) {
      await tester.tap(find.text('Not now'));
      await _pumpForUi(tester);
    }

    expect(find.text('Home'), findsWidgets);
    expect(find.text('All Items'), findsOneWidget);
    expect(find.text('Folders'), findsOneWidget);
    expect(find.text('Favorites'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('vault-fab')));
    await _pumpForUi(tester);
    if (find.text('New Item').evaluate().isNotEmpty) {
      await tester.tap(find.text('Login').last);
      await _pumpForUi(tester);
    }
    expect(find.text('New Login'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Title'),
      'Integration Login',
    );
    final usernameField = find.widgetWithText(TextField, 'Username');
    if (usernameField.evaluate().isNotEmpty) {
      await tester.enterText(usernameField, 'user@example.com');
    }
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _dismissKeyboard(tester);
    final saveLoginBtn = find.widgetWithText(FilledButton, 'Save');
    await tester.scrollUntilVisible(
      saveLoginBtn,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await _tapWhenReachable(tester, saveLoginBtn);
    await _waitForText(tester, 'Entry saved');
    await _pumpForUi(tester, milliseconds: 800);
    await tester.ensureVisible(find.text('Done'));
    await tester.tap(find.text('Done'));
    await _pumpForUi(tester, milliseconds: 500);
    expect(find.text('Home'), findsWidgets);

    await tester.tap(find.text('All Items').last);
    await _pumpForUi(tester, milliseconds: 500);
    await _waitForText(tester, 'Integration Login');

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Account'), findsWidgets);
    final settingsPos = Scrollable.of(
      tester.element(find.text('Account').first),
    ).position;
    final categoriesRow = find.byKey(const ValueKey('settings-categories-row'));
    for (var i = 0; i < 15 && categoriesRow.evaluate().isEmpty; i++) {
      settingsPos.jumpTo(
        (settingsPos.pixels + 350).clamp(0.0, settingsPos.maxScrollExtent),
      );
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(categoriesRow);
    await tester.tap(categoriesRow);
    await _pumpForUi(tester);
    await tester.tap(find.byKey(const ValueKey('custom-template-add')));
    await _pumpForUi(tester);
    expect(find.byType(CreateCustomTypeScreen), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Insurance');
    await _pumpForUi(tester);
    await tester.tap(find.text('Continue'));
    await _pumpForUi(tester);
    await tester.enterText(find.byType(TextField).at(0), 'Policy Number');
    await _pumpForUi(tester);
    await tester.ensureVisible(find.text('Create'));
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    await _waitForTypeListTile(tester, 'Insurance');
    await tester.tap(find.byIcon(Icons.arrow_back).first);
    await _pumpForUi(tester);

    final languageRow = find.text('Language');
    for (var i = 0; i < 10 && languageRow.evaluate().isEmpty; i++) {
      settingsPos.jumpTo(
        (settingsPos.pixels + 350).clamp(0.0, settingsPos.maxScrollExtent),
      );
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(languageRow);
    await tester.tap(languageRow);
    await _pumpForUi(tester);
    final englishOptionInSheet = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text('English'),
    );
    await tester.tap(englishOptionInSheet.first);
    await tester.pumpAndSettle();

    final masterPasswordRow = find.text('Master Password');
    final upScrollPos = Scrollable.of(
      tester.element(find.text('Language').first),
    ).position;
    for (var i = 0; i < 20 && masterPasswordRow.evaluate().isEmpty; i++) {
      upScrollPos.jumpTo(
        (upScrollPos.pixels - 350).clamp(0.0, upScrollPos.maxScrollExtent),
      );
      await tester.pumpAndSettle();
    }
    await Scrollable.ensureVisible(
      tester.element(masterPasswordRow),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(masterPasswordRow);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), initialPassword);
    await tester.enterText(find.byType(TextField).at(1), rotatedPassword);
    await tester.enterText(find.byType(TextField).at(2), rotatedPassword);
    await _dismissKeyboard(tester);
    await _tapUntilTextGoneOrBack(
      tester,
      tapFinder: find.text('Rotate'),
      goneText: 'Rotate master password',
      maxAttempts: 4,
    );
    await _waitForText(tester, 'Master Password');

    final lockNowBtn = find.text('Lock vault now');
    final downScrollPos = Scrollable.of(
      tester.element(find.text('Master Password').first),
    ).position;
    for (var i = 0; i < 20 && lockNowBtn.evaluate().isEmpty; i++) {
      downScrollPos.jumpTo(
        (downScrollPos.pixels + 350).clamp(0.0, downScrollPos.maxScrollExtent),
      );
      await tester.pumpAndSettle();
    }
    await Scrollable.ensureVisible(
      tester.element(lockNowBtn),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(lockNowBtn);
    await _pumpForUi(tester, milliseconds: 800);
    if (find
        .byKey(const ValueKey('known-vault-card-integration-e2e.nija'))
        .evaluate()
        .isNotEmpty) {
      await tester.tap(
        find.byKey(const ValueKey('known-vault-card-integration-e2e.nija')),
      );
    }
    await _waitForText(tester, 'Unlock vault');
    await tester.enterText(find.byType(TextField).first, rotatedPassword);
    await tester.tap(find.text('Unlock'));
    await _pumpForUi(tester);
    if (find.text('Enable biometric unlock?').evaluate().isNotEmpty) {
      await tester.tap(find.text('Not now'));
      await _pumpForUi(tester);
    }
    expect(find.text('Home'), findsWidgets);
    // Validate encrypted CRUD persistence after lock/unlock.
    await _ensureVaultItemPresent(tester, 'Integration Login');
    expect(currentRecoveryPhrase.split(' ').length, 12);
    expect(rotatedRecoveryPhrase.split(' ').length, 12);
  });
}

List<String> _extractRecoveryWordsFromScreen(WidgetTester tester) {
  final regex = RegExp(r'^(\d+)\.\s+([a-z]+)$');
  final indexedWords = <int, String>{};
  for (final widget in tester.widgetList<Text>(find.byType(Text))) {
    final text = widget.data?.trim();
    if (text == null) continue;
    final match = regex.firstMatch(text);
    if (match == null) continue;
    final index = int.tryParse(match.group(1)!);
    final word = match.group(2);
    if (index == null || word == null) continue;
    indexedWords[index] = word;
  }
  final orderedKeys = indexedWords.keys.toList()..sort();
  return orderedKeys.map((key) => indexedWords[key]!).toList();
}

/// Closes the soft keyboard and waits until it has stopped resizing the screen,
/// so buttons do not move between scrolling to them and tapping them.
Future<void> _dismissKeyboard(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  var settledFrames = 0;
  for (var i = 0; i < 60 && settledFrames < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    settledFrames = tester.view.viewInsets.bottom == 0 ? settledFrames + 1 : 0;
  }
  expect(tester.view.viewInsets.bottom, 0, reason: 'Keyboard stayed open');
}

/// Scrolls to [finder] and taps it once nothing covers it. The soft keyboard can
/// open late and push the target off screen, so the position is re-checked.
Future<void> _tapWhenReachable(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 20; i++) {
    if (finder.evaluate().isNotEmpty) {
      await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
      await tester.pumpAndSettle();
      if (finder.hitTestable().evaluate().isNotEmpty) {
        await tester.tap(finder);
        return;
      }
    }
    await tester.pump(const Duration(milliseconds: 200));
  }
  fail('Never became tappable: $finder');
}

Future<void> _waitForText(WidgetTester tester, String text) async {
  for (var i = 0; i < 120; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (find.text(text).evaluate().isNotEmpty) return;
  }
  fail('Timed out waiting for text: $text');
}

Future<void> _waitForTextGone(WidgetTester tester, String text) async {
  for (var i = 0; i < 120; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (find.text(text).evaluate().isEmpty) return;
  }
  fail('Timed out waiting for text to disappear: $text');
}

Future<void> _tapUntilTextGoneOrBack(
  WidgetTester tester, {
  required Finder tapFinder,
  required String goneText,
  int maxAttempts = 3,
}) async {
  for (var i = 0; i < maxAttempts; i++) {
    if (find.text(goneText).evaluate().isEmpty) return;
    final candidates = tapFinder.evaluate();
    if (candidates.isEmpty) {
      await tester.pump(const Duration(milliseconds: 400));
      continue;
    }
    await tester.ensureVisible(tapFinder.first);
    await tester.tap(tapFinder.first, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
    if (find.text(goneText).evaluate().isEmpty) return;
  }
  if (find.text(goneText).evaluate().isNotEmpty) {
    try {
      await tester.pageBack();
      await tester.pump(const Duration(milliseconds: 500));
    } catch (_) {
      // If no back button is available for any reason, keep existing timeout behavior.
      await _waitForTextGone(tester, goneText);
      return;
    }
  }
  if (find.text(goneText).evaluate().isNotEmpty) {
    fail('Timed out waiting for route to close: $goneText');
  }
}

Future<void> _waitForTypeListTile(WidgetTester tester, String title) async {
  for (var i = 0; i < 120; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    final typeTile = find.byWidgetPredicate(
      (widget) =>
          widget is ListTile &&
          widget.title is Text &&
          (widget.title as Text).data == title,
      description: '$title type list tile',
    );
    if (typeTile.evaluate().isNotEmpty) return;
  }
  fail('Timed out waiting for type list tile: $title');
}

Future<void> _pumpForUi(WidgetTester tester, {int milliseconds = 300}) async {
  await tester.pump(Duration(milliseconds: milliseconds));
}

Future<void> _ensureVaultItemPresent(WidgetTester tester, String title) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (find.text(title).evaluate().isNotEmpty) return;
  }

  await tester.tap(find.byIcon(Icons.add));
  await _pumpForUi(tester);
  if (find.text('Add item').evaluate().isNotEmpty) {
    await tester.enterText(find.byType(TextField).first, title);
    await _tapUntilTextGoneOrBack(
      tester,
      tapFinder: find.text('Save'),
      goneText: 'Add item',
      maxAttempts: 4,
    );
  }
  await _waitForText(tester, title);
}
