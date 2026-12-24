// Asks UIKit in the simulator what a held key shows on Apple's Urdu keyboard, letter by letter.
#import <Foundation/Foundation.h>
#include <dlfcn.h>

int main(void) {
    @autoreleasepool {
        const char *libraries[] = {
            "/System/Library/PrivateFrameworks/UIKitCore.framework/UIKitCore",
            "/System/Library/PrivateFrameworks/TextInputUI.framework/TextInputUI",
            "/System/Library/PrivateFrameworks/KeyboardServices.framework/KeyboardServices",
            "/System/Library/PrivateFrameworks/TextInput.framework/TextInput",
        };
        const char *names[] = {
            "UIKeyboardRomanAccentVariants", "_UIKeyboardRomanAccentVariants",
            "UIKeyboardStringVariants", "UIKeyboardVariants", "TIGetRomanAccentVariants",
        };
        NSString *letters = @"قوعرتےیئہپاسدفگھجکلزشچطبنمؤڑٹۓءۂآصڈغحضخذژثظں۔،؟!-/۱۲۳۴۵۶۷۸۹۰";
        for (int l = 0; l < 4; l++) {
            void *library = dlopen(libraries[l], RTLD_NOW);
            printf("%s %s\n", libraries[l], library ? "open" : dlerror());
            if (!library) continue;
            for (int n = 0; n < 5; n++) {
                id (*variants)(NSString *, NSString *) = dlsym(library, names[n]);
                if (!variants) continue;
                printf("SYMBOL %s\n", names[n]);
                for (NSString *language in @[@"ur", @"ur_PK", @"ar", @"en_US"]) {
                    NSString *keys = [language hasPrefix:@"en"] ? @"aeo" : letters;
                    for (NSUInteger i = 0; i < keys.length; i++) {
                        NSString *key = [keys substringWithRange:NSMakeRange(i, 1)];
                        @try {
                            id found = variants(key, language);
                            NSData *json = [NSJSONSerialization isValidJSONObject:found]
                                ? [NSJSONSerialization dataWithJSONObject:found options:NSJSONWritingWithoutEscapingSlashes error:nil] : nil;
                            NSString *text = json ? [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding] : [found description];
                            printf("VARIANT %s %s %s\n", language.UTF8String, key.UTF8String, text.UTF8String ?: "none");
                        } @catch (NSException *error) {
                            printf("VARIANT %s %s threw %s\n", language.UTF8String, key.UTF8String, error.reason.UTF8String);
                        }
                        fflush(stdout);
                    }
                }
            }
        }
    }
    return 0;
}
