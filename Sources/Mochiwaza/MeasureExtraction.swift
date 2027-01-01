import Foundation

extension SkillCatalog {
    private typealias Cell = Substring.UnicodeScalarView

    private enum Measure: String, CaseIterable {
        case amount, quantity

        init?(label: String) {
            switch label {
            case "Amount", "金額": self = .amount
            case "Quantity", "数量": self = .quantity
            default: return nil
            }
        }

        func accepts(header: String) -> Bool {
            switch self {
            case .amount: header == "Currency" || header == "通貨"
            case .quantity: header == "Unit" || header == "単位"
            }
        }

        func canonical(_ literal: Cell, _ unit: Cell) -> String? {
            guard literal.count <= 32, (1...3).contains(unit.count) else { return nil }
            let symbol = String(unit)
            switch self {
            case .amount: guard ["JPY", "円", "USD", "EUR"].contains(symbol) else { return nil }
            case .quantity: guard ["g", "kg", "m", "cm", "個", "pcs"].contains(symbol) else { return nil }
            }
            // Exact decimal text. No rounding, scale inference or exchange rates.
            let parts = String(literal).split(separator: ".", omittingEmptySubsequences: false)
            guard (1...2).contains(parts.count) else { return nil }
            let groups = parts[0].split(separator: ",", omittingEmptySubsequences: false)
            guard groups.count == 1 || ((1...3).contains(groups[0].count) && groups.dropFirst().allSatisfy({ $0.count == 3 }))
            else { return nil }
            let whole = groups.joined()
            var fraction = parts.count == 2 ? String(parts[1]) : ""
            guard (1...18).contains(whole.count), whole.count == 1 || whole.first != "0",
                  parts.count == 1 || (1...6).contains(fraction.count),
                  (whole + fraction).utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
            while fraction.last == "0" { fraction.removeLast() }
            return whole + (fraction.isEmpty ? "" : "." + fraction) + " " + (symbol == "円" ? "JPY" : symbol)
        }
    }

    private struct Reading {
        var first: String?
        var spans = [Span]()
        var invalid: Span?

        mutating func add(_ value: String?, location: @autoclosure () -> Span) {
            guard spans.count < 2 else { return }
            guard let value else {
                if invalid == nil { invalid = location() }
                return
            }
            if first == value { return }
            if first == nil { first = value }
            spans.append(location())
        }

        func finding(for key: Measure) -> Finding {
            if spans.count == 2 { return Finding(field: key.rawValue, state: .conflict, value: nil, evidence: spans) }
            if let invalid {
                return Finding(field: key.rawValue, state: .unreadable, value: nil,
                               evidence: [invalid] + spans, withheld: first)
            }
            return Finding(field: key.rawValue, state: first == nil ? .missing : .observed, value: first, evidence: spans)
        }
    }

    /// Each page owns its table. Only adjacent, explicitly labelled value/unit pairs are supported.
    static func measures(_ pages: [Page]) -> [Finding] {
        let space = CharacterSet.whitespaces.contains
        func trim(_ cell: Cell) -> Cell {
            var body = cell.drop(while: space)
            while let last = body.last, space(last) { body.removeLast() }
            return body
        }
        var readings = [Measure: Reading]()
        for page in pages {
            let text = page.text.unicodeScalars
            func span(_ first: Cell, through last: Cell) -> Span {
                Span(page: page.page, start: text.distance(from: text.startIndex, to: first.startIndex),
                     end: text.distance(from: text.startIndex, to: last.endIndex))
            }
            var table: (keys: [Measure], header: Cell, last: Cell, empty: Bool)?
            func closeTable() {
                if let table, table.empty {
                    for key in table.keys { readings[key, default: Reading()].add(nil, location: span(table.header, through: table.header)) }
                }
                table = nil
            }
            for line in text.split(whereSeparator: CharacterSet.newlines.contains) {
                if let colon = line.firstIndex(where: { $0 == ":" || $0 == "：" }),
                   let key = Measure(label: String(trim(line[..<colon]))) {
                    closeTable()
                    let cells = line[line.index(after: colon)...].split(maxSplits: 2, whereSeparator: space)
                    if cells.count == 2 {
                        readings[key, default: Reading()].add(key.canonical(cells[0], cells[1]),
                                                              location: span(cells[0], through: cells[1]))
                    } else {
                        readings[key, default: Reading()].add(nil, location: span(line, through: line))
                    }
                    continue
                }
                guard line.contains("\t") else { closeTable(); continue }
                // Check all labels even when the table is too wide to accept.
                let cells = line.split(separator: "\t", omittingEmptySubsequences: false).map(trim)
                let keys = cells.compactMap { Measure(label: String($0)) }
                if !keys.isEmpty, cells.count == keys.count * 2, Set(keys).count == keys.count,
                   keys.enumerated().allSatisfy({ i, key in
                       Measure(label: String(cells[2*i])) == key && key.accepts(header: String(cells[2*i+1]))
                   }) {
                    closeTable()
                    table = (keys, line, line, true)
                    continue
                }
                // A malformed cell can itself be a label. Keep reading other established pairs.
                for key in keys { readings[key, default: Reading()].add(nil, location: span(line, through: line)) }
                if let previous = table {
                    let gap = text[previous.last.endIndex..<line.startIndex]
                    guard cells.count == previous.keys.count * 2,
                          gap.count == 1 || gap.elementsEqual("\r\n".unicodeScalars) else {
                        for key in previous.keys { readings[key, default: Reading()].add(nil, location: span(line, through: line)) }
                        table = nil
                        continue
                    }
                    for (i, key) in previous.keys.enumerated() {
                        let number = cells[2*i], unit = cells[2*i+1]
                        let value = key.canonical(number, unit)
                        readings[key, default: Reading()].add(value, location:
                            value == nil ? span(line, through: line) : span(number, through: unit))
                    }
                    table = (previous.keys, previous.header, line, false)
                }
            }
            closeTable()
        }
        return Measure.allCases.map { readings[$0, default: Reading()].finding(for: $0) }
    }
}
