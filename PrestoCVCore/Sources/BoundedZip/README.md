# BoundedZip

`BoundedZip` reads the entries a caller wants from a ZIP archive, in memory, within bounds the caller gives (#166). It
is a module of its own, written in Swift with Foundation only, so it builds on iOS, macOS, Linux and Android: it
inflates deflated entries with its own decoder, since Apple's Compression is not on Linux or Android. It has no
dependency, and nothing of the import is in it: PrestoCV reads LinkedIn's data archive with it.

```swift
let files = try ZipReader.entries(named: ["Positions.csv"], in: archive, limits: limits)
```

Its inflater has one public entry of its own, for a raw DEFLATE stream outside an archive, of a size the caller knows
(see [The raw entry](#the-raw-entry)). The screen walk's tool (`Tools/ScreenWalk`) reads PNG pictures with it.

The archive is untrusted input (R8 in `docs/architecture/rules.md`). The reader:

- reads the archive's bytes only: it writes nothing, follows no path and opens no entry it was not asked for;
- takes each entry's size and place from the central directory, never from its local header;
- checks every bound before the bytes it bounds are read.

## What it reads

- **Wanted entries:** an entry is wanted when its name, ignoring case, is one of the names asked for, at the root of
  the archive or in one folder (`Positions.csv`, `Export/positions.csv`). A deeper entry, a folder entry and a name
  that is not UTF-8 are not wanted. An entry more than one folder deep (`Export/Deep/Positions.csv`) is ignored: it is
  never opened (not checked for encryption, its method, its size or its CRC-32), and it does not refuse the archive.
  Of two asked names that differ only in case, the one that sorts first names the entry.
- **Stored entries** (method 0), whose bytes are kept as they are, and **deflated entries** (method 8), which the
  inflater below inflates. The CRC-32 is checked on the bytes once read, and a deflated entry must inflate to exactly
  the size the central directory declares.
- **Sizes after the data:** a writer that streams its output leaves the sizes and the CRC-32 out of the local header
  (bit 3) and writes them after the data. The reader reads them from the central directory, so such an archive reads
  the same.
- **No overlap:** no two entries, wanted or not, have their local headers at one place, and a wanted entry's bytes end
  at or before the next entry's local header (or the central directory), so a forged size cannot reach into another
  entry: for a deflated entry, its compressed bytes end there. When bit 3 is not set, the local header's CRC-32 and
  sizes must be the central record's. All of it is checked before any entry's bytes are read.

## The inflater

`Inflater` decodes a raw DEFLATE stream (RFC 1951): stored blocks, and blocks of fixed and dynamic Huffman codes, a
code a bit at a time, as zlib's reference decoder `puff` does. It reads the archive's bytes in place, without a copy.

- **Bounded output.** The output is one buffer of the declared size, allocated before the first block, and it never
  grows. A byte, a copy or a stored block that would pass it is refused at once, so a stream that holds more than it
  declares (a ZIP bomb) stops at its declared size. The result is a `Data` copied once from that buffer, so the peak
  is twice the entry's declared size. That size has passed the entry's bound, the total and the ratio before the
  stream is read, so no stream allocates past the limits.
- **Bounded work.** Every code reads one bit at least and every copy writes the output, so the work follows the
  entry's compressed bytes and its declared size, and the reader bounds both by the same limits: a deflated entry's
  compressed size counts against `maximumEntryBytes`, and the total counts each wanted entry at the larger of its two
  sizes, all before any of it is inflated (see the bounds below). Without it a stream of empty blocks (non-final
  dynamic blocks of 11 or 12 bytes that code nothing, each rebuilding its tables) would be ratio-checked against a
  declared size of 0 and cost about 70 ns per compressed byte, 7 s of one core for 100 MB. Empty blocks are not refused
  as such, nor is a stream longer than its content: a sync flush writes an empty stored block and a partial flush an
  empty fixed one, and a writer that flushes after every line makes a stream several times its text, so real archives
  hold both. Measured in a release build on Linux (x86-64), the worst stream the limits of LinkedIn's archive let in
  (empty dynamic blocks, declared size 0) inflates in 0.35 s at 4.8 MB, the most one entry may hold of the 5 MB bound,
  and in 0.67 s at 9.6 MB, the most all the entries together may hold of the 10 MB bound.
- **The whole stream, exactly.** The last block must fill the declared size, and no byte may follow it: a stream that
  ends early, falls short of its size or has bytes after its end is damaged.
- **Never a trap.** A stream that breaks the format is `damaged`: a block of type 3; a stored block whose length's
  complement is wrong; more than 286 literal and length codes or 30 distance codes; a code length code that is not
  complete; a repeat with no length before it, or past the counts; an over-subscribed or incomplete code (but the
  format's one code of one bit, and no distance code at all); a code that an incomplete code leaves unused; the fixed
  codes no stream uses (lengths 286 and 287, distances 30 and 31); a copy from before the output's start. A block
  with no end-of-block code never ends, so its stream ends early.

## The raw entry

`RawDeflate.inflate(_:size:)` inflates a raw DEFLATE stream that is not in a ZIP archive to exactly `size` bytes, with
the inflater above and its rules: a stream that would pass the size, falls short of it, has a byte after its last block
or breaks the format is `damaged`, and so is a size under zero. The caller bounds the size, since no `ZipLimits` stand
before it: the output buffer of that size is allocated before the first block is read. The caller also takes off any
wrapper around the stream; a PNG picture's pixels, for example, are a zlib stream, a 2-byte header and a 4-byte
Adler-32 around the raw stream (#731).

```swift
let scanlines = try RawDeflate.inflate(zlibStream.dropFirst(2).dropLast(4), size: height * (1 + width * 4))
```

## The bounds

`ZipLimits` holds five bounds, and an archive over one is refused as `tooLarge` with the bound's name:

| Bound | Checked | Refused as |
|---|---|---|
| `maximumArchiveBytes` | before anything is read | `tooLarge(.archiveBytes)` |
| `maximumEntries` | from the end record, before the central directory is read | `tooLarge(.entries)` |
| `maximumEntryBytes` | for each wanted entry, its declared size and its compressed size (a stored entry's is the same), before its bytes are read | `tooLarge(.entryBytes)` |
| `maximumTotalBytes` | for the wanted entries together, each counted at the larger of its declared and its compressed size, before any of their bytes is read | `tooLarge(.totalBytes)` |
| `maximumCompressionRatio` | for each wanted entry: its declared size against its compressed bytes (200 to 1 unless the caller gives another; a stored entry is at 1 to 1) | `tooLarge(.compressionRatio)` |

## What it refuses

A refusal is a code of `ZipFailure`, never a name from the archive. Nothing is returned in part: the first failure
ends the reading.

| Failure | When |
|---|---|
| `damaged` | No end record in the last 65,557 bytes; a size or an offset the device's number cannot hold; a central directory outside the archive, or whose records do not fill it exactly; a local header without its signature, or that names the entry or its method otherwise, or whose CRC-32 or sizes differ from the central record's (bit 3 not set); two local headers at one place; bytes that run into the next entry or past the central directory; a stored entry whose two sizes differ; a deflated entry whose stream breaks the format or inflates to another size than it declares (the inflater above); a CRC-32 that does not match. A cut archive is damaged. |
| `unsafeName` | Any entry, wanted or not, whose name has a `..` part, a leading `/`, a backslash or a control character. |
| `duplicateName` | Two entries with the same wanted name, whatever their folder or case. |
| `encrypted` | A wanted entry with an encryption flag (bit 0 or bit 6) or the AES method (99). |
| `unsupported` | A ZIP64 archive, an archive split across disks, or a wanted entry that is ZIP64, starts on another disk or is in another method than stored or deflated (Deflate64, bzip2, LZMA...). |
| `nestedArchive` | A wanted entry that is a ZIP archive itself, once inflated. It is never opened. |

An entry that is not wanted is never checked for encryption, its method or its bytes: it is never read.

## Tests

`BoundedZipTests` builds every archive in memory with `ZipWriter` and every crafted stream with `DeflateWriter`
(`BoundedZipTestSupport`), which can give any field the value a damaged or hostile archive or stream holds. They also
read streams zlib deflated at several levels, and archives that Python's `zipfile` and Info-ZIP's `zip` wrote, stored
and deflated; the commands that made them are beside them. They cover every line and region of the module. The tests
of the raw entry import the module without `@testable`, as a caller outside it does.
