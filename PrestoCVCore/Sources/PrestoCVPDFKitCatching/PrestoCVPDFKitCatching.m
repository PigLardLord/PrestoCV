#import "PrestoCVPDFKitCatching.h"

NSErrorDomain const PrestoCVPDFKitCatchingErrorDomain = @"PrestoCVPDFKitCatching";
NSErrorUserInfoKey const PrestoCVPDFKitCatchingExceptionNameKey = @"PrestoCVPDFKitCatchingExceptionName";

/// Calls `read` inside `@try` and turns what it raises into `error`.
static NSAttributedString *_Nullable Caught(NSAttributedString *_Nullable (^NS_NOESCAPE read)(void), NSError **error) {
    NSAttributedString *result = nil;
    @try {
        result = read();
    } @catch (NSException *exception) {
        if (error) {
            *error = [NSError errorWithDomain:PrestoCVPDFKitCatchingErrorDomain
                                         code:PrestoCVPDFKitCatchingErrorCodeExceptionRaised
                                     userInfo:@{
                PrestoCVPDFKitCatchingExceptionNameKey: exception.name,
                NSLocalizedFailureReasonErrorKey: exception.reason ?: @"",
            }];
        }
        return nil;
    }
    if (result == nil && error) {
        *error = [NSError errorWithDomain:PrestoCVPDFKitCatchingErrorDomain code:PrestoCVPDFKitCatchingErrorCodeNoAttributedString userInfo:nil];
    }
    return result;
}

@implementation PrestoCVPDFKitCatching

+ (NSAttributedString *)attributedStringOfPage:(PDFPage *)page error:(NSError **)error {
    return Caught(^{ return page.attributedString; }, error);
}

+ (NSAttributedString *)attributedStringOfSelection:(PDFSelection *)selection error:(NSError **)error {
    return Caught(^{ return selection.attributedString; }, error);
}

@end
