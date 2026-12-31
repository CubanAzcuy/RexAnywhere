/// Where the log lines go: standard output, unless the app says otherwise. The terminal render draws its screen on standard output, so
/// it sets this once at start, before anything connects, and a line can't land on top of what it drew.
nonisolated(unsafe) public var logSink: (String) -> Void = { print($0) }
