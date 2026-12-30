import Foundation

/// Stands in for a line whose quoting is broken, so it gets reported instead of swallowing later rows.
let brokenQuoteRow = "\u{0}broken-quote"

/// Blank lines are kept (as `[""]`) so row numbers match the file.
public func parseCSV(_ text: String) -> [[String]] {
    var source = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    if source.hasPrefix("\u{FEFF}") { source.removeFirst() }
    let header = source.prefix { $0 != "\n" }
    let separator: Character = header.filter { $0 == ";" }.count > header.filter { $0 == "," }.count ? ";" : ","

    var rows: [[String]] = []
    var row: [String] = []
    var field = ""
    var quoted = false
    var quoteStart = source.startIndex
    var index = source.startIndex

    func endRow() {
        row.append(field)
        rows.append(row)
        row = []
        field = ""
    }

    // Drop the line that opened the bad quote and carry on with the next one.
    func recover() {
        row = []
        field = ""
        quoted = false
        rows.append([brokenQuoteRow])
        index = source[quoteStart...].firstIndex(of: "\n").map { source.index(after: $0) } ?? source.endIndex
    }

    while true {
        while index < source.endIndex {
            let char = source[index]
            let next = source.index(after: index)
            if quoted {
                if char == "\"" {
                    if next < source.endIndex, source[next] == "\"" {
                        field.append("\"")
                        index = source.index(after: next)
                        continue
                    }
                    if next < source.endIndex, source[next] != separator, source[next] != "\n" {
                        recover()
                        continue
                    }
                    quoted = false
                } else {
                    field.append(char)
                }
            } else if char == "\"", field.isEmpty {
                quoted = true
                quoteStart = index
            } else if char == separator {
                row.append(field)
                field = ""
            } else if char == "\n" {
                endRow()
            } else {
                field.append(char)
            }
            index = next
        }
        guard quoted else { break }
        recover()
    }
    if !field.isEmpty || !row.isEmpty { endRow() }
    while rows.last == [""] { rows.removeLast() }
    return rows
}

public func writeCSV(_ rows: [[String]]) -> String {
    rows.map { row in
        row.map { field in
            field.contains(where: { ",;\"\n\r".contains($0) })
                ? "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
                : field
        }.joined(separator: ",")
    }.joined(separator: "\n") + "\n"
}
