#import "CVRenderingPDFKitCatching.h"

NSErrorDomain const CVRenderingPDFKitCatchingErrorDomain = @"CVRenderingPDFKitCatching";
NSErrorUserInfoKey const CVRenderingPDFKitCatchingExceptionNameKey = @"CVRenderingPDFKitCatchingExceptionName";

@implementation CVRenderingPDFKitCatching

+ (NSAttributedString *)attributedStringOfSelection:(PDFSelection *)selection error:(NSError **)error {
    NSAttributedString *result = nil;
    @try {
        result = selection.attributedString;
    } @catch (NSException *exception) {
        if (error) {
            *error = [NSError errorWithDomain:CVRenderingPDFKitCatchingErrorDomain
                                         code:CVRenderingPDFKitCatchingErrorCodeExceptionRaised
                                     userInfo:@{CVRenderingPDFKitCatchingExceptionNameKey: exception.name}];
        }
        return nil;
    }
    if (result == nil && error) {
        *error = [NSError errorWithDomain:CVRenderingPDFKitCatchingErrorDomain code:CVRenderingPDFKitCatchingErrorCodeNoAttributedString userInfo:nil];
    }
    return result;
}

@end
