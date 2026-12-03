#import "MLKitTranslation.h"

#if MLKIT_TRANSLATION_USES_SIMULATOR_STUB

// Error code shared with `src/translation-error.js`.
static NSString *const MLKitTranslationUnsupportedOnSimulator = @"UNSUPPORTED_ON_SIMULATOR";

/**
 * The module in arm64 iOS Simulator builds, where ML Kit is not linked (Google ships ML Kit without an arm64 simulator
 * slice; see ios/mlkit_translation_simulator_stub.rb). Every call that needs ML Kit rejects
 * UNSUPPORTED_ON_SIMULATOR; releaseTranslator resolves because no translator ever exists.
 */
@implementation MLKitTranslation

RCT_EXPORT_MODULE(MLKitTranslation)

+ (BOOL)requiresMainQueueSetup
{
  return NO;
}

- (std::shared_ptr<facebook::react::TurboModule>)getTurboModule:
    (const facebook::react::ObjCTurboModule::InitParams &)params
{
  return std::make_shared<facebook::react::NativeMLKitTranslationSpecJSI>(params);
}

- (void)isModelDownloaded:(NSString *)language
                  resolve:(RCTPromiseResolveBlock)resolve
                   reject:(RCTPromiseRejectBlock)reject
{
  [self rejectUnsupported:reject];
}

- (void)getDownloadedModels:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  [self rejectUnsupported:reject];
}

- (void)downloadModel:(NSString *)language
             wifiOnly:(BOOL)wifiOnly
              resolve:(RCTPromiseResolveBlock)resolve
               reject:(RCTPromiseRejectBlock)reject
{
  [self rejectUnsupported:reject];
}

- (void)deleteModel:(NSString *)language resolve:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  [self rejectUnsupported:reject];
}

- (void)prepareTranslator:(NSString *)sourceLanguage
            targetLanguage:(NSString *)targetLanguage
                   resolve:(RCTPromiseResolveBlock)resolve
                    reject:(RCTPromiseRejectBlock)reject
{
  [self rejectUnsupported:reject];
}

- (void)translate:(NSString *)text
    sourceLanguage:(NSString *)sourceLanguage
    targetLanguage:(NSString *)targetLanguage
           resolve:(RCTPromiseResolveBlock)resolve
            reject:(RCTPromiseRejectBlock)reject
{
  [self rejectUnsupported:reject];
}

- (void)releaseTranslator:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject
{
  resolve(nil);
}

- (void)invalidate
{
}

- (void)rejectUnsupported:(RCTPromiseRejectBlock)reject
{
  reject(
      MLKitTranslationUnsupportedOnSimulator,
      @"ML Kit is not linked into this iOS Simulator build. Translate and manage models on a device.",
      nil);
}

@end

#endif // MLKIT_TRANSLATION_USES_SIMULATOR_STUB
