import Foundation

/// The inflater for a raw DEFLATE stream (RFC 1951) that is not in a ZIP archive, of a size the caller knows (#731):
/// the screen walk's tool (`Tools/ScreenWalk`) reads a PNG picture's pixels with it, once it has taken off the zlib
/// header and checksum around them. It is `Inflater` as `ZipReader` uses it, with the same rules (this folder's README).
public enum RawDeflate {

    /// The bytes `stream` inflates to, exactly `size` of them.
    ///
    /// The caller bounds `size`: the output is one buffer of that size, allocated before the first block is read, which
    /// never grows. A stream that would pass `size`, falls short of it, has a byte after its last block or breaks the
    /// format throws `damaged`, and so does a size under zero, which no stream inflates to.
    public static func inflate(_ stream: Data, size: Int) throws(ZipFailure) -> Data {
        guard size >= 0 else { throw .damaged }
        return try Inflater.inflate(stream, size: size)
    }
}
