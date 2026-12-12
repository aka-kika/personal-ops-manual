import Foundation

/// A tiny JSON tree that keeps key order and the exact text of every number and string.
/// Copied from Photka. The writer changes one field and prints the rest back
/// unchanged, so a write never reshuffles an agent's settings file. Kept as in Photka:
/// `serialized()` prints two-space indent, `serialized(compact: true)` prints no spaces.
indirect enum OrderedJSON: Equatable {
    case object([(key: String, value: OrderedJSON)])
    case array([OrderedJSON])
    /// A literal exactly as it appeared: `"text"`, `12.5`, `true`, `null`.
    case literal(String)

    static func == (a: OrderedJSON, b: OrderedJSON) -> Bool {
        switch (a, b) {
        case (.literal(let x), .literal(let y)): x == y
        case (.array(let x), .array(let y)): x == y
        case (.object(let x), .object(let y)):
            x.count == y.count && zip(x, y).allSatisfy { $0.key == $1.key && $0.value == $1.value }
        default: false
        }
    }

    enum ParseError: Error { case unexpected(Int) }

    // MARK: Building values

    static func string(_ s: String?) -> OrderedJSON {
        guard let s else { return .literal("null") }
        let enc = JSONEncoder()
        enc.outputFormatting = .withoutEscapingSlashes
        let data = (try? enc.encode(s)) ?? Data("\"\"".utf8)
        return .literal(String(decoding: data, as: UTF8.self))
    }

    /// A key whose text would not come back the same from `string(_:)` (an escape written
    /// another way, or one JSONDecoder refuses) keeps its exact text behind this mark, so it is
    /// printed back byte for byte (found in a code review, 2026-10-17).
    static let rawKeyMark = "\u{0}raw "

    fileprivate static func key(fromToken raw: String) -> String {
        // Most keys have no escapes: the text between the quotes is the key.
        if !raw.contains("\\") { return String(raw.dropFirst().dropLast()) }
        if let decoded = try? JSONDecoder().decode(String.self, from: Data(raw.utf8)), string(decoded) == .literal(raw) {
            return decoded
        }
        return rawKeyMark + raw
    }

    fileprivate static func keyToken(_ key: String) -> String {
        if key.hasPrefix(rawKeyMark) { return String(key.dropFirst(rawKeyMark.count)) }
        guard case .literal(let text) = string(key) else { return "\"\"" }
        return text
    }

    static func bool(_ b: Bool) -> OrderedJSON { .literal(b ? "true" : "false") }

    static func int(_ n: Int64) -> OrderedJSON { .literal(String(n)) }

    static func strings(_ list: [String]) -> OrderedJSON { .array(list.map { .string($0) }) }

    /// The decoded Swift value of a literal string, or nil.
    var stringValue: String? {
        guard case .literal(let raw) = self, raw.hasPrefix("\"") else { return nil }
        return try? JSONDecoder().decode(String.self, from: Data(raw.utf8))
    }

    var arrayValue: [OrderedJSON]? {
        if case .array(let items) = self { items } else { nil }
    }

    subscript(key: String) -> OrderedJSON? {
        get {
            guard case .object(let pairs) = self else { return nil }
            return pairs.first { $0.key == key }?.value
        }
        set {
            guard case .object(var pairs) = self else { return }
            if pairs.contains(where: { $0.key == key }) {
                // A duplicated key gets the new value everywhere, so no reader sees the old one.
                if let newValue {
                    for i in pairs.indices where pairs[i].key == key { pairs[i].value = newValue }
                } else {
                    pairs.removeAll { $0.key == key }
                }
            } else if let newValue {
                pairs.append((key, newValue))
            }
            self = .object(pairs)
        }
    }

    var isObject: Bool { if case .object = self { true } else { false } }

    // MARK: Parse

    static func parse(_ data: Data) throws -> OrderedJSON {
        var p = Parser(bytes: Array(data))
        if data.starts(with: [0xEF, 0xBB, 0xBF]) { p.i = 3 }  // a byte order mark is not JSON text
        p.skipWS()
        let v = try p.value()
        p.skipWS()
        guard p.i == p.bytes.count else { throw ParseError.unexpected(p.i) }
        return v
    }

    private struct Parser {
        let bytes: [UInt8]
        var i = 0
        /// How deep the value being read sits. A line of many thousands of "[" would run out of
        /// stack, which nothing can catch. A library's own nesting stays far below this.
        var depth = 0
        static let deepest = 256

        mutating func skipWS() {
            while i < bytes.count, [0x20, 0x0A, 0x0D, 0x09].contains(bytes[i]) { i += 1 }
        }

        mutating func value() throws -> OrderedJSON {
            guard i < bytes.count else { throw ParseError.unexpected(i) }
            guard depth < Self.deepest else { throw ParseError.unexpected(i) }
            depth += 1
            defer { depth -= 1 }
            switch bytes[i] {
            case UInt8(ascii: "{"): return try object()
            case UInt8(ascii: "["): return try array()
            case UInt8(ascii: "\""): return .literal(try stringToken())
            default: return .literal(try bareToken())
            }
        }

        mutating func object() throws -> OrderedJSON {
            i += 1
            var pairs: [(key: String, value: OrderedJSON)] = []
            skipWS()
            if i < bytes.count, bytes[i] == UInt8(ascii: "}") { i += 1; return .object(pairs) }
            while true {
                skipWS()
                let key = OrderedJSON.key(fromToken: try stringToken())
                skipWS()
                guard i < bytes.count, bytes[i] == UInt8(ascii: ":") else { throw ParseError.unexpected(i) }
                i += 1
                skipWS()
                pairs.append((key, try value()))
                skipWS()
                guard i < bytes.count else { throw ParseError.unexpected(i) }
                if bytes[i] == UInt8(ascii: ",") { i += 1; continue }
                if bytes[i] == UInt8(ascii: "}") { i += 1; return .object(pairs) }
                throw ParseError.unexpected(i)
            }
        }

        mutating func array() throws -> OrderedJSON {
            i += 1
            var items: [OrderedJSON] = []
            skipWS()
            if i < bytes.count, bytes[i] == UInt8(ascii: "]") { i += 1; return .array(items) }
            while true {
                skipWS()
                items.append(try value())
                skipWS()
                guard i < bytes.count else { throw ParseError.unexpected(i) }
                if bytes[i] == UInt8(ascii: ",") { i += 1; continue }
                if bytes[i] == UInt8(ascii: "]") { i += 1; return .array(items) }
                throw ParseError.unexpected(i)
            }
        }

        mutating func stringToken() throws -> String {
            guard i < bytes.count, bytes[i] == UInt8(ascii: "\"") else { throw ParseError.unexpected(i) }
            let start = i
            i += 1
            while i < bytes.count {
                if bytes[i] == UInt8(ascii: "\\") { i += 2; continue }
                if bytes[i] == UInt8(ascii: "\"") {
                    i += 1
                    return String(decoding: bytes[start..<i], as: UTF8.self)
                }
                i += 1
            }
            throw ParseError.unexpected(i)
        }

        mutating func bareToken() throws -> String {
            let start = i
            while i < bytes.count, !",}] \n\r\t".utf8.contains(bytes[i]) { i += 1 }
            let tok = String(decoding: bytes[start..<i], as: UTF8.self)
            guard !tok.isEmpty else { throw ParseError.unexpected(i) }
            return tok
        }
    }

    // MARK: Print

    /// `compact`: no whitespace at all, the way Eagle writes. Otherwise Python's indent=2 layout.
    func serialized(compact: Bool = false) -> Data {
        var out = ""
        if compact { writeCompact(into: &out) } else { write(into: &out, indent: 0) }
        return Data(out.utf8)
    }

    private func writeCompact(into out: inout String) {
        switch self {
        case .literal(let s): out += s
        case .array(let items):
            out += "["
            for (n, item) in items.enumerated() {
                if n > 0 { out += "," }
                item.writeCompact(into: &out)
            }
            out += "]"
        case .object(let pairs):
            out += "{"
            for (n, pair) in pairs.enumerated() {
                if n > 0 { out += "," }
                out += OrderedJSON.keyToken(pair.key)
                out += ":"
                pair.value.writeCompact(into: &out)
            }
            out += "}"
        }
    }

    private func write(into out: inout String, indent: Int) {
        switch self {
        case .literal(let s): out += s
        case .array(let items):
            if items.isEmpty { out += "[]"; return }
            out += "[\n"
            for (n, item) in items.enumerated() {
                out += String(repeating: " ", count: indent + 2)
                item.write(into: &out, indent: indent + 2)
                out += n == items.count - 1 ? "\n" : ",\n"
            }
            out += String(repeating: " ", count: indent) + "]"
        case .object(let pairs):
            if pairs.isEmpty { out += "{}"; return }
            out += "{\n"
            for (n, pair) in pairs.enumerated() {
                out += String(repeating: " ", count: indent + 2)
                out += OrderedJSON.keyToken(pair.key)
                out += ": "
                pair.value.write(into: &out, indent: indent + 2)
                out += n == pairs.count - 1 ? "\n" : ",\n"
            }
            out += String(repeating: " ", count: indent) + "}"
        }
    }
}
