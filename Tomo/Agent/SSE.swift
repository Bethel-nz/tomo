import Foundation

/// Server-sent events, parsed per the spec. Ported from the parser in greppa's `sseIterator`.
struct SSEEvent {
    var event: String
    var data: String
}

/// Splits a byte stream into lines on `\n`, `\r\n` or `\r`.
/// A `\r` is a line end on its own, but if the next byte is `\n` the pair is one line end,
/// even when the two arrive in different reads. Splitting on raw bytes keeps multi-byte
/// UTF-8 (all of Japanese) intact: a newline byte never falls inside a character.
struct SSELineSplitter {
    private var buffer: [UInt8] = []
    private var afterCR = false

    mutating func feed(_ byte: UInt8) -> String? {
        if byte == 0x0A && afterCR {
            afterCR = false
            return nil
        }
        afterCR = false
        guard byte == 0x0A || byte == 0x0D else {
            buffer.append(byte)
            return nil
        }
        afterCR = byte == 0x0D
        defer { buffer.removeAll(keepingCapacity: true) }
        return String(decoding: buffer, as: UTF8.self)
    }
}

/// Collects `event:` and `data:` fields until a blank line dispatches the block.
/// Comment lines (`:` keepalives) are skipped; a block with no data fires nothing.
struct SSEParser {
    private var event = ""
    private var data: [String] = []

    mutating func feed(line: String) -> SSEEvent? {
        if line.isEmpty { return dispatch() }
        if line.hasPrefix(":") { return nil }
        let field: Substring
        var value: Substring
        if let colon = line.firstIndex(of: ":") {
            field = line[..<colon]
            value = line[line.index(after: colon)...]
            if value.hasPrefix(" ") { value = value.dropFirst() }
        } else {
            field = Substring(line)
            value = ""
        }
        switch field {
        case "event": event = String(value)
        case "data": data.append(String(value))
        default: break
        }
        return nil
    }

    private mutating func dispatch() -> SSEEvent? {
        defer {
            event = ""
            data = []
        }
        guard !data.isEmpty else { return nil }
        return SSEEvent(event: event.isEmpty ? "message" : event, data: data.joined(separator: "\n"))
    }
}
