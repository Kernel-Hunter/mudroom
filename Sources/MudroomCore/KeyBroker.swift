import Foundation

/// A provider key the proxy holds for one session. It prints as a
/// placeholder so it can't end up in a log line or an error by accident.
struct BrokerSecret: Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let value: String
    var description: String { "<key held by the proxy>" }
    var debugDescription: String { description }
}

struct BrokerRefusal: Error { var reason: String }

/// One brokered provider: a name the proxy answers itself over plain HTTP,
/// the real API host it forwards to over TLS, which header carries the key,
/// and which requests may go through.
struct BrokerRoute: Sendable {
    struct PathRule: Sendable {
        var method: String
        var path: String
        /// Also allows `path/<one segment>` (a model id).
        var oneMoreSegment = false
    }

    var provider: String
    var virtualHost: String
    var upstreamHost: String
    var upstreamPort: UInt16
    var header: String
    var headerPrefix: String
    var rules: [PathRule]
    var secret: BrokerSecret

    /// Header names removed from every brokered request before the real one
    /// is added, whatever case the client used.
    static let strippedHeaders: Set<String> = [
        "authorization", "proxy-authorization", "x-api-key", "api-key", "x-goog-api-key",
    ]

    /// Why a request may not go through, or nil. `target` is the origin-form
    /// request target ("/v1/messages?beta=true"). The path is matched as
    /// sent: anything percent-encoded, dotted or doubled is refused rather
    /// than normalized, so the check and the upstream server can't read it
    /// differently.
    func refusal(method: String, target: String) -> String? {
        let path = String(target.prefix { $0 != "?" })
        let shown = HostName.printable(String(path.prefix(80)))
        guard path.hasPrefix("/"), !path.contains("%"), !path.contains("\\"), !path.contains(";"),
              !path.contains("//") else { return "path not allowed for \(provider): \(shown)" }
        let segments = path.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
        if segments.contains(where: { $0 == "." || $0 == ".." }) { return "path not allowed for \(provider): \(shown)" }
        var pathMatched = false
        for rule in rules {
            var hit = path == rule.path
            if !hit, rule.oneMoreSegment, path.hasPrefix(rule.path + "/") {
                let id = path.dropFirst(rule.path.count + 1)
                hit = !id.isEmpty && !id.contains("/") && id.unicodeScalars.allSatisfy {
                    HostName.isLDH($0) || $0 == "." || $0 == "_" || $0 == ":"
                }
            }
            guard hit else { continue }
            pathMatched = true
            if rule.method == method { return nil }
        }
        return pathMatched ? "method \(HostName.printable(method)) not allowed on \(shown) for \(provider)"
                           : "path not allowed for \(provider): \(shown)"
    }

    /// The head sent to the real API host, or why it can't be. Every auth
    /// header the client sent is dropped and the real one added once.
    func upstreamHead(for req: ProxyRequest) -> Result<Data, BrokerRefusal> {
        var lengths = 0
        var encodings = 0
        for line in req.headerLines {
            switch line.split(separator: ":", maxSplits: 1).first.map({ $0.lowercased() }) ?? "" {
            case "content-length": lengths += 1
            case "transfer-encoding": encodings += 1
            default: break
            }
        }
        if lengths > 1 || encodings > 1 || (lengths > 0 && encodings > 0) {
            return .failure(BrokerRefusal(reason: "ambiguous request body length"))
        }
        let authority = upstreamHost + (upstreamPort == 443 ? "" : ":\(upstreamPort)")
        return .success(req.upstreamHead(dropping: Self.strippedHeaders,
                                         adding: ["\(header): \(headerPrefix)\(secret.value)"], host: authority))
    }
}

/// Keeps provider keys on the Mac. The VM gets a placeholder and a plain
/// HTTP base URL; the proxy answers that name itself, removes whatever auth
/// the client sent, adds the real key and forwards over TLS.
public struct KeyBroker: Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    /// What the VM holds in place of a key.
    public static let placeholder = "mudroom-brokered"

    var routes: [BrokerRoute]

    public var description: String { "KeyBroker(\(routes.map(\.virtualHost).joined(separator: ", ")))" }
    public var debugDescription: String { description }

    public static let anthropicHost = "anthropic.mudroom.internal"

    /// The Anthropic route. Nil if the key couldn't be sent in a header
    /// (control characters, spaces, or an absurd length).
    static func anthropic(key: String, upstreamHost: String = "api.anthropic.com", upstreamPort: UInt16 = 443) -> KeyBroker? {
        guard (8...8192).contains(key.utf8.count),
              key.utf8.allSatisfy({ $0 > 0x20 && $0 < 0x7F }) else { return nil }
        return KeyBroker(routes: [BrokerRoute(
            provider: "Anthropic", virtualHost: anthropicHost, upstreamHost: upstreamHost, upstreamPort: upstreamPort,
            header: "x-api-key", headerPrefix: "",
            rules: [.init(method: "POST", path: "/v1/messages"),
                    .init(method: "POST", path: "/v1/messages/count_tokens"),
                    .init(method: "GET", path: "/v1/models", oneMoreSegment: true)],
            secret: BrokerSecret(value: key))])
    }

    func route(forHost name: String) -> BrokerRoute? { routes.first { $0.virtualHost == name } }
}

/// How the proxy's outgoing TLS leg is made. Returns a connected, blocking
/// descriptor that carries the plain bytes of an established TLS session
/// to `host`. Tests give it a fake upstream.
public protocol BrokerTransport: Sendable {
    func connect(host: String, port: UInt16, timeout: TimeInterval, cancelled: () -> Bool) -> Result<Int32, MudroomError>
}

public enum BrokerTransports {
    /// TLS through Network.framework on macOS; elsewhere none.
    public static var system: BrokerTransport {
        #if canImport(Network)
        return TLSUpstream()
        #else
        return UnavailableTransport()
        #endif
    }

    /// True where `system` can make a TLS connection.
    public static var systemAvailable: Bool {
        #if canImport(Network)
        return true
        #else
        return false
        #endif
    }

    struct UnavailableTransport: BrokerTransport {
        func connect(host: String, port: UInt16, timeout: TimeInterval, cancelled: () -> Bool) -> Result<Int32, MudroomError> {
            .failure(.invalid("TLS to \(host) isn't available on this platform"))
        }
    }
}

/// What a session does about the key broker, worked out before the VM
/// starts: which keys stay on the Mac and what the VM gets instead.
public struct KeyBrokerPlan: Sendable {
    public var broker: KeyBroker?
    /// Secrets for the VM with the brokered key taken out.
    public var secrets: [String: String]
    /// Names passed through from the shell, with the brokered key taken out.
    public var passNames: [String]
    /// Variables for the VM: base URL and placeholder.
    public var environment: [String: String] = [:]
    /// Lines for the session log.
    public var notes: [String] = []

    /// Brokers Claude Code's Anthropic API key when the project turned it on
    /// and the session is locked on a platform with a TLS client. Everything
    /// else keeps today's behaviour (keys as environment variables); when
    /// the broker was asked for but can't be used, `notes` says why.
    public static func make(enabled: Bool, mode: NetworkMode, supported: Bool = BrokerTransports.systemAvailable,
                            preset: AgentPreset?, secrets: [String: String], passNames: [String],
                            hostEnvironment: [String: String] = ProcessInfo.processInfo.environment) -> KeyBrokerPlan {
        var plan = KeyBrokerPlan(broker: nil, secrets: secrets, passNames: passNames)
        guard enabled else { return plan }
        func fallback(_ why: String) -> KeyBrokerPlan {
            plan.notes.append("key broker: \(why); keys go to the VM as environment variables, as without the broker")
            return plan
        }
        guard preset?.id == "claude" else { return fallback("only Claude Code's Anthropic key is brokered so far") }
        guard mode == .locked else { return fallback("it needs locked mode (the proxy)") }
        guard supported else { return fallback("it needs macOS for the TLS connection to the provider") }
        let oauth = "CLAUDE_CODE_OAUTH_TOKEN"
        if secrets[oauth] != nil || passNames.contains(oauth) {
            return fallback("a Claude sign-in token is in use and sign-in tokens are not brokered")
        }
        let name = "ANTHROPIC_API_KEY"
        let key = secrets[name] ?? (passNames.contains(name) ? hostEnvironment[name] : nil)
        guard let key, !key.isEmpty else { return plan }
        guard let broker = KeyBroker.anthropic(key: key) else { return fallback("the Anthropic key has characters that can't go in a header") }
        plan.broker = broker
        plan.secrets[name] = nil
        plan.passNames.removeAll { $0 == name }
        plan.environment = ["ANTHROPIC_BASE_URL": "http://\(KeyBroker.anthropicHost)", "ANTHROPIC_AUTH_TOKEN": KeyBroker.placeholder]
        plan.notes.append("key broker: the Anthropic key stays on this Mac; the VM gets a placeholder and http://\(KeyBroker.anthropicHost)")
        return plan
    }
}
