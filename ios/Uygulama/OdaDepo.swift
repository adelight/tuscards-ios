import Foundation
import Observation
import TusCekirdek

struct Oda: Decodable, Identifiable, Hashable {
    struct Uye: Decodable, Identifiable, Hashable {
        var id: String
        var ben: Bool
        var ad: String
        var avatar: String?
        var durum: String?
        var ders: String?
        var baslangic: Int?
        var bugunSn: Int
        var haftaSn: Int
        var aySn: Int
        var son: Int

        var cevrim: Cevrim? { durum.flatMap(Cevrim.init(rawValue:)) }
        func toplam(_ donem: Donem, _ t: Date) -> Int {
            let sn = switch donem { case .bugun: bugunSn; case .hafta: haftaSn; case .ay: aySn }
            return sn + (baslangic.map { max(0, Int(t.timeIntervalSince1970) - $0) } ?? 0)
        }
    }
    var kod: String
    var ad: String
    var aciklama: String
    var herkese: Bool
    var sinir: Int
    var uyeler: [Uye]
    var id: String { kod }
}

enum Donem: String, Encodable, CaseIterable, Identifiable {
    case bugun, hafta, ay
    var id: String { rawValue }
    var ad: String { switch self { case .bugun: "Bugün"; case .hafta: "Bu hafta"; case .ay: "Bu ay" } }
}

/// Keşfet listesindeki açık oda. Üyelerin adı girmeden görünmez
struct AcikOda: Decodable, Identifiable, Hashable {
    var kod: String
    var ad: String
    var aciklama: String
    var sayi: Int
    var sinir: Int
    var calisan: Int
    var benim: Bool
    var avatarlar: [String]
    var id: String { kod }
    var dolu: Bool { sayi >= sinir }
}

struct Sampiyon: Decodable, Identifiable, Hashable {
    var id: String
    var sira: Int
    var ben: Bool
    var ad: String
    var avatar: String?
    var durum: String?
    var baslangic: Int?
    var sn: Int

    func toplam(_ t: Date) -> Int { sn + (baslangic.map { max(0, Int(t.timeIntervalSince1970) - $0) } ?? 0) }
}

/// Çalışma odaları sunucuda durur (src/odalar.js). Hiç oda açılmadıysa sunucuya hiçbir şey gönderilmez.
@MainActor @Observable
final class OdaDepo {
    private(set) var odalar: [Oda] = []
    private(set) var baglantiHatasi: String?

    /// Uygulama önde mi ve bir kart destesi açık mı; çevrimiçi noktası bunlardan çıkar
    var acik = true
    var kartta = false

    func benim(_ depo: Depo) -> Cevrim { kartta || depo.calisma.sayac?.baslangic != nil ? .calisiyor : .aktif }

    private var odadaMi: Bool {
        get { UserDefaults.standard.bool(forKey: "odadaMi") }
        set { UserDefaults.standard.set(newValue, forKey: "odadaMi") }
    }

    private struct Uye: Encodable {
        var avatar: String, gun: String, bugunSn: Int, haftaSn: Int, aySn: Int, acik: Bool, kartta: Bool
        var ders: String?, baslangic: Int?
    }
    private struct Istek: Encodable {
        var jeton = Anahtarlik.jeton
        var uye: Uye?
        var ad: String?, kod: String?, gun: String?
        var aciklama: String?, herkese: Bool?, ara: String?, donem: Donem?
    }
    private struct Yanit: Decodable { var odalar: [Oda]; var kod: String? }
    private struct Liste<T: Decodable>: Decodable { var liste: [T] }
    private struct Tamam: Decodable { var tamam: Bool }

    private func uye(_ depo: Depo) -> Uye {
        let u = UserDefaults.standard, c = depo.calisma, simdi = Date()
        var suren = 0
        var baslangic: Int?
        if let s = c.sayac {
            // Çalışan sayacın duraklatmadan önceki kısmı da toplama girer
            if let b = s.baslangic { baslangic = Int(b.timeIntervalSince1970); suren = Int(s.gecen(b)) } else { suren = Int(s.gecen(simdi)) }
        }
        // Son n günün toplamı; hafta pazartesi (1 Ocak 2024 pazartesiydi), ay 1'inde başlar
        let toplam = { (n: Int) in (0..<max(1, n)).reduce(suren) { $0 + c.saniye(Gun.ekle(depo.bugun, -$1)) } }
        let haftaGunu = (Gun.fark("2024-01-01", depo.bugun) % 7 + 7) % 7 + 1, ayGunu = Int(depo.bugun.suffix(2)) ?? 1
        return Uye(avatar: u.string(forKey: "avatar") ?? Avatar.ilk, gun: depo.bugun,
                   bugunSn: toplam(1), haftaSn: toplam(haftaGunu), aySn: toplam(ayGunu), acik: acik, kartta: kartta, ders: depo.dersAdi(c.sayac?.ders), baslangic: baslangic)
    }

    @discardableResult
    private func gonder(_ is: String, _ istek: Istek) async throws -> String? {
        let y = try await Sunucu.gonder("oda/\(`is`)", istek, Yanit.self)
        odalar = y.odalar
        odadaMi = !odalar.isEmpty
        baglantiHatasi = nil
        return y.kod
    }

    /// Yeni girişte hesabın odaları bir kez sorulur
    func girisYapildi() { odadaMi = true }
    func sifirla() {
        odalar = []
        odadaMi = false
        baglantiHatasi = nil
    }

    /// Durumunu bildirir ve odaları tazeler
    func bildir(_ depo: Depo) async {
        guard odadaMi else { return }
        do { try await gonder("durum", Istek(uye: uye(depo))) } catch is CancellationError {} catch {
            baglantiHatasi = error.localizedDescription
        }
    }

    /// Kurma ve katılma, girilen odanın kodunu döndürür
    func kur(_ ad: String, aciklama: String, herkese: Bool, _ depo: Depo) async throws -> String? {
        try await gonder("kur", Istek(uye: uye(depo), ad: ad, aciklama: aciklama, herkese: herkese))
    }
    func kesfet(_ ara: String, _ depo: Depo) async throws -> [AcikOda] {
        try await Sunucu.gonder("oda/kesfet", Istek(gun: depo.bugun, ara: ara), Liste<AcikOda>.self).liste
    }
    func sampiyonlar(_ donem: Donem, _ depo: Depo) async throws -> [Sampiyon] {
        try await Sunucu.gonder("oda/sampiyonlar", Istek(gun: depo.bugun, donem: donem), Liste<Sampiyon>.self).liste
    }
    func sikayet(_ kod: String) async throws { _ = try await Sunucu.gonder("oda/sikayet", Istek(kod: kod), Tamam.self) }
    func katil(_ kod: String, _ depo: Depo) async throws -> String? { try await gonder("katil", Istek(uye: uye(depo), kod: kod)) }
    func ayril(_ kod: String, _ depo: Depo) async throws { try await gonder("ayril", Istek(kod: kod, gun: depo.bugun)) }
}
