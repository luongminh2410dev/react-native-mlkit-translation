---
name: react-native-library-architecture
description: Use when adding or changing features, native code, JS API, types, the translation queue, model state, autolinking, or the podspec in this React Native ML Kit translation library.
---

# React Native Library Architecture

Adapted from the `react-native-android-navigation-mode` library skill for a published Android + iOS TurboModule. Repository source wins over this summary; read the files before assuming behavior.

For non-trivial changes, present approach, scope, and material decisions (public API, error codes, defaults, native minimums, ML Kit versions, new dependencies) before implementation. Existing user approval covers the agreed scope. A plan in `docs/superpowers/plans/` records approved decisions and execution limits for its tasks; read it when the task belongs to it.

The layer map below is the current structure. When an authorized change adds layers, update this skill and `AGENTS.md` in the same task.

## Layer map

| Layer | Source | Responsibility |
| --- | --- | --- |
| Codegen spec | `src/NativeMLKitTranslation.ts`, `package.json` `codegenConfig` (`RNMLKitTranslationSpec`, iOS `modulesProvider`) | Seven Promise methods; `TurboModuleRegistry.get('MLKitTranslation')`. Required lazily by `src/index.js`. |
| JS API | `src/index.js` | Validation, native call + error mapping (`callNative`), wiring of queue and store, public functions and `useModelState`. |
| Queue | `src/translation-queue.js` | FIFO, one running task, 32 waiting, abort, barriers (release/delete) outside the limit, settle once. |
| Model store | `src/model-store.js` | `ModelStatus` constants; frozen state per language, listeners, one download in flight per language, presence updates that keep `ModelStatus.DOWNLOADING`/`FAILED`. |
| Errors | `src/translation-error.js` | `TranslationErrorCode` constants, `TranslationError`, default messages, `toTranslationError`. |
| Languages | `src/languages.js` | `TranslateLanguage` constants (59, named like ML Kit's `TranslateLanguage`), `TRANSLATE_LANGUAGES`, `BUILT_IN_LANGUAGE`, `isTranslateLanguage`. |
| Types | `src/index.d.ts` | Hand-written declarations for every JS export. |
| Android module | `android/src/main/java/com/reactnativemlkittranslation/MLKitTranslationModule.kt` | Extends generated `NativeMLKitTranslationSpec`; `RemoteModelManager` for models; translation work on one executor thread; `invalidate`. |
| Translator slot | `.../TranslatorSlot.kt` | One translator keyed by language pair, busy guard, deferred release. No Android/ML Kit APIs (JVM tests). |
| Model checks | `.../ModelAvailabilityCheck.kt` | Shared monotonic budget for model checks before translation; injected clock/check callback for JVM tests without Android/ML Kit. |
| Android package | `.../MLKitTranslationPackage.kt` | `BaseReactPackage`, `ReactModuleInfo` with `isTurboModule = true`. |
| Gradle | `android/build.gradle` | `namespace`, SDK/Java/Kotlin targets via `safeExtGet`, `com.facebook.react` plugin + Codegen, `com.google.mlkit:translate` pin. |
| iOS module | `ios/MLKitTranslation.h`, `ios/MLKitTranslation.mm` | Conforms to generated `NativeMLKitTranslationSpec`; serial queue owns translator, busy flag and download waiters; ML Kit download notifications. |
| Podspec | `RNMLKitTranslation.podspec` | iOS 15.5, `GoogleMLKit/Translate` pin, static framework, `install_modules_dependencies`, loads the simulator stub script. |
| iOS Simulator stub | `ios/MLKitTranslationSimulatorStub.mm`, `ios/mlkit_translation_simulator_stub.rb` (required by the podspec), `MLKIT_TRANSLATION_USES_SIMULATOR_STUB` in `MLKitTranslation.h` | Prepends a patch to CocoaPods' private `Pod::Installer#run_podfile_post_install_hooks`; after the Podfile's `post_install` it removes ML Kit's `EXCLUDED_ARCHS`, moves the ML Kit `-framework` flags into `RNMLKIT_TRANSLATION_MLKIT_LDFLAGS` (referenced from `OTHER_LDFLAGS`, empty for `[sdk=iphonesimulator*][arch=arm64]`), and defines `RNMLKIT_TRANSLATION_SIMULATOR_STUB` through `RNMLKIT_TRANSLATION_SIMULATOR_STUB_DEFINITIONS` (referenced from `GCC_PREPROCESSOR_DEFINITIONS`, set only for that condition). Conditions go on these helper settings because an app target's own `OTHER_LDFLAGS = $(inherited) …` makes Xcode ignore a conditional `OTHER_LDFLAGS[...]` from the xcconfig. Edits xcconfig lines in place (conditional keys, duplicate keys: last wins) and checks the final state of every file before writing any. Skips app targets with other ML Kit pods or Podfile-declared ML Kit pods (`root_name`); skips `skip_pods_project_generation`; `$RNMLKitTranslationSimulatorStub = false` opts out; missing CocoaPods APIs or failed checks warn and write nothing. `MLKIT_PODS` follows the `GoogleMLKit/Translate` pin. |
| Autolinking | `react-native.config.js` (Android), podspec at the package root (iOS) | Package class import and instance. |
| Publish | `package.json` `files`, `main`, `types`, `peerDependencies` | What npm ships and the supported React / React Native range. |
| Docs | `README.md`, `docs/*.md`, `CHANGELOG.md` | README: only what is needed to integrate (pitch, features, Requirements table, per-platform install, one usage example, grouped API table, links). `docs/`: API reference, models, queue and memory, privacy and attribution, compatibility, Jest. |
| Tests and tooling | `__tests__/`, `type-tests/`, `android/src/test/`, `babel.config.js` (Jest only), `eslint.config.js`, `tsconfig.json`, `tsconfig.codegen-spec.json`, `.npmrc` | Jest with mocked `react-native`, ESLint, consumer and spec type checks, Kotlin tests; none ship in the tarball. |
| Example | `example/shared/`, `example/scripts/` | Shared screen and on-launch self-test (`selfTest.js`) against the real native module; committed `rn-0.88` (Android + iOS) and `expo-sdk-58` (Expo prebuild, native folders git-ignored); other versions generated by `example/scripts/create-fixture.sh`; all installed from the packed tarball. |
| CI | `.github/workflows/ci.yml`, `native-fixtures.yml`, `release.yml` | JS checks on push/PR; path-filtered PR/push-main Android + iOS builds for RN and Expo, Kotlin tests through RN; manual dispatch selects one fixture; npm publish on a `v<version>` tag on `main`. |

## Contracts kept in sync

- Every fixed set of public string values is an enum constant: a frozen object with UPPER_SNAKE_CASE keys in `src/`, a `declare const` with literal values plus a same-name type in `src/index.d.ts`, a section in `docs/api-reference.md`, and cases in `type-tests/`. Plain strings stay accepted; library code, docs, and examples use the constants.
- Error codes exist in `TranslationErrorCode` (`src/translation-error.js`), `src/index.d.ts`, the Kotlin companion object, the `.mm` constants, `docs/api-reference.md`, and `type-tests/`. Change them together.
- `TranslateLanguage` in `src/languages.js` and `src/index.d.ts` (names and codes) matches ML Kit's `TranslateLanguage.getAllLanguages()` / `MLKTranslateAllLanguages()` for the pinned SDK versions.
- Native module name `MLKitTranslation` (Kotlin `NAME`, `RCT_EXPORT_MODULE`, `modulesProvider`) must match `TurboModuleRegistry.get` in the spec.
- Method signatures in the spec, the Kotlin module (`Promise` last; booleans are `Boolean`) and the `.mm` selectors (`resolve:reject:`) must match what Codegen generates.
- Kotlin package `com.reactnativemlkittranslation`, Gradle `namespace`, `codegenJavaPackageName`, `codegenConfig.android.javaPackageName`, and `react-native.config.js` must agree.
- Every JS export has a declaration in `src/index.d.ts`, a place in the grouped README API table, and a section in `docs/api-reference.md`.
- Files that must ship are listed in `package.json` `files`; `.agents/`, `.claude/`, docs, tests, tool configs, `example/`, and local config stay out of the tarball.

## JS behavior rules

- Importing the package never touches native code; a missing module rejects `NATIVE_UNAVAILABLE` per call.
- Compare and pass values through the constants (`TranslationErrorCode.ABORTED`, `ModelStatus.FAILED`, `TranslateLanguage.ENGLISH`), not string literals.
- Validation happens before queueing: empty/whitespace text `INVALID_INPUT`, unknown code `UNSUPPORTED_LANGUAGE`, `from === to` returns the text. Text is never modified, logged, cached, or persisted.
- `translate` and `prepareTranslator` go through the queue; downloads (`downloadModel`, `downloadModels`) never do and never block translations. `releaseTranslator` and `deleteModel` are barriers. `downloadModels` validates every code before starting and rejects with the first failure after all settle.
- Abort of a running request rejects the caller immediately, but the slot stays busy until native settles. Do not add JS timeouts that free the slot.
- Downloads are shared per language with the first caller's `wifiOnly`; failures clear the in-flight entry so the next call retries. No automatic retry loop.
- Model state objects are frozen and replaced only on change, so `useSyncExternalStore` snapshots stay stable.
- Keep `src/*.js` free of syntax a host Metro/Babel setup for React Native 0.76+ cannot handle.

## Native rules

- New Architecture only. Keep the module lazy (no ML Kit work at package creation or import).
- One translator at a time; same pair reused, another pair closes/drops the old one first; release waits for the running translation.
- Do not block the main/UI thread; Android may block only its own translation thread. Model-presence checks before translate/prepare share a 10-second monotonic budget via timed `Tasks.await`; timeout rejects `MODEL_MANAGER_FAILED` before translator acquisition. Queue wait, translator creation, warm-up and translation are excluded. Recheck invalidation before acquiring the translator.
- `translate` and `prepareTranslator` check models and reject `MODEL_NOT_DOWNLOADED`; they never call `downloadModelIfNeeded`. ML Kit loads models on the first translation, so `prepareTranslator` runs a short warm-up translation and drops the result.
- iOS downloads go through a background `URLSession`; verify iOS downloads with a signed build (ad-hoc is enough on the simulator).
- iOS download observers are registered before `downloadModel:conditions:`, filter by model, settle every waiter once, and are removed on invalidate/dealloc.
- `MLKitTranslation.mm` and `MLKitTranslationSimulatorStub.mm` implement the same spec; exactly one compiles, chosen by `MLKIT_TRANSLATION_USES_SIMULATOR_STUB`. A new spec method goes in both.
- Use `safeExtGet` for SDK values. Raising `minSdkVersion`, the iOS deployment target, Java/Kotlin targets, ML Kit versions, or `peerDependencies` is a public change.

## Search before creation

Before adding a helper, constant, or file, check `src/index.js`, the existing modules in `src/`, the Kotlin companion object, and the `.mm` constants. Keep the library small: no new folders or abstractions for a single function.

## Verification

Run `npm test -- --runInBand`, `npm run lint`, and `npm run typecheck`, plus the no-install checks listed in `AGENTS.md` → Finishing pass. Installing dependencies, generating fixtures, `pod install`, compiling Kotlin/Objective-C++, or running on a device/simulator requires user authorization per `AGENTS.md`. Report what was actually run; native behavior is unverified until it runs on a device.
