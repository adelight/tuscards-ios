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
        var kartta: Bool?
        var ders: String?
        var baslangic: Int?
        var bugunSn: Int
        var haftaSn: Int
        var aySn: Int
        var son: Int
        /// Bugün aldığı alkış ve benim alkışlayıp alkışlamadığım
        var alkis: Int
        var alkisladim: Bool

        var cevrim: Cevrim? { Cevrim(durum, kartta: kartta) }
        func toplam(_ donem: Donem, _ t: Date) -> Int {
            let sn = switch donem { case .bugun: bugunSn; case .hafta: haftaSn; case .ay: aySn }
            return sn + (baslangic.map { max(0, Int(t.timeIntervalSince1970) - $0) } ?? 0)
        }
    }
    var kod: String
    var ad: String
    var aciklama: String
    var herkese: Bool
    var sifreli: Bool
    var sinir: Int
    /// Bu odadan bildirim geliyor mu
    var zil: Bool
    var sonMesaj: SonMesaj?
    var uyeler: [Uye]
    var id: String { kod }
}

/// Oda sayfasındaki sohbet satırında görünen son mesaj
struct SonMesaj: Decodable, Hashable {
    var id: String
    var ben: Bool
    var ad: String
    var metin: String
}

struct Sohbet: Decodable, Hashable {
    struct Mesaj: Decodable, Identifiable, Hashable {
        var id: String
        /// Yazanın odadaki kimliği
        var uye: String
        var ben: Bool
        var ad: String
        var avatar: String?
        var metin: String
        var an: Int
    }
    var hak: Int
    var hakSiniri: Int
    /// Yeni hakka kalan çalışma süresi
    var kalanSn: Int
    var mesajlar: [Mesaj]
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
    var sifreli: Bool
    var sayi: Int
    var sinir: Int
    var calisan: Int
    var benim: Bool
    var avatarlar: [String]
    var id: String { kod }
    var dolu: Bool { sayi >= sinir }
}

struct Davet: Decodable, Identifiable, Hashable {
    var kod: String
    var ad: String
    var kimden: String
    var sayi: Int
    var id: String { kod }
}

/// Kişinin şu anki hali ve ne kadar çalıştığı
struct Hal: Decodable, Hashable {
    var durum: String?
    var kartta: Bool?
    var ders: String?
    var baslangic: Int?
    var bugunSn: Int
    var haftaSn: Int
    var aySn: Int
    /// En son görüldüğü an; gizlediyse 0
    var son: Int?

    var cevrim: Cevrim? { Cevrim(durum, kartta: kartta) }
    /// Sayaç çalışıyorsa süre akar
    func suren(_ t: Date) -> Int { baslangic.map { max(0, Int(t.timeIntervalSince1970) - $0) } ?? 0 }
}

struct Arkadas: Decodable, Identifiable, Hashable {
    var id: Int
    var ad: String?
    var avatar: String?
    var hal: Hal?
}

struct Profil: Decodable, Hashable {
    enum Bag: String, Decodable { case ben, arkadas, gelen, giden, yok }
    var id: Int
    var ad: String
    var avatar: String?
    var bag: Bag
    /// Arkadaş değilse ve ortak ya da açık bir odada değilse boş
    var hal: Hal?
}

struct Arkadaslar: Decodable, Hashable {
    var arkadaslar: [Arkadas]
    var gelen: [Arkadas]
    var giden: [Arkadas]
}

struct Sampiyon: Decodable, Identifiable, Hashable {
    var id: String
    var sira: Int
    var ben: Bool
    var ad: String
    var avatar: String?
    var durum: String?
    var kartta: Bool?
    var baslangic: Int?
    var sn: Int

    var cevrim: Cevrim? { Cevrim(durum, kartta: kartta) }
    func toplam(_ t: Date) -> Int { sn + (baslangic.map { max(0, Int(t.timeIntervalSince1970) - $0) } ?? 0) }
}

/// Çalışma odaları sunucuda durur (src/odalar.js). Hiç oda açılmadıysa sunucuya hiçbir şey gönderilmez.
@MainActor @Observable
final class OdaDepo {
    private(set) var odalar: [Oda] = []
    private(set) var davetler: [Davet] = []
    private(set) var arkadaslar: Arkadaslar?
    private(set) var baglantiHatasi: String?
    /// Bu açılışta sunucudan bir kez geldi mi
    private(set) var yuklendi = false

    /// Uygulama önde mi ve bir kart destesi açık mı; çevrimiçi noktası bunlardan çıkar
    var acik = true
    var kartta = false

    func benim(_ depo: Depo) -> Cevrim? { !Ag.ortak.bagli ? nil : depo.calisma.sayac?.baslangic != nil ? .calisiyor : kartta ? .kart : .aktif }

    private var odadaMi: Bool {
        get { UserDefaults.standard.bool(forKey: "odadaMi") }
        set { UserDefaults.standard.set(newValue, forKey: "odadaMi") }
    }

    private struct Uye: Encodable {
        var avatar: String, gun: String, bugunSn: Int, haftaSn: Int, aySn: Int, acik: Bool, kartta: Bool, sonGizli: Bool
        var ders: String?, baslangic: Int?
    }
    private struct Istek: Encodable {
        var jeton = Anahtarlik.jeton
        var uye: Uye?
        var ad: String?, kod: String?, gun: String?
        var aciklama: String?, herkese: Bool?, ara: String?, donem: Donem?, sifre: String?, id: Int?, uyeId: String?, acik: Bool?, metin: String?, mesajId: String?
    }
    private struct Yanit: Decodable { var odalar: [Oda]; var davetler: [Davet]; var kod: String? }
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
                   bugunSn: toplam(1), haftaSn: toplam(haftaGunu), aySn: toplam(ayGunu), acik: acik, kartta: kartta,
                   sonGizli: u.object(forKey: "sonGorulme") as? Bool == false, ders: depo.dersAdi(c.sayac?.ders), baslangic: baslangic)
    }

    @discardableResult
    private func gonder(_ is: String, _ istek: Istek) async throws -> String? {
        let y = try await Sunucu.gonder("oda/\(`is`)", istek, Yanit.self)
        odalar = y.odalar
        davetler = y.davetler
        yuklendi = true
        odadaMi = !odalar.isEmpty
        baglantiHatasi = nil
        return y.kod
    }

    /// Yeni girişte hesabın odaları bir kez sorulur
    func girisYapildi() { odadaMi = true }
    func sifirla() {
        odalar = []
        davetler = []
        arkadaslar = nil
        yuklendi = false
        odadaMi = false
        baglantiHatasi = nil
    }

    /// Durumunu bildirir ve odaları tazeler. Odası olmayan yalnızca Odalar sekmesindeyken sorar: davet gelmiş olabilir
    func bildir(_ depo: Depo, zorla: Bool = false) async {
        guard Ag.ortak.bagli, odadaMi || zorla || arkadaslar?.arkadaslar.isEmpty == false else { return }
        do { try await gonder("durum", Istek(uye: uye(depo))) } catch is CancellationError {} catch {
            baglantiHatasi = error.localizedDescription
        }
    }

    /// Kurma ve katılma, girilen odanın kodunu döndürür
    func kur(_ ad: String, aciklama: String, sifre: String?, _ depo: Depo) async throws -> String? {
        try await gonder("kur", Istek(uye: uye(depo), ad: ad, aciklama: aciklama, herkese: sifre == nil, sifre: sifre))
    }
    func kesfet(_ ara: String, _ depo: Depo) async throws -> [AcikOda] {
        try await Sunucu.gonder("oda/kesfet", Istek(gun: depo.bugun, ara: ara), Liste<AcikOda>.self).liste
    }
    func sampiyonlar(_ donem: Donem, _ depo: Depo) async throws -> [Sampiyon] {
        try await Sunucu.gonder("oda/sampiyonlar", Istek(gun: depo.bugun, donem: donem), Liste<Sampiyon>.self).liste
    }
    func sikayet(_ kod: String) async throws { _ = try await Sunucu.gonder("oda/sikayet", Istek(kod: kod), Tamam.self) }
    func katil(_ kod: String, sifre: String? = nil, _ depo: Depo) async throws -> String? {
        try await gonder("katil", Istek(uye: uye(depo), kod: kod, sifre: sifre))
    }
    func zil(_ kod: String, _ acik: Bool, _ depo: Depo) async throws { try await gonder("zil", Istek(kod: kod, gun: depo.bugun, acik: acik)) }
    func alkisla(_ kod: String, _ uyeId: String, _ depo: Depo) async throws { try await gonder("alkis", Istek(kod: kod, gun: depo.bugun, uyeId: uyeId)) }
    func sohbet(_ kod: String) async throws -> Sohbet { try await Sunucu.gonder("oda/mesajlar", Istek(kod: kod), Sohbet.self) }
    func mesajYaz(_ kod: String, _ metin: String) async throws -> Sohbet { try await Sunucu.gonder("oda/mesaj", Istek(kod: kod, metin: metin), Sohbet.self) }
    func mesajSil(_ kod: String, _ id: String) async throws -> Sohbet { try await Sunucu.gonder("oda/mesaj-sil", Istek(kod: kod, mesajId: id), Sohbet.self) }
    func mesajSikayet(_ kod: String, _ id: String) async throws -> Sohbet { try await Sunucu.gonder("oda/mesaj-sikayet", Istek(kod: kod, mesajId: id), Sohbet.self) }
    func davetSil(_ kod: String, _ depo: Depo) async throws { try await gonder("davet-sil", Istek(kod: kod, gun: depo.bugun)) }
    func davetEt(_ id: Int, _ kod: String) async throws { _ = try await Sunucu.gonder("oda/davet", Istek(kod: kod, id: id), Tamam.self) }

    func profil(_ ad: String, _ depo: Depo) async throws -> Profil { try await Sunucu.gonder("profil", Istek(ad: ad, gun: depo.bugun), Profil.self) }
    func arkadasTazele() async throws { try await arkadas("liste", Istek()) }
    func arkadasEkle(_ ad: String) async throws { try await arkadas("ekle", Istek(ad: ad)) }
    func arkadasKabul(_ id: Int) async throws { try await arkadas("kabul", Istek(id: id)) }
    func arkadasSil(_ id: Int) async throws { try await arkadas("sil", Istek(id: id)) }
    private func arkadas(_ is: String, _ istek: Istek) async throws {
        var i = istek
        i.gun = Gun.anahtar()
        arkadaslar = try await Sunucu.gonder("arkadas/\(`is`)", i, Arkadaslar.self)
    }
    func ayril(_ kod: String, _ depo: Depo) async throws { try await gonder("ayril", Istek(kod: kod, gun: depo.bugun)) }
}
