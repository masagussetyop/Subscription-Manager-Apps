import Foundation

/// Built-in categories. The key is what gets stored, so switching language does not split them.
public let categoryKeys = ["entertainment", "music", "ai", "productivity", "storage", "design", "development", "education", "other"]

private let labels: [String: (id: String, en: String)] = [
    "entertainment": ("Hiburan", "Entertainment"), "music": ("Musik", "Music"), "ai": ("AI", "AI"),
    "productivity": ("Produktivitas", "Productivity"), "storage": ("Penyimpanan", "Storage"),
    "design": ("Desain", "Design"), "development": ("Pengembangan", "Development"),
    "education": ("Pendidikan", "Education"), "other": ("Lainnya", "Other"),
]

private let byService: [String: String] = [
    "netflix": "entertainment", "youtube-premium": "entertainment", "disney-hotstar": "entertainment",
    "prime-video": "entertainment", "vidio": "entertainment",
    "spotify": "music", "apple-music": "music",
    "chatgpt": "ai", "claude": "ai",
    "notion": "productivity", "microsoft-365": "productivity", "zoom": "productivity",
    "icloud": "storage", "google-one": "storage", "dropbox": "storage",
    "canva": "design", "figma": "design", "adobe-creative-cloud": "design",
    "github": "development", "duolingo": "education",
]

/// The built-in key when the text names one in either language, otherwise the text itself.
public func categoryKey(_ text: String) -> String {
    let trimmed = text.trimmingCharacters(in: .whitespaces)
    let lower = trimmed.lowercased()
    return categoryKeys.first { [$0, labels[$0]!.id.lowercased(), labels[$0]!.en.lowercased()].contains(lower) } ?? trimmed
}

public func categoryLabel(_ category: String, _ language: Language) -> String {
    guard let label = labels[category] else { return category }
    return language.pick(label.id, label.en)
}

/// What was chosen, or a guess from the service name. Nothing is written back.
public func effectiveCategory(_ sub: SubscriptionInfo) -> String {
    let chosen = categoryKey(sub.category)
    return chosen.isEmpty ? byService[logoSlug(sub.name)] ?? "" : chosen
}
