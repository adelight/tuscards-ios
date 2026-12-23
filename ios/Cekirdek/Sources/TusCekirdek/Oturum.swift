import Foundation

/// Bir çalışma turu: bilinmeyen kartlar bilinene kadar yeni turlarda tekrar gelir.
public struct Oturum: Sendable {
    public struct Durum: Hashable, Sendable {
        public internal(set) var sira: [String]
        public internal(set) var tekrar: [String] = []
        public internal(set) var yer = 0
        public internal(set) var tur = 1
        public internal(set) var acilan = 0
        public internal(set) var sik: String?
        public internal(set) var bilinen: [String] = []
        public internal(set) var kacan: [String] = []
        public internal(set) var sonuclar: [Bool] = []
        public internal(set) var bitti = false
    }

    public private(set) var durum: Durum
    private let kartlar: [String: Kart]
    private var gecmis: [(islem: Int, once: Durum)] = []

    public init?(_ deste: [Kart]) {
        guard !deste.isEmpty else { return nil }
        kartlar = Dictionary(deste.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        durum = Durum(sira: deste.map(\.id))
    }

    public func kart(_ id: String) -> Kart { kartlar[id]! }
    public var simdiki: Kart { kart(durum.sira[min(durum.yer, durum.sira.count - 1)]) }
    public var acildi: Bool { durum.acilan >= simdiki.adim }
    /// Yanlış şık seçilen soru Bildim sayılamaz; şansa doğru bulan yine Bilemedim diyebilir
    public var bildimSecilebilir: Bool { acildi && (simdiki.siklar == nil || durum.sik == simdiki.dogru) }
    public var sonIslem: Int? { gecmis.last?.islem }

    /// Her dokunuş yalnızca sıradaki tek cevabı açar
    public mutating func ac() {
        guard !durum.bitti, simdiki.siklar == nil else { return }
        durum.acilan = min(simdiki.adim, durum.acilan + 1)
    }

    public mutating func sec(_ harf: String) {
        guard !durum.bitti, simdiki.siklar != nil, durum.acilan == 0 else { return }
        durum.sik = harf
        durum.acilan = 1
    }

    public mutating func cevapla(_ bildi: Bool, islem: Int, karistir: ([String]) -> [String] = { $0.shuffled() }) {
        guard !durum.bitti, acildi, !bildi || bildimSecilebilir else { return }
        gecmis.append((islem, durum))
        let id = simdiki.id
        durum.sonuclar.append(bildi)
        if bildi { durum.bilinen.append(id) } else {
            durum.tekrar.append(id)
            if !durum.kacan.contains(id) { durum.kacan.append(id) }
        }
        durum.yer += 1
        durum.acilan = 0
        durum.sik = nil
        guard durum.yer >= durum.sira.count else { return }
        if durum.tekrar.isEmpty { durum.bitti = true; return }
        durum.sira = karistir(durum.tekrar)
        durum.tekrar = []
        durum.sonuclar = []
        durum.yer = 0
        durum.tur += 1
    }

    /// Kartı cevapları açık halde geri getirir
    public mutating func geriAl() {
        guard let g = gecmis.popLast() else { return }
        durum = g.once
    }
}
