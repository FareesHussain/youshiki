#import "RuntimeBridge.h"
#include "jni.h"
#include <locale.h>
#include <stdlib.h>

extern void loadfunctions(void);

static JavaVM *gVM = NULL;
static dispatch_once_t gVMToken;
static NSError *gVMError = nil;
static long YKEngineHeapMiB = 128;
static long YKEngineStackKiB = 1024;
static BOOL gVMCreated = NO;

void YKConfigureEngine(int heapMiB, int stackKiB) {
    if (gVMCreated) return;   // VM options are fixed at creation.
    if (heapMiB > 0) YKEngineHeapMiB = heapMiB;
    if (stackKiB > 0) YKEngineStackKiB = stackKiB;
}

static NSError *YKError(NSString *message) {
    return [NSError errorWithDomain:@"app.farees.youshiki.runtime"
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

static NSString *YKString(JNIEnv *env, jstring value) {
    if (value == NULL) return nil;
    const jchar *characters = (*env)->GetStringChars(env, value, NULL);
    if (characters == NULL) return nil;
    NSString *result = [[NSString alloc] initWithCharacters:characters
                                                    length:(NSUInteger)(*env)->GetStringLength(env, value)];
    (*env)->ReleaseStringChars(env, value, characters);
    return result;
}

static jstring YKJavaString(JNIEnv *env, NSString *value) {
    NSUInteger length = value.length;
    unichar *characters = malloc(MAX(length, 1) * sizeof(unichar));
    if (characters == NULL) return NULL;
    [value getCharacters:characters range:NSMakeRange(0, length)];
    jstring result = (*env)->NewString(env, characters, (jsize)length);
    free(characters);
    return result;
}

// All local references belong to the caller's PushLocalFrame scope.
static NSString *YKThrowableDescription(JNIEnv *env) {
    jthrowable throwable = (*env)->ExceptionOccurred(env);
    (*env)->ExceptionClear(env);
    if (throwable == NULL) return @"No Java exception detail";
    jclass throwableClass = (*env)->FindClass(env, "java/lang/Throwable");
    if (throwableClass == NULL) {
        (*env)->ExceptionClear(env);
        return @"Java exception (class unavailable)";
    }
    jmethodID toString = (*env)->GetMethodID(env, throwableClass, "toString", "()Ljava/lang/String;");
    if (toString == NULL) {
        (*env)->ExceptionClear(env);
        return @"Java exception (toString unavailable)";
    }
    jstring text = (jstring)(*env)->CallObjectMethod(env, throwable, toString);
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        return @"Java exception (toString failed)";
    }
    NSString *result = YKString(env, text);
    if ((*env)->ExceptionCheck(env)) (*env)->ExceptionClear(env);
    return result ?: @"Java exception (text unavailable)";
}

static void YKCreateVM(void) {
    NSString *resources = NSBundle.mainBundle.resourcePath;
    // This iOS port derives java.home as <app>/lib before processing properties.
    NSString *modules = [resources stringByAppendingPathComponent:@"lib/lib/modules"];
    NSString *engine = [resources stringByAppendingPathComponent:@"YoushikiEngine.jar"];
    NSString *probe = [resources stringByAppendingPathComponent:@"ProbeEngine.jar"];
    NSString *trustStore = [resources stringByAppendingPathComponent:@"cacerts"];
    for (NSString *path in @[modules, engine, probe, trustStore]) {
        if (![NSFileManager.defaultManager fileExistsAtPath:path]) {
            gVMError = YKError([NSString stringWithFormat:@"Missing runtime resource: %@", path.lastPathComponent]);
            return;
        }
    }
    NSArray<NSString *> *values = @[
        [NSString stringWithFormat:@"-Djava.class.path=%@:%@", probe, engine],
        [@"-Djava.io.tmpdir=" stringByAppendingString:NSTemporaryDirectory()],
        [@"-Duser.home=" stringByAppendingString:NSTemporaryDirectory()],
        [@"-Djavax.net.ssl.trustStore=" stringByAppendingString:trustStore],
        [NSString stringWithFormat:@"-Xmx%ldm", (long)YKEngineHeapMiB],
        [NSString stringWithFormat:@"-Xss%ldk", (long)YKEngineStackKiB]
    ];
    JavaVMOption options[6] = {0};
    for (NSUInteger i = 0; i < values.count; i++) {
        options[i].optionString = (char *)values[i].UTF8String;
    }
    JavaVMInitArgs args = {0};
    args.version = JNI_VERSION_1_8;
    args.nOptions = (jint)values.count;
    args.options = options;
    args.ignoreUnrecognized = JNI_FALSE;
    loadfunctions();
    JNIEnv *env = NULL;
    jint result = JNI_CreateJavaVM(&gVM, (void **)&env, &args);
    gVMCreated = (result == JNI_OK && gVM != NULL);
    if (!gVMCreated) {
        gVMError = YKError([NSString stringWithFormat:@"JNI_CreateJavaVM failed: %d", result]);
        return;
    }
    // GCD workers are reused; never leave a Java attachment on an arbitrary worker.
    (*gVM)->DetachCurrentThread(gVM);
}

static NSString *YKRunProbe(JNIEnv *env, NSError **error) {
    jclass probeClass = (*env)->FindClass(env, "app/youshiki/RuntimeProbe");
    if (probeClass == NULL) {
        if (error) *error = YKError(YKThrowableDescription(env));
        return nil;
    }
    jmethodID run = (*env)->GetStaticMethodID(env, probeClass, "run",
                                            "(Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;");
    if (run == NULL) {
        if (error) *error = YKError(YKThrowableDescription(env));
        return nil;
    }
    NSString *documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *payloadPath = [NSBundle.mainBundle.resourcePath stringByAppendingPathComponent:@"ProbePayload.jar"];
    jstring directory = YKJavaString(env, documents);
    if (directory == NULL) {
        if (error) *error = YKError(@"Cannot allocate Java directory string");
        return nil;
    }
    jstring payload = YKJavaString(env, payloadPath);
    if (payload == NULL) {
        if (error) *error = YKError(@"Cannot allocate Java payload string");
        return nil;
    }
    jstring resultText = (jstring)(*env)->CallStaticObjectMethod(env, probeClass, run, directory, payload);
    if ((*env)->ExceptionCheck(env)) {
        if (error) *error = YKError(YKThrowableDescription(env));
        return nil;
    }
    NSString *result = YKString(env, resultText);
    if (result == nil && error) *error = YKError(@"RuntimeProbe returned no readable report");
    return result;
}

@implementation YKJavaRuntime

+ (nullable NSString *)runProbeWithError:(NSError **)error {
    dispatch_once(&gVMToken, ^{ YKCreateVM(); });
    if (gVMError) {
        if (error) *error = gVMError;
        return nil;
    }
    JNIEnv *env = NULL;
    BOOL attached = NO;
    jint state = (*gVM)->GetEnv(gVM, (void **)&env, JNI_VERSION_1_8);
    if (state == JNI_EDETACHED) {
        if ((*gVM)->AttachCurrentThread(gVM, (void **)&env, NULL) == JNI_OK) attached = YES;
    }
    if (env == NULL) {
        if (error) *error = YKError(@"Cannot attach thread to the JVM");
        return nil;
    }
    NSString *result = nil;
    if ((*env)->PushLocalFrame(env, 32) == JNI_OK) {
        result = YKRunProbe(env, error);
        if ((*env)->ExceptionCheck(env)) (*env)->ExceptionClear(env);
        (*env)->PopLocalFrame(env, NULL);
    } else {
        (*env)->ExceptionClear(env);
        if (error) *error = YKError(@"Cannot allocate JNI local frame");
    }
    if (attached) (*gVM)->DetachCurrentThread(gVM);
    return result;
}

@end

static NSString *YKEngineSignature(NSUInteger argumentCount) {
    NSMutableString *signature = [NSMutableString stringWithString:@"("];
    for (NSUInteger index = 0; index < argumentCount; index++) {
        [signature appendString:@"Ljava/lang/String;"];
    }
    [signature appendString:@")Ljava/lang/String;"];
    return signature;
}

@interface YKEngine ()
+ (nullable NSString *)callWithEnv:(JNIEnv *)env
                            method:(NSString *)method
                         arguments:(NSArray<NSString *> *)arguments
                             error:(NSError **)error;
@end

@implementation YKEngine

+ (nullable NSString *)call:(NSString *)method
                  arguments:(NSArray<NSString *> *)arguments
                      error:(NSError **)error {
    dispatch_once(&gVMToken, ^{ YKCreateVM(); });
    if (gVMError) {
        if (error) *error = gVMError;
        return nil;
    }
    JNIEnv *env = NULL;
    BOOL attached = NO;
    if ((*gVM)->GetEnv(gVM, (void **)&env, JNI_VERSION_1_8) == JNI_EDETACHED) {
        if ((*gVM)->AttachCurrentThread(gVM, (void **)&env, NULL) == JNI_OK) attached = YES;
    }
    if (env == NULL) {
        if (error) *error = YKError(@"Cannot attach thread to the JVM");
        return nil;
    }
    NSString *result = nil;
    jint frame = (*env)->PushLocalFrame(env, (jint)arguments.count + 8);
    if (frame == JNI_OK) {
        result = [self callWithEnv:env method:method arguments:arguments error:error];
        if ((*env)->ExceptionCheck(env)) (*env)->ExceptionClear(env);
        (*env)->PopLocalFrame(env, NULL);
    } else {
        (*env)->ExceptionClear(env);
        if (error) *error = YKError(@"Cannot allocate JNI local frame");
    }
    if (attached) (*gVM)->DetachCurrentThread(gVM);
    return result;
}

+ (nullable NSString *)callWithEnv:(JNIEnv *)env
                            method:(NSString *)method
                         arguments:(NSArray<NSString *> *)arguments
                             error:(NSError **)error {
    jclass engineClass = (*env)->FindClass(env, "app/youshiki/Engine");
    if (engineClass == NULL) {
        if (error) *error = YKError(YKThrowableDescription(env));
        return nil;
    }
    NSString *signature = YKEngineSignature(arguments.count);
    jmethodID function = (*env)->GetStaticMethodID(env, engineClass, method.UTF8String, signature.UTF8String);
    if (function == NULL) {
        NSString *detail = YKThrowableDescription(env);
        if (error) *error = YKError([NSString stringWithFormat:@"Engine.%@ is missing: %@", method, detail]);
        return nil;
    }
    jvalue *values = calloc(MAX(arguments.count, 1), sizeof(jvalue));
    if (values == NULL) {
        if (error) *error = YKError(@"Cannot allocate JNI argument array");
        return nil;
    }
    jstring *texts = calloc(MAX(arguments.count, 1), sizeof(jstring));
    if (texts == NULL) {
        free(values);
        if (error) *error = YKError(@"Cannot allocate JNI argument array");
        return nil;
    }
    for (NSUInteger index = 0; index < arguments.count; index++) {
        texts[index] = YKJavaString(env, arguments[index]);
        values[index].l = texts[index];
    }
    jstring resultText = (jstring)(*env)->CallStaticObjectMethodA(env, engineClass, function, values);
    free(texts);
    free(values);
    if ((*env)->ExceptionCheck(env)) {
        if (error) *error = YKError(YKThrowableDescription(env));
        return nil;
    }
    NSString *result = YKString(env, resultText);
    if (result == nil && error) *error = YKError(@"Engine returned no readable result");
    return result;
}

@end
