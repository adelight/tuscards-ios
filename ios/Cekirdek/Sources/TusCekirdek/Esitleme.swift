import Foundation

/// Hesapta saklanan ilerleme. Geri alma geçmişi ve çalışan sayaç telefona özeldir, gönderilmez.
public struct EsitVeri: Codable, Hashable, Sendable {
    public var kartlar: [String: Kayit] = [:]
    public var pinler: [String] = []
    public var gunlukHedef: Int?
    public var sureler: [String: [String: Int]] = [:]
    public var cevaplar: [String: Int] = [:]
    /// Eski sürümün yazdığı veride yoktur
    public var oturumlar: [String: Calisma.Oturum]?

    public init() {}

    public init(_ i: Ilerleme, _ c: Calisma) {
        kartlar = i.kartlar
        pinler = i.pinler
        gunlukHedef = i.gunlukHedef
        sureler = c.sureler
        cevaplar = c.kartlar
        oturumlar = c.oturumlar.isEmpty ? nil : c.oturumlar
    }

    public var bos: Bool { self == EsitVeri() }

    /// Üç yönlü birleştirme. taban: bu telefonla sunucunun en son aynı olduğu hal.
    /// Yalnızca bir tarafta değişen o taraftan alınır; süre ve cevap sayılarında iki tarafın eklediği toplanır.
    public static func birlestir(taban t: EsitVeri, yerel y: EsitVeri, sunucu s: EsitVeri) -> EsitVeri {
        var r = s
        for id in Set(y.kartlar.keys).union(t.kartlar.keys) {
            let a = y.kartlar[id], b = s.kartlar[id], o = t.kartlar[id]
            if a == o { continue }
            if b == o { r.kartlar[id] = a; continue }
            // Aynı kart iki telefonda da çalışılmış: son çalışılan geçerli, aynı günse daha erken tekrar edilecek olan
            if let a, let b { r.kartlar[id] = (a.son, b.tarih) > (b.son, a.tarih) ? a : b } else { r.kartlar[id] = a ?? b }
        }
        let eklenen = y.pinler.filter { !t.pinler.contains($0) && !s.pinler.contains($0) }
        let kalkan = Set(t.pinler).subtracting(y.pinler)
        r.pinler = s.pinler.filter { !kalkan.contains($0) } + eklenen
        if y.gunlukHedef != t.gunlukHedef { r.gunlukHedef = y.gunlukHedef }

        for g in Set(y.sureler.keys).union(t.sureler.keys) {
            let gunler = topla(t.sureler[g] ?? [:], y.sureler[g] ?? [:], s.sureler[g] ?? [:])
            r.sureler[g] = gunler.isEmpty ? nil : gunler
        }
        r.cevaplar = topla(t.cevaplar, y.cevaplar, s.cevaplar)
        // Oturum silinmez: iki tarafınki birleşir, uzatılmış oturumun uzunu kalır
        let o = (s.oturumlar ?? [:]).merging(y.oturumlar ?? [:]) { $0.saniye >= $1.saniye ? $0 : $1 }
        r.oturumlar = o.isEmpty ? nil : o
        return r
    }

    private static func topla(_ t: [String: Int], _ y: [String: Int], _ s: [String: Int]) -> [String: Int] {
        var r = s
        for k in Set(y.keys).union(t.keys) {
            let n = max(0, (s[k] ?? 0) + (y[k] ?? 0) - (t[k] ?? 0))
            r[k] = n == 0 ? nil : n
        }
        return r
    }
}

extension Ilerleme {
    public mutating func uygula(_ v: EsitVeri) {
        // Başka telefondan değişen kartın eski cevabı burada geri alınamaz
        let degisen = Set(kartlar.keys).union(v.kartlar.keys).filter { kartlar[$0] != v.kartlar[$0] }
        esitle(kartlar: v.kartlar, pinler: v.pinler, hedef: v.gunlukHedef, unut: degisen)
    }
}

extension Calisma {
    public mutating func uygula(_ v: EsitVeri) { esitle(sureler: v.sureler, kartlar: v.cevaplar, oturumlar: v.oturumlar ?? [:]) }
}
