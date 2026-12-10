import XCTest
import StoreKitTest
import StoreKit
import Application
import Device

/// PREP-5: StoreKit through the Device port, against a local StoreKit configuration (no App Store Connect needed).
/// Tests run in name order: A (the real configuration) runs first on a cold simulator, B (control) second.
final class StoreKitPurchasesTests: XCTestCase {
    /// Seconds until the test session first serves the product (measured, not assumed), up to 60 s.
    func firstAvailability() async -> (count: Int, seconds: Double) {
        let start = ContinuousClock.now; var found = 0
        while ContinuousClock.now - start < .seconds(60) {
            found = (try? await Product.products(for: ["lcnext.pro.monthly"]).count) ?? -1
            if found > 0 { break }
            try? await Task.sleep(for: .milliseconds(250))
        }
        let d = (ContinuousClock.now - start).components
        return (found, Double(d.seconds) + Double(d.attoseconds) / 1e18)
    }

    func testA_PriceAndPurchaseThroughThePort() async throws {
        let session = try SKTestSession(configurationFileNamed: "LCNext")
        session.disableDialogs = true
        session.clearTransactions()
        // E35 marker of Apple FB22237318: SKTestSession methods throw "Error saving configuration file" (Code=3) when the
        // configuration never reached storekitd. Printed, not asserted: the product assertions below decide.
        do { try await session.setSimulatedError(nil, forAPI: .loadProducts); print("E36 session save: ok") }
        catch { print("E36 session save error: \(error)") }
        let r = await firstAvailability(); print("E36 config: products=\(r.count) after \(r.seconds) s")
        let purchases: any Purchases = StoreKitPurchases()
        let t0 = ContinuousClock.now
        let price = await purchases.price(of: "lcnext.pro.monthly")
        print("E43 price call took \(ContinuousClock.now - t0)")
        XCTAssertNotNil(price); print("E34 price", price ?? "nil")
        let t1 = ContinuousClock.now
        let bought = await purchases.buy("lcnext.pro.monthly")
        print("E43 purchase call took \(ContinuousClock.now - t1)")
        XCTAssertTrue(bought)
        XCTAssertEqual(session.allTransactions().count, 1)
    }

}
