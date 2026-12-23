import Foundation

// scripts/ios-veri.js çıktısının karşılığı. Yalnızca onaylı kartlar gelir.

public struct Cevap: Codable, Hashable, Sendable {
    public var etiket: String?
    public var cevap: String
}

public struct Kaynak: Codable, Hashable, Sendable {
    public var dosya: String
    public var sayfa: Int
}

public struct Gorsel: Codable, Hashable, Sendable {
    public var dosya: String
    public var alt: String
}

public struct Kart: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var tip: String
    public var ders: String
    public var unite: String
    public var konu: String
    public var altKonu: String
    public var yol: [String]
    public var soru: String
    public var vaka: String?
    public var cevaplar: [Cevap]
    public var siklar: [String]?
    public var dogru: String?
    public var aciklama: String?
    public var gorsel: Gorsel?
    public var kaynak: Kaynak?
    public var notlar: [String]

    /// Şıklı soru tek adımda, açık uçlu soru cevap sayısı kadar adımda açılır
    public var adim: Int { siklar == nil ? cevaplar.count : 1 }
}

public struct Unite: Codable, Hashable, Identifiable, Sendable {
    public var kod: String
    public var ad: String
    public var id: String { kod }
}

public struct Ders: Codable, Hashable, Identifiable, Sendable {
    public var kod: String
    public var ad: String
    public var agirlik: Double
    public var uniteler: [Unite]
    public var id: String { kod }
}

public struct Ayarlar: Codable, Hashable, Sendable {
    public var araliklar: [Int]
    public var gunlukHedef: Int
    public var desteSiniri: Int

    public init(araliklar: [Int], gunlukHedef: Int, desteSiniri: Int) {
        self.araliklar = araliklar
        self.gunlukHedef = gunlukHedef
        self.desteSiniri = desteSiniri
    }
}

public struct Icerik: Codable, Sendable {
    public var dersler: [Ders]
    public var ayarlar: Ayarlar
    public var kartlar: [Kart]

    public var agirliklar: [String: Double] {
        Dictionary(uniqueKeysWithValues: dersler.map { ($0.kod, $0.agirlik) })
    }
}
