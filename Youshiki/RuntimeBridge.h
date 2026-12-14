#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Sets the JVM heap and stack for the process. Call once at launch, before any
/// engine call. Values from YoushikiPolicy keep Swift as the single source.
void YKConfigureEngine(int heapMiB, int stackKiB);

/// Runs app.youshiki.RuntimeProbe.run(writableDirectory, payloadJarPath) inside the
/// embedded OpenJDK Mobile VM. Creates the VM once per process.
/// Returns the probe report, or nil with an error describing the native failure.
@interface YKJavaRuntime : NSObject
+ (nullable NSString *)runProbeWithError:(NSError **)error;
@end

/// Calls a static method on app.youshiki.Engine with String arguments and a String
/// result. Every engine method has the signature (String...)Ljava/lang/String;.
/// Blocks the calling thread; call it off the main thread.
@interface YKEngine : NSObject
+ (nullable NSString *)call:(NSString *)method
                  arguments:(NSArray<NSString *> *)arguments
                      error:(NSError **)error;
@end

NS_ASSUME_NONNULL_END
