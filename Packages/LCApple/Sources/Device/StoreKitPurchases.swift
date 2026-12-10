import StoreKit
import Application

/// Device adapter for Application's `Purchases` port. Listens to `Transaction.updates` for its whole life, as Apple asks
/// ("Making a purchase without listening for transaction updates risks missing successful purchases").
public final class StoreKitPurchases: Purchases, @unchecked Sendable {
    private let updates: Task<Void, Never>
    public init() {
        updates = Task.detached {
            for await result in Transaction.updates { if case .verified(let t) = result { await t.finish() } }
        }
    }
    deinit { updates.cancel() }
    public func price(of product: String) async -> String? { try? await Product.products(for: [product]).first?.displayPrice }
    public func buy(_ product: String) async -> Bool {
        guard let p = try? await Product.products(for: [product]).first, let r = try? await p.purchase() else { return false }
        if case .success(.verified(let t)) = r { await t.finish(); return true }
        return false
    }
}
