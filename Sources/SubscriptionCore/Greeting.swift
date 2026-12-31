import Foundation

/// "Selamat pagi, Agus": by the hour of the day, with the nickname when there is one.
public func greeting(hour: Int, name: String, language: Language) -> String {
    let words = switch hour {
    case 5..<11: language.pick("Selamat pagi", "Good morning")
    case 11..<15: language.pick("Selamat siang", hour < 12 ? "Good morning" : "Good afternoon")
    case 15..<18: language.pick("Selamat sore", "Good afternoon")
    default: language.pick("Selamat malam", "Good evening")
    }
    let nickname = name.trimmingCharacters(in: .whitespacesAndNewlines)
    return nickname.isEmpty ? words : "\(words), \(nickname)"
}
