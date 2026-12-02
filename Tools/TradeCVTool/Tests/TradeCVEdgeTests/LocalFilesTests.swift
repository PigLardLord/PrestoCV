import Foundation
import Synchronization
import Testing
@testable import TradeCVEdge
import TradeCVGeneration

private func scratchFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("trade-cv-edge-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

@Suite("Local files: the ledger is one file that several runs book into")
struct LocalFilesTests {
    /// Eight runs, each wanting to book one unit of a cap of five: the sum is read and the line added in one step, so
    /// exactly five bookings are made, whatever the order of the runs.
    @Test("runs that read the sum and then book never go over the cap, whatever their order")
    func concurrentBookings() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("ledger.jsonl").path
        let files = LocalFiles()
        try files.prepareAppend(path)

        // One thread each, so that the runs really overlap.
        let done = DispatchGroup()
        for _ in 1...8 {
            done.enter()
            Thread.detachNewThread {
                try? files.appendDeciding(to: path) { contents in
                    let booked = contents.filter { $0 == UInt8(ascii: "\n") }.count
                    // The pause between the read and the booking is where an unlocked ledger loses a line.
                    usleep(20_000)
                    return booked + 1 <= 5 ? Data("booked\n".utf8) : nil
                }
                done.leave()
            }
        }
        done.wait()
        let text = String(decoding: try files.read(path), as: UTF8.self)

        #expect(text.split(separator: "\n").count == 5)
    }

    @Test("a line appended after the file grew is added at its end, and no other line is lost")
    func appendsAtTheEnd() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("ledger.jsonl").path
        let files = LocalFiles()
        try files.prepareAppend(path)

        try files.append(Data("one\n".utf8), to: path)
        try files.appendDeciding(to: path) { contents in
            #expect(String(decoding: contents, as: UTF8.self) == "one\n")
            return Data("two\n".utf8)
        }
        try files.appendDeciding(to: path) { _ in nil }

        #expect(String(decoding: try files.read(path), as: UTF8.self) == "one\ntwo\n")
    }
}

@Suite("Local files: a CV is made exclusively")
struct CreateTests {
    @Test("create makes the file and its folder, and refuses a file that is there, which stays byte for byte")
    func exclusive() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("out/cv.json").path
        let files = LocalFiles()

        try files.create(Data("first".utf8), at: path)
        let refusal = #expect(throws: FileExists.self) { try files.create(Data("second".utf8), at: path) }

        #expect(refusal == FileExists(path: path))
        #expect(String(decoding: try files.read(path), as: UTF8.self) == "first")
    }

    private struct DiskFull: Error {}

    @Test("a write that fails leaves nothing at the final name and no temporary file, and a later run can make the CV")
    func failedWrite() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("cv.json").path
        let failing = LocalFiles(writing: { descriptor, data in
            // Half of the bytes reach the file, then the disk is full.
            _ = data.prefix(data.count / 2).withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
            throw DiskFull()
        })

        #expect(throws: DiskFull.self) { try failing.create(Data("whole CV".utf8), at: path) }

        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == [])
        try LocalFiles().create(Data("whole CV".utf8), at: path)
        #expect(String(decoding: try LocalFiles().read(path), as: UTF8.self) == "whole CV")
    }

    @Test("a file that is there leaves no temporary file behind")
    func existingLeavesNoTemporary() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("cv.json").path
        let files = LocalFiles()
        try files.create(Data("first".utf8), at: path)

        #expect(throws: FileExists.self) { try files.create(Data("second".utf8), at: path) }

        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["cv.json"])
    }

    private static let noHardLinks: LocalFiles.Linker = { _, _ in EPERM }

    @Test("on a filesystem without hard links the CV is made at its name, and no temporary file is left")
    func noHardLinksFallback() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("cv.json").path
        let files = LocalFiles(writing: LocalFiles.writeAndSync, linking: Self.noHardLinks)

        try files.create(Data("whole CV".utf8), at: path)

        #expect(String(decoding: try LocalFiles().read(path), as: UTF8.self) == "whole CV")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["cv.json"])
    }

    @Test("without hard links, a file that appears first stays byte for byte and the run says it exists")
    func noHardLinksFileAppears() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("cv.json").path
        let files = LocalFiles(writing: LocalFiles.writeAndSync, linking: { _, new in
            FileManager.default.createFile(atPath: new, contents: Data("other".utf8))
            return EPERM
        })

        let refusal = #expect(throws: FileExists.self) { try files.create(Data("mine".utf8), at: path) }

        #expect(refusal == FileExists(path: path))
        #expect(String(decoding: try LocalFiles().read(path), as: UTF8.self) == "other")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["cv.json"])
    }

    @Test("without hard links, a failed write does not remove a file another run renamed over the name meanwhile")
    func noHardLinksRenamedOver() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("cv.json").path
        let other = folder.appendingPathComponent("other.json").path
        try Data("other run".utf8).write(to: URL(fileURLWithPath: other))
        let calls = Mutex(0)
        let files = LocalFiles(writing: { descriptor, data in
            let call = calls.withLock { count -> Int in count += 1; return count }
            if call == 1 {
                _ = data.withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
                return
            }
            // Meanwhile another run renames its file over the name; then this write fails.
            rename(other, path)
            throw DiskFull()
        }, linking: Self.noHardLinks)

        #expect(throws: DiskFull.self) { try files.create(Data("whole CV".utf8), at: path) }

        #expect(String(decoding: try LocalFiles().read(path), as: UTF8.self) == "other run")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["cv.json"])
    }

    @Test("without hard links, a symlink at the name is refused as existing and neither it nor its target changes")
    func noHardLinksSymlinkAtName() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("cv.json").path
        let target = folder.appendingPathComponent("target.json").path
        try Data("target bytes".utf8).write(to: URL(fileURLWithPath: target))
        try FileManager.default.createSymbolicLink(atPath: path, withDestinationPath: target)
        let files = LocalFiles(writing: LocalFiles.writeAndSync, linking: Self.noHardLinks)

        let refusal = #expect(throws: FileExists.self) { try files.create(Data("mine".utf8), at: path) }

        #expect(refusal == FileExists(path: path))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: path) == target)
        #expect(String(decoding: try LocalFiles().read(target), as: UTF8.self) == "target bytes")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() == ["cv.json", "target.json"])
    }

    @Test("without hard links, a write that fails leaves nothing at the name and no temporary file")
    func noHardLinksWriteFails() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("cv.json").path
        let calls = Mutex(0)
        let files = LocalFiles(writing: { descriptor, data in
            let call = calls.withLock { count -> Int in count += 1; return count }
            // The temporary file is written whole; the write to the final name gets half of the bytes, then fails.
            let part = call == 1 ? data : data.prefix(data.count / 2)
            _ = part.withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
            if call > 1 { throw DiskFull() }
        }, linking: Self.noHardLinks)

        #expect(throws: DiskFull.self) { try files.create(Data("whole CV".utf8), at: path) }

        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == [])
    }
}
