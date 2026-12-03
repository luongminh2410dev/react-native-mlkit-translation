# Compatibility matrix

Requirements: React Native 0.76+ with the New Architecture, React 18+, iOS 15.5+, Android `minSdkVersion` 24+. The Android build uses Java/Kotlin target 17 (JDK 17). Pinned SDKs: `com.google.mlkit:translate` 17.0.3, `GoogleMLKit/Translate` 9.0.0.

Verified with the [example fixtures](../example/README.md) and their on-launch self-test (multi-model download, prepare, pair switches, 10 concurrent callers, abort, `QUEUE_FULL`, delete, release; since 0.1.2 also cancelling a download with `deleteModel()` and `signal`, and a 7,000-character text):

- 0.1.2, 2026-11-03: release builds of `rn-0.88` and `expo-sdk-58` passed the 18-step self-test on an iOS 18.6 simulator (iPhone 16 Pro, arm64, ad-hoc signed). On Android, both fixtures built and the Kotlin unit tests passed; the emulator run was cut short because the test network could not reach Google's model CDN over IPv6, so the new self-test steps ran on iOS only.
- 0.1.1, 2026-11-02: `rn-0.88` release builds passed the 13-step self-test on an Android 16 (API 36, arm64) emulator and an iOS 18.6 simulator.

| Fixture | Android | iOS |
| --- | --- | --- |
| React Native 0.76.x (minimum) | Not verified | Not verified |
| React Native 0.83.x | Not verified | Not verified |
| React Native 0.88.1 (`rn-0.88`) | Build and Kotlin tests (0.1.2); emulator runtime (0.1.1) | Build and simulator runtime (0.1.2) |
| Expo SDK 58, React Native 0.88.1 (`expo-sdk-58`) | Build (0.1.2) | Build and simulator runtime (0.1.2) |

Fixtures for any version can be generated with `example/scripts/create-fixture.sh` (see [example/README.md](../example/README.md)). This table lists only what was built and run. Not yet verified on physical devices.

Known platform limits:

- ML Kit iOS APIs run on 64-bit devices only. ML Kit has no arm64 iOS Simulator build, so translation does not run on simulators; see [iOS Simulator](#ios-simulator) for how arm64 simulator builds work.
- Expo: development and production builds only, not Expo Go (the package has native code). Install it, then `npx expo prebuild` or `npx expo run:android|ios`; autolinking needs no config plugin. Expo SDK 58 already targets iOS 16.4 and Android API 24. An older SDK whose iOS target is below 15.5 needs `expo-build-properties` with `ios.deploymentTarget: '15.5'` (not verified).
- The Legacy Architecture is not supported.

## iOS Simulator

Google ships ML Kit for iOS with an arm64 slice for devices and an x86_64 slice for simulators, and its pods set `EXCLUDED_ARCHS[sdk=iphonesimulator*] = arm64` on the app. Xcode 27 offers only arm64 simulators, so an app that depends on ML Kit would list every simulator as incompatible ("mismatched platform" or "mismatched supported architecture").

The podspec handles this during `pod install`, with no Podfile change. After the Podfile's `post_install`, it edits the generated xcconfig files:

- removes that `EXCLUDED_ARCHS` setting from the app and the ML Kit pods;
- for arm64 simulator builds, stops linking the ML Kit frameworks and compiles the module as a stub: every native call except `releaseTranslator()` rejects `TranslationErrorCode.UNSUPPORTED_ON_SIMULATOR`.

`pod install` prints `[react-native-mlkit-translation] arm64 iOS Simulator builds leave out …` when it applies. Translate on a device.

| Build | ML Kit |
| --- | --- |
| Device, archive | Linked, unchanged |
| x86_64 simulator (Rosetta, Xcode 26 and earlier) | Linked, unchanged; Google does not support Translation there |
| arm64 simulator | Not linked; calls reject `UNSUPPORTED_ON_SIMULATOR` |

- An app target that uses ML Kit in another way is left unchanged, with a warning: another ML Kit pod (text recognition, language identification, …) or an ML Kit pod declared in the Podfile (`pod 'GoogleMLKit/…'`, `pod 'MLKit…'`). That code cannot link on arm64 simulators either.
- To turn it off, add `$RNMLKitTranslationSimulatorStub = false` at the top of `ios/Podfile` and run `pod install`.
- It runs inside CocoaPods' private post-install step (checked with CocoaPods 1.16). All files are checked before any is written; when a CocoaPods version lacks that step or a check fails, `pod install` warns and the project stays as CocoaPods generated it.
- Expo prebuild runs `pod install`, so Expo apps get the same setup.
