import CoreWebSocket

/// Where a Rex server is, as a person types it: `https://rex.my-tailnet.ts.net`, `http://100.64.0.7:7777`, `mac-mini:7777`, or
/// `unix:///run/user/1000/rex/server.sock` for one on this computer.
public struct RexEndpoint: Hashable, Sendable {
    public let transport: WebSocketAddress.Transport

    public init(_ transport: WebSocketAddress.Transport) { self.transport = transport }

    /// Nil when `text` is no address. Without `http://` or `https://`, an address with a port is plain and one without is secure.
    public init?(_ text: String) {
        var rest = Substring(text.filter { !$0.isWhitespace })
        guard !rest.isEmpty else { return nil }
        if rest.hasPrefix("unix://") || rest.hasPrefix("/") {
            let path = Self.percentDecoded(rest.hasPrefix("/") ? rest : rest.dropFirst(7))
            guard path.hasPrefix("/"), path.count > 1 else { return nil }
            transport = .unixSocket(path: path)
            return
        }
        var isSecure: Bool?
        for (scheme, secure) in [("https://", true), ("wss://", true), ("http://", false), ("ws://", false)] where rest.lowercased().hasPrefix(scheme) {
            isSecure = secure
            rest = rest.dropFirst(scheme.count)
        }
        guard !rest.contains("://") else { return nil }
        rest = rest.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        if let at = rest.lastIndex(of: "@") { rest = rest[rest.index(after: at)...] }           // an account's name, which only a login server reads
        var host = rest, port: Int?
        if rest.hasPrefix("[") {                                                                // an IPv6 address
            guard let end = rest.firstIndex(of: "]") else { return nil }
            host = rest[rest.index(after: rest.startIndex)..<end]
            let after = rest[rest.index(after: end)...]
            if after.hasPrefix(":") { port = Int(after.dropFirst()) } else if !after.isEmpty { return nil }
        } else if let colon = rest.lastIndex(of: ":") {
            host = rest[..<colon]
            port = Int(rest[rest.index(after: colon)...])
            guard port != nil else { return nil }
        }
        guard !host.isEmpty, !host.hasPrefix("-"), port.map({ (1...65535).contains($0) }) ?? true else { return nil }
        let secure = isSecure ?? (port == nil)
        transport = .network(host: String(host), port: port ?? (secure ? 443 : 80), isSecure: secure)
    }

    /// The address written out in full, the same for every way of typing it.
    public var text: String {
        switch transport {
        case .unixSocket(let path): return "unix://\(path)"
        case .network(let host, let port, let isSecure):
            let name = host.contains(":") ? "[\(host)]" : host
            return (isSecure ? "https://" : "http://") + name + (port == (isSecure ? 443 : 80) ? "" : ":\(port)")
        }
    }

    func address(_ path: String) -> WebSocketAddress { WebSocketAddress(transport, path: path) }

    private static func percentDecoded(_ text: Substring) -> String {
        var bytes: [UInt8] = [], rest = Array(text.utf8)[...]
        while let byte = rest.first {
            if byte == UInt8(ascii: "%"), rest.count >= 3, let value = UInt8(String(decoding: rest.dropFirst().prefix(2), as: UTF8.self), radix: 16) {
                bytes.append(value)
                rest = rest.dropFirst(3)
            } else {
                bytes.append(byte)
                rest = rest.dropFirst()
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}
