import Foundation
import Testing
@testable import SubscriptionCore

@Test func brandComesFromAWholeWordInTheNickname() {
    #expect(paymentBrand(for: "BCA debit") == "BCA mobile")
    #expect(paymentBrand(for: "Kartu kredit Mandiri") == "Livin by Mandiri")
    #expect(paymentBrand(for: "gopay") == "GoPay")
    #expect(paymentBrand(for: "Shopee Pay") == "ShopeePay")
    #expect(paymentBrand(for: "blu by BCA Digital") == "blu by BCA Digital")
    #expect(paymentBrand(for: "Tabungan pribadi") == nil)
    #expect(paymentBrand(for: "Abrit") == nil)
}

@Test func brandLogoMustComeFromTheOfficialApp() {
    let data = Data(#"""
    {"results":[
     {"trackName":"BCA mobile","bundleId":"com.fake.bca","artworkUrl512":"https://is1-ssl.mzstatic.com/fake.png"},
     {"trackName":"BCA mobile","bundleId":"com.bca.bcamobile","artworkUrl512":"https://is1-ssl.mzstatic.com/real.png"}]}
    """#.utf8)
    #expect(logoURL(in: data, for: "BCA mobile")?.lastPathComponent == "real.png")
}
