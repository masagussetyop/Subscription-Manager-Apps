import AppIntents
import SwiftData
import SubscriptionCore

/// Read-only answers for Siri and Shortcuts. They open the store, read, and change nothing.
@MainActor private func answer(
    _ sentence: ([SubscriptionInfo], (currency: String, language: Language, rates: ExchangeRates?)) -> String
) throws -> String {
    let container = try makeContainer(inMemory: false)
    let subs = try container.mainContext.fetch(FetchDescriptor<SubscriptionRecord>()).map(\.info)
    return sentence(subs, spokenSettings())
}

struct DueSoonIntent: AppIntent {
    static let title: LocalizedStringResource = "Due in 7 days"
    static let description = IntentDescription("Says what is due in the next 7 days.")

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = try answer {
            spokenDue($0, today: Date(), currency: $1.currency, language: $1.language, rates: $1.rates)
        }
        return .result(value: text, dialog: "\(text)")
    }
}

struct MonthlyCostIntent: AppIntent {
    static let title: LocalizedStringResource = "Monthly cost"
    static let description = IntentDescription("Says what your subscriptions cost per month.")

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = try answer {
            spokenMonthly($0, today: Date(), currency: $1.currency, language: $1.language, rates: $1.rates)
        }
        return .result(value: text, dialog: "\(text)")
    }
}

struct SubscriptionShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: DueSoonIntent(),
                    phrases: ["What is due in \(.applicationName)", "Upcoming charges in \(.applicationName)"],
                    shortTitle: "Due in 7 days", systemImageName: "calendar.badge.clock")
        AppShortcut(intent: MonthlyCostIntent(),
                    phrases: ["Monthly cost in \(.applicationName)", "How much do I pay in \(.applicationName)"],
                    shortTitle: "Monthly cost", systemImageName: "creditcard")
    }
}
