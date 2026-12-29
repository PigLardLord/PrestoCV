import Foundation
import Synchronization
#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#elseif canImport(Darwin)
import Darwin
#endif

/// A server of HTTP on this machine alone, which answers each path as the test says and keeps what each request
/// carried, byte for byte. A connection has one request.
final class LoopbackServer: Sendable {
    enum Reply: Sendable {
        case answer(status: Int, headers: [String] = [], body: Data = Data())
        /// Says there is more than it sends, and closes.
        case brokenOff
        /// Never answers.
        case silence
        /// A body with no end, as fast as it is taken.
        case endless
        /// A body with no end, a byte at a time.
        case drip
    }

    private struct State {
        var replies: [String: Reply] = [:]
        var requests: [String] = []
        var isStopped = false
    }

    let port: Int
    private let listener: Int32
    private let state = Mutex(State())
    /// A value when a request has come whole.
    let arrivals: AsyncStream<Void>
    private let arrived: AsyncStream<Void>.Continuation
    /// The bytes of the body sent on each connection, once the other side has closed it.
    let closings: AsyncStream<Int>
    private let closed: AsyncStream<Int>.Continuation
    /// A value when the first piece of a body with no end has left.
    let bodies: AsyncStream<Void>
    private let begun: AsyncStream<Void>.Continuation

    struct Failure: Error { let step: String }

    init() throws {
        #if canImport(Glibc)
        let descriptor = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #else
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        #endif
        guard descriptor >= 0 else { throw Failure(step: "socket") }
        var address = Self.address(port: 0)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let isListening = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(descriptor, $0, length) == 0 && listen(descriptor, 16) == 0
                    && getsockname(descriptor, $0, &length) == 0
            }
        }
        guard isListening else {
            close(descriptor)
            throw Failure(step: "listen")
        }
        listener = descriptor
        port = Int(UInt16(bigEndian: address.sin_port))
        (arrivals, arrived) = AsyncStream.makeStream()
        (closings, closed) = AsyncStream.makeStream()
        (bodies, begun) = AsyncStream.makeStream()
        Thread { [self] in serve() }.start()
    }

    /// Every test ends its server, whose thread holds it until then.
    func stop() {
        state.withLock { $0.isStopped = true }
        // Closing the listener ends a wait for a connection on some systems only: a last connection ends it on all.
        #if canImport(Glibc)
        let last = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #else
        let last = socket(AF_INET, SOCK_STREAM, 0)
        #endif
        var address = Self.address(port: port)
        withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                _ = connect(last, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        close(last)
    }

    fileprivate static func address(port: Int) -> sockaddr_in {
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = UInt32(0x7F00_0001).bigEndian
        address.sin_port = UInt16(port).bigEndian
        return address
    }

    func reply(to path: String, with reply: Reply) { state.withLock { $0.replies[path] = reply } }
    /// The head of each request, in the order they came.
    var requests: [String] { state.withLock { $0.requests } }

    private func serve() {
        while true {
            let connection = accept(listener, nil, nil)
            guard connection >= 0, !state.withLock({ $0.isStopped }) else {
                if connection >= 0 { close(connection) }
                break
            }
            Thread { [self] in
                #if canImport(Darwin)
                var isOn: Int32 = 1
                setsockopt(connection, SOL_SOCKET, SO_NOSIGPIPE, &isOn, socklen_t(MemoryLayout<Int32>.size))
                #endif
                answer(on: connection)
                close(connection)
            }.start()
        }
        close(listener)
    }

    private func answer(on connection: Int32) {
        var head: [UInt8] = []
        while !head.suffix(4).elementsEqual([13, 10, 13, 10]) {
            var byte: UInt8 = 0
            guard recv(connection, &byte, 1, 0) == 1 else { return }
            head.append(byte)
        }
        let text = String(decoding: head, as: UTF8.self)
        let path = text.split(separator: " ").dropFirst().first.map(String.init) ?? ""
        let reply = state.withLock { state in
            state.requests.append(text)
            return state.replies[path] ?? .answer(status: 404)
        }
        arrived.yield()
        switch reply {
        case .answer(let status, let headers, let body):
            let lines = ["HTTP/1.1 \(status) Test", "Content-Length: \(body.count)", "Connection: close"] + headers
            _ = send(Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8) + body, on: connection)
        case .brokenOff:
            _ = send(Data("HTTP/1.1 200 Test\r\nContent-Length: 100\r\n\r\nshort".utf8), on: connection)
        case .silence:
            var byte: UInt8 = 0
            while recv(connection, &byte, 1, 0) > 0 {}
            closed.yield(0)
        case .endless:
            closed.yield(sendWithNoEnd(Data(repeating: 0x61, count: 4_096), pause: 0, on: connection))
        case .drip:
            closed.yield(sendWithNoEnd(Data([0x61]), pause: 20_000, on: connection))
        }
    }

    /// Sends the piece again and again until the other side closes; the pause, in microseconds, is the server's pace.
    private func sendWithNoEnd(_ piece: Data, pause: UInt32, on connection: Int32) -> Int {
        var sent = 0
        guard send(Data("HTTP/1.1 200 Test\r\nContent-Length: 1000000000000\r\n\r\n".utf8), on: connection) else {
            return sent
        }
        while send(piece, on: connection) {
            if sent == 0 { begun.yield() }
            sent += piece.count
            usleep(pause)
        }
        return sent
    }

    private func send(_ bytes: Data, on connection: Int32) -> Bool {
        #if canImport(Darwin)
        let flags: Int32 = 0
        #else
        let flags = Int32(MSG_NOSIGNAL)
        #endif
        var rest = bytes[...]
        while !rest.isEmpty {
            let count = rest.withUnsafeBytes { buffer in
                #if canImport(Darwin)
                Darwin.send(connection, buffer.baseAddress, buffer.count, flags)
                #elseif canImport(Glibc)
                Glibc.send(connection, buffer.baseAddress, buffer.count, flags)
                #else
                Android.send(connection, buffer.baseAddress, buffer.count, flags)
                #endif
            }
            guard count > 0 else { return false }
            rest = rest.dropFirst(count)
        }
        return true
    }
}

/// A port of this machine that nobody listens on, held so that no server can take it meanwhile.
final class SilentPort {
    let number: Int
    private let descriptor: Int32

    init() throws {
        #if canImport(Glibc)
        descriptor = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #else
        descriptor = socket(AF_INET, SOCK_STREAM, 0)
        #endif
        var address = LoopbackServer.address(port: 0)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let descriptor = descriptor
        let isHeld = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(descriptor, $0, length) == 0 && getsockname(descriptor, $0, &length) == 0
            }
        }
        number = Int(UInt16(bigEndian: address.sin_port))
        guard isHeld else { throw LoopbackServer.Failure(step: "hold") }
    }

    deinit { close(descriptor) }
}
