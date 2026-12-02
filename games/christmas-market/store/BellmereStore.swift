import Foundation
import StoreKit
import UIKit

private let chapters = [
    "com.corepunch.christmasmarket.advent2",
    "com.corepunch.christmasmarket.advent3",
    "com.corepunch.christmasmarket.advent4",
    "com.corepunch.christmasmarket.christmas"
]
private let movesProduct = "com.corepunch.christmasmarket.moves-pack"
private let products = chapters + [movesProduct]
private let movesPerPack = 3

private final class BellmereStore {
    static let shared = BellmereStore()

    private struct Stock: Codable {
        var balance = 0
        var delivered = Set<UInt64>()
    }

    private let lock = NSLock()
    private var owned = Set<String>()
    private var legacy = false
    private var cachedStock: Stock?
    private var updates: Task<Void, Never>?
    private var busy = false

    private func stockURL() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                    appropriateFor: nil, create: true)
            .appendingPathComponent("BellmerePurchases.json")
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
            NSLog("Bellmere purchases: could not write booster stock: %@", error.localizedDescription)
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

    func owns(_ product: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return legacy || owned.contains(product)
    }

    private func replaceEntitlements(_ products: Set<String>, legacy: Bool?) {
        lock.lock()
        owned = products
        if let legacy { self.legacy = legacy }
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
            Task { @MainActor in await self.refresh() }
        }
    }

    @MainActor
    func refresh() async {
        var previousOwner: Bool?
        if case .verified(let app) = try? await AppTransaction.shared {
            // iOS reports the original build number. Test purchases use ordinary StoreKit products.
            previousOwner = app.environment == .production &&
                app.originalAppVersion.compare("9000", options: .numeric) == .orderedAscending
        }
        var active = Set<String>()
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, chapters.contains(transaction.productID) {
                active.insert(transaction.productID)
            }
        }
        replaceEntitlements(active, legacy: previousOwner)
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
        } else if chapters.contains(transaction.productID) {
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
        if productID != movesProduct, owns(productID) { busy = false; return }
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
        if productID != movesProduct {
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
            let hasPurchases = chapters.contains(where: owns)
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

@_cdecl("bellmere_store_start")
func storeStart() { Task { @MainActor in BellmereStore.shared.start() } }

@_cdecl("bellmere_store_owns")
func storeOwns(_ sku: Int32) -> Bool {
    chapters.indices.contains(Int(sku) - 1) && BellmereStore.shared.owns(chapters[Int(sku) - 1])
}

@_cdecl("bellmere_store_balance")
func storeBalance() -> Int32 { BellmereStore.shared.balance() }

@_cdecl("bellmere_store_spend")
func storeSpend() -> Bool { BellmereStore.shared.spend() }

@_cdecl("bellmere_store_offer")
func storeOffer(_ sku: Int32, _ values: UnsafePointer<UnsafePointer<CChar>?>?) {
    guard sku >= 0, Int(sku) <= products.count, let values else { return }
    let labels = (0..<8).compactMap { values[$0].map { String(cString: $0) } }
    guard labels.count == 8 else { return }
    let id = sku == 0 ? nil : products[Int(sku) - 1]
    Task { @MainActor in await BellmereStore.shared.offer(id, labels) }
}
