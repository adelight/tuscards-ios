import Foundation

/// Çalışma sayacı ve günlük istatistikler. Süreler gün ve derse göre toplanır; saatler ve molalar oturumlarda durur.
public struct Calisma: Codable, Hashable, Sendable {
    public struct Sayac: Codable, Hashable, Sendable {
        public internal(set) var ders: String?
        /// Dakika. nil ise serbest sayar
        public internal(set) var hedef: Int?
        /// nil ise duraklatılmış
        public internal(set) var baslangic: Date?
        public internal(set) var birikmis: Double = 0
        /// Yazılacağı oturum ve duraklatılmış dilimleri. Eski sürümün kaydında yoktur
        public internal(set) var oturum: String?
        var dilimler: [Dilim]?

        var sinir: Double { hedef.map { Double($0) * 60 } ?? Calisma.enUzun }

        public func gecen(_ simdi: Date) -> Double {
            min(sinir, birikmis + (baslangic.map { max(0, simdi.timeIntervalSince($0)) } ?? 0))
        }
        /// Süren dilimi kapatıp bütün dilimleri verir
        func kapat(_ simdi: Date) -> [Dilim] {
            var d = dilimler ?? []
            var bas = baslangic?.timeIntervalSince1970, bit = min(simdi, bitis ?? simdi).timeIntervalSince1970
            if dilimler == nil, birikmis > 0 {
                // Eski sürümde başlamış sayaç: önceki molaların yeri bilinmez, çalışılan süre bitişik yazılır
                if bas == nil { bit = simdi.timeIntervalSince1970 }
                bas = (bas ?? bit) - birikmis
            }
            if let bas, Int(bit) > Int(bas) { d.append(Dilim(bas: Int(bas), bit: Int(bit), ders: ders)) }
            return d
        }

        public var bitis: Date? { baslangic?.addingTimeInterval(sinir - birikmis) }
    }

    /// Açık unutulan sayaç en fazla bu kadar sayar
    public static let enUzun = 12.0 * 3600
    static let derssiz = "-"

    public private(set) var sayac: Sayac?
    /// gün → ders kodu → saniye
    public private(set) var sureler: [String: [String: Int]] = [:]
    /// gün → cevaplanan kart
    public private(set) var kartlar: [String: Int] = [:]

    /// oturum kimliği → oturum
    public internal(set) var oturumlar: [String: Oturum] = [:]

    public init() {}

    /// Oturumlar sonradan eklendi; eski dosyada olmaması bozukluk değildir
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        sayac = try c.decodeIfPresent(Sayac.self, forKey: .sayac)
        sureler = try c.decode([String: [String: Int]].self, forKey: .sureler)
        kartlar = try c.decode([String: Int].self, forKey: .kartlar)
        oturumlar = try c.decodeIfPresent([String: Oturum].self, forKey: .oturumlar) ?? [:]
    }

    public mutating func basla(ders: String?, hedef: Int?, simdi: Date) {
        guard sayac == nil else { return }
        sayac = Sayac(ders: ders, hedef: hedef, baslangic: simdi, oturum: surecek(simdi) ?? UUID().uuidString, dilimler: [])
    }

    public mutating func duraklat(_ simdi: Date) {
        guard let s = sayac, s.baslangic != nil else { return }
        sayac!.dilimler = s.kapat(simdi)
        sayac!.birikmis = s.gecen(simdi)
        sayac!.baslangic = nil
    }

    public mutating func devam(_ simdi: Date) {
        if sayac != nil, sayac!.baslangic == nil { sayac!.baslangic = simdi }
    }

    /// Süreyi bittiği güne yazar, saniyeyi döndürür
    @discardableResult
    public mutating func bitir(_ simdi: Date, dilim: TimeZone = .current) -> Int {
        guard let s = sayac else { return 0 }
        sayac = nil
        let sn = Int(s.gecen(simdi))
        guard sn > 0 else { return 0 }
        let gun = Gun.anahtar(min(simdi, s.bitis ?? simdi), dilim: dilim)
        sureler[gun, default: [:]][s.ders ?? Self.derssiz, default: 0] += sn
        let d = s.kapat(simdi)
        if !d.isEmpty {
            var id = s.oturum ?? UUID().uuidString
            // Gece yarısını geçince günlük toplamlar ayrı kaldığı için oturum da ayrılır
            if let o = oturumlar[id], o.gun != gun { id = UUID().uuidString }
            oturumlar[id] = Oturum(gun: gun, dilimler: (oturumlar[id]?.dilimler ?? []) + d, surer: s.hedef != nil && s.bitis.map { simdi >= $0 } == true)
        }
        return sn
    }

    /// Hedefi dolan sayacı bitirir; uygulama kapalıyken dolduysa da doğru güne yazılır
    public mutating func tazele(_ simdi: Date, dilim: TimeZone = .current) -> Bool {
        guard let b = sayac?.bitis, simdi >= b else { return false }
        bitir(simdi, dilim: dilim)
        return true
    }

    public mutating func kartSay(_ gun: String, _ n: Int) {
        let yeni = max(0, kartlar[gun, default: 0] + n)
        kartlar[gun] = yeni == 0 ? nil : yeni
    }

    public func saniye(_ gun: String) -> Int { sureler[gun]?.values.reduce(0, +) ?? 0 }
    public var toplamSaniye: Int { sureler.keys.reduce(0) { $0 + saniye($1) } }

    public func dersSureleri() -> [String: Int] {
        sureler.values.reduce(into: [:]) { t, g in for (d, s) in g where d != Self.derssiz { t[d, default: 0] += s } }
    }

    public func calisilanGunler(_ ilerleme: Ilerleme) -> Set<String> {
        Set(sureler.keys).union(kartlar.keys).union(ilerleme.kartlar.values.map(\.son))
    }

    /// Ara vermeden çalışılan gün sayısı. Bugün henüz çalışılmadıysa seri bozulmuş sayılmaz
    public func seri(_ bugun: String, _ ilerleme: Ilerleme) -> Int {
        let gunler = calisilanGunler(ilerleme)
        var g = gunler.contains(bugun) ? bugun : Gun.ekle(bugun, -1), n = 0
        while gunler.contains(g) { n += 1; g = Gun.ekle(g, -1) }
        return n
    }

    mutating func esitle(sureler: [String: [String: Int]], kartlar: [String: Int], oturumlar: [String: Oturum]) {
        self.oturumlar = oturumlar
        self.sureler = sureler
        self.kartlar = kartlar
    }

    public static func oku(_ yol: URL) throws -> Calisma {
        guard FileManager.default.fileExists(atPath: yol.path) else { return Calisma() }
        return try JSONDecoder().decode(Calisma.self, from: Data(contentsOf: yol))
    }

    public func yaz(_ yol: URL) throws {
        try FileManager.default.createDirectory(at: yol.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: yol, options: .atomic)
    }
}

/// Dışa aktarılan dosya: sitedeki ilerleme.json, içinde ek olarak "calisma". Site bu alanı yok sayar.
public struct Yedek: Codable, Hashable, Sendable {
    public var ilerleme: Ilerleme
    public var calisma: Calisma?

    private enum Alan: String, CodingKey { case calisma }

    public init(ilerleme: Ilerleme, calisma: Calisma?) {
        self.ilerleme = ilerleme
        self.calisma = calisma
    }
    public init(from d: Decoder) throws {
        ilerleme = try Ilerleme(from: d)
        calisma = try d.container(keyedBy: Alan.self).decodeIfPresent(Calisma.self, forKey: .calisma)
    }
    public func encode(to e: Encoder) throws {
        try ilerleme.encode(to: e)
        var c = e.container(keyedBy: Alan.self)
        try c.encodeIfPresent(calisma, forKey: .calisma)
    }

    public static func coz(_ veri: Data) throws -> Yedek {
        _ = try Ilerleme.coz(veri)
        guard let y = try? JSONDecoder().decode(Yedek.self, from: veri) else { throw Ilerleme.Hata.bozuk }
        return y
    }
    public func veri() throws -> Data { try JSONEncoder().encode(self) }
}
