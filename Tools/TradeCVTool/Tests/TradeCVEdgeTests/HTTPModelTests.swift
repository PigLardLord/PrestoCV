import Foundation
import Synchronization
import Testing
import TradeCVEdge
import TradeCVGeneration

/// A server on this machine that answers the first request it gets: `head`, then `bodyBytes` bytes of body, with no
/// length given, so the client cannot know the size before it reads.
private final class Seen: Sendable {
    let text = Mutex("")
}

private final class LocalServer: Sendable {
    let port: UInt16
    private let listener: Int32
    private let seen = Seen()

    /// With `listening` false the socket is bound and never listens, and nothing accepts: a port that refuses every
    /// connection for as long as the server lives, which no other test can be given meanwhile.
    init(status: Int = 200, bodyBytes: Int, listening: Bool = true) throws {
        signal(SIGPIPE, SIG_IGN)
        #if canImport(Glibc)
        let kind = Int32(SOCK_STREAM.rawValue)
        #else
        let kind = SOCK_STREAM
        #endif
        let descriptor = socket(AF_INET, kind, 0)
        guard descriptor >= 0 else { throw POSIXError(.EIO) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = UInt32(0x7F00_0001).bigEndian
        address.sin_port = 0
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard bound == 0, !listening || listen(descriptor, 1) == 0 else {
            close(descriptor)
            throw POSIXError(.EADDRINUSE)
        }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) }
        }
        port = UInt16(bigEndian: address.sin_port)
        listener = descriptor
        guard listening else { return }
        let seen = self.seen
        Thread.detachNewThread {
            let client = accept(descriptor, nil, nil)
            guard client >= 0 else { return }
            var request = Data()
            var buffer = [UInt8](repeating: 0, count: 65_536)
            while !request.suffix(4).elementsEqual("\r\n\r\n".utf8), request.count < 1_000_000 {
                let count = read(client, &buffer, buffer.count)
                if count <= 0 { break }
                request.append(contentsOf: buffer.prefix(count))
                if let text = String(data: request, encoding: .utf8), text.contains("\r\n\r\n") { break }
            }
            seen.text.withLock { $0 = String(decoding: request, as: UTF8.self) }
            let head = "HTTP/1.1 \(status) X\r\nContent-Type: application/json\r\nConnection: close\r\n\r\n"
            _ = Array(head.utf8).withUnsafeBufferPointer { write(client, $0.baseAddress, $0.count) }
            let chunk = [UInt8](repeating: UInt8(ascii: "a"), count: 65_536)
            var sent = 0
            while sent < bodyBytes {
                let count = write(client, chunk, min(chunk.count, bodyBytes - sent))
                if count <= 0 { break }
                sent += count
            }
            close(client)
        }
    }

    deinit { close(listener) }

    var url: URL { URL(string: "http://127.0.0.1:\(port)/v1/chat")! }
    var request: String { seen.text.withLock { $0 } }
}

@Suite("The provider over HTTP: the body is counted as it arrives")
struct HTTPModelTests {
    private let key = APIKey(value: ["fake", "http", String(repeating: "k3", count: 6)].joined(separator: "-"))

    @Test("a body of 3 MiB is cut at the limit and one byte, never read whole")
    func bodyOverTheLimit() async throws {
        let server = try LocalServer(bodyBytes: 3 * 1_048_576)

        let reply = try await HTTPModel().send(Data("{}".utf8), to: server.url, key: key)

        #expect(reply.status == 200)
        #expect(reply.body.count == Limits.replyBytes + 1)
    }

    @Test("a body within the limit comes whole, and the request carries the key and the body")
    func smallBody() async throws {
        let server = try LocalServer(status: 401, bodyBytes: 1_000)

        let reply = try await HTTPModel().send(Data(#"{"a":1}"#.utf8), to: server.url, key: key)
        let request = server.request
        let carriesTheKey = request.contains("Bearer " + key.value)

        #expect(reply.status == 401)
        #expect(reply.body.count == 1_000)
        #expect(carriesTheKey)
        #expect(request.hasPrefix("POST /v1/chat"))
    }

    @Test("a body of exactly the limit is not cut")
    func bodyAtTheLimit() async throws {
        let server = try LocalServer(bodyBytes: Limits.replyBytes)

        let reply = try await HTTPModel().send(Data("{}".utf8), to: server.url, key: key)

        #expect(reply.body.count == Limits.replyBytes)
    }

    @Test("a server that is not there is a transport failure that never holds the key")
    func noServer() async throws {
        // A port that is bound and never listens, held until the test ends: the connection is refused, and no other test
        // can be given the port, as it could after a close.
        let server = try LocalServer(bodyBytes: 0, listening: false)
        defer { withExtendedLifetime(server) {} }
        let url = server.url

        let failure = await #expect(throws: TransportFailure.self) {
            try await HTTPModel().send(Data("{}".utf8), to: url, key: key)
        }
        let showsTheKey = failure?.message.contains(key.value) ?? false

        #expect(failure != nil)
        #expect(!showsTheKey)
    }
}
