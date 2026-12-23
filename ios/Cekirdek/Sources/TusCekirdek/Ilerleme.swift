import Foundation

/// Sitedeki veri/ilerleme.json ile aynı biçim: dosya iki yönde de taşınabilir.
public struct Ilerleme: Codable, Hashable, Sendable {
    public struct Islem: Codable, Hashable, Sendable {
        public var islem: Int
        public var id: String
        public var onceki: Kayit?
    }

    static let gecmisSiniri = 500

    public private(set) var kartlar: [String: Kayit] = [:]
    public private(set) var pinler: [String] = []
    public private(set) var gecmis: [Islem] = []
    public private(set) var sayac = 0
    public private(set) var gunlukHedef: Int?

    public init() {}

    public mutating func hedefKoy(_ n: Int) { gunlukHedef = min(500, max(5, n)) }

    public mutating func pinle(_ id: String, _ pinli: Bool) {
        pinler.removeAll { $0 == id }
        if pinli { pinler.append(id) }
    }

    /// Geri almak için kullanılacak işlem numarasını döndürür
    public mutating func cevap(_ id: String, bildi: Bool, bugun: String, araliklar: [Int]) -> Int {
        let onceki = kartlar[id]
        kartlar[id] = Planlama.cevapla(onceki, bildi: bildi, bugun: bugun, araliklar: araliklar)
        sayac += 1
        gecmis.append(Islem(islem: sayac, id: id, onceki: onceki))
        if gecmis.count > Self.gecmisSiniri { gecmis.removeFirst(gecmis.count - Self.gecmisSiniri) }
        return sayac
    }

    /// Yalnızca o kartın en son cevabı geri alınabilir
    public mutating func geriAl(_ islem: Int) -> Bool {
        guard let i = gecmis.firstIndex(where: { $0.islem == islem }) else { return false }
        let g = gecmis[i]
        if gecmis.contains(where: { $0.id == g.id && $0.islem > islem }) { return false }
        kartlar[g.id] = g.onceki
        gecmis.remove(at: i)
        return true
    }

    mutating func esitle(kartlar: [String: Kayit], pinler: [String], hedef: Int?, unut: Set<String>) {
        self.kartlar = kartlar
        self.pinler = pinler
        gunlukHedef = hedef
        gecmis.removeAll { unut.contains($0.id) }
    }

    // MARK: Dosya

    public enum Hata: LocalizedError {
        case bozuk
        public var errorDescription: String? { "Bu dosya bir TUS ilerleme yedeği değil ya da bozulmuş." }
    }

    public static func coz(_ veri: Data) throws -> Ilerleme {
        guard let d = try? JSONDecoder().decode(Ilerleme.self, from: veri),
              d.kartlar.values.allSatisfy({ $0.seviye >= 0 && Gun.gecerli($0.tarih) && Gun.gecerli($0.son) })
        else { throw Hata.bozuk }
        return d
    }

    public func veri() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = .sortedKeys
        return try e.encode(self)
    }

    /// Dosya yoksa boş kayıt; bozuksa hata verir ki üzerine boş kayıt yazılmasın
    public static func oku(_ yol: URL) throws -> Ilerleme {
        guard FileManager.default.fileExists(atPath: yol.path) else { return Ilerleme() }
        return try coz(Data(contentsOf: yol))
    }

    public func yaz(_ yol: URL) throws {
        try FileManager.default.createDirectory(at: yol.deletingLastPathComponent(), withIntermediateDirectories: true)
        try veri().write(to: yol, options: .atomic)
    }
}
