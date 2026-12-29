import Foundation
import Synchronization
#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

/// A server of HTTP on this machine alone, for the monitor's test of a live site. A path it was given nothing for
/// answers 404, and a connection has one request.
final class LocalSite: Sendable {
    struct Reply: Sendable {
        var status = 200
        var headers: [String] = []
        var body = Data()
        /// Sends the body again and again until the other side closes.
        var isEndless = false
        /// The pause after each body of an endless one, in microseconds.
        var pause: UInt32 = 0
    }

    struct Failure: Error {}

    let port: Int
    private let listener: Int32
    private let state = Mutex((replies: [String: Reply](), paths: [String]()))

    init() throws {
        #if canImport(Glibc)
        listener = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #else
        listener = socket(AF_INET, SOCK_STREAM, 0)
        #endif
        var address = sockaddr_in(), length = socklen_t(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = UInt32(0x7F00_0001).bigEndian
        let descriptor = listener
        let isListening = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(descriptor, $0, length) == 0 && listen(descriptor, 16) == 0
                    && getsockname(descriptor, $0, &length) == 0
            }
        }
        guard isListening else { throw Failure() }
        port = Int(UInt16(bigEndian: address.sin_port))
        // The thread and its listener last as long as the tests' process.
        Thread { [self] in
            while true {
                let connection = accept(listener, nil, nil)
                guard connection >= 0 else { continue }
                Thread { [self] in
                    answer(on: connection)
                    close(connection)
                }.start()
            }
        }.start()
    }

    var address: String { "http://127.0.0.1:\(port)" }
    /// The paths asked for, in order.
    var paths: [String] { state.withLock { $0.paths } }
    func reply(to path: String, with reply: Reply?) { state.withLock { $0.replies[path] = reply } }

    /// Serves these files in place of every other.
    func serve(_ files: [String: Data]) {
        state.withLock { state in
            state.replies = Dictionary(uniqueKeysWithValues: files.map { ("/" + $0.key, Reply(body: $0.value)) })
        }
    }

    private func answer(on connection: Int32) {
        #if canImport(Darwin)
        var isOn: Int32 = 1
        setsockopt(connection, SOL_SOCKET, SO_NOSIGPIPE, &isOn, socklen_t(MemoryLayout<Int32>.size))
        #endif
        var head: [UInt8] = []
        while !head.suffix(4).elementsEqual([13, 10, 13, 10]) {
            var byte: UInt8 = 0
            guard recv(connection, &byte, 1, 0) == 1 else { return }
            head.append(byte)
        }
        let path = String(decoding: head, as: UTF8.self).split(separator: " ").dropFirst().first.map(String.init) ?? ""
        let reply = state.withLock { state in
            state.paths.append(path)
            return state.replies[path] ?? Reply(status: 404)
        }
        let length = reply.isEndless ? 1_000_000_000_000 : reply.body.count
        let lines = ["HTTP/1.1 \(reply.status) Test", "Content-Length: \(length)", "Connection: close"] + reply.headers
        guard Self.send(Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8), on: connection) else { return }
        repeat {
            guard Self.send(reply.body, on: connection) else { return }
            usleep(reply.pause)
        } while reply.isEndless
    }

    private static func send(_ bytes: Data, on connection: Int32) -> Bool {
        #if canImport(Darwin)
        let flags: Int32 = 0
        #else
        let flags = Int32(MSG_NOSIGNAL)
        #endif
        var rest = bytes[...]
        while !rest.isEmpty {
            #if canImport(Darwin)
            let count = rest.withUnsafeBytes { Darwin.send(connection, $0.baseAddress, $0.count, flags) }
            #else
            let count = rest.withUnsafeBytes { Glibc.send(connection, $0.baseAddress, $0.count, flags) }
            #endif
            guard count > 0 else { return false }
            rest = rest.dropFirst(count)
        }
        return true
    }
}
