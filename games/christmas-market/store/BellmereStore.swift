import Foundation
import StoreKit
import UIKit

private let movesProduct = "com.corepunch.christmasmarket.moves_pack"
private let movesPerPack = 3

private final class BellmereStore {
    static let shared = BellmereStore()

    private struct Stock: Codable {
        var balance = 0
        var delivered = Set<UInt64>()
    }

    private let lock = NSLock()
    private var cachedStock: Stock?
    private var updates: Task<Void, Never>?
    private var busy = false
    // 0 while the system sheet is open, 1 for completion, -1 otherwise.
    private var shareResult: Int32 = -1

    func shareStatus() -> Int32 {
        lock.lock()
        defer { lock.unlock() }
        return shareResult
    }

    private func finishShare(_ result: Int32) {
        lock.lock()
        defer { lock.unlock() }
        shareResult = result
    }

    func queueShare(_ message: String, artwork: String) -> Bool {
        lock.lock()
        guard shareResult != 0 else { lock.unlock(); return false }
        shareResult = 0
        lock.unlock()
        Task { @MainActor in self.share(message, artwork: artwork) }
        return true
    }

    @MainActor
    private func share(_ message: String, artwork: String) {
        guard !busy, let presenter = Self.presenter(),
              let view = presenter.viewIfLoaded, view.window != nil,
              presenter.presentedViewController == nil,
              let link = URL(string: "https://apps.apple.com/app/id6830562867") else {
            finishShare(-1)
            return
        }
        var items: [Any] = [message, link]
        if let banner = UIImage(contentsOfFile: artwork) { items.append(banner) }
        let activity = UIActivityViewController(activityItems: items, applicationActivities: nil)
        activity.excludedActivityTypes = [.copyToPasteboard, .addToReadingList, .print, .assignToContact, .saveToCameraRoll]
        activity.popoverPresentationController?.sourceView = view
        activity.popoverPresentationController?.sourceRect =
            CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        activity.completionWithItemsHandler = { [weak self] _, completed, _, error in
            self?.finishShare(completed && error == nil ? 1 : -1)
        }
        presenter.present(activity, animated: true)
    }

    private func stockURL() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                    appropriateFor: nil, create: true)
            .appendingPathComponent("BellmerePurchases.json")
    }

    private func readStock(_ url: URL) throws -> Stock {
        do {
            return try JSONDecoder().decode(Stock.self, from: Data(contentsOf: url))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return Stock()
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

    @MainActor
    func start() {
        guard updates == nil else { return }
        updates = Task {
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { _ = await deliver(transaction) }
            }
        }
        Task {
            for await result in Transaction.unfinished {
                if case .verified(let transaction) = result { _ = await deliver(transaction) }
            }
        }
    }

    @MainActor
    private func deliver(_ transaction: Transaction) async -> Bool {
        guard transaction.productID == movesProduct else { return false }
        guard changeStock({ stock in
            if stock.delivered.insert(transaction.id).inserted, transaction.revocationDate == nil {
                stock.balance += movesPerPack * transaction.purchasedQuantity
            }
            return true
        }) else { return false }
        // The atomic stock write makes a redelivered consumable transaction idempotent.
        await transaction.finish()
        return true
    }

    @MainActor
    func offer(_ labels: [String]) async {
        guard !busy, let presenter = Self.presenter(), presenter.presentedViewController == nil else { return }
        busy = true
        let product = (try? await Product.products(for: [movesProduct]))?.first
        guard presenter.viewIfLoaded?.window != nil,
              presenter.presentedViewController == nil else { busy = false; return }
        let alert = UIAlertController(title: labels[0], message: product == nil ? labels[3] : labels[1],
                                      preferredStyle: .alert)
        if let product {
            alert.addAction(UIAlertAction(title: product.displayPrice, style: .default) { _ in
                Task {
                    defer { self.busy = false }
                    do {
                        switch try await product.purchase() {
                        case .success(.verified(let transaction)):
                            if !(await self.deliver(transaction)) { self.notice(labels[0], labels[3], labels[2], on: presenter) }
                        case .pending:
                            self.notice(labels[0], labels[4], labels[2], on: presenter)
                        case .userCancelled:
                            break
                        default:
                            self.notice(labels[0], labels[3], labels[2], on: presenter)
                        }
                    } catch {
                        self.notice(labels[0], labels[3], labels[2], on: presenter)
                    }
                }
            })
        }
        alert.addAction(UIAlertAction(title: labels[2], style: .cancel) { _ in self.busy = false })
        presenter.present(alert, animated: true)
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

@_cdecl("bellmere_store_balance")
func storeBalance() -> Int32 { BellmereStore.shared.balance() }

@_cdecl("bellmere_store_spend")
func storeSpend() -> Bool { BellmereStore.shared.spend() }

@_cdecl("bellmere_share_status")
func shareStatus() -> Int32 { BellmereStore.shared.shareStatus() }

@_cdecl("bellmere_share_invite")
func shareInvite(_ message: UnsafePointer<CChar>, _ artwork: UnsafePointer<CChar>) -> Bool {
    BellmereStore.shared.queueShare(String(cString: message), artwork: String(cString: artwork))
}

@_cdecl("bellmere_store_offer")
func storeOffer(_ values: UnsafePointer<UnsafePointer<CChar>?>?) {
    guard let values else { return }
    let labels = (0..<5).compactMap { values[$0].map { String(cString: $0) } }
    guard labels.count == 5 else { return }
    Task { @MainActor in await BellmereStore.shared.offer(labels) }
}
