#import <React/RCTInvalidating.h>
#import <RNMLKitTranslationSpec/RNMLKitTranslationSpec.h>
#import <TargetConditionals.h>

/// 1 in arm64 iOS Simulator builds, where ios/mlkit_translation_simulator_stub.rb leaves ML Kit out and defines
/// RNMLKIT_TRANSLATION_SIMULATOR_STUB: MLKitTranslationSimulatorStub.mm implements the module instead of
/// MLKitTranslation.mm.
#if defined(RNMLKIT_TRANSLATION_SIMULATOR_STUB) && RNMLKIT_TRANSLATION_SIMULATOR_STUB && TARGET_OS_SIMULATOR
#define MLKIT_TRANSLATION_USES_SIMULATOR_STUB 1
#else
#define MLKIT_TRANSLATION_USES_SIMULATOR_STUB 0
#endif

NS_ASSUME_NONNULL_BEGIN

/// ML Kit on-device translation as a TurboModule. See MLKitTranslation.mm for the threading model.
@interface MLKitTranslation : NSObject <NativeMLKitTranslationSpec, RCTInvalidating>
@end

NS_ASSUME_NONNULL_END
