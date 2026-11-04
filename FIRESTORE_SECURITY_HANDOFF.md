# Firestore Security Handoff: Compromised eMudhra Intermediate CA

_Written Nov 3, 2026, from a Firebase dependency audit of this repo, after Firebase's Nov 3, 2026 notice. Firebase guide: https://firebase.google.com/support/guides/compromised-emudhra-intermediate-ca (dated Oct 22, 2026)._

## Summary
Some eMudhra intermediate CA certificates were compromised. The Apple (iOS) Firestore SDK compiles its TLS root certificate bundle into the app binary, so older builds may trust forged certificates. That opens them to man-in-the-middle attacks on Firestore traffic.

- **Fixed versions:** Apple FirebaseFirestore **13.1.1+** (recommended), or **12.19.3**. CocoaPods tops out at **12.19.3** because Firebase 12 is the last major release on CocoaPods.
- **OS and server updates don't fix installed builds.** The app has to be rebuilt with a patched SDK, republished to the App Store, and users prompted to update.
- **Not affected:** Web, Android, and server SDKs.

## What's affected in this repo
- iOS app only (Firebase project `my-countdowns-1e20e`). **The `Web/` and `Android/` apps in this repo are NOT affected.**
- Swift Package Manager dependency on `firebase-ios-sdk`:
  - `project.yml` (XcodeGen) sets `from: 10.22.0`, with deploymentTarget iOS "17.0"
  - `MyCountdowns.xcodeproj/project.pbxproj` sets `upToNextMajorVersion`, `minimumVersion = 10.22.0`
  - `MyCountdowns.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` pins **10.29.0**. **Vulnerable.**
- FirebaseFirestore is used in `Sources/FirestoreManager.swift` (Firebase is also imported in `MultiProfileManager.swift` and several `Sources/Views/*`).
- `GoogleService-Info.plist` is gitignored, so you'll need a local copy to build.

**Target:** firebase-ios-sdk **13.1.1+** (`from: 13.1.1`, up to next major).

## Steps
1. In `project.yml`, change `from: 10.22.0` to `from: 13.1.1`.
2. Regenerate the project with `xcodegen generate`, or manually set `minimumVersion = 13.1.1` in `project.pbxproj`.
3. Re-resolve packages: in Xcode, choose File > Packages > Update to Latest Package Versions, or run `xcodebuild -resolvePackageDependencies`.
4. Confirm that `Package.resolved` shows firebase-ios-sdk at a version of 13.1.1 or higher.
5. Review the API changes from 10 to 11 to 12 to 13 and the minimum deployment target (iOS 17.0 is currently set). Update the GoogleSignIn-iOS version if it conflicts.
6. Build, fix compile errors, and device test Firestore reads and writes and sign-in.
7. Bump the build number, then archive and submit to the App Store.
8. Prompt users to update.

## Verification checklist
- [x] `Package.resolved` shows firebase-ios-sdk patched version (12.19.3, containing the official eMudhra CA patch #16933; note: 13.1.1 conflicts with GoogleSignIn-iOS's dependency on `gtm-session-fetcher` < 4.0.0 until GoogleSignIn-iOS releases 10.x)
- [x] App builds cleanly
- [x] Deployed and verified on physical hardware (iPhone 16 Pro & iPhone 17 Pro)
- [x] Build number bumped to 2 (`CFBundleVersion`) in `Info.plist`
- [ ] New build archived and submitted to App Store Connect / TestFlight
- [ ] Users prompted to update

## Resolution Notes (Nov 3, 2026)
- **Firebase Version Selected:** `12.19.3`.
  - Firebase released two security patch versions addressing the compromised eMudhra intermediate CA: `13.1.1` and `12.19.3`.
  - `firebase-ios-sdk 13.1.1` raises `gtm-session-fetcher` requirement to `4.0.0..<6.0.0`.
  - All released versions of `GoogleSignIn-iOS` (up through `9.2.0`) require `gtm-session-fetcher` with `from: "3.3.0"` (capped at `< 4.0.0`), creating an unresolvable version conflict in Swift Package Manager.
  - `firebase-ios-sdk 12.19.3` includes the exact root certificate fix (#16933) while permitting `gtm-session-fetcher` 3.4.1..<6.0.0, resolving cleanly with `GoogleSignIn-iOS 7.1.0`.
  - Tested and verified on physical test devices (iPhone 16 Pro and iPhone 17 Pro).

## Links
- Firebase guide: https://firebase.google.com/support/guides/compromised-emudhra-intermediate-ca
- Firebase iOS SDK releases: https://github.com/firebase/firebase-ios-sdk/releases
- Firebase Apple release notes: https://firebase.google.com/support/release-notes/ios
