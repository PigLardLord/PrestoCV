#import "CVRenderingPDFKitCatching.h"

NSErrorDomain const CVRenderingPDFKitCatchingErrorDomain = @"CVRenderingPDFKitCatching";
NSErrorUserInfoKey const CVRenderingPDFKitCatchingExceptionNameKey = @"CVRenderingPDFKitCatchingExceptionName";

/// Calls `read` inside `@try` and turns what it raises into `error`.
static NSAttributedString *_Nullable Caught(NSAttributedString *_Nullable (^NS_NOESCAPE read)(void), NSError **error) {
    NSAttributedString *result = nil;
    @try {
        result = read();
    } @catch (NSException *exception) {
        if (error) {
            *error = [NSError errorWithDomain:CVRenderingPDFKitCatchingErrorDomain
                                         code:CVRenderingPDFKitCatchingErrorCodeExceptionRaised
                                     userInfo:@{
                CVRenderingPDFKitCatchingExceptionNameKey: exception.name,
                NSLocalizedFailureReasonErrorKey: exception.reason ?: @"",
            }];
        }
        return nil;
    }
    if (result == nil && error) {
        *error = [NSError errorWithDomain:CVRenderingPDFKitCatchingErrorDomain code:CVRenderingPDFKitCatchingErrorCodeNoAttributedString userInfo:nil];
    }
    return result;
}

@implementation CVRenderingPDFKitCatching

+ (NSAttributedString *)attributedStringOfPage:(PDFPage *)page error:(NSError **)error {
    return Caught(^{ return page.attributedString; }, error);
}

+ (NSAttributedString *)attributedStringOfSelection:(PDFSelection *)selection error:(NSError **)error {
    return Caught(^{ return selection.attributedString; }, error);
}

@end
