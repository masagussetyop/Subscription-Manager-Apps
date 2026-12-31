import Testing
@testable import SubscriptionCore

@Test(arguments: [(4, "Selamat malam"), (5, "Selamat pagi"), (10, "Selamat pagi"), (11, "Selamat siang"),
                  (15, "Selamat sore"), (18, "Selamat malam"), (23, "Selamat malam")])
func greetingFollowsTheClock(hour: Int, expected: String) {
    #expect(greeting(hour: hour, name: "", language: .id) == expected)
}

@Test func greetingUsesTheNicknameWhenThereIsOne() {
    #expect(greeting(hour: 9, name: " Agus ", language: .id) == "Selamat pagi, Agus")
    #expect(greeting(hour: 13, name: "Agus", language: .en) == "Good afternoon, Agus")
    #expect(greeting(hour: 20, name: "   ", language: .en) == "Good evening")
}
