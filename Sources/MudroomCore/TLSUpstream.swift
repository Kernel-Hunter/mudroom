#if canImport(Network)
import Darwin
import Foundation
import Network

/// The key broker's TLS client (macOS): a Network.framework connection that
/// checks the server's certificate and host name against the system trust
/// store, with TLS 1.2 or later and HTTP/1.1 only. There is no plain-text
/// fallback: if the handshake fails, the connection fails.
///
/// The proxy relays between plain descriptors, so this hands it one end of
/// a socket pair and pumps the other end through the TLS connection.
public struct TLSUpstream: BrokerTransport {
    public init() {}

    public func connect(host: String, port: UInt16, timeout: TimeInterval, cancelled: () -> Bool) -> Result<Int32, MudroomError> {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return .failure(.invalid("bad port \(port)")) }
        var pair: [Int32] = [-1, -1]
        guard socketpair(AF_UNIX, SOCK_STREAM, 0, &pair) == 0 else {
            return .failure(.posix("socketpair", host, errno))
        }
        for fd in pair {
            var one: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
        }
        let tls = NWProtocolTLS.Options()
        let sec = tls.securityProtocolOptions
        sec_protocol_options_set_min_tls_protocol_version(sec, .TLSv12)
        sec_protocol_options_set_tls_server_name(sec, host)
        sec_protocol_options_add_tls_application_protocol(sec, "http/1.1")
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: NWParameters(tls: tls, tcp: tcp))
        let bridge = TLSBridge(connection: connection, fd: pair[1])
        let ready = DispatchSemaphore(value: 0)
        let outcome = LockedBox<Result<Void, MudroomError>?>(nil)
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                if outcome.value == nil { outcome.value = .success(()); ready.signal() } else { bridge.upstreamStateChanged(failed: false) }
            case .failed(let e), .waiting(let e):
                if outcome.value == nil {
                    outcome.value = .failure(.invalid("TLS connection to \(host) failed: \(e)"))
                    ready.signal()
                } else {
                    bridge.upstreamStateChanged(failed: true)
                }
            case .cancelled:
                if outcome.value == nil {
                    outcome.value = .failure(.invalid("TLS connection to \(host) was cancelled"))
                    ready.signal()
                }
                bridge.upstreamStateChanged(failed: true)
            default:
                break
            }
        }
        connection.start(queue: bridge.queue)
        let deadline = Date().addingTimeInterval(timeout)
        while outcome.value == nil {
            if cancelled() || Date() >= deadline {
                if outcome.value == nil { outcome.value = .failure(.invalid(cancelled() ? "proxy stopped" : "TLS handshake with \(host) timed out")) }
                break
            }
            _ = ready.wait(timeout: .now() + 0.2)
        }
        if case .success? = outcome.value {
            bridge.start()
            return .success(pair[0])
        }
        connection.cancel()
        Sock.close(pair[0])
        Sock.close(pair[1])
        if case .failure(let e)? = outcome.value { return .failure(e) }
        return .failure(.invalid("TLS connection to \(host) failed"))
    }
}

/// Copies bytes between a socket-pair end and a TLS connection, both ways.
final class TLSBridge: @unchecked Sendable {
    let queue = DispatchQueue(label: "mudroom.broker.tls")
    private let connection: NWConnection
    private let fd: Int32
    private let lock = NSLock()
    private var closed = false
    private let downDone = DispatchSemaphore(value: 0)

    init(connection: NWConnection, fd: Int32) {
        self.connection = connection
        self.fd = fd
    }

    func start() {
        receiveLoop()
        let t = Thread { [self] in sendLoop() }
        t.name = "mudroom.broker.tls.send"
        t.start()
    }

    /// The TLS connection broke after it was up: end both directions.
    func upstreamStateChanged(failed: Bool) {
        guard failed else { return }
        finish()
    }

    /// Ends everything once: cancels the connection and closes our end of
    /// the socket pair. Data already written to it stays readable.
    private func finish() {
        let first: Bool = lock.withLock {
            defer { closed = true }
            return !closed
        }
        guard first else { return }
        connection.cancel()
        Sock.shutdown(fd, both: true)
        downDone.signal()
        // The reader thread closes the descriptor when it wakes.
    }

    /// TLS to the socket pair.
    private func receiveLoop() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [self] data, _, isComplete, error in
            if let data, !data.isEmpty, !Sock.sendAll(fd, data) {
                return finish()
            }
            if error != nil { return finish() }
            if isComplete {
                // The server is done: the proxy sees end of stream after the
                // last byte. Our half stays open until the proxy lets go.
                Sock.shutdown(fd)
                downDone.signal()
                return
            }
            receiveLoop()
        }
    }

    /// Socket pair to TLS.
    private func sendLoop() {
        var buf = [UInt8](repeating: 0, count: 64 * 1024)
        defer {
            // Wait for the server's side to end (or the proxy to give up),
            // then release the descriptor.
            _ = downDone.wait(timeout: .now() + 900)
            finish()
            Sock.close(fd)
        }
        while true {
            guard let n = Sock.receive(fd, &buf) else { continue }
            if n <= 0 {
                connection.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in })
                return
            }
            let chunk = Data(buf[0..<n])
            let sent = DispatchSemaphore(value: 0)
            let failed = LockedBox(false)
            connection.send(content: chunk, completion: .contentProcessed { e in
                if e != nil { failed.value = true }
                sent.signal()
            })
            sent.wait()
            if failed.value { return }
        }
    }
}
#endif
