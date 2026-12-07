# Coding Agent Base Instructions

These instructions are mandatory for every task.

1. Always update `CHANGELOG.md` with clear details of what changed.
   - Every entry must include both date and time (timestamp).
   - If `CHANGELOG.md` does not exist, create it before continuing.
2. Keep changes minimal and scoped to the requested task.
3. Validate every change before moving to the next task.
   - Run relevant checks/tests for the files you changed.
4. Update `README.md` whenever behavior, setup, usage, or structure changes.
5. Keep implementation simple and easy to read.
6. Use locale and configuration files for dynamic content (for example: strings, images, labels, constants).
   - Code changes should primarily focus on business logic.
7. Keep `docs/screen_flow_graph.md` updated for every new screen, feature, and navigation change.
   - Update the screen catalog, navigation graph, and E2E coverage checklist whenever UI/flow changes.
8. Add or update integration tests for every screen/flow change.
   - Integration tests must be maintained as part of feature delivery, not deferred.
   - Ensure the single-run E2E suite remains current and covers newly added flows.
9. Always run the integration test suite before finishing any task and verify all core functionality works end-to-end:
   - Run `flutter test integration_test` (and `./scripts/browser_agent_integration_test.sh --all` for web/ChromeDriver targets when applicable).
   - Ensure end-to-end coverage and verification across all core app flows, especially:
     - **Vault creation & lifecycle**: onboarding, guardian selection, master password setup, recovery phrase generation/verification, unlock (password & recovery phrase), password reset, key rotation, and lock/relock.
     - **Backup, import & export**: automated/background backup, cloud/Google Drive backup & restore portability, local encrypted vault export/import, and encrypted secret (`.nijas`) export/share/import.
     - **Item creation & management**: creating, editing, viewing, pinning, tagging, searching, multi-select bulk actions, and deleting vault items, custom item types/templates, secure notes (rich text & autosave), and document/file attachments & previews.
     - **Folder creation & explorer**: creating, renaming, moving, and deleting folders (reparent/cascade), moving/copying items and notes between folders, and explorer List/Grid/Tree navigation, breadcrumbs, and sorting.
     - **Security & limits**: wrong password/recovery rejection, tampered/corrupted payload handling, storage size limits & vault count/entitlement checks, biometric/PIN quick-unlock, and secure clipboard.
     - **Navigation & localization**: responsive mobile/wide layouts (`Home`, `All Items`, `Folders`, `Favorites`, `Settings`), language switching (`en`/`es`), and explore demo mode.

## Working Style

- Prefer small, incremental commits.
- Avoid unrelated refactors.
- Preserve existing project conventions unless the task explicitly requires changes.

## Definition of Done

A task is complete only when all of the following are true:

1. Requested code changes are implemented and scoped to the task.
2. Relevant validation has been run and passed (lint/checks/tests as applicable), including running the full integration test suite (`flutter test integration_test` and, when applicable, `./scripts/browser_agent_integration_test.sh --all`) and verifying all core functionality (vault creation, backup/import/export, item/note/document creation, folder creation/explorer, security/limits, and navigation).
3. `CHANGELOG.md` is updated with the change details.
4. `README.md` is updated when behavior, setup, usage, or structure changes.
5. A short summary of changed files and impact is provided.
6. `docs/screen_flow_graph.md` is updated when screen/flow behavior changes.
7. Integration tests are added/updated for changed screens and flows.

## Scope Guardrails

- Do not modify unrelated files.
- Do not perform broad refactors unless explicitly requested.
- Prefer the smallest reversible change that satisfies the requirement.
- Maintain backward compatibility unless a breaking change is explicitly approved.

## Safety Rules

- Never commit secrets, tokens, credentials, or private keys.
- Do not add new dependencies unless necessary for the task and clearly justified.
- Favor existing project utilities/configuration before introducing new patterns.

## Validation Standard

- Run linting (`flutter analyze lib test integration_test`) for affected areas when available.
- Run targeted unit/widget tests for changed modules.
- **Mandatory pre-completion integration run**: Before marking any task complete, run the integration test suite (`flutter test integration_test`, plus `./scripts/browser_agent_integration_test.sh --all` when verifying web/Chrome targets) and verify all core functionality — specifically vault creation, backup/export/import, item & note/document creation, folder creation & explorer, security/abuse/size-limit checks, and lock/unlock flows.
- If any integration target cannot be executed in the current environment (for example, missing ChromeDriver or desktop platform tooling), document the exact command run, what passed, and what remains.

## Dynamic Content Policy

- Do not hardcode user-facing strings, image paths, labels, or environment-specific values in business logic.
- Add dynamic content to locale/configuration files with clear naming and sensible defaults.
- Keep code changes focused on business logic and wiring to configuration/locale layers.
