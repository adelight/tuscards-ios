import Foundation

/// Dosyaları sırayla arka planda yazar; ekran diski beklemez.
/// Yazılamayan iş saklanır, `bitsin` çağrılınca yeniden denenir
final class DiskYazici: @unchecked Sendable {
    private let kuyruk = DispatchQueue(label: "disk", qos: .userInitiated)
    /// Yalnızca kuyrukta okunup değiştirilir
    private var kalan: [URL: @Sendable () throws -> Void] = [:]

    func yaz(_ yol: URL, _ f: @escaping @Sendable () throws -> Void, hata: @escaping @Sendable (Error) -> Void) {
        kuyruk.async { [self] in
            do {
                try f()
                kalan[yol] = nil
            } catch {
                kalan[yol] = f
                hata(error)
            }
        }
    }

    /// Sırası gelince yazar ve sonucu bekler
    func hemen(_ yol: URL, _ f: () throws -> Void) throws {
        try kuyruk.sync {
            try f()
            kalan[yol] = nil
        }
    }

    /// Bekleyen her şey yazılana kadar durur. false: en az biri yazılamadı
    @discardableResult
    func bitsin() -> Bool { kuyruk.sync { yenidenDene() } }

    func bitsinBekle() async -> Bool {
        await withCheckedContinuation { c in kuyruk.async { [self] in c.resume(returning: yenidenDene()) } }
    }

    private func yenidenDene() -> Bool {
        for (yol, f) in kalan where (try? f()) != nil { kalan[yol] = nil }
        return kalan.isEmpty
    }
}
