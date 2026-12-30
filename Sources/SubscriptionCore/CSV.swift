import Foundation

public func parseCSV(_ text: String) -> [[String]] {
    var source = text.replacingOccurrences(of: "\r\n", with: "\n")
    if source.hasPrefix("\u{FEFF}") { source.removeFirst() }
    let header = source.prefix { $0 != "\n" }
    let separator: Character = header.filter { $0 == ";" }.count > header.filter { $0 == "," }.count ? ";" : ","

    var rows: [[String]] = []
    var row: [String] = []
    var field = ""
    var quoted = false
    var index = source.startIndex

    func endRow() {
        row.append(field)
        if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
        row = []
        field = ""
    }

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
                quoted = false
            } else {
                field.append(char)
            }
        } else if char == "\"", field.isEmpty {
            quoted = true
        } else if char == separator {
            row.append(field)
            field = ""
        } else if char == "\n" || char == "\r" {
            endRow()
        } else {
            field.append(char)
        }
        index = next
    }
    if !field.isEmpty || !row.isEmpty { endRow() }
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
