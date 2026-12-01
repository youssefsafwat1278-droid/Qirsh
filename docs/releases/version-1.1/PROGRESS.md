# Qirsh 1.1 progress

- Created an isolated `release/version-1.1` branch from the locally available v1 release ref.
- Implemented the six changes in the agreed order and added regression coverage.
- [Test evidence](TEST-EVIDENCE.md) tracks the local checks and physical-iPhone checks.

## Builds 203–206

- Build 203 was submitted to App Review before the follow-up fixes.
- Build 204 included the resume-session fix and the subscription and bill fixes. A device trace reproduced a separate cold-launch case.
- Build 205 included the cold-launch fix and was installed on the connected iPhone over USB.
- Build 206 included those fixes and the new iOS display name. The signed IPA was verified and the owner reported uploading it through Transporter. App Store listing metadata and selection of build 206 for review were not independently verified.

## Build 212

- Installed and launched Qirsh 1.1.0 (212) over USB; Xcode reported the expected production bundle identifier.
- Exported `app/build/ios/ipa/Qirsh.ipa` using the App Store Connect method. Verified the signature and matching build 212 in the app and share extension.
- Transporter delivery and App Review submission are pending owner action.
