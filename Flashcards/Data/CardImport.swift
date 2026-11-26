import Foundation
import Compression

// Pasting a list: one card per line, front and back split by a tab, a | or a dash with spaces round it.
enum ListParser {
    static func parse(_ text: String) -> (cards: [(front: String, back: String)], skipped: Int) {
        var cards: [(String, String)] = []
        var skipped = 0
        for raw in text.components(separatedBy: .newlines) {
            guard !raw.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            var split: Range<String.Index>?
            if let r = raw.range(of: "\t") { split = r }
            else if let r = raw.range(of: "|") { split = r }
            else if let r = raw.range(of: #"\s[-–—]\s"#, options: .regularExpression) { split = r }
            guard let r = split else { skipped += 1; continue }
            let front = raw[..<r.lowerBound].trimmingCharacters(in: .whitespaces)
            let back = raw[r.upperBound...].trimmingCharacters(in: .whitespaces)
            if front.isEmpty || back.isEmpty { skipped += 1; continue }
            cards.append((front, back))
        }
        return (cards.map { (front: $0.0, back: $0.1) }, skipped)
    }
}

// Reading cards from a table file: Excel (.xlsx), or CSV / tab-separated text. The left column is
// the front, the right column the back. Everything is read on the device.
enum TableReader {
    enum Failure: Error { case format }
    private static let header = try! NSRegularExpression(pattern: "^(front|back|question|answer|term|definition|word|meaning|translation|prompt|response)s?$", options: .caseInsensitive)

    static func read(_ url: URL) throws -> (cards: [(front: String, back: String)], skipped: Int) {
        let name = url.lastPathComponent.lowercased()
        if name.hasSuffix(".numbers") || name.hasSuffix(".xls") || name.hasSuffix(".ods") { throw Failure.format }
        let data = try Data(contentsOf: url)
        let rows = name.hasSuffix(".xlsx") ? try readXlsx(data) : readDelimited(String(decoding: data, as: UTF8.self))
        return toCards(rows)
    }

    // the two leftmost columns with anything in them are the front and the back
    private static func toCards(_ rows: [[String]]) -> (cards: [(front: String, back: String)], skipped: Int) {
        var used = Set<Int>()
        for r in rows { for (i, v) in r.enumerated() where !clean(v).isEmpty { used.insert(i) } }
        let cols = used.sorted()
        guard cols.count >= 2 else { return ([], rows.filter { $0.contains { !clean($0).isEmpty } }.count) }
        let a = cols[0], b = cols[1]
        var cards: [(front: String, back: String)] = []
        var skipped = 0, first = true
        for r in rows {
            let front = clean(a < r.count ? r[a] : ""), back = clean(b < r.count ? r[b] : "")
            if front.isEmpty && back.isEmpty { continue }
            if first {
                first = false
                if isHeader(front) && isHeader(back) { continue }
            }
            if front.isEmpty || back.isEmpty { skipped += 1; continue }
            cards.append((front, back))
        }
        return (cards, skipped)
    }
    private static func isHeader(_ s: String) -> Bool {
        header.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }
    private static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: "\r", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: CSV and tab-separated text

    private static func readDelimited(_ input: String) -> [[String]] {
        let text = input.hasPrefix("\u{FEFF}") ? String(input.dropFirst()) : input
        let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.prefix(20)
        // the separator is the one that splits the most lines into two or more parts
        let candidates: [Character] = ["\t", ",", ";", "|"]
        func score(_ d: Character) -> Int { lines.filter { $0.split(separator: d, omittingEmptySubsequences: false).count >= 2 }.count }
        var sep: Character = "\t"
        for d in candidates where score(d) > score(sep) { sep = d }
        var rows: [[String]] = []
        var row: [String] = [], cell = "", quoted = false
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if quoted {
                if ch == "\"" && i + 1 < chars.count && chars[i + 1] == "\"" { cell.append("\""); i += 1 }
                else if ch == "\"" { quoted = false }
                else { cell.append(ch) }
            } else if ch == "\"" && cell.trimmingCharacters(in: .whitespaces).isEmpty { quoted = true; cell = "" }
            else if ch == sep { row.append(cell); cell = "" }
            else if ch == "\n" || ch == "\r\n" { row.append(cell); rows.append(row); row = []; cell = "" }
            else if ch != "\r" { cell.append(ch) }
            i += 1
        }
        if !cell.isEmpty || !row.isEmpty { row.append(cell); rows.append(row) }
        return rows
    }

    // MARK: Excel (.xlsx): a zip of XML files

    private struct Entry { let method: UInt16; let compressed: Int; let size: Int; let offset: Int }

    private static func unzip(_ data: Data) throws -> (names: [String], read: (String) throws -> String?) {
        let b = [UInt8](data)
        func u16(_ p: Int) -> Int { Int(b[p]) | Int(b[p + 1]) << 8 }
        func u32(_ p: Int) -> Int { u16(p) | u16(p + 2) << 16 }
        guard b.count >= 22 else { throw Failure.format }
        var end = -1
        var i = b.count - 22
        while i >= max(0, b.count - 65557) { if u32(i) == 0x06054b50 { end = i; break }; i -= 1 }
        guard end >= 0 else { throw Failure.format }
        var files: [String: Entry] = [:]
        var names: [String] = []
        var p = u32(end + 16)
        for _ in 0 ..< u16(end + 10) {
            guard p + 46 <= b.count, u32(p) == 0x02014b50 else { break }
            let nameLen = u16(p + 28)
            let name = String(decoding: b[(p + 46) ..< (p + 46 + nameLen)], as: UTF8.self)
            files[name] = Entry(method: UInt16(u16(p + 10)), compressed: u32(p + 20), size: u32(p + 24), offset: u32(p + 42))
            names.append(name)
            p += 46 + nameLen + u16(p + 30) + u16(p + 32)
        }
        let read: (String) throws -> String? = { name in
            guard let f = files[name] else { return nil }
            let start = f.offset + 30 + u16(f.offset + 26) + u16(f.offset + 28)
            guard start + f.compressed <= b.count else { throw Failure.format }
            let slice = Array(b[start ..< start + f.compressed])
            if f.method == 0 { return String(decoding: slice, as: UTF8.self) }
            guard f.method == 8 else { throw Failure.format }
            var out = [UInt8](repeating: 0, count: max(f.size, 1))
            // COMPRESSION_ZLIB is raw deflate, which is what zip files hold
            let n = compression_decode_buffer(&out, out.count, slice, slice.count, nil, COMPRESSION_ZLIB)
            guard n > 0 else { throw Failure.format }
            return String(decoding: out[0 ..< n], as: UTF8.self)
        }
        return (names, read)
    }

    private static func readXlsx(_ data: Data) throws -> [[String]] {
        let zip = try unzip(data)
        // the workbook's first sheet
        var path: String?
        if let book = try zip.read("xl/workbook.xml"), let rels = try zip.read("xl/_rels/workbook.xml.rels") {
            let sheet = XMLScan.elements("sheet", in: book).first
            let rid = sheet?.first { $0.key.hasSuffix(":id") || $0.key == "id" }?.value
            if let rid, let rel = XMLScan.elements("Relationship", in: rels).first(where: { $0["Id"] == rid }), let t = rel["Target"] {
                path = t.hasPrefix("/") ? String(t.dropFirst()) : "xl/" + (t.hasPrefix("./") ? String(t.dropFirst(2)) : t)
            }
        }
        if path == nil || !zip.names.contains(path!) {
            path = zip.names.filter { $0.hasPrefix("xl/worksheets/") && $0.hasSuffix(".xml") && !$0.dropFirst(14).contains("/") }.sorted().first
        }
        guard let path, let sheetXML = try zip.read(path) else { throw Failure.format }
        let shared = try zip.read("xl/sharedStrings.xml").map(SharedStrings.parse) ?? []
        return SheetRows.parse(sheetXML, shared: shared)
    }
}

// Small XML readers for the parts of an .xlsx we need.
private enum XMLScan {
    final class Collector: NSObject, XMLParserDelegate {
        let name: String
        var found: [[String: String]] = []
        init(_ name: String) { self.name = name }
        func parser(_ parser: XMLParser, didStartElement el: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            if el == name || el.hasSuffix(":" + name) { found.append(attributes) }
        }
    }
    static func elements(_ name: String, in xml: String) -> [[String: String]] {
        let c = Collector(name)
        let p = XMLParser(data: Data(xml.utf8))
        p.delegate = c
        p.parse()
        return c.found
    }
}

private final class SharedStrings: NSObject, XMLParserDelegate {
    var items: [String] = []
    private var current = "", inSI = false, inT = false
    static func parse(_ xml: String) -> [String] {
        let s = SharedStrings()
        let p = XMLParser(data: Data(xml.utf8))
        p.delegate = s
        p.parse()
        return s.items
    }
    func parser(_ parser: XMLParser, didStartElement el: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        if el == "si" { inSI = true; current = "" } else if el == "t" && inSI { inT = true }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { if inT { current += string } }
    func parser(_ parser: XMLParser, didEndElement el: String, namespaceURI: String?, qualifiedName: String?) {
        if el == "t" { inT = false } else if el == "si" { items.append(current); inSI = false }
    }
}

private final class SheetRows: NSObject, XMLParserDelegate {
    let shared: [String]
    var rows: [[String]] = []
    private var row: [String] = []
    private var col = 0, type = "", value = "", inV = false, inT = false
    init(shared: [String]) { self.shared = shared }
    static func parse(_ xml: String, shared: [String]) -> [[String]] {
        let s = SheetRows(shared: shared)
        let p = XMLParser(data: Data(xml.utf8))
        p.delegate = s
        p.parse()
        return s.rows
    }
    private static func column(_ ref: String) -> Int {
        var n = 0
        for ch in ref.uppercased() where ch.isLetter { n = n * 26 + Int(ch.asciiValue! - 64) }
        return n - 1
    }
    func parser(_ parser: XMLParser, didStartElement el: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        switch el {
        case "row": row = []
        case "c":
            type = attributes["t"] ?? ""; value = ""
            let c = SheetRows.column(attributes["r"] ?? "")
            col = c >= 0 ? c : row.count
        case "v": inV = true
        case "t": inT = true
        default: break
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { if inV || inT { value += string } }
    func parser(_ parser: XMLParser, didEndElement el: String, namespaceURI: String?, qualifiedName: String?) {
        switch el {
        case "v": inV = false
        case "t": inT = false
        case "c":
            let text = type == "s" ? (Int(value).flatMap { $0 < shared.count ? shared[$0] : nil } ?? "") : value
            while row.count <= col { row.append("") }
            row[col] = text
        case "row": rows.append(row)
        default: break
        }
    }
}
