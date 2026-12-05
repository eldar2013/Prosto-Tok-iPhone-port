#import <Foundation/Foundation.h>

__attribute__((constructor))
static void ProstoTokRuntimeInitialize(void) {
    @autoreleasepool {
        NSString *bundleID = NSBundle.mainBundle.bundleIdentifier;
        if (![bundleID isEqualToString:@"com.zhiliaoapp.musically"]) {
            return;
        }
        NSLog(@"[Prosto Tok] runtime loaded; feature hooks are not enabled in this bootstrap build");
    }
}
