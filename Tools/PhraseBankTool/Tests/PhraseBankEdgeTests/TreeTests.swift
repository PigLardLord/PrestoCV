import Foundation
import PhraseBankEdge
import PhraseBankPublishing
import Testing

@Suite("Phrase bank tool - folders and commits")
struct TreeTests {
    private let scratch: Scratch

    init() throws { scratch = try Scratch() }

    // MARK: A folder

    @Test("A folder lists every file under it, and reads one up to a byte over the limit")
    func folder() throws {
        try scratch.write("12345", "a/b/one.json")
        try scratch.write("x", "a/.hidden")
        try scratch.write("x", "other")
        let tree = FolderTree(scratch.path)
        #expect(try tree.paths(under: "a") == ["a/.hidden", "a/b/one.json"])
        #expect(try tree.paths(under: "none").isEmpty)
        #expect(try tree.paths(under: "").count == 3)
        #expect(try tree.bytes(of: "a/b/one.json", limit: 3) == Data("1234".utf8))
        #expect(try tree.bytes(of: "a/none", limit: 3) == nil)
        #expect(throws: EdgeFailure.self) { try tree.bytes(of: "a/b", limit: 3) }
    }

    @Test("A link is refused in a folder, whatever it leads to")
    func links() throws {
        try scratch.write("x", "outside")
        try scratch.write("x", "a/file")
        try FileManager.default.createSymbolicLink(
            atPath: scratch.path + "/a/link", withDestinationPath: scratch.path + "/outside")
        let tree = FolderTree(scratch.path)
        #expect(throws: EdgeFailure.self) { try tree.paths(under: "a") }
        #expect(throws: EdgeFailure.self) { try tree.bytes(of: "a/link", limit: 3) }
    }

    @Test("A file is written with its folders, stays when it is the same, and is replaced only when that is asked")
    func writing() throws {
        let edge = MachineEdge(), path = scratch.path + "/new/deep/file"
        try edge.write(Data("one".utf8), to: path, replacing: false)
        try edge.write(Data("one".utf8), to: path, replacing: false)
        #expect(throws: EdgeFailure.self) { try edge.write(Data("on".utf8), to: path, replacing: false) }
        #expect(throws: EdgeFailure.self) { try edge.write(Data("one!".utf8), to: path, replacing: false) }
        #expect(try edge.file(at: path, limit: 9) == Data("one".utf8))
        try edge.write(Data("two".utf8), to: path, replacing: true)
        #expect(try edge.file(at: path, limit: 9) == Data("two".utf8))
    }

    // MARK: A commit

    @Test("A commit is read as it was, whatever the folder holds now, by whole commits of the branch alone")
    func commit() throws {
        try scratch.git("init", "-q", "-b", "main")
        try scratch.write("old\n", "bank/à.json")
        let merged = try scratch.commit()
        try scratch.write("new", "bank/à.json")
        try scratch.write("new", "bank/more.json")
        let tree = try CommitTree(merged, of: scratch.path, on: "main")
        #expect(try tree.paths(under: "bank") == ["bank/à.json"])
        #expect(try tree.bytes(of: "bank/à.json", limit: 100) == Data("old\n".utf8))
        #expect(try tree.bytes(of: "bank/à.json", limit: 1) == Data("ol".utf8))
        #expect(try tree.bytes(of: "bank/more.json", limit: 100) == nil)

        try scratch.git("checkout", "-q", "-b", "side")
        let side = try scratch.commit()
        #expect(throws: EdgeFailure.self) { try CommitTree(side, of: scratch.path, on: "main") }
        #expect(throws: EdgeFailure.self) { try CommitTree(merged, of: scratch.path, on: "none") }
        #expect(throws: EdgeFailure.self) { try CommitTree(merged, of: scratch.path, on: "--all") }
        for name in ["main", String(merged.prefix(12)), merged.uppercased() + "0", String(repeating: "0", count: 40)] {
            #expect(throws: EdgeFailure.self) { try CommitTree(name, of: scratch.path, on: "main") }
        }
        let blob = try scratch.git("rev-parse", "\(merged):bank/à.json")
        #expect(throws: EdgeFailure.self) { try CommitTree(blob, of: scratch.path, on: "main") }
    }

    @Test("An object that a replacement stands for is read as the commit has it")
    func replacedObjects() throws {
        try scratch.git("init", "-q", "-b", "main")
        try scratch.write("old", "bank/a.json")
        let merged = try scratch.commit()
        try scratch.write("other", "elsewhere")
        let other = try scratch.git("hash-object", "-w", scratch.path + "/elsewhere")
        try scratch.git("replace", try scratch.git("rev-parse", "\(merged):bank/a.json"), other)
        let tree = try CommitTree(merged, of: scratch.path, on: "main")
        #expect(try tree.bytes(of: "bank/a.json", limit: 100) == Data("old".utf8))
    }

    @Test("A link in a commit is refused with the folder that holds it")
    func committedLink() throws {
        try scratch.git("init", "-q", "-b", "main")
        try scratch.write("x", "bank/a.json")
        try FileManager.default.createSymbolicLink(
            atPath: scratch.path + "/bank/link.json", withDestinationPath: "a.json")
        let tree = try CommitTree(try scratch.commit(), of: scratch.path, on: "main")
        #expect(throws: EdgeFailure.self) { try tree.paths(under: "bank") }
        #expect(try tree.bytes(of: "bank/link.json", limit: 10) == nil)
        #expect(try tree.paths(under: "other").isEmpty)
    }
}
