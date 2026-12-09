import StoreKit
import Application

public struct StoreKitPurchases: Purchases {
    public init() {}
    public func price(of product: String) async -> String? { try? await Product.products(for: [product]).first?.displayPrice }
    public func buy(_ product: String) async -> Bool {
        guard let p = try? await Product.products(for: [product]).first, let r = try? await p.purchase() else { return false }
        if case .success(.verified(let t)) = r { await t.finish(); return true }
        return false
    }
}
