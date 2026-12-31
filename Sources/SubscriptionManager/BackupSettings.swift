import Foundation

/// The settings that travel with a backup. Calendar sync and opening at login belong to one device.
struct BackupSettings: Codable {
    var nickname: String?
    var language: String?
    var currency: String?
    var budget: String?
    var budgetCurrency: String?
    var reminderHour: Int?
    var reminderOffsets: [Int]?
    var checkEveryDays: Int?
    var autoRates: Bool?
    var downloadLogos: Bool?

    init(_ defaults: UserDefaults) {
        nickname = defaults.string(forKey: "nickname")
        language = defaults.string(forKey: "language")
        currency = defaults.string(forKey: "currency")
        budget = defaults.string(forKey: "budget")
        budgetCurrency = defaults.string(forKey: "budgetCurrency")
        reminderHour = defaults.object(forKey: "reminderHour") as? Int
        reminderOffsets = defaults.array(forKey: "reminderOffsets") as? [Int]
        checkEveryDays = defaults.object(forKey: "checkEveryDays") as? Int
        autoRates = defaults.object(forKey: "autoRates") as? Bool
        downloadLogos = defaults.object(forKey: "downloadLogos") as? Bool
    }

    /// Only what the backup has is written.
    func write(to defaults: UserDefaults) {
        let values: [String: Any?] = [
            "nickname": nickname, "language": language, "currency": currency,
            "budget": budget, "budgetCurrency": budgetCurrency, "reminderHour": reminderHour,
            "reminderOffsets": reminderOffsets, "checkEveryDays": checkEveryDays,
            "autoRates": autoRates, "downloadLogos": downloadLogos,
        ]
        for (key, value) in values {
            if let value { defaults.set(value, forKey: key) }
        }
    }
}
