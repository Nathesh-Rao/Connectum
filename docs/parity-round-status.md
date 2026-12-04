# Parity round status

## 4 Dec 2026, finished

| Part | Status |
|---|---|
| 1. Connection requests and type parity | done except the gaps marked "not done" in `docs/connection-requests-parity.md` section 4 |
| 2. Smart view card actions | done |
| 3. Back button flow | done |

Checks: `dart analyze lib test` has one warning (`test/conversation/e2e_notice_test.dart`, also on the last commit) and some info lints. Full `flutter test`: 5922 passed, 3 skipped, 3 failed; the 3 (the approval card golden and two `onboarding_art` generator tests) also fail on the last commit. `test/home_shell/leave_to_home_test.dart` was added after that run and passes. `flutter build apk --debug` and `flutter build ios --debug --no-codesign` succeed. Nothing was installed, run or committed.

Another Claude session was editing voice-message, session and other files in the same working tree during this round.
