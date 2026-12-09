import XCTest
import StoreKitTest
import Application
import Device

/// PREP-5: StoreKit through the Device port, against a local StoreKit configuration (no App Store Connect needed).
final class StoreKitPurchasesTests: XCTestCase {
    func testPriceAndPurchaseThroughThePort() async throws {
        let session = try SKTestSession(configurationFileNamed: "LCNext")
        session.disableDialogs = true
        session.clearTransactions()
        let purchases: any Purchases = StoreKitPurchases()
        let price = await purchases.price(of: "lcnext.pro.monthly")
        XCTAssertNotNil(price); print("E17 price", price ?? "nil")
        let bought = await purchases.buy("lcnext.pro.monthly")
        XCTAssertTrue(bought)
        XCTAssertEqual(session.allTransactions().count, 1)
    }
}
