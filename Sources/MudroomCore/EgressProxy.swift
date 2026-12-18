#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(WinSDK)
import WinSDK
#endif
import Foundation


/// One line of `network.jsonl`: a proxied (or refused) connection.
public struct NetworkLogEntry: Codable, Sendable, Equatable {
    public var time: Date
    public var host: String
    public var port: Int
    /// "CONNECT" for HTTPS tunnels, else the HTTP method.
    public var method: String
    public var allowed: Bool
    /// Why it was refused or failed; nil for a normal allowed connection.
    public var reason: String?
    /// Bytes sent by the VM (after the proxy request) and bytes received.
    public var bytesOut: Int64
    public var bytesIn: Int64
    public var durationMs: Int
    /// The process in the sandbox that opened the connection, as the
    /// watcher in the VM reported it (see `ConnectionWatch`). All three are
    /// nil when it wasn't running or missed this connection, and in logs
    /// from before it existed.
    public var pid: Int?
    /// Its command line.
    public var command: String?
    /// Its parents' command lines, nearest first, up to the agent.
    public var parents: [String]?
    /// Set when the key broker added a provider key to this request
    /// ("Anthropic"). Never the key itself.
    public var brokered: String?

    public init(time: Date, host: String, port: Int, method: String, allowed: Bool, reason: String? = nil,
                bytesOut: Int64 = 0, bytesIn: Int64 = 0, durationMs: Int = 0, origin: ConnectionOrigin? = nil,
                brokered: String? = nil) {
        self.time = time
        self.host = host
        self.port = port
        self.method = method
        self.allowed = allowed
        self.reason = reason
        self.bytesOut = bytesOut
        self.bytesIn = bytesIn
        self.durationMs = durationMs
        self.brokered = brokered
        if let origin { setOrigin(origin.pid, origin.commands) }
    }

    /// Sets pid, command and parents from `commands` (the process first),
    /// cleaned and capped (see `ConnectionOrigin.capped`).
    mutating func setOrigin(_ pid: Int?, _ commands: [String]) {
        let c = ConnectionOrigin.capped(commands)
        self.pid = pid
        command = c.first ?? ""
        parents = c.count > 1 ? Array(c.dropFirst()) : nil
    }
}

/// Reads and summarizes a session's network log.
public enum NetworkLog {
    /// Millisecond timestamps, so entries keep their order and duration.
    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .custom { date, enc in
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            var c = enc.singleValueContainer()
            try c.encode(f.string(from: date))
        }
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return e
    }

    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = f.date(from: s) { return date }
            f.formatOptions = [.withInternetDateTime]
            if let date = f.date(from: s) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "bad date \(s)"))
        }
        return d
    }

    /// One entry as it is written to network.jsonl.
    public static func jsonLine(_ e: NetworkLogEntry) -> String {
        (try? encoder().encode(e)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }

    /// The entries of a network.jsonl. Command lines are cleaned again on
    /// the way in: they are the sandbox's words, and they end up in a
    /// terminal.
    public static func read(_ url: URL) -> [NetworkLogEntry] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let decoder = decoder()
        return data.split(separator: UInt8(ascii: "\n")).compactMap {
            guard var e = try? decoder.decode(NetworkLogEntry.self, from: Data($0)) else { return nil }
            if let command = e.command {
                e.setOrigin(e.pid, [command] + (e.parents ?? []))
            } else {
                e.pid = nil
                e.parents = nil
            }
            return e
        }
    }

    /// How a logged destination is shown: "example.com:443", "[::1]:443".
    /// A request that never named a host shows as "(no host)", and a
    /// missing port is left off rather than shown as ":0".
    public static func endpoint(_ host: String, _ port: Int) -> String {
        guard !host.isEmpty else { return "(no host)" }
        let h = host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
        return port > 0 ? "\(h):\(port)" : h
    }

    /// "0 B", "812 B", "4.1 KB", "2.3 MB".
    public static func byteString(_ n: Int64) -> String {
        if n < 1000 { return "\(n) B" }
        let units = ["KB", "MB", "GB", "TB"]
        var v = Double(n) / 1000
        var i = 0
        while v >= 1000 && i < units.count - 1 { v /= 1000; i += 1 }
        return String(format: v < 10 ? "%.1f %@" : "%.0f %@", v, units[i])
    }

    public struct HostSummary: Sendable, Equatable, Identifiable {
        public var id: String { "\(host):\(port):\(allowed)" }
        public var host: String
        public var port: Int
        public var allowed: Bool
        public var count: Int
        public var bytesOut: Int64
        public var bytesIn: Int64
        public var first: Date
        public var last: Date
        /// Most recent refusal or failure reason.
        public var reason: String?
        /// Programs that made these connections ("curl", "npm"), in the
        /// order they first did, as the connection watcher reported them.
        public var programs: [String] = []
        /// Connections the watcher reported no process for.
        public var unattributed: Int = 0
    }

    /// "[1234] curl -sI https://github.com", cut to `width` characters
    /// ("..." at the end), or "unknown" when the watcher reported no
    /// process for the connection. The program is shown without its
    /// directory ("python3 -c ..." for "/opt/uv/.../bin/python3 -c ...").
    public static func commandLabel(_ e: NetworkLogEntry, width: Int = 60) -> String {
        guard let command = e.command else { return "unknown" }
        let text = (e.pid.map { "[\($0)] " } ?? "") + (command.isEmpty ? "(no command line)" : shortCommand(command))
        return truncate(text, width)
    }

    /// `command` with its first word cut to the last path component.
    public static func shortCommand(_ command: String) -> String {
        let end = command.firstIndex(of: " ") ?? command.endIndex
        let program = command[..<end]
        guard let slash = program.lastIndex(of: "/"), program.index(after: slash) < end else { return command }
        return String(command[command.index(after: slash)...])
    }

    /// "curl, npm", or "curl, npm and 2 unknown", at most `limit` names.
    public static func programsLabel(_ r: HostSummary, limit: Int = 3) -> String {
        var parts = Array(r.programs.prefix(limit))
        if r.programs.count > limit { parts.append("\(r.programs.count - limit) more") }
        if r.unattributed > 0 { parts.append(r.unattributed == r.count ? "unknown" : "\(r.unattributed) unknown") }
        guard parts.count > 1 else { return parts.first ?? "" }
        return parts.dropLast().joined(separator: ", ") + " and " + parts.last!
    }

    /// `s` cut to `width` characters, ending in "..." when cut.
    public static func truncate(_ s: String, _ width: Int) -> String {
        guard s.count > width else { return s }
        return String(s.prefix(max(0, width - 3))) + "..."
    }

    /// One row per host, port and decision. Blocked rows first, then by volume.
    public static func summarize(_ entries: [NetworkLogEntry]) -> [HostSummary] {
        var rows: [String: HostSummary] = [:]
        for e in entries {
            let key = "\(e.host):\(e.port):\(e.allowed)"
            if var r = rows[key] {
                r.count += 1
                r.bytesOut += e.bytesOut
                r.bytesIn += e.bytesIn
                r.first = min(r.first, e.time)
                r.last = max(r.last, e.time)
                if e.reason != nil { r.reason = e.reason }
                r.add(program: e)
                rows[key] = r
            } else {
                var r = HostSummary(host: e.host, port: e.port, allowed: e.allowed, count: 1, bytesOut: e.bytesOut,
                                    bytesIn: e.bytesIn, first: e.time, last: e.time, reason: e.reason)
                r.add(program: e)
                rows[key] = r
            }
        }
        return rows.values.sorted {
            if $0.allowed != $1.allowed { return !$0.allowed }
            if $0.bytesIn + $0.bytesOut != $1.bytesIn + $1.bytesOut { return $0.bytesIn + $0.bytesOut > $1.bytesIn + $1.bytesOut }
            return $0.host < $1.host
        }
    }
}

/// An IPv4 network such as 192.168.128.0/24.
public struct IPv4Subnet: Sendable, Equatable, CustomStringConvertible {
    public let base: UInt32
    public let prefix: Int

    public init?(_ cidr: String) {
        let parts = cidr.split(separator: "/")
        guard parts.count == 2, let prefix = Int(parts[1]), (0...32).contains(prefix),
              case .v4(let addr)? = IPAddress(String(parts[0])) else { return nil }
        self.prefix = prefix
        self.base = addr & Self.mask(prefix)
    }

    static func mask(_ prefix: Int) -> UInt32 { prefix == 0 ? 0 : UInt32.max << (32 - prefix) }

    /// True for an IPv4 address (or IPv4-mapped IPv6 address) in this network.
    public func contains(_ a: IPAddress) -> Bool {
        guard let v = a.asIPv4 else { return false }
        return v & Self.mask(prefix) == base
    }

    public var description: String {
        "\(IPAddress.v4(base))/\(prefix)"
    }
}

/// A small HTTP forward proxy for the sandbox: `CONNECT host:port` tunnels
/// (HTTPS) and absolute-URI requests (plain HTTP). Only hosts on the
/// allowlist get through; everything is logged to `network.jsonl`.
///
/// It runs inside `mudroom start` for the lifetime of the agent. With the
/// sandbox on a host-only (or internal) network it is the only way out.
///
/// Plain BSD sockets and one thread per connection, so it builds on macOS
/// and Linux alike. Agents open a few dozen connections, not thousands.
public final class EgressProxy: @unchecked Sendable {
    public struct Configuration: Sendable {
        public var allowlist: Allowlist
        /// Where to append log lines; nil keeps them in memory only.
        public var logURL: URL?
        /// Address to listen on; nil listens on all addresses (the vmnet
        /// gateway address only exists while a VM is attached, so the proxy
        /// can't bind to it before the VM starts).
        public var bindHost: String?
        public var port: UInt16
        /// Clients allowed to use the proxy besides loopback, e.g. the VM
        /// network. Anyone else is disconnected without a reply.
        public var clientSubnets: [IPv4Subnet]
        /// Refuse upstream connections to addresses that aren't on the public
        /// internet: loopback, link-local, multicast, this machine's own
        /// addresses, the sandbox's networks (`clientSubnets` and
        /// `blockedSubnets`), and private ranges (RFC 1918, CGNAT, ULA...).
        /// A private address is reachable only when that exact IP is on the
        /// allowlist. Checked after DNS, on the address actually connected to.
        public var blockLocalDestinations: Bool
        /// More networks to refuse as destinations (e.g. a container
        /// runtime's internal network).
        public var blockedSubnets: [IPv4Subnet]
        public var connectTimeout: Int
        /// Seconds a client gets to send its request head.
        public var headerTimeout: TimeInterval
        /// Open connections at most; more are closed straight away.
        public var maxConnections: Int
        /// Services on this machine the VM may use, by the port it asks for
        /// on `NetworkDefaults.hostServiceName` -> the port on 127.0.0.1.
        /// The proxy picks the destination itself, so no other local port
        /// (and no other address) becomes reachable. Empty = none.
        public var hostServices: [UInt16: UInt16]
        /// Accept the connection watcher (`ConnectionWatch`) when it sends
        /// this token, and add the process it reports to each log entry.
        /// Nil: no watcher.
        public var watchToken: String?
        /// Clients may start with a PROXY protocol (v1) line giving the
        /// address they forward for. Docker's forwarder container sends one,
        /// so the source port the watcher reports can be matched.
        public var acceptsProxyLine: Bool
        /// Provider keys the proxy adds itself for plain-HTTP requests to
        /// the broker's virtual hosts (see `KeyBroker`). Nil: none.
        public var broker: KeyBroker?
        /// How the broker reaches the real API host.
        public var brokerTransport: BrokerTransport

        public init(allowlist: Allowlist, logURL: URL? = nil, bindHost: String? = nil, port: UInt16 = 0,
                    clientSubnets: [IPv4Subnet] = [], blockLocalDestinations: Bool = true,
                    blockedSubnets: [IPv4Subnet] = [], connectTimeout: Int = 15,
                    headerTimeout: TimeInterval = 10, maxConnections: Int = 256,
                    hostServices: [UInt16: UInt16] = [:], watchToken: String? = nil, acceptsProxyLine: Bool = false,
                    broker: KeyBroker? = nil, brokerTransport: BrokerTransport = BrokerTransports.system) {
            self.allowlist = allowlist
            self.logURL = logURL
            self.bindHost = bindHost
            self.port = port
            self.clientSubnets = clientSubnets
            self.blockLocalDestinations = blockLocalDestinations
            self.blockedSubnets = blockedSubnets
            self.connectTimeout = connectTimeout
            self.headerTimeout = headerTimeout
            self.maxConnections = maxConnections
            self.hostServices = hostServices
            self.watchToken = watchToken
            self.acceptsProxyLine = acceptsProxyLine
            self.broker = broker
            self.brokerTransport = brokerTransport
        }
    }

    public let configuration: Configuration
    private let lock = NSLock()
    private var listenFD: Int32 = -1
    private var wakeFDs: [Int32] = [-1, -1]
    private let acceptDone = DispatchSemaphore(value: 0)
    private var running = false
    private var active: [ObjectIdentifier: ProxyExchange] = [:]
    private var logHandle: FileHandle?
    private var entries: [NetworkLogEntry] = []
    private let encoder = NetworkLog.encoder()
    private var ownAddresses: (Set<IPAddress>, Date) = ([], .distantPast)
    /// What the connection watcher reported; nil without one.
    let origins: ConnectionOrigins?
    private var watchersConnected = 0
    private var watcherEverConnected = false

    /// The port actually listened on (after `start`).
    public private(set) var port: UInt16 = 0

    public init(_ configuration: Configuration) {
        self.configuration = configuration
        origins = configuration.watchToken == nil ? nil : ConnectionOrigins()
    }

    /// Starts listening; returns once the port is known.
    public func start() throws {
        if let url = configuration.logURL {
            if !FileManager.default.fileExists(atPath: url.path) {
                _ = FileManager.default.createFile(atPath: url.path, contents: nil)
            }
            logHandle = try FileHandle(forWritingTo: url)
            try logHandle?.seekToEnd()
        }
        Self.raiseFileLimit()
        let (fd, p) = try Sock.listen(host: configuration.bindHost, port: configuration.port)
        let fds: (Int32, Int32)
        do {
            fds = try Sock.wakePair()
        } catch {
            Sock.close(fd)
            throw error
        }
        lock.withLock {
            listenFD = fd
            wakeFDs = [fds.0, fds.1]
            port = p
            running = true
        }
        let wakeRead = fds.0
        let t = Thread { [self] in acceptLoop(fd, wake: wakeRead) }
        t.name = "mudroom.proxy.accept"
        t.start()
    }

    /// Stops listening and closes open tunnels (they are logged as they close).
    public func stop() {
        let open: [ProxyExchange]
        let wasRunning: Bool = lock.withLock {
            let r = running
            running = false
            return r
        }
        guard wasRunning else { return }
        Sock.wake(wakeFDs[1])
        acceptDone.wait()
        open = lock.withLock { Array(active.values) }
        for ex in open { ex.abort() }
        // Give the exchanges a moment to log themselves.
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline, lock.withLock({ !active.isEmpty }) { usleep(10_000) }
        lock.withLock {
            Sock.close(listenFD)
            Sock.close(wakeFDs[0])
            Sock.close(wakeFDs[1])
            listenFD = -1
            try? logHandle?.synchronize()
            try? logHandle?.close()
            logHandle = nil
        }
    }

    /// True while a watcher with the right token is connected. Without one
    /// nothing is held waiting for its reports.
    var hasWatcher: Bool { lock.withLock { watchersConnected > 0 } }

    /// True if a watcher with the right token connected at any point.
    public var watcherConnected: Bool { lock.withLock { watcherEverConnected } }

    func watcher(connected: Bool) {
        lock.withLock {
            watchersConnected += connected ? 1 : -1
            if connected { watcherEverConnected = true }
        }
    }

    /// Log entries so far (for tests and live views).
    public var loggedEntries: [NetworkLogEntry] { lock.withLock { entries } }

    // MARK: Internals

    private func acceptLoop(_ fd: Int32, wake: Int32) {
        defer { acceptDone.signal() }
        while true {
            guard let ready = Sock.poll([fd, wake], timeoutMs: -1) else { return }
            if ready[1] { return }
            guard ready[0], let (conn, peer, peerPort) = Sock.accept(fd) else { continue }
            guard let peer, isAllowedClient(peer) else {
                Sock.close(conn)
                continue
            }
            let ex = ProxyExchange(proxy: self, client: conn, clientPort: peerPort)
            let accepted: Bool? = lock.withLock {
                guard running else { return false }
                guard active.count < configuration.maxConnections else { return nil }
                active[ObjectIdentifier(ex)] = ex
                return true
            }
            guard let accepted else {
                // Over the cap: refuse without a thread.
                Sock.setNonBlocking(conn, true)
                _ = Sock.sendAll(conn, Data("HTTP/1.1 503 Service Unavailable\r\nConnection: close\r\nContent-Length: 0\r\n\r\n".utf8))
                #if os(Windows)
                // Closing with the request unread, or before it arrives, sends
                // a reset, and Windows then drops the 503 the client hasn't
                // read yet. Read the request (briefly: this is the accept
                // loop) until the client closes its side.
                Sock.shutdown(conn, both: false)
                var scratch = [UInt8](repeating: 0, count: 4096)
                let deadline = Date().addingTimeInterval(0.25)
                drain: while deadline.timeIntervalSinceNow > 0 {
                    guard Sock.waitReadable(conn, timeout: deadline.timeIntervalSinceNow) else { break }
                    switch Sock.receive(conn, &scratch) {
                    case let n? where n > 0: continue
                    case nil: continue
                    default: break drain
                    }
                }
                #endif
                Sock.close(conn)
                continue
            }
            guard accepted else {
                Sock.close(conn)
                return
            }
            let t = Thread { ex.run() }
            t.name = "mudroom.proxy.conn"
            t.start()
        }
    }

    func finished(_ ex: ProxyExchange, entry: NetworkLogEntry?) {
        lock.withLock {
            active[ObjectIdentifier(ex)] = nil
            guard let entry else { return }
            entries.append(entry)
            if let h = logHandle, var line = try? encoder.encode(entry) {
                line.append(UInt8(ascii: "\n"))
                try? h.write(contentsOf: line)
            }
        }
    }

    func isAllowedClient(_ a: IPAddress) -> Bool {
        if a.isLoopback { return true }
        return configuration.clientSubnets.contains { $0.contains(a) }
    }

    /// True if an upstream address must not be connected to (see
    /// `blockLocalDestinations`).
    func isLocalDestination(_ a: IPAddress) -> Bool {
        destinationRefusal(a) != nil
    }

    /// Why an upstream address is refused, or nil if it may be used.
    func destinationRefusal(_ a: IPAddress) -> String? {
        guard configuration.blockLocalDestinations else { return nil }
        if a.isLocal { return "resolves to a local address (\(a))" }
        if (configuration.clientSubnets + configuration.blockedSubnets).contains(where: { $0.contains(a) }) {
            return "resolves to a sandbox network address (\(a))"
        }
        let mapped = a.embeddedIPv4.map(IPAddress.v4)
        let own = hostAddresses()
        if own.contains(a) || mapped.map(own.contains) == true { return "resolves to an address of this machine (\(a))" }
        if a.isPrivate && !configuration.allowlist.listsAddress(a) {
            return "resolves to a private network address (\(a)); allow that exact IP to reach it"
        }
        return nil
    }

    /// This machine's addresses, re-read every few seconds (networks come
    /// and go while a session runs).
    func hostAddresses() -> Set<IPAddress> {
        lock.withLock {
            if ownAddresses.1.timeIntervalSinceNow < -5 { ownAddresses = (IPAddress.hostAddresses(), Date()) }
            return ownAddresses.0
        }
    }

    /// One thread and two descriptors per connection: make sure the cap,
    /// not the descriptor limit, is what runs out first.
    static func raiseFileLimit() {
        #if os(Windows)
        // No descriptor limit to raise: sockets are handles.
        #else
        #if canImport(Glibc)
        let resource = __rlimit_resource_t(RLIMIT_NOFILE.rawValue)
        #else
        let resource = RLIMIT_NOFILE
        #endif
        var rl = rlimit()
        guard getrlimit(resource, &rl) == 0 else { return }
        let want = rlim_t(min(UInt64(rl.rlim_max), 10240))
        if rl.rlim_cur < want {
            rl.rlim_cur = want
            _ = setrlimit(resource, &rl)
        }
        #endif
    }
}

/// A tiny thread-safe box for values set from callbacks.
final class LockedBox<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var _value: T
    init(_ v: T) { _value = v }
    var value: T {
        get { lock.withLock { _value } }
        set { lock.withLock { _value = newValue } }
    }
}

/// One client connection, handled start to finish on its own thread: read
/// the proxy request, decide, connect, then pipe bytes both ways.
final class ProxyExchange: @unchecked Sendable {
    unowned let proxy: EgressProxy
    let client: Int32
    /// The client's source port: from accept, or from the forwarder's
    /// PROXY line. 0 if unknown.
    var clientPort: UInt16
    private var upstream: Int32 = -1
    private let fdLock = NSLock()
    private var aborted = false
    let started = Date()
    var host = ""
    var port = 0
    var method = ""
    var allowed = false
    var bytesOut: Int64 = 0
    var bytesIn: Int64 = 0
    var failure: String?
    var destination: ProxyHost?
    var brokered: String?

    static let maxHeader = 32 * 1024
    /// How long a refusal waits for the watcher to report the client.
    /// A refused client closes as soon as it has the answer, often before
    /// the watcher's next look; this holds it open long enough to be seen.
    static let refusalHold: TimeInterval = 0.5
    /// How long a finished connection's log line waits for a report that
    /// may still be on its way.
    static let logHold: TimeInterval = 0.25

    init(proxy: EgressProxy, client: Int32, clientPort: UInt16 = 0) {
        self.proxy = proxy
        self.client = client
        self.clientPort = clientPort
    }

    var isAborted: Bool { fdLock.withLock { aborted } }

    /// Called from `EgressProxy.stop`: unblocks any read or write.
    func abort() {
        fdLock.withLock {
            aborted = true
            Sock.shutdown(client, both: true)
            if upstream >= 0 { Sock.shutdown(upstream, both: true) }
        }
    }

    func run() {
        var log = true
        defer {
            fdLock.withLock {
                Sock.close(client)
                if upstream >= 0 { Sock.close(upstream) }
                upstream = -1
            }
            let ended = Date()
            let entry = log && !host.isEmpty ? NetworkLogEntry(
                // `allowed` is the policy decision; an allowed host whose
                // connection failed keeps allowed = true and gets a reason.
                time: Date(timeIntervalSince1970: (started.timeIntervalSince1970 * 1000).rounded() / 1000), host: host, port: port,
                method: method, allowed: allowed, reason: failure, bytesOut: bytesOut, bytesIn: bytesIn,
                durationMs: Int(ended.timeIntervalSince(started) * 1000), origin: origin(at: ended), brokered: brokered) : nil
            proxy.finished(self, entry: entry)
        }
        guard var (head, rest) = readHeader() else {
            log = false
            return
        }
        if proxy.configuration.acceptsProxyLine, let (peerPort, after) = Self.splitProxyLine(head) {
            // The TCP peer is the forwarder; its own port means nothing here.
            clientPort = peerPort ?? 0
            head = after
        }
        if let token = proxy.configuration.watchToken, head.starts(with: Data((ConnectionWatch.greeting + " ").utf8)) {
            log = false
            guard Self.sameBytes(head, Data("\(ConnectionWatch.greeting) \(token)".utf8)) else {
                return reject(403, "wrong watcher token")
            }
            return readWatcher(rest)
        }
        handle(head: head, rest: rest)
    }

    /// The process the watcher reported for this connection, waiting
    /// briefly for a report that may still be on its way.
    private func origin(at ended: Date) -> ConnectionOrigin? {
        guard let origins = proxy.origins, clientPort != 0 else { return nil }
        if let r = origins.find(port: clientPort, start: started, end: ended) { return r.origin }
        if isAborted || !proxy.hasWatcher { return nil }
        return origins.wait(port: clientPort, start: started, deadline: Date().addingTimeInterval(Self.logHold),
                            cancelled: { isAborted })?.origin
    }

    /// Reads the watcher's reports until it disconnects or the proxy stops.
    private func readWatcher(_ first: Data) {
        guard let origins = proxy.origins else { return }
        proxy.watcher(connected: true)
        defer { proxy.watcher(connected: false) }
        var pending: Data? = first.isEmpty ? nil : first
        var buf = [UInt8](repeating: 0, count: 16 * 1024)
        origins.consume {
            if let p = pending {
                pending = nil
                return p
            }
            while !isAborted {
                guard Sock.waitReadable(client, timeout: 1) else { continue }
                guard let n = Sock.receive(client, &buf) else { continue }
                return n > 0 ? Data(buf[0..<n]) : nil
            }
            return nil
        }
    }

    /// "PROXY TCP4 172.18.0.3 172.18.0.2 41234 3128" at the start of the
    /// head: the client's source port (nil if the line has none) and the
    /// rest of the head. Nil if the head doesn't start with such a line.
    static func splitProxyLine(_ head: Data) -> (UInt16?, Data)? {
        guard head.starts(with: Data("PROXY ".utf8)), let end = head.range(of: Data("\r\n".utf8)),
              end.lowerBound - head.startIndex <= 107 else { return nil }
        let line = String(decoding: head[head.startIndex..<end.lowerBound], as: UTF8.self)
        let f = line.split(separator: " ")
        let port = f.count == 6 && (f[1] == "TCP4" || f[1] == "TCP6") ? UInt16(f[4]) : nil
        return (port, Data(head[end.upperBound...]))
    }

    static func sameBytes(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var d: UInt8 = 0
        for (x, y) in zip(a, b) { d |= x ^ y }
        return d == 0
    }

    /// Reads up to the blank line. Nil if the client went away first.
    private func readHeader() -> (Data, Data)? {
        var header = Data()
        var buf = [UInt8](repeating: 0, count: 16 * 1024)
        let deadline = Date().addingTimeInterval(proxy.configuration.headerTimeout)
        while true {
            if let end = header.range(of: Data("\r\n\r\n".utf8)), end.lowerBound - header.startIndex <= Self.maxHeader {
                return (header.subdata(in: header.startIndex..<end.lowerBound), header.subdata(in: end.upperBound..<header.endIndex))
            }
            if header.count > Self.maxHeader {
                reject(400, "request header too large")
                return nil
            }
            let left = deadline.timeIntervalSinceNow
            if isAborted { return nil }
            if left <= 0 {
                reject(408, "no request within \(Int(proxy.configuration.headerTimeout)) s")
                return nil
            }
            if !Sock.waitReadable(client, timeout: min(left, 1)) { continue }
            guard let n = Sock.receive(client, &buf) else { continue }
            if n <= 0 { return nil }
            header.append(contentsOf: buf[0..<n])
        }
    }

    private func handle(head: Data, rest: Data) {
        let req: ProxyRequest
        switch ProxyRequest.parse(head) {
        case .failure(let f):
            if let raw = f.rawHost {
                host = raw
                port = f.port ?? 0
                method = f.method ?? ""
            }
            return reject(400, f.reason)
        case .success(let r):
            req = r
        }
        method = req.method
        host = req.host.canonical
        port = req.port
        destination = req.host
        if case .name(let name) = req.host, let broker = proxy.configuration.broker, let route = broker.route(forHost: name) {
            return handleBrokered(req, route: route, rest: rest)
        }
        if case .name(NetworkDefaults.hostServiceName) = req.host {
            // A service on this Mac (local models): the proxy connects to
            // loopback itself, and only on the ports set up for it.
            guard let target = proxy.configuration.hostServices[UInt16(clamping: req.port)] else {
                let what = proxy.configuration.hostServices.isEmpty
                    ? "turn on Local models for this project to reach Ollama or LM Studio on the Mac"
                    : "only " + proxy.configuration.hostServices.keys.sorted().map(String.init).joined(separator: " and ") + " are open on the Mac"
                return reject(403, what)
            }
            allowed = true
            var local = req
            local.host = .name("localhost")
            local.port = Int(target)
            return connectUpstream(then: req.isConnect ? rest : local.upstreamHead() + rest,
                                   fixed: (.v4(0x7F00_0001), target))
        }
        guard proxy.configuration.allowlist.allows(req.host) else {
            return reject(403, "not on this project's allowlist")
        }
        allowed = true
        connectUpstream(then: req.isConnect ? rest : req.upstreamHead() + rest)
    }

    /// A request to a broker's virtual host: checked against the provider's
    /// path list, rebuilt without the client's auth headers and with the
    /// real key, and sent over TLS to the real API host. Only the first
    /// request head on the connection is rewritten; anything pipelined after
    /// its body is passed on untouched and reaches the provider without a key.
    private func handleBrokered(_ req: ProxyRequest, route: BrokerRoute, rest: Data) {
        guard !req.isConnect else { return reject(403, "\(route.virtualHost) is plain HTTP: use http://\(route.virtualHost), not CONNECT") }
        guard req.port == 80 else { return reject(403, "\(route.virtualHost) is only on port 80") }
        if let why = route.refusal(method: req.method, target: req.originTarget ?? "/") { return reject(403, why) }
        let head: Data
        switch route.upstreamHead(for: req) {
        case .failure(let why): return reject(400, why.reason)
        case .success(let h): head = h
        }
        allowed = true
        brokered = route.provider
        let timeout = TimeInterval(proxy.configuration.connectTimeout)
        switch proxy.configuration.brokerTransport.connect(host: route.upstreamHost, port: route.upstreamPort, timeout: timeout,
                                                           cancelled: { isAborted }) {
        case .success(let fd):
            connected(fd, initial: head + rest)
        case .failure(let e):
            if isAborted { failure = "proxy stopped"; return }
            reject(502, "\(route.upstreamHost): \(e)")
        }
    }

    private func connectUpstream(then initial: Data, fixed: (IPAddress, UInt16)? = nil) {
        if let (a, p) = fixed {
            switch Sock.connect(a, port: p, timeout: TimeInterval(proxy.configuration.connectTimeout), cancelled: { isAborted }) {
            case .success(let c):
                return connected(c, initial: initial)
            case .failure(let e):
                return reject(502, "nothing answers on port \(p) on the Mac (\(Sock.errorText(e.code)))")
            }
        }
        let addresses: [IPAddress]
        switch destination {
        case .ip(let a)?:
            addresses = [a]
        case .name(let n)?:
            switch Sock.resolve(n) {
            case .success(let a): addresses = a
            case .failure(let e): return reject(502, "upstream: \(e)")
            }
        case nil:
            return reject(400, "no destination")
        }
        // Checked on the resolved addresses, and the connection goes to the
        // address that was checked: a name re-pointed between the check and
        // the connect (DNS rebinding) can't slip through.
        var refusal: String?
        let candidates = addresses.filter { a in
            guard let why = proxy.destinationRefusal(a) else { return true }
            refusal = refusal ?? why
            return false
        }
        if candidates.isEmpty {
            allowed = false
            return reject(403, refusal ?? "no usable address")
        }
        let timeout = TimeInterval(proxy.configuration.connectTimeout)
        let deadline = Date().addingTimeInterval(timeout)
        var lastError: Int32 = ECONNREFUSED
        var fd: Int32 = -1
        for a in candidates {
            let left = max(1, deadline.timeIntervalSinceNow)
            switch Sock.connect(a, port: UInt16(port), timeout: left, cancelled: { isAborted }) {
            case .success(let c): fd = c
            case .failure(let e): lastError = e.code
            }
            if fd >= 0 || isAborted || deadline.timeIntervalSinceNow <= 0 { break }
        }
        guard fd >= 0 else {
            if isAborted { failure = "proxy stopped"; return }
            return reject(502, "upstream: \(Sock.errorText(lastError))")
        }
        connected(fd, initial: initial)
    }

    private func connected(_ fd: Int32, initial: Data) {
        let stillOpen: Bool = fdLock.withLock {
            upstream = fd
            return !aborted
        }
        guard stillOpen else { return }

        if method == "CONNECT" {
            guard Sock.sendAll(client, Data("HTTP/1.1 200 Connection Established\r\n\r\n".utf8)) else { return }
        }
        if !initial.isEmpty {
            bytesOut += Int64(initial.count)
            guard Sock.sendAll(fd, initial) else {
                failure = "upstream: write failed"
                return
            }
        }
        relay(fd)
    }

    /// Copies bytes both ways until both sides are done. When the server
    /// finishes, the client gets two seconds to close its side too.
    private func relay(_ up: Int32) {
        var clientOpen = true
        var upstreamOpen = true
        var upstreamDone: Date?
        var buf = [UInt8](repeating: 0, count: 64 * 1024)
        while (clientOpen || upstreamOpen) && !isAborted {
            if let t = upstreamDone, Date().timeIntervalSince(t) >= 2 { break }
            var fds: [Int32] = []
            if clientOpen { fds.append(client) }
            if upstreamOpen { fds.append(up) }
            guard let ready = Sock.poll(fds, timeoutMs: 250) else { break }
            for (fd, isReady) in zip(fds, ready) where isReady {
                let fromClient = fd == client
                guard let got = Sock.receive(fd, &buf) else { continue }
                if got > 0 {
                    let data = Data(buf[0..<got])
                    if fromClient {
                        bytesOut += Int64(got)
                        if !Sock.sendAll(up, data) { return }
                    } else {
                        bytesIn += Int64(got)
                        if !Sock.sendAll(client, data) { return }
                    }
                } else if fromClient {
                    clientOpen = false
                    Sock.shutdown(up)
                } else {
                    upstreamOpen = false
                    Sock.shutdown(client)
                    upstreamDone = Date()
                }
            }
        }
    }

    private func reject(_ status: Int, _ reason: String) {
        failure = reason
        if let origins = proxy.origins, clientPort != 0, !host.isEmpty, proxy.hasWatcher {
            _ = origins.wait(port: clientPort, start: started, deadline: Date().addingTimeInterval(Self.refusalHold),
                             cancelled: { isAborted })
        }
        let phrase = [400: "Bad Request", 403: "Forbidden", 408: "Request Timeout", 502: "Bad Gateway"][status] ?? "Error"
        let body = "mudroom: \(host.isEmpty ? "request" : NetworkLog.endpoint(host, port)) refused: \(reason)\n"
        let resp = "HTTP/1.1 \(status) \(phrase)\r\nContent-Type: text/plain\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
        _ = Sock.sendAll(client, Data(resp.utf8))
        Sock.shutdown(client)
        // Read what the client still sends before closing, so the close
        // doesn't turn into a reset that eats the reply.
        var buf = [UInt8](repeating: 0, count: 4096)
        let deadline = Date().addingTimeInterval(1)
        while deadline.timeIntervalSinceNow > 0, !isAborted, Sock.waitReadable(client, timeout: deadline.timeIntervalSinceNow) {
            if (Sock.receive(client, &buf) ?? 0) <= 0 { break }
        }
    }
}
