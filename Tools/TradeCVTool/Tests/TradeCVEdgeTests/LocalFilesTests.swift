import Foundation
import Testing
import TradeCVEdge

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
