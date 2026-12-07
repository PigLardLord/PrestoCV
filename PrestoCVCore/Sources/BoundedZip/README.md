# BoundedZip

`BoundedZip` reads the entries a caller wants from a ZIP archive, in memory, within bounds the caller gives (#166). It
is a module of its own, written in Swift with Foundation only, so it builds on iOS, macOS, Linux and Android. It has no
dependency, and nothing of the import is in it: PrestoCV reads LinkedIn's data archive with it.

```swift
let files = try ZipReader.entries(named: ["Positions.csv"], in: archive, limits: limits)
```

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
- **Stored entries** (method 0), whose bytes are kept as they are. Their CRC-32 is checked.
- **Sizes after the data:** a writer that streams its output leaves the sizes and the CRC-32 out of the local header
  (bit 3) and writes them after the data. The reader reads them from the central directory, so such an archive reads
  the same.
- **No overlap:** no two entries, wanted or not, have their local headers at one place, and a wanted entry's bytes end
  at or before the next entry's local header (or the central directory), so a forged size cannot reach into another
  entry. When bit 3 is not set, the local header's CRC-32 and sizes must be the central record's. All of it is checked
  before any entry's bytes are read.

A compressed entry (deflate, method 8) is not read yet: it is refused as `unsupported` until the reader inflates.

## The bounds

`ZipLimits` holds four bounds, and an archive over one is refused as `tooLarge` with the bound's name:

| Bound | Checked | Refused as |
|---|---|---|
| `maximumArchiveBytes` | before anything is read | `tooLarge(.archiveBytes)` |
| `maximumEntries` | from the end record, before the central directory is read | `tooLarge(.entries)` |
| `maximumEntryBytes` | for each wanted entry, before its bytes are read | `tooLarge(.entryBytes)` |
| `maximumTotalBytes` | for the wanted entries together, before any of their bytes is read | `tooLarge(.totalBytes)` |

## What it refuses

A refusal is a code of `ZipFailure`, never a name from the archive. Nothing is returned in part: the first failure
ends the reading.

| Failure | When |
|---|---|
| `damaged` | No end record in the last 65,557 bytes; a central directory outside the archive, or whose records do not fill it exactly; a local header without its signature, or that names the entry or its method otherwise, or whose CRC-32 or sizes differ from the central record's (bit 3 not set); two local headers at one place; bytes that run into the next entry or past the central directory; a stored entry whose two sizes differ; a CRC-32 that does not match. A cut archive is damaged. |
| `unsafeName` | Any entry, wanted or not, whose name has a `..` part, a leading `/`, a backslash or a control character. |
| `duplicateName` | Two entries with the same wanted name, whatever their folder or case. |
| `encrypted` | A wanted entry with an encryption flag (bit 0 or bit 6) or the AES method (99). |
| `unsupported` | A ZIP64 archive, an archive split across disks, or a wanted entry that is ZIP64, starts on another disk or is in another method than stored. |
| `nestedArchive` | A wanted entry that is a ZIP archive itself. It is never opened. |

An entry that is not wanted is never checked for encryption, its method or its bytes: it is never read.

## Tests

`BoundedZipTests` builds every archive in memory with `ZipWriter` (`BoundedZipTestSupport`), which can give any field
the value a damaged or hostile archive holds, and reads two archives that Python's `zipfile` wrote. They cover every
line and region of the module.
