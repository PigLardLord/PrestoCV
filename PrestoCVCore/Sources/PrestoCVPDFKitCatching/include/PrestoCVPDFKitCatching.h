#import <Foundation/Foundation.h>
#import <PDFKit/PDFKit.h>

NS_ASSUME_NONNULL_BEGIN

/// The error domain of the errors this target returns.
extern NSErrorDomain const PrestoCVPDFKitCatchingErrorDomain;
/// The key of an error's user info that holds the name of the exception PDFKit raised.
extern NSErrorUserInfoKey const PrestoCVPDFKitCatchingExceptionNameKey;

/// The codes of the errors in `PrestoCVPDFKitCatchingErrorDomain`.
typedef NS_ENUM(NSInteger, PrestoCVPDFKitCatchingErrorCode) {
    /// PDFKit raised an Objective-C exception; its name is in the user info, and nothing else of the exception (its reason can hold document text).
    PrestoCVPDFKitCatchingErrorCodeExceptionRaised = 1,
    /// PDFKit raised nothing and gave no attributed string.
    PrestoCVPDFKitCatchingErrorCodeNoAttributedString = 2,
};

/// PDFKit's attributed strings, read so that an exception PDFKit raises while it builds one cannot end the process.
///
/// PDFKit sometimes raises `NSInvalidArgumentException` ("object cannot be nil (key: NSFont)") inside
/// `-[PDFPage attributedString]`, which Swift cannot catch. `attributedStringOfPage:error:` calls PDFKit itself inside `@try`, so no
/// Swift frame lies between the `@try` and the throw, and returns nil with an error for the exception.
@interface PrestoCVPDFKitCatching : NSObject

/// The attributed string of `page`, or nil with `error` set when PDFKit raised an exception or gave none.
+ (nullable NSAttributedString *)attributedStringOfPage:(PDFPage *)page
                                                  error:(NSError **)error NS_SWIFT_NAME(attributedString(ofPage:));

+ (instancetype)new NS_UNAVAILABLE;
- (instancetype)init NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
