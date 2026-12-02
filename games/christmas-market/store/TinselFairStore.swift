import Foundation
import StoreKit
import UIKit

private let campaignProduct = "com.corepunch.tinselfair.campaign"
private let movesProduct = "com.corepunch.tinselfair.moves_pack"
private let products = [campaignProduct, movesProduct]
private let movesPerPack = 3

private final class TinselFairStore {
    static let shared = TinselFairStore()

    private struct Stock: Codable {
        var balance = 0
        var delivered = Set<UInt64>()
    }

    private let lock = NSLock()
    private var campaignOwned = false
    private var cachedStock: Stock?
    private var updates: Task<Void, Never>?
    private var busy = false

    private func stockURL() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                    appropriateFor: nil, create: true)
            .appendingPathComponent("TinselFairPurchases.json")
    }

    private func readStock(_ url: URL) throws -> Stock {
        do {
            return try JSONDecoder().decode(Stock.self, from: Data(contentsOf: url))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // One sample per installation. A saved zero balance stays zero.
            return Stock(balance: 1)
        }
    }

    private func changeStock(_ change: (inout Stock) -> Bool) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        do {
            let url = try stockURL()
            var stock = try cachedStock ?? readStock(url)
            guard change(&stock) else { return false }
            try JSONEncoder().encode(stock).write(to: url, options: .atomic)
            cachedStock = stock
            return true
        } catch {
            NSLog("Tinsel Fair purchases: could not write booster stock: %@", error.localizedDescription)
            return false
        }
    }

    func balance() -> Int32 {
        lock.lock()
        defer { lock.unlock() }
        if cachedStock == nil { cachedStock = try? readStock(stockURL()) }
        return Int32(clamping: cachedStock?.balance ?? 0)
    }

    func spend() -> Bool {
        changeStock { stock in
            guard stock.balance > 0 else { return false }
            stock.balance -= 1
            return true
        }
    }

    func ownsCampaign() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return campaignOwned
    }

    private func setCampaignOwned(_ owned: Bool) {
        lock.lock()
        campaignOwned = owned
        lock.unlock()
    }

    @MainActor
    func start() {
        guard updates == nil else { return }
        updates = Task {
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { _ = await deliver(transaction) }
            }
        }
        Task {
            await refresh()
            for await result in Transaction.unfinished {
                if case .verified(let transaction) = result { _ = await deliver(transaction) }
            }
        }
        _ = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification,
                                               object: nil, queue: .main) { _ in
            Task { @MainActor in await TinselFairStore.shared.refresh() }
        }
    }

    @MainActor
    func refresh() async {
        var active = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.productID == campaignProduct {
                active = true
                break
            }
        }
        setCampaignOwned(active)
    }

    @MainActor
    private func deliver(_ transaction: Transaction) async -> Bool {
        if transaction.productID == movesProduct {
            guard changeStock({ stock in
                if stock.delivered.insert(transaction.id).inserted, transaction.revocationDate == nil {
                    stock.balance += movesPerPack * transaction.purchasedQuantity
                }
                return true
            }) else { return false }
        } else if transaction.productID == campaignProduct {
            await refresh()
        } else {
            return false
        }
        // The atomic stock write makes a redelivered consumable transaction idempotent.
        await transaction.finish()
        return true
    }

    @MainActor
    func offer(_ productID: String?, _ labels: [String]) async {
        guard !busy, let presenter = Self.presenter(), presenter.presentedViewController == nil else { return }
        busy = true
        guard let productID else {
            defer { busy = false }
            await restore(labels, on: presenter)
            return
        }
        await refresh()
        if productID == campaignProduct, ownsCampaign() { busy = false; return }
        let product = (try? await Product.products(for: [productID]))?.first
        guard presenter.viewIfLoaded?.window != nil,
              presenter.presentedViewController == nil else { busy = false; return }
        let alert = UIAlertController(title: labels[0], message: product == nil ? labels[4] : labels[1],
                                      preferredStyle: .alert)
        if let product {
            alert.addAction(UIAlertAction(title: product.displayPrice, style: .default) { _ in
                Task {
                    defer { self.busy = false }
                    do {
                        switch try await product.purchase() {
                        case .success(.verified(let transaction)):
                            if !(await self.deliver(transaction)) { self.notice(labels[0], labels[4], labels[3], on: presenter) }
                        case .pending:
                            self.notice(labels[0], labels[5], labels[3], on: presenter)
                        case .userCancelled:
                            break
                        default:
                            self.notice(labels[0], labels[4], labels[3], on: presenter)
                        }
                    } catch {
                        self.notice(labels[0], labels[4], labels[3], on: presenter)
                    }
                }
            })
        }
        if productID == campaignProduct {
            alert.addAction(UIAlertAction(title: labels[2], style: .default) { _ in
                Task {
                    defer { self.busy = false }
                    await self.restore(labels, on: presenter)
                }
            })
        }
        alert.addAction(UIAlertAction(title: labels[3], style: .cancel) { _ in self.busy = false })
        presenter.present(alert, animated: true)
    }

    @MainActor
    private func restore(_ labels: [String], on presenter: UIViewController) async {
        do {
            try await AppStore.sync()
            await refresh()
            let hasPurchases = ownsCampaign()
            notice(labels[2], labels[hasPurchases ? 6 : 7], labels[3], on: presenter)
        } catch {
            notice(labels[2], labels[4], labels[3], on: presenter)
        }
    }

    @MainActor
    private static func presenter() -> UIViewController? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first(where: { $0.windowScene?.activationState == .foregroundActive })?.rootViewController
    }

    @MainActor
    private func notice(_ title: String, _ detail: String, _ close: String, on presenter: UIViewController) {
        guard presenter.viewIfLoaded?.window != nil else { return }
        let alert = UIAlertController(title: title, message: detail, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: close, style: .cancel))
        if let previous = presenter.presentedViewController {
            previous.dismiss(animated: true) { presenter.present(alert, animated: true) }
        } else {
            presenter.present(alert, animated: true)
        }
    }
}

@_cdecl("tinsel_fair_store_start")
func storeStart() { Task { @MainActor in TinselFairStore.shared.start() } }

@_cdecl("tinsel_fair_store_owns")
func storeOwns() -> Bool { TinselFairStore.shared.ownsCampaign() }

@_cdecl("tinsel_fair_store_balance")
func storeBalance() -> Int32 { TinselFairStore.shared.balance() }

@_cdecl("tinsel_fair_store_spend")
func storeSpend() -> Bool { TinselFairStore.shared.spend() }

@_cdecl("tinsel_fair_store_offer")
func storeOffer(_ sku: Int32, _ values: UnsafePointer<UnsafePointer<CChar>?>?) {
    guard sku >= 0, Int(sku) <= products.count, let values else { return }
    let labels = (0..<8).compactMap { values[$0].map { String(cString: $0) } }
    guard labels.count == 8 else { return }
    let id = sku == 0 ? nil : products[Int(sku) - 1]
    Task { @MainActor in await TinselFairStore.shared.offer(id, labels) }
}
