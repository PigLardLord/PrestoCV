#import "PrestoCVPDFKitCatching.h"

NSErrorDomain const PrestoCVPDFKitCatchingErrorDomain = @"PrestoCVPDFKitCatching";
NSErrorUserInfoKey const PrestoCVPDFKitCatchingExceptionNameKey = @"PrestoCVPDFKitCatchingExceptionName";

@implementation PrestoCVPDFKitCatching

+ (NSAttributedString *)attributedStringOfPage:(PDFPage *)page error:(NSError **)error {
    NSAttributedString *result = nil;
    @try {
        result = page.attributedString;
    } @catch (NSException *exception) {
        if (error) {
            *error = [NSError errorWithDomain:PrestoCVPDFKitCatchingErrorDomain
                                         code:PrestoCVPDFKitCatchingErrorCodeExceptionRaised
                                     userInfo:@{PrestoCVPDFKitCatchingExceptionNameKey: exception.name}];
        }
        return nil;
    }
    if (result == nil && error) {
        *error = [NSError errorWithDomain:PrestoCVPDFKitCatchingErrorDomain code:PrestoCVPDFKitCatchingErrorCodeNoAttributedString userInfo:nil];
    }
    return result;
}

@end
