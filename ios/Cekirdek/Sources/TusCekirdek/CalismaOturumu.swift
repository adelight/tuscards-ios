import Foundation

extension Calisma {
    /// Ara vermeden çalışılan tek dilim. Saatler 1970'ten beri saniyedir
    public struct Dilim: Codable, Hashable, Sendable {
        public var bas: Int
        public var bit: Int
        public var ders: String?
        public var saniye: Int { bit - bas }
    }

    /// Bir çalışma oturumu: dilimler ve aralarındaki molalar
    public struct Oturum: Codable, Hashable, Sendable {
        /// Günlük toplamda yazıldığı gün
        public var gun: String
        public var dilimler: [Dilim]
        /// Hedef dolunca kendi biten oturum, kısa moladan sonra kaldığı yerden sürer
        public var surer: Bool

        public var bas: Int { dilimler.first?.bas ?? 0 }
        public var bit: Int { dilimler.last?.bit ?? 0 }
        /// Molasız çalışma
        public var saniye: Int { dilimler.reduce(0) { $0 + $1.saniye } }
        public var mola: Int { max(0, bit - bas - saniye) }

        /// Ekrandaki dakikalar: süre + mola, yazılan iki saatin farkını tutar
        public var dakika: Int { saniye / 60 }
        public var molaDakika: Int { mola == 0 ? 0 : max(0, bit / 60 - bas / 60 - dakika) }

        public var dersler: [String] {
            dilimler.compactMap(\.ders).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        }
    }

    public struct OturumGunu: Hashable, Sendable, Identifiable {
        public var gun: String
        /// Yeniden eskiye; no günün kaçıncı oturumu olduğu
        public var oturumlar: [Sirali]
        /// Oturum kaydı olmayan süre: bu özellikten önceki çalışmalar
        public var ayrintisiz: Int
        public var id: String { gun }

        public struct Sirali: Hashable, Sendable, Identifiable {
            public var id: String
            public var no: Int
            public var oturum: Oturum
        }
    }

    /// Hedefi dolan oturum bu süre içinde yeniden başlatılırsa aynı oturum sayılır, arası mola olur
    static let molaSiniri = 30 * 60

    /// Yeni sayacın yazılacağı oturum
    func surecek(_ simdi: Date) -> String? {
        let t = Int(simdi.timeIntervalSince1970)
        guard let s = oturumlar.max(by: { $0.value.bit < $1.value.bit }), s.value.surer,
              (0...Self.molaSiniri).contains(t - s.value.bit) else { return nil }
        return s.key
    }

    /// Oturumlar gün gün, yeniden eskiye. Çalışan sayaç o ana kadarki haliyle listeye girer
    public func oturumGunleri(_ simdi: Date, dilim: TimeZone = .current) -> [OturumGunu] {
        var c = self
        c.bitir(simdi, dilim: dilim)
        let gunler = Dictionary(grouping: c.oturumlar, by: \.value.gun)
        return Set(gunler.keys).union(c.sureler.keys).sorted(by: >).map { g in
            let s = (gunler[g] ?? []).sorted { ($0.value.bas, $0.key) < ($1.value.bas, $1.key) }
                .enumerated().map { OturumGunu.Sirali(id: $1.key, no: $0 + 1, oturum: $1.value) }
            let fark = c.saniye(g) - s.reduce(0) { $0 + $1.oturum.saniye }
            // Bir dakikadan azı saniye yuvarlamasıdır
            return OturumGunu(gun: g, oturumlar: s.reversed(), ayrintisiz: s.isEmpty || fark >= 60 ? max(0, fark) : 0)
        }
    }
}
