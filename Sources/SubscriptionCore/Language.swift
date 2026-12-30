import Foundation

public enum Language: String, Codable, CaseIterable, Sendable {
    case id, en

    public func pick(_ indonesian: String, _ english: String) -> String {
        self == .id ? indonesian : english
    }

    public var locale: Locale { Locale(identifier: pick("id_ID", "en_US")) }
}
