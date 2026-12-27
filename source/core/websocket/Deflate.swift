// The only calls into zlib.
#if canImport(Darwin) || canImport(Android)
import zlib
#else
import CZlib
#endif

/// The compression of `permessage-deflate` (RFC 7692) without context takeover: each message is a raw deflate stream of its own, without
/// the four bytes `00 00 ff ff` that a sync flush ends with.
enum PerMessageDeflate {
    private static let tail: [UInt8] = [0x00, 0x00, 0xFF, 0xFF]
    private static let rawWindow: Int32 = -15           // negative: no zlib header
    private static let chunk = 32 * 1024

    static func compress(_ message: [UInt8]) throws -> [UInt8] {
        // On the heap: zlib keeps the stream's address.
        let stream = UnsafeMutablePointer<z_stream>.allocate(capacity: 1)
        stream.initialize(to: z_stream())
        defer { stream.deallocate() }
        guard deflateInit2_(stream, Z_DEFAULT_COMPRESSION, Z_DEFLATED, rawWindow, 8, Z_DEFAULT_STRATEGY, ZLIB_VERSION,
                            Int32(MemoryLayout<z_stream>.size)) == Z_OK else { throw failure("can't compress") }
        defer { _ = deflateEnd(stream) }

        var input = message, output: [UInt8] = [], piece = [UInt8](repeating: 0, count: chunk)
        try input.withUnsafeMutableBufferPointer { source in
            stream.pointee.next_in = source.baseAddress
            stream.pointee.avail_in = uInt(source.count)
            repeat {
                let written = try piece.withUnsafeMutableBufferPointer { target in
                    stream.pointee.next_out = target.baseAddress
                    stream.pointee.avail_out = uInt(target.count)
                    let result = deflate(stream, Z_SYNC_FLUSH)
                    guard result == Z_OK || result == Z_BUF_ERROR else { throw failure("can't compress") }
                    return target.count - Int(stream.pointee.avail_out)
                }
                output += piece[..<written]
            } while stream.pointee.avail_out == 0           // a full piece may mean there is more
        }
        if output.suffix(tail.count).elementsEqual(tail) { output.removeLast(tail.count) }
        return output
    }

    /// Throws when the bytes are no deflate stream, or hold more than `limit` bytes.
    static func inflate(_ payload: [UInt8], limit: Int) throws -> [UInt8] {
        let stream = UnsafeMutablePointer<z_stream>.allocate(capacity: 1)
        stream.initialize(to: z_stream())
        defer { stream.deallocate() }
        guard inflateInit2_(stream, rawWindow, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else { throw failure("can't inflate") }
        defer { _ = inflateEnd(stream) }

        var input = payload + tail, output: [UInt8] = [], piece = [UInt8](repeating: 0, count: chunk)
        try input.withUnsafeMutableBufferPointer { source in
            stream.pointee.next_in = source.baseAddress
            stream.pointee.avail_in = uInt(source.count)
            var result = Z_OK
            repeat {
                let written = try piece.withUnsafeMutableBufferPointer { target in
                    stream.pointee.next_out = target.baseAddress
                    stream.pointee.avail_out = uInt(target.count)
                    result = zlibInflate(stream)
                    // Z_BUF_ERROR: nothing left to do, which is how the last round ends.
                    guard result == Z_OK || result == Z_STREAM_END || result == Z_BUF_ERROR else { throw failure("a compressed message that makes no sense") }
                    return target.count - Int(stream.pointee.avail_out)
                }
                guard written <= limit - output.count else { throw WebSocketClosed(code: 1009, reason: "a message too large to hold") }
                output += piece[..<written]
            } while result != Z_STREAM_END && stream.pointee.avail_out == 0
            // All of it must have been read, unless the sender ended its stream before the tail.
            guard result == Z_STREAM_END || stream.pointee.avail_in == 0 else { throw failure("a compressed message that makes no sense") }
        }
        return output
    }

    /// zlib's `inflate`, whose name this enum's own method takes.
    private static func zlibInflate(_ stream: UnsafeMutablePointer<z_stream>) -> Int32 {
        #if canImport(Darwin) || canImport(Android)
        zlib.inflate(stream, Z_SYNC_FLUSH)
        #else
        CZlib.inflate(stream, Z_SYNC_FLUSH)
        #endif
    }

    private static func failure(_ reason: String) -> WebSocketClosed { WebSocketClosed(code: 1007, reason: reason) }
}
