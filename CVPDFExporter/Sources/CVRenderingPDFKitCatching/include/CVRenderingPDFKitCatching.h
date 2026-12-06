#import <Foundation/Foundation.h>
#import <PDFKit/PDFKit.h>

NS_ASSUME_NONNULL_BEGIN

/// The error domain of the errors this target returns.
extern NSErrorDomain const CVRenderingPDFKitCatchingErrorDomain;
/// The key of an error's user info that holds the name of the exception PDFKit raised.
extern NSErrorUserInfoKey const CVRenderingPDFKitCatchingExceptionNameKey;

/// The codes of the errors in `CVRenderingPDFKitCatchingErrorDomain`.
typedef NS_ENUM(NSInteger, CVRenderingPDFKitCatchingErrorCode) {
    /// PDFKit raised an Objective-C exception; its name is in the user info and its reason is the failure reason.
    CVRenderingPDFKitCatchingErrorCodeExceptionRaised = 1,
    /// PDFKit raised nothing and gave no attributed string.
    CVRenderingPDFKitCatchingErrorCodeNoAttributedString = 2,
};

/// PDFKit's attributed strings, read so that an exception PDFKit raises while it builds one cannot end the process.
///
/// PDFKit sometimes raises `NSInvalidArgumentException` ("object cannot be nil (key: NSFont)") inside
/// `-[PDFSelection attributedString]`, which Swift cannot catch. Each method calls PDFKit itself inside `@try`, so no
/// Swift frame lies between the `@try` and the throw, and returns nil with an error for the exception.
@interface CVRenderingPDFKitCatching : NSObject

/// The attributed string of `page`, or nil with `error` set when PDFKit raised an exception or gave none.
+ (nullable NSAttributedString *)attributedStringOfPage:(PDFPage *)page
                                                  error:(NSError **)error NS_SWIFT_NAME(attributedString(ofPage:));

/// The attributed string of `selection`, or nil with `error` set when PDFKit raised an exception or gave none.
+ (nullable NSAttributedString *)attributedStringOfSelection:(PDFSelection *)selection
                                                       error:(NSError **)error NS_SWIFT_NAME(attributedString(ofSelection:));

+ (instancetype)new NS_UNAVAILABLE;
- (instancetype)init NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
