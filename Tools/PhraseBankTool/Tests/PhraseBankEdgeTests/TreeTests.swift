import Foundation
@testable import PhraseBankEdge
import PhraseBankPublishing
import Testing

@Suite("Phrase bank tool - folders and commits")
struct TreeTests {
    private let scratch: Scratch
    private let main = "refs/heads/main"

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

    @Test("A folder that is a link is refused at any level under the root, which may be one itself")
    func linkedFolders() throws {
        try scratch.write("x", "outside/r1/file")
        try scratch.write("x", "real/bank/file")
        let files = FileManager.default
        try files.createSymbolicLink(
            atPath: scratch.path + "/real/publication", withDestinationPath: scratch.path + "/outside")
        try files.createSymbolicLink(
            atPath: scratch.path + "/root", withDestinationPath: scratch.path + "/real")
        let tree = FolderTree(scratch.path + "/root")
        #expect(try tree.paths(under: "bank") == ["bank/file"])
        #expect(try tree.bytes(of: "bank/file", limit: 3) == Data("x".utf8))
        for folder in ["publication", "publication/r1", ""] {
            #expect(throws: EdgeFailure.self, "\(folder)") { try tree.paths(under: folder) }
        }
        #expect(throws: EdgeFailure.self) { try tree.bytes(of: "publication/r1/file", limit: 3) }
        #expect(throws: EdgeFailure.self) { try tree.bytes(of: "bank/file/more", limit: 3) }
    }

    @Test("A build writes nothing through a linked folder of the clone")
    func linkedOutput() async throws {
        try scratch.write("""
            {"schema": 1, "market": "it-IT", "part": "curated", "minimumBuild": 1,
             "trades": [{"id": "cook", "names": {"shown": "Cuoco/a", "aliases": []}, "occupations": [],
              "qualifications": [], "lines": ["l1"]}],
             "lines": [{"id": "l1", "section": "duty", "texts": ["Uno"], "source": "prestocv"}]}
            """, "data/bank/it-IT.curated.json")
        try scratch.write("x", "outside/kept")
        try scratch.write("x", "data/publication/note")
        try scratch.git("init", "-q", "-b", "main", "data")
        try scratch.git("-C", "data", "commit", "-q", "--allow-empty", "-m", "Test")
        try FileManager.default.createSymbolicLink(
            atPath: scratch.path + "/data/publication/files", withDestinationPath: scratch.path + "/outside")
        let made = await PhraseBankCommand.run(
            ["build", "--generation", "1", "--data", scratch.path + "/data", "--branch", main], edge: MachineEdge())
        #expect(made.status == 1 && made.standardError.contains("publication/files: "), "\(made.standardError)")
        #expect(try FileManager.default.contentsOfDirectory(atPath: scratch.path + "/outside") == ["kept"])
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
        let tree = try CommitTree(merged, of: scratch.path, on: main)
        #expect(try tree.paths(under: "bank") == ["bank/à.json"])
        #expect(try tree.bytes(of: "bank/à.json", limit: 100) == Data("old\n".utf8))
        #expect(try tree.bytes(of: "bank/à.json", limit: 1) == Data("ol".utf8))
        #expect(try tree.bytes(of: "bank/more.json", limit: 100) == nil)

        try scratch.git("checkout", "-q", "-b", "side")
        let side = try scratch.commit()
        #expect(throws: EdgeFailure.self) { try CommitTree(side, of: scratch.path, on: main) }
        #expect(throws: EdgeFailure.self) { try CommitTree(merged, of: scratch.path, on: "refs/heads/none") }
        #expect(throws: EdgeFailure.self) { try CommitTree(merged, of: scratch.path, on: "--all") }
        for name in ["main", String(merged.prefix(12)), merged.uppercased() + "0", String(repeating: "0", count: 40)] {
            #expect(throws: EdgeFailure.self) { try CommitTree(name, of: scratch.path, on: main) }
        }
        let blob = try scratch.git("rev-parse", "\(merged):bank/à.json")
        #expect(throws: EdgeFailure.self) { try CommitTree(blob, of: scratch.path, on: main) }
    }

    @Test("A branch is one full name of a branch, which no tag of a like name stands for")
    func branches() throws {
        try scratch.git("init", "-q", "-b", "main")
        let merged = try scratch.commit()
        try scratch.git("update-ref", "refs/remotes/origin/main", merged)
        try scratch.git("checkout", "-q", "-b", "side")
        let side = try scratch.commit()
        for tag in ["origin/main", "main", "refs/remotes/origin/main", "refs/heads/gone"] {
            try scratch.git("update-ref", "refs/tags/" + tag, side)
        }
        let remote = "refs/remotes/origin/main"
        #expect(try CommitTree(merged, of: scratch.path, on: remote).paths(under: "").isEmpty)
        for name in [remote, main, "origin/main", "main", "refs/heads/gone", "refs/tags/main", side, "HEAD"] {
            #expect(throws: EdgeFailure.self, "\(name)") { try CommitTree(side, of: scratch.path, on: name) }
        }
        #expect(throws: EdgeFailure.self) { try CommitTree(merged, of: scratch.path, on: main + "^{commit}") }
    }

    @Test("What a hook or a shell set for another repository changes nothing")
    func environment() throws {
        let other = try Scratch()
        try other.git("init", "-q", "-b", "main")
        _ = try other.commit()
        try scratch.git("init", "-q", "-b", "main")
        try scratch.write("x", "bank/a.json")
        let commit = try scratch.commit()
        var environment = ProcessInfo.processInfo.environment
        environment["GIT_DIR"] = other.path + "/.git"
        let tree = try CommitTree(commit, of: scratch.path, on: main, environment: environment)
        #expect(try tree.bytes(of: "bank/a.json", limit: 10) == Data("x".utf8))
    }

    @Test("An object that a replacement stands for is read as the commit has it")
    func replacedObjects() throws {
        try scratch.git("init", "-q", "-b", "main")
        try scratch.write("old", "bank/a.json")
        let merged = try scratch.commit()
        try scratch.write("other", "elsewhere")
        let other = try scratch.git("hash-object", "-w", scratch.path + "/elsewhere")
        try scratch.git("replace", try scratch.git("rev-parse", "\(merged):bank/a.json"), other)
        let tree = try CommitTree(merged, of: scratch.path, on: main)
        #expect(try tree.bytes(of: "bank/a.json", limit: 100) == Data("old".utf8))
    }

    @Test("A link in a commit is refused with the folder that holds it")
    func committedLink() throws {
        try scratch.git("init", "-q", "-b", "main")
        try scratch.write("x", "bank/a.json")
        try FileManager.default.createSymbolicLink(
            atPath: scratch.path + "/bank/link.json", withDestinationPath: "a.json")
        let tree = try CommitTree(try scratch.commit(), of: scratch.path, on: main)
        #expect(throws: EdgeFailure.self) { try tree.paths(under: "bank") }
        #expect(try tree.bytes(of: "bank/link.json", limit: 10) == nil)
        #expect(try tree.paths(under: "other").isEmpty)
    }
}
