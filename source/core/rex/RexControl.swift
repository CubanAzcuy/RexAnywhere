import CoreWebSocket
import Foundation

/// What this program tells the server about itself. People see it in Rex's list of clients.
public struct RexClient: Hashable, Sendable {
    public var name: String
    public var version: String
    /// macos, ios, linux, windows, freebsd, web, or other.
    public var platform: String

    public init(name: String, version: String, platform: String) {
        self.name = name
        self.version = version
        self.platform = platform
    }
}

/// The server's first message.
public struct RexWelcome: Hashable, Sendable {
    public var clientId: String?
    /// Continues this client on a new connection, within a minute of losing the old one. A secret: never log it.
    public var reconnectToken: String?
    public var apiRevision: Int
    public var maxMessageBytes: Int
    public var isResumed: Bool
}

/// A request the server answered with an error. Branch on `code`; `message` is for people.
public struct RexFailure: Error, Hashable, Sendable {
    public let code: String
    public let message: String
    public let status: Int

    /// The `code` of a proxy's refusal to let the app in without the right user name and password.
    public static let signIn = "sign_in"

    public init(code: String, message: String, status: Int) {
        self.code = code
        self.message = message
        self.status = status
    }
}

public enum RexConnectionError: Error, Equatable, Sendable {
    /// Something answered at the address, but not as a Rex server does.
    case notRex(String)
    /// The connection is gone. Requests that waited may or may not have run.
    case closed(code: Int, reason: String)
}

/// An event, already taken out of its `session_event` wrapper.
public struct RexEvent: Hashable, Sendable {
    /// Its place among the events of this connection, from 1 up without gaps.
    public var seq: Int
    public var type: String
    public var payload: JSONValue
    /// The session it happened in; nil for the server's own events.
    public var sessionId: String?

    public init(seq: Int, type: String, payload: JSONValue, sessionId: String? = nil) {
        self.seq = seq
        self.type = type
        self.payload = payload
        self.sessionId = sessionId
    }
}

/// The control connection of the Rex protocol (`rex.control.v1`): every method call and every event, as JSON over one WebSocket.
/// Safe from any thread.
public final class RexControl: @unchecked Sendable {
    /// The API revision this code was written for. The server translates for older and newer ones.
    public static let apiRevision = 31

    /// Every event, in order. It ends when the connection does; `closed` then says why.
    public let events: AsyncStream<RexEvent>
    public private(set) var welcome = RexWelcome(
        apiRevision: 0,
        maxMessageBytes: 65536,
        isResumed: false
    )

    private let socket: any WebSocket
    private let eventsOut: AsyncStream<RexEvent>.Continuation
    private let lock = NSLock()
    private var waiting: [String: CheckedContinuation<(seq: Int, payload: JSONValue), Error>] = [:]
    private var welcomed: CheckedContinuation<RexWelcome, Error>?
    private var lastId = 0
    private var end: RexConnectionError?

    /// Why the connection ended, or nil while it is open.
    public var closed: RexConnectionError? { lock.withLock { end } }

    private init(_ socket: any WebSocket) {
        self.socket = socket
        (events, eventsOut) = AsyncStream<RexEvent>.makeStream()
    }

    /// Connects and says hello. `reconnectToken` is the one of the last welcome, to go on as the same client.
    public static func open(
        _ dialer: any WebSocketDialer,
        _ endpoint: RexEndpoint,
        client: RexClient,
        reconnectToken: String? = nil,
        isCompressed: Bool = true
    ) async throws -> RexControl {
        // Screens come as text, a lot of it: the server compresses them if asked. Data connections are never compressed.
        let socket: any WebSocket
        do {
            socket = try await dialer.open(
                endpoint.address("/api/control"),
                subprotocol: "rex.control.v1",
                isCompressed: isCompressed
            )
        } catch WebSocketError.refused(let status, let body) {
            // A sign-in that is missing or wrong stays so: told as a failure that is not tried again.
            guard status == 401 || (status == 403 && endpoint.hasPassword) else {
                throw WebSocketError.refused(status: status, body: body)
            }
            throw RexFailure(
                code: RexFailure.signIn,
                message: signInRefusal(status, sent: endpoint.hasPassword),
                status: status
            )
        }
        let control = RexControl(socket)
        var hello: [String: JSONValue] = [
            "type": "hello", "api_revision": .number(Double(apiRevision)),
            "client": [
                "kind": "app", "platform": .string(client.platform),
                "name": .string(String(client.name.prefix(64))),
                "version": .string(String(client.version.prefix(32)))
            ]
        ]
        if let reconnectToken { hello["reconnect_token"] = .string(reconnectToken) }
        do {
            try control.socket.send(.text(JSONValue.object(hello).text))
            control.welcome = try await withCheckedThrowingContinuation { welcomed in
                control.welcomed = welcomed
                Task.detached { await control.read() }
            }
        } catch {
            control.socket.close()
            throw (error as? WebSocketClosed).map {
                RexConnectionError.closed(code: $0.code, reason: $0.reason)
            } ?? error
        }
        return control
    }

    private func read() async {
        var reason = RexConnectionError.closed(code: 1006, reason: "the connection was lost")
        do {
            for try await message in socket.messages {
                guard case .text(let text) = message, let json = JSONValue(parsing: text) else {
                    continue
                }
                switch json["type"].string {
                case "welcome":
                    guard json["protocol"].string == "rex.control.v1" else {
                        throw RexConnectionError.notRex(
                            "it speaks \(json["protocol"].string ?? "something else")"
                        )
                    }
                    let client = json["client"]
                    take(&welcomed)?.resume(
                        returning: RexWelcome(
                            clientId: client["id"].string,
                            reconnectToken: client["reconnect_token"].string,
                            apiRevision: json["api_revision"].int ?? 0,
                            maxMessageBytes: json["limits"]["max_message_bytes"].int ?? 65536,
                            isResumed: client["resumed"].bool ?? false
                        )
                    )
                case "response":
                    guard let id = json["id"].string,
                        let asker = lock.withLock({ waiting.removeValue(forKey: id) })
                    else { continue }
                    let error = json["error"]
                    if error.isNull {
                        asker.resume(returning: (json["seq"].int ?? 0, json["payload"]))
                    } else {
                        asker.resume(
                            throwing: RexFailure(
                                code: error["code"].string ?? "internal",
                                message: error["message"].string ?? "",
                                status: error["status"].int ?? 500
                            )
                        )
                    }
                case "event":
                    let seq = json["seq"].int ?? 0, event = json["payload"]
                    if event["type"].string == "session_event" {
                        let inner = event["payload"]["event"]
                        eventsOut.yield(
                            RexEvent(
                                seq: seq,
                                type: inner["type"].string ?? "",
                                payload: inner["payload"],
                                sessionId: event["payload"]["session_id"].string
                            )
                        )
                    } else {
                        eventsOut.yield(
                            RexEvent(
                                seq: seq,
                                type: event["type"].string ?? "",
                                payload: event["payload"]
                            )
                        )
                    }
                default: break  // a newer server's kind of message
                }
            }
        } catch let closed as WebSocketClosed {
            reason = .closed(code: closed.code, reason: closed.reason)
        } catch let error as RexConnectionError {
            reason = error
            socket.close()
        } catch {}
        let (askers, welcomed) = lock.withLock {
            end = reason
            defer { waiting = [:]; self.welcomed = nil }
            return (Array(waiting.values), self.welcomed)
        }
        welcomed?.resume(throwing: reason)
        for asker in askers { asker.resume(throwing: reason) }
        eventsOut.finish()
    }

    private func take<T>(_ value: inout T?) -> T? {
        lock.withLock {
            defer { value = nil }
            return value
        }
    }

    /// Calls a method and returns its result. Throws `RexFailure` when the server refuses, `RexConnectionError.closed` when the connection is gone.
    @discardableResult
    public func call(_ method: String, _ payload: JSONValue = [:]) async throws -> JSONValue {
        try await callWithSeq(method, payload).payload
    }

    /// Also the `seq` of the last event the result already includes: apply only events with a higher one on top of it.
    public func callWithSeq(_ method: String, _ payload: JSONValue = [:]) async throws -> (
        seq: Int, payload: JSONValue
    ) {
        try await withCheckedThrowingContinuation { asker in
            let id: String? = lock.withLock {
                guard end == nil else { return nil }
                lastId += 1
                waiting[String(lastId)] = asker
                return String(lastId)
            }
            guard let id else {
                return asker.resume(
                    throwing: closed ?? .closed(code: 1006, reason: "the connection is closed")
                )
            }
            do {
                try socket.send(
                    .text(
                        JSONValue.object([
                            "type": "request", "id": .string(id), "method": .string(method),
                            "payload": payload
                        ]).text
                    )
                )
            } catch {
                // Only if the reader hasn't already answered it with the reason the connection ended.
                lock
                    .withLock { waiting.removeValue(forKey: id) }?
                    .resume(
                        throwing: RexConnectionError.closed(
                            code: 1006,
                            reason: "the connection is closed"
                        )
                    )
            }
        }
    }

    /// A method of a block, such as `com.superlogical.terminal.write`, whose own arguments go under `args`.
    @discardableResult
    public func callBlock(_ method: String, session: String, block: String, _ args: JSONValue = [:])
        async throws -> JSONValue
    {
        try await call(
            method,
            ["session_id": .string(session), "block_id": .string(block), "args": args]
        )
    }

    /// Says goodbye, so the server forgets this client at once.
    public func close() { socket.close() }
}

/// What a proxy's 401, or its 403 to a password, means.
private func signInRefusal(_ status: Int, sent: Bool) -> String {
    sent
        ? "The server refused the user name and password (it answered \(status))."
        : "The server asks for a user name and password. Give them with its address: under Servers, \(openServerMenu) the server and choose Edit."
}

/// How the menu of a saved server is opened.
#if targetEnvironment(macCatalyst)
    private let openServerMenu = "right-click"
#else
    private let openServerMenu = "touch and hold"
#endif

/// Why a request for a WebSocket got an ordinary answer, mostly from a reverse proxy in between.
private func refusal(_ status: Int, _ body: String) -> String {
    switch status {
    case 200:
        "No Rex server there for this name (it answered 200). A reverse proxy needs a site for the name or address you typed."
    case 301, 302, 307, 308:
        "The server sends you elsewhere (it answered \(status)). Try the address with https://."
    case 400:
        "The server didn't understand (it answered 400). If it expects https, type https:// before the address."
    case 401: signInRefusal(status, sent: false)
    // A proxy's page of HTML is nothing to show in a line of text.
    case 403:
        body.isEmpty || body.hasPrefix("<")
            ? "The server doesn't let this device in (it answered 403)."
            : "The server doesn't let this device in. \(body)"
    case 502, 503, 504: "The proxy there couldn't reach Rex (it answered \(status))."
    default: "That is not a Rex server (it answered \(status))."
    }
}

/// What to tell the person about a failure: nil for work that was cancelled, as by leaving its screen, which is nothing to tell.
public func problem(_ error: Error) -> String? {
    error is CancellationError || Task.isCancelled ? nil : describe(error)
}

/// In words for a person.
public func describe(_ error: Error) -> String {
    switch error {
    case let failure as RexFailure: return failure.message.isEmpty ? failure.code : failure.message
    case RexConnectionError.notRex(let why): return "That is not a Rex server: \(why)."
    // The app's own reasons, which would only say the same thing twice.
    case RexConnectionError.closed(_, "not connected"): return "Not connected to the server."
    case RexConnectionError.closed(_, "the connection was lost"),
        RexConnectionError.closed(_, "the connection is closed"):
        return "The connection was lost."
    case RexConnectionError.closed(_, let reason):
        return reason.isEmpty
            ? "The connection was lost." : "The connection ended: \(sentence(reason))"
    case let closed as WebSocketClosed:
        return closed.reason.isEmpty
            ? "The connection was lost." : "The connection ended: \(sentence(closed.reason))"
    case WebSocketError.cannotConnect(let why): return "Can't connect: \(sentence(why))"
    case WebSocketError.refused(let status, let body):
        return refusal(status, body)
    case WebSocketError.notAWebSocket(let why): return "That is not a Rex server: \(why)."
    case WebSocketError.unsupported(let why): return sentence(why)
    case WebSocketError.certificate(let why):
        return "The server's certificate is not trusted: \(sentence(why))"
    default: return "\(error)"
    }
}

/// `text` with one full stop at its end. The system's own descriptions of a failure already have theirs.
private func sentence(_ text: String) -> String {
    text.hasSuffix(".") || text.hasSuffix("!") || text.hasSuffix("?") ? text : text + "."
}
