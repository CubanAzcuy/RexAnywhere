/// The frames of RFC 6455, as bytes. Nothing here touches a socket, so all of it is tested with plain arrays.
struct Frame: Equatable {
    enum Opcode: UInt8 {
        case continuation = 0, text = 1, binary = 2, close = 8, ping = 9, pong = 10
    }

    var isFinal = true
    var opcode: Opcode
    var payload: [UInt8]
    /// RSV1, which `permessage-deflate` sets on the first frame of a compressed message.
    var isCompressed = false

    /// The smallest message that is compressed. Rex asks that smaller ones stay as they are: the hello carries the reconnect token, and
    /// compressing a secret can let someone who watches the connection guess it.
    static let compressionThreshold = 512

    /// The one frame of a message. `compressing`: the connection agreed on `permessage-deflate`.
    static func carrying(_ message: WebSocketMessage, compressing: Bool) throws -> Frame {
        let opcode: Opcode, payload: [UInt8]
        switch message {
        case .text(let text): (opcode, payload) = (.text, Array(text.utf8))
        case .binary(let bytes): (opcode, payload) = (.binary, bytes)
        }
        guard compressing, payload.count >= compressionThreshold else {
            return Frame(opcode: opcode, payload: payload)
        }
        return Frame(
            opcode: opcode,
            payload: try PerMessageDeflate.compress(payload),
            isCompressed: true
        )
    }

    /// As a client sends it: masked with `key`, which must be new for each frame.
    func encoded(maskedWith key: [UInt8]) -> [UInt8] {
        var bytes: [UInt8] = [(isFinal ? 0x80 : 0) | (isCompressed ? 0x40 : 0) | opcode.rawValue]
        switch payload.count {
        case 0..<126: bytes.append(0x80 | UInt8(payload.count))
        case 126..<65536:
            bytes += [0x80 | 126, UInt8(payload.count >> 8), UInt8(payload.count & 0xFF)]
        default:
            bytes +=
                [0x80 | 127]
                + (0..<8).map { UInt8(truncatingIfNeeded: payload.count >> (56 - 8 * $0)) }
        }
        bytes += key
        let start = bytes.count
        bytes += payload
        // In place: an upload's frames are large, and a debug build is slow at appending byte by byte.
        bytes.withUnsafeMutableBufferPointer { buffer in
            var index = 0
            while index < buffer.count - start {
                buffer[start + index] ^= key[index & 3]
                index += 1
            }
        }
        return bytes
    }

    /// The first frame in `buffer` and how many bytes it took, or nil while it isn't all there.
    static func decode(_ buffer: [UInt8], from start: Int) throws -> (frame: Frame, length: Int)? {
        let available = buffer.count - start
        guard available >= 2 else { return nil }
        let first = buffer[start], second = buffer[start + 1]
        guard first & 0x30 == 0 else {
            throw WebSocketClosed(code: 1002, reason: "a frame with an extension nobody asked for")
        }
        guard let opcode = Opcode(rawValue: first & 0x0F) else {
            throw WebSocketClosed(code: 1002, reason: "an unknown kind of frame")
        }
        var header = 2, length = Int(second & 0x7F)
        if length == 126 {
            guard available >= 4 else { return nil }
            length = Int(buffer[start + 2]) << 8 | Int(buffer[start + 3])
            header = 4
        } else if length == 127 {
            guard available >= 10 else { return nil }
            guard buffer[start + 2] == 0, buffer[start + 3] == 0, buffer[start + 4] == 0 else {
                throw WebSocketClosed(code: 1009, reason: "a frame too large to hold")
            }
            length = (3..<10).reduce(0) { $0 << 8 | Int(buffer[start + $1]) }
            header = 10
        }
        let isMasked = second & 0x80 != 0, payloadStart = start + header + (isMasked ? 4 : 0)
        guard buffer.count - payloadStart >= length else { return nil }
        var payload = Array(buffer[payloadStart..<payloadStart + length])
        if isMasked {
            let key = Array(buffer[start + header..<start + header + 4])
            for index in payload.indices { payload[index] ^= key[index & 3] }
        }
        return (
            Frame(
                isFinal: first & 0x80 != 0,
                opcode: opcode,
                payload: payload,
                isCompressed: first & 0x40 != 0
            ), payloadStart + length - start
        )
    }
}

/// Joins fragments into messages, and says what to answer to pings and a close.
struct MessageAssembler {
    enum Output: Equatable {
        case message(WebSocketMessage)
        case reply(Frame)
        case closed(WebSocketClosed)
    }
    private var buffer: [UInt8] = []
    private var fragments: (opcode: Frame.Opcode, payload: [UInt8], isCompressed: Bool)?
    private let acceptsCompressed: Bool
    private let largestInflated: Int

    /// `isCompressed`: the connection agreed on `permessage-deflate`. `largestInflated` is the most a compressed message may hold once
    /// opened, so that a few bytes can't fill the memory.
    init(isCompressed: Bool = false, largestInflated: Int = 16 * 1024 * 1024) {
        acceptsCompressed = isCompressed
        self.largestInflated = largestInflated
    }

    mutating func add(_ bytes: [UInt8]) throws -> [Output] {
        buffer += bytes
        var outputs: [Output] = [], used = 0
        while let (frame, length) = try Frame.decode(buffer, from: used) {
            used += length
            // Only the first frame of a message says it is compressed, and only if that was agreed.
            if frame.isCompressed,
                !acceptsCompressed || !(frame.opcode == .text || frame.opcode == .binary)
                    || fragments != nil
            {
                throw WebSocketClosed(
                    code: 1002,
                    reason: "a frame marked as compressed that may not be"
                )
            }
            switch frame.opcode {
            case .ping: outputs.append(.reply(Frame(opcode: .pong, payload: frame.payload)))
            case .pong: break
            case .close:
                let code = frame.payload.count >= 2
                    ? Int(frame.payload[0]) << 8 | Int(frame.payload[1]) : 1005
                outputs.append(
                    .reply(Frame(opcode: .close, payload: Array(frame.payload.prefix(2))))
                )
                outputs.append(
                    .closed(
                        WebSocketClosed(
                            code: code,
                            reason: String(decoding: frame.payload.dropFirst(2), as: UTF8.self)
                        )
                    )
                )
                buffer.removeFirst(used)
                return outputs
            case .text, .binary, .continuation:
                var whole = fragments ?? (frame.opcode, [], frame.isCompressed)
                if frame.opcode == .continuation, fragments == nil {
                    throw WebSocketClosed(
                        code: 1002,
                        reason: "the rest of a message that never began"
                    )
                }
                whole.payload += frame.payload
                if frame.isFinal {
                    fragments = nil
                    if whole.isCompressed {
                        whole.payload = try PerMessageDeflate.inflate(
                            whole.payload,
                            limit: largestInflated
                        )
                    }
                    outputs.append(
                        .message(
                            whole.opcode == .text
                                ? .text(String(decoding: whole.payload, as: UTF8.self))
                                : .binary(whole.payload)
                        )
                    )
                } else {
                    fragments = whole
                }
            }
        }
        buffer.removeFirst(used)
        return outputs
    }
}

/// The HTTP request that asks for a WebSocket, and the check of the answer.
struct Handshake {
    let key: String
    let request: [UInt8]
    private let subprotocol: String
    private let offersCompression: Bool

    /// What the server's answer brought: what came after its head, which already belongs to the WebSocket, and whether messages may be compressed.
    struct Answer: Equatable {
        var rest: [UInt8]
        var isCompressed: Bool
    }

    init(
        _ address: WebSocketAddress,
        subprotocol: String,
        keyBytes: [UInt8],
        offersCompression: Bool = false
    ) {
        key = Base64.encode(keyBytes)
        self.subprotocol = subprotocol
        self.offersCompression = offersCompression
        var lines = [
            "GET \(address.path) HTTP/1.1", "Host: \(address.host)", "Upgrade: websocket",
            "Connection: Upgrade", "Sec-WebSocket-Key: \(key)",
            "Sec-WebSocket-Version: 13"
        ]
        if let authorization = address.authorization {
            lines.append("Authorization: \(authorization)")
        }
        if !subprotocol.isEmpty { lines.append("Sec-WebSocket-Protocol: \(subprotocol)") }
        // As Rex's own client offers it: each message compressed by itself.
        if offersCompression {
            lines.append(
                "Sec-WebSocket-Extensions: permessage-deflate; client_no_context_takeover; server_no_context_takeover"
            )
        }
        lines += ["", ""]
        request = Array(lines.joined(separator: "\r\n").utf8)
    }

    /// Nil while the answer's head isn't all there.
    func answer(in received: [UInt8]) throws -> Answer? {
        let end: [UInt8] = [13, 10, 13, 10]
        guard received.count >= 4,
            let headEnd = (0...(received.count - 4)).first(where: {
                Array(received[$0..<$0 + 4]) == end
            })
        else { return nil }
        let lines = String(decoding: received[..<headEnd], as: UTF8.self)
            .split(separator: "\r\n", omittingEmptySubsequences: false)
            .map(String.init)
        let status = lines.first
            .flatMap {
                $0
                    .split(separator: " ")
                    .dropFirst().first
            }
            .flatMap { Int($0) } ?? 0
        let rest = Array(received[(headEnd + 4)...])
        guard status == 101 else {
            throw WebSocketError.refused(
                status: status,
                body: String(decoding: rest.prefix(500), as: UTF8.self)
            )
        }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].lowercased(),
                value = line[line.index(after: colon)...].trimmingSpaces()
            // A list may be spread over several headers of one name.
            headers[name] = headers[name].map { "\($0), \(value)" } ?? value
        }
        let proof = Base64.encode(
            Sha1.hash(Array((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").utf8))
        )
        guard headers["sec-websocket-accept"] == proof else {
            throw WebSocketError.notAWebSocket("the server's answer doesn't match our key")
        }
        guard subprotocol.isEmpty || headers["sec-websocket-protocol"] == subprotocol else {
            throw WebSocketError.notAWebSocket("the server doesn't speak \(subprotocol)")
        }
        return Answer(
            rest: rest,
            isCompressed: try acceptsCompression(headers["sec-websocket-extensions"])
        )
    }

    /// Whether `Sec-WebSocket-Extensions` of the answer accepts our offer (RFC 7692, section 7.1). An answer we can't work with ends the
    /// connection, as the server would go on as if we had agreed.
    private func acceptsCompression(_ header: String?) throws -> Bool {
        guard let header else { return false }
        let extensions = header
            .split(separator: ",")
            .map {
                $0
                    .split(separator: ";", omittingEmptySubsequences: false)
                    .map { $0.trimmingSpaces() }
            }
        guard offersCompression, extensions.count == 1, let parts = extensions.first,
            parts.first?.lowercased() == "permessage-deflate"
        else {
            throw WebSocketError.notAWebSocket(
                "the server uses an extension nobody asked for: \(header)"
            )
        }
        var seen: Set<String> = []
        for part in parts.dropFirst() {
            let sides = part
                .split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                .map { $0.trimmingSpaces() }
            let name = sides[0].lowercased()
            let value = sides.count > 1 ? sides[1].filter { $0 != "\"" } : nil
            let isUnderstood =
                switch name {
                case "server_no_context_takeover", "client_no_context_takeover": value == nil
                // We inflate with the largest window, which reads what a smaller one wrote.
                case "server_max_window_bits":
                    value
                        .flatMap { Int($0) }
                        .map { (8...15).contains($0) } ?? false
                // `client_max_window_bits` may only answer an offer of it, and ours has none.
                default: false
                }
            guard isUnderstood, seen.insert(name).inserted else {
                throw WebSocketError.notAWebSocket(
                    "the server's compression is one we can't use: \(header)"
                )
            }
        }
        // We keep nothing from one message to the next, so the server must not either.
        guard seen.contains("server_no_context_takeover") else {
            throw WebSocketError.notAWebSocket(
                "the server's compression is one we can't use: \(header)"
            )
        }
        return true
    }
}

private extension Substring {
    func trimmingSpaces() -> String {
        var text = self
        while text.first == " " || text.first == "\t" { text = text.dropFirst() }
        while text.last == " " || text.last == "\t" { text = text.dropLast() }
        return String(text)
    }
}
