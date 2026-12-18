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
import Testing
@testable import MudroomCore

private let realKey = "sk-ant-api03-REALKEYREALKEYREALKEYREALKEY"

/// Records every byte a client sends until it goes quiet, then answers and
/// closes. Stands in for the provider.
final class RecordingServer: @unchecked Sendable {
    let fd: Int32
    let port: UInt16
    private let received = LockedBox<[Data]>([])
    private let stopped = LockedBox(false)
    let reply: String
    var connections: [Data] { received.value }

    init(reply: String = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\nok") throws {
        self.reply = reply
        (fd, port) = try Sock.listen(host: "127.0.0.1", port: 0)
        let t = Thread { [self] in serve() }
        t.start()
    }

    private func serve() {
        while !stopped.value {
            guard Sock.waitReadable(fd, timeout: 0.1) else { continue }
            if stopped.value { return }
            guard let (conn, _, _) = Sock.accept(fd) else { continue }
            var all = Data()
            var chunk = [UInt8](repeating: 0, count: 65536)
            while Sock.waitReadable(conn, timeout: 0.4) {
                guard let n = Sock.receive(conn, &chunk) else { continue }
                if n <= 0 { break }
                all.append(contentsOf: chunk[0..<n])
            }
            received.value = received.value + [all]
            _ = Sock.sendAll(conn, Data(reply.utf8))
            Sock.close(conn)
        }
    }

    func cancel() {
        guard !stopped.value else { return }
        stopped.value = true
        usleep(150_000)
        Sock.close(fd)
    }

    deinit { cancel() }
}

/// A fake TLS leg: connects to a local plain-text server and records what
/// was asked for.
struct LoopbackTransport: BrokerTransport {
    let port: UInt16
    let asked = LockedBox<[String]>([])

    func connect(host: String, port: UInt16, timeout: TimeInterval, cancelled: () -> Bool) -> Result<Int32, MudroomError> {
        asked.value = asked.value + ["\(host):\(port)"]
        switch Sock.connect(.v4(0x7F00_0001), port: self.port, timeout: timeout, cancelled: cancelled) {
        case .success(let fd): return .success(fd)
        case .failure(let e): return .failure(.invalid("loopback: \(Sock.errorText(e.code))"))
        }
    }
}

private func parsed(_ lines: [String]) throws -> ProxyRequest {
    try ProxyRequest.parse(Data(lines.joined(separator: "\r\n").utf8)).get()
}

@Suite("Key broker: requests")
struct KeyBrokerRequestTests {
    let route = KeyBroker.anthropic(key: realKey)!.routes[0]

    @Test("every auth header the client sent is removed, in any case and any number, and the real key is added once")
    func stripAndAdd() throws {
        let req = try parsed([
            "POST http://anthropic.mudroom.internal/v1/messages?beta=true HTTP/1.1", "Host: evil.example",
            "AUTHORIZATION: Bearer mudroom-brokered", "authorization: Bearer second", "X-Api-Key: attacker-chosen",
            "x-api-key: another", "api-key: x", "X-Goog-Api-Key: y", "Proxy-Authorization: Basic abc",
            "Anthropic-Version: 2023-06-01", "Content-Length: 5",
        ])
        let head = String(decoding: try route.upstreamHead(for: req).get(), as: UTF8.self)
        let lines = head.components(separatedBy: "\r\n")
        #expect(lines[0] == "POST /v1/messages?beta=true HTTP/1.1")
        #expect(lines[1] == "Host: api.anthropic.com")
        let lower = lines.map { $0.lowercased() }
        #expect(lower.filter { $0.hasPrefix("x-api-key:") } == ["x-api-key: \(realKey.lowercased())"])
        for gone in ["authorization", "proxy-authorization", "api-key", "x-goog-api-key", "evil.example", "attacker", "mudroom-brokered", "second", "another"] {
            #expect(!lower.joined(separator: "\n").replacingOccurrences(of: "x-api-key: \(realKey.lowercased())", with: "").contains(gone), "\(gone) leaked")
        }
        #expect(lines.contains("Anthropic-Version: 2023-06-01") && lines.contains("Content-Length: 5"))
        #expect(lines.contains("Connection: close"))
    }

    @Test("ambiguous body lengths are refused")
    func smuggling() throws {
        let twice = try parsed(["POST http://anthropic.mudroom.internal/v1/messages HTTP/1.1", "Content-Length: 1", "Content-Length: 2"])
        let both = try parsed(["POST http://anthropic.mudroom.internal/v1/messages HTTP/1.1", "Content-Length: 1", "Transfer-Encoding: chunked"])
        for r in [twice, both] {
            if case .success = route.upstreamHead(for: r) { Issue.record("accepted an ambiguous request") }
        }
    }

    @Test("only the Anthropic message and model paths, with the right methods")
    func paths() {
        let ok: [(String, String)] = [("POST", "/v1/messages"), ("POST", "/v1/messages?beta=true"), ("POST", "/v1/messages/count_tokens?beta=true"),
                                      ("GET", "/v1/models"), ("GET", "/v1/models?limit=5"), ("GET", "/v1/models/claude-sonnet-4-5")]
        for (m, p) in ok { #expect(route.refusal(method: m, target: p) == nil, "\(m) \(p)") }
        let bad: [(String, String)] = [("GET", "/v1/messages"), ("POST", "/v1/models"), ("DELETE", "/v1/messages"),
                                       ("POST", "/v1/messages/batches"), ("GET", "/v1/organizations/me"), ("POST", "/v1/files"),
                                       ("GET", "/api/claude_cli/bootstrap"), ("POST", "/"), ("POST", "/v1/messages/"),
                                       ("POST", "/v1//messages"), ("POST", "/v1/messages%2Fcount_tokens"), ("POST", "/v1/%6dessages"),
                                       ("POST", "/v1/models/../messages"), ("GET", "/v1/models/a/b"), ("GET", "/v1/models/.."),
                                       ("POST", "/v1/messages;x=1"), ("POST", "/V1/messages"), ("GET", "/v1/models/x%20y")]
        for (m, p) in bad { #expect(route.refusal(method: m, target: p) != nil, "\(m) \(p)") }
    }

    @Test("the key prints as a placeholder")
    func redacted() {
        let broker = KeyBroker.anthropic(key: realKey)!
        for text in ["\(broker)", "\(broker.routes[0])", "\(broker.routes[0].secret)", String(reflecting: broker), String(describing: broker.routes)] {
            #expect(!text.contains(realKey) && !text.contains("REALKEY"), "\(text)")
        }
    }

    @Test("a key that can't be a header value is not brokered")
    func badKeys() {
        for bad in ["", "short", "has space in it 12345", "line\nbreak12345", "nul\u{0}12345678", String(repeating: "a", count: 9000)] {
            #expect(KeyBroker.anthropic(key: bad) == nil, "\(bad.debugDescription.prefix(30))")
        }
    }
}

@Suite("Key broker: session plan")
struct KeyBrokerPlanTests {
    func make(enabled: Bool = true, mode: NetworkMode = .locked, supported: Bool = true, preset: AgentPreset? = .claude,
              secrets: [String: String] = ["ANTHROPIC_API_KEY": realKey], pass: [String] = [],
              host: [String: String] = [:]) -> KeyBrokerPlan {
        KeyBrokerPlan.make(enabled: enabled, mode: mode, supported: supported, preset: preset, secrets: secrets,
                           passNames: pass, hostEnvironment: host)
    }

    @Test("a brokered key leaves the VM's secrets, names and variables; the placeholder is never the key")
    func brokered() throws {
        let p = make()
        #expect(p.broker != nil)
        #expect(p.secrets.isEmpty && p.passNames.isEmpty)
        #expect(p.environment == ["ANTHROPIC_BASE_URL": "http://anthropic.mudroom.internal", "ANTHROPIC_AUTH_TOKEN": "mudroom-brokered"])
        #expect(KeyBroker.placeholder != realKey)
        let everything = (p.secrets.map { $0.key + $0.value } + p.passNames + p.environment.map { $0.key + "=" + $0.value } + p.notes).joined()
        #expect(!everything.contains(realKey) && !everything.contains("REALKEY"))
    }

    @Test("a key set in the shell is brokered too, and its name no longer goes to the VM")
    func shellKey() {
        let p = make(secrets: [:], pass: ["ANTHROPIC_API_KEY", "OPENAI_API_KEY"], host: ["ANTHROPIC_API_KEY": realKey])
        #expect(p.broker != nil)
        #expect(p.passNames == ["OPENAI_API_KEY"])
    }

    @Test("without the broker, today's behaviour: off, open or offline mode, other agents, no TLS client, sign-in token")
    func fallbacks() {
        let aider = make(preset: .aider)
        let cases: [(KeyBrokerPlan, Bool)] = [
            (make(enabled: false), false), (make(mode: .open), true), (make(mode: .offline), true),
            (make(supported: false), true), (aider, true), (make(preset: nil), true),
            (make(secrets: ["CLAUDE_CODE_OAUTH_TOKEN": "tok", "ANTHROPIC_API_KEY": realKey]), true),
            (make(secrets: [:], pass: ["ANTHROPIC_API_KEY", "CLAUDE_CODE_OAUTH_TOKEN"], host: ["ANTHROPIC_API_KEY": realKey]), true),
        ]
        for (plan, warns) in cases {
            #expect(plan.broker == nil && plan.environment.isEmpty)
            #expect(plan.secrets.count + plan.passNames.count > 0)
            #expect(plan.notes.isEmpty != warns)
        }
        #expect(make(enabled: false).secrets["ANTHROPIC_API_KEY"] == realKey)
        // On and eligible, but no Anthropic key: nothing to do, nothing to say.
        let none = make(secrets: [:])
        #expect(none.broker == nil && none.notes.isEmpty)
    }

    @Test("the project setting defaults to off and survives old files")
    func setting() throws {
        #expect(ProjectConfig(projectPath: "/p").keyBroker == false)
        let old = #"{"projectPath":"/p"}"#
        #expect(try JSONDecoder().decode(ProjectConfig.self, from: Data(old.utf8)).keyBroker == false)
        var c = ProjectConfig(projectPath: "/p")
        c.keyBroker = true
        let back = try JSONDecoder().decode(ProjectConfig.self, from: JSONEncoder().encode(c))
        #expect(back.keyBroker)
    }
}

@Suite("Key broker: proxy", .serialized)
struct KeyBrokerProxyTests {
    let host = "anthropic.mudroom.internal"

    func makeProxy(_ transport: BrokerTransport, log: URL? = nil, allow: [String] = []) throws -> EgressProxy {
        let proxy = EgressProxy(.init(allowlist: Allowlist(strings: allow), logURL: log, bindHost: "127.0.0.1",
                                      blockLocalDestinations: false, connectTimeout: 5,
                                      broker: KeyBroker.anthropic(key: realKey), brokerTransport: transport))
        try proxy.start()
        return proxy
    }

    func entries(_ p: EgressProxy, _ n: Int) -> [NetworkLogEntry] {
        for _ in 0..<150 {
            if p.loggedEntries.count >= n { break }
            usleep(20_000)
        }
        return p.loggedEntries
    }

    func post(_ extra: String = "", body: String = "{}") -> String {
        "POST http://\(host)/v1/messages HTTP/1.1\r\nHost: \(host)\r\nAuthorization: Bearer mudroom-brokered\r\nx-api-key: sneaky\r\n\(extra)Content-Length: \(body.utf8.count)\r\n\r\n\(body)"
    }

    @Test("the provider gets the real key once and nothing the client sent; the client and the logs never see the key")
    func forwards() throws {
        let server = try RecordingServer()
        let tmp = try TempDir()
        let log = tmp.path("network.jsonl")
        let transport = LoopbackTransport(port: server.port)
        let proxy = try makeProxy(transport, log: log)
        defer { proxy.stop() }

        let reply = try talk(port: proxy.port, post(body: "{\"a\":1}"))
        #expect(reply.hasPrefix("HTTP/1.1 200 OK") && reply.hasSuffix("ok"))
        #expect(!reply.contains(realKey))
        let seen = String(decoding: try #require(server.connections.first), as: UTF8.self)
        #expect(seen.hasPrefix("POST /v1/messages HTTP/1.1\r\nHost: api.anthropic.com\r\n"))
        #expect(seen.components(separatedBy: realKey).count == 2)
        #expect(seen.contains("x-api-key: \(realKey)\r\n") && seen.hasSuffix("{\"a\":1}"))
        #expect(!seen.lowercased().contains("authorization") && !seen.contains("sneaky") && !seen.contains("mudroom-brokered"))
        #expect(transport.asked.value == ["api.anthropic.com:443"])

        let e = try #require(entries(proxy, 1).first)
        #expect(e.host == host && e.allowed && e.reason == nil && e.brokered == "Anthropic" && e.bytesOut > 0 && e.bytesIn > 0)
        proxy.stop()
        let logText = try read(log)
        #expect(!logText.contains(realKey) && !logText.contains("REALKEY") && logText.contains("\"brokered\":\"Anthropic\""))
    }

    @Test("a request pipelined behind the first reaches the provider without a key")
    func pipelined() throws {
        let server = try RecordingServer()
        let proxy = try makeProxy(LoopbackTransport(port: server.port))
        defer { proxy.stop() }
        let second = "GET /v1/organizations HTTP/1.1\r\nHost: api.anthropic.com\r\nx-api-key: stolen\r\n\r\n"
        _ = try talk(port: proxy.port, post(body: "{}") + second)
        let seen = String(decoding: try #require(server.connections.first), as: UTF8.self)
        let parts = seen.components(separatedBy: "GET /v1/organizations")
        #expect(parts.count == 2)
        #expect(parts[0].components(separatedBy: realKey).count == 2)
        #expect(!parts[1].contains(realKey))
    }

    @Test("unknown paths, methods and virtual hosts get 403 and nothing reaches the provider")
    func refusals() throws {
        let server = try RecordingServer()
        let transport = LoopbackTransport(port: server.port)
        let tmp = try TempDir()
        let log = tmp.path("network.jsonl")
        let proxy = try makeProxy(transport, log: log)
        defer { proxy.stop() }
        let requests = [
            "POST http://\(host)/v1/files HTTP/1.1\r\nHost: x\r\nContent-Length: 0\r\n\r\n",
            "GET http://\(host)/v1/messages HTTP/1.1\r\nHost: x\r\n\r\n",
            "GET http://\(host)/v1/models/../messages HTTP/1.1\r\nHost: x\r\n\r\n",
            "POST http://openai.mudroom.internal/v1/chat/completions HTTP/1.1\r\nHost: x\r\nContent-Length: 0\r\n\r\n",
            "POST http://\(host):8080/v1/messages HTTP/1.1\r\nHost: x\r\nContent-Length: 0\r\n\r\n",
            "CONNECT \(host):443 HTTP/1.1\r\nHost: \(host):443\r\n\r\n",
            "POST http://api.anthropic.com/v1/messages HTTP/1.1\r\nHost: x\r\nContent-Length: 0\r\n\r\n",
        ]
        for r in requests {
            let reply = try talk(port: proxy.port, r)
            #expect(reply.hasPrefix("HTTP/1.1 403"), "\(r.prefix(50)) -> \(reply.prefix(30))")
            #expect(!reply.contains(realKey))
        }
        usleep(200_000)
        #expect(server.connections.isEmpty && transport.asked.value.isEmpty)
        let all = entries(proxy, requests.count)
        #expect(all.count == requests.count && all.allSatisfy { !$0.allowed && $0.reason != nil && $0.brokered == nil })
        proxy.stop()
        #expect(!(try read(log)).contains(realKey))
    }

    @Test("without a broker, the virtual host is just an unlisted name")
    func off() throws {
        let proxy = EgressProxy(.init(allowlist: Allowlist(strings: []), bindHost: "127.0.0.1"))
        try proxy.start()
        defer { proxy.stop() }
        let reply = try talk(port: proxy.port, post())
        #expect(reply.hasPrefix("HTTP/1.1 403") && reply.contains("allowlist"))
    }

    @Test("a failed upstream connection is a 502 that names the provider host, and no key is sent")
    func upstreamDown() throws {
        struct Down: BrokerTransport {
            func connect(host: String, port: UInt16, timeout: TimeInterval, cancelled: () -> Bool) -> Result<Int32, MudroomError> {
                .failure(.invalid("TLS connection to \(host) failed: nope"))
            }
        }
        let proxy = try makeProxy(Down())
        defer { proxy.stop() }
        let reply = try talk(port: proxy.port, post())
        #expect(reply.hasPrefix("HTTP/1.1 502") && reply.contains("api.anthropic.com") && !reply.contains(realKey))
    }

    #if canImport(Network)
    @Test("the real TLS client fails closed against a server that doesn't speak TLS: 502, and the key is never sent in clear")
    func tlsFailsClosed() throws {
        let server = try RecordingServer(reply: "HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\n\r\n")
        let broker = try #require(KeyBroker.anthropic(key: realKey, upstreamHost: "127.0.0.1", upstreamPort: server.port))
        let proxy = EgressProxy(.init(allowlist: Allowlist(strings: []), bindHost: "127.0.0.1", blockLocalDestinations: false,
                                      connectTimeout: 5, broker: broker, brokerTransport: TLSUpstream()))
        try proxy.start()
        defer { proxy.stop() }
        let reply = try talk(port: proxy.port, post())
        #expect(reply.hasPrefix("HTTP/1.1 502") && !reply.contains(realKey))
        usleep(300_000)
        let sent = server.connections.map { String(decoding: $0, as: UTF8.self) }.joined()
        #expect(!sent.contains(realKey) && !sent.contains("POST /v1/messages"))
    }
    #endif
}

@Suite("Key broker: sessions", .serialized)
struct KeyBrokerSessionTests {
    @Test("a locked Claude session with the broker on: no key in the environment, names or secrets handed to the VM, and the proxy adds it")
    func endToEnd() throws {
        var f = try Fixture { try write("a\n", to: $0.appendingPathComponent("a.txt")) }
        f.handle.session.agent = "Claude Code"
        f.handle.session.command = ["claude"]
        try ProjectConfigStore(store: f.store).update(f.project.path) { $0.keyBroker = true }
        let tokens = FileTokenStore(root: f.tmp.path("tokens"))
        try APIKeys.write("ANTHROPIC_API_KEY", realKey, to: tokens)

        let server = try RecordingServer()
        let backend = FakeBackend(hostOnly: true)
        let reply = LockedBox("")
        backend.onRun = { spec in
            // The proxy is up while the "VM" runs: talk to it as the agent would.
            guard let url = spec.environment["HTTP_PROXY"], let port = UInt16(url.split(separator: ":").last ?? "") else { return }
            reply.value = (try? talk(port: port, "POST \(spec.environment["ANTHROPIC_BASE_URL"] ?? "")/v1/messages HTTP/1.1\r\nHost: x\r\nAuthorization: Bearer \(spec.environment["ANTHROPIC_AUTH_TOKEN"] ?? "")\r\nContent-Length: 2\r\n\r\n{}")) ?? ""
        }
        let lines = LockedBox<[String]>([])
        var runner = SessionRunner(backend: backend, store: f.store) { l in lines.value = lines.value + [l] }
        runner.brokerTransport = LoopbackTransport(port: server.port)
        runner.brokerSupported = true
        _ = try runner.run(&f.handle, options: RunOptions(tty: false, environmentNames: [], tokenStore: tokens))

        let spec = try #require(backend.specs.first)
        #expect(spec.environment["ANTHROPIC_BASE_URL"] == "http://anthropic.mudroom.internal")
        #expect(spec.environment["ANTHROPIC_AUTH_TOKEN"] == KeyBroker.placeholder)
        #expect(spec.environment["ANTHROPIC_API_KEY"] == nil)
        #expect(spec.secretEnvironment.isEmpty && !spec.environmentNames.contains("ANTHROPIC_API_KEY") && !spec.passedNames.contains("ANTHROPIC_API_KEY"))
        let args = AppleContainerBackend.runArguments(for: spec)
        let visible = (args + spec.environment.map { "\($0.key)=\($0.value)" } + spec.environmentNames + Array(spec.secretEnvironment.values)).joined(separator: "\n")
        #expect(!visible.contains(realKey) && !visible.contains("REALKEY"))
        #expect(!lines.value.joined().contains(realKey))

        #expect(reply.value.hasPrefix("HTTP/1.1 200"))
        let seen = String(decoding: try #require(server.connections.first), as: UTF8.self)
        #expect(seen.contains("x-api-key: \(realKey)\r\n") && !seen.contains(KeyBroker.placeholder))
        // The key is not in the agent's own config copy either.
        let copy = try FileManager.default.subpathsOfDirectory(atPath: f.handle.agentHomeCopy.path)
        for p in copy {
            let d = try? Data(contentsOf: f.handle.agentHomeCopy.appendingPathComponent(p))
            #expect(d.map { !String(decoding: $0, as: UTF8.self).contains("REALKEY") } ?? true, "\(p)")
        }
        // And the session record.
        var h = f.handle
        try h.reload()
        #expect(!String(decoding: try JSONEncoder().encode(h.session), as: UTF8.self).contains("REALKEY"))
    }

    @Test("with the broker off, the key still goes to the VM by name, as before")
    func offDefault() throws {
        var f = try Fixture { try write("a\n", to: $0.appendingPathComponent("a.txt")) }
        f.handle.session.agent = "Claude Code"
        f.handle.session.command = ["claude"]
        let tokens = FileTokenStore(root: f.tmp.path("tokens"))
        try APIKeys.write("ANTHROPIC_API_KEY", realKey, to: tokens)
        let backend = FakeBackend(hostOnly: true)
        _ = try SessionRunner(backend: backend, store: f.store) { _ in }
            .run(&f.handle, options: RunOptions(tty: false, environmentNames: [], tokenStore: tokens))
        let spec = try #require(backend.specs.first)
        #expect(spec.secretEnvironment["ANTHROPIC_API_KEY"] == realKey)
        #expect(spec.environment["ANTHROPIC_BASE_URL"] == nil && spec.environment["ANTHROPIC_AUTH_TOKEN"] == nil)
    }
}
