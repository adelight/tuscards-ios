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
        var son: Int

        var cevrim: Cevrim? { durum.flatMap(Cevrim.init(rawValue:)) }
        func toplam(_ t: Date) -> Int { bugunSn + (baslangic.map { max(0, Int(t.timeIntervalSince1970) - $0) } ?? 0) }
    }
    var kod: String
    var ad: String
    var uyeler: [Uye]
    var id: String { kod }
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
        var avatar: String, gun: String, bugunSn: Int, acik: Bool, kartta: Bool
        var ders: String?, baslangic: Int?
    }
    private struct Istek: Encodable {
        var jeton = Anahtarlik.jeton
        var uye: Uye?
        var ad: String?, kod: String?, gun: String?
    }
    private struct Yanit: Decodable { var odalar: [Oda] }

    private func uye(_ depo: Depo) -> Uye {
        let u = UserDefaults.standard, c = depo.calisma, simdi = Date()
        var bugunSn = c.saniye(depo.bugun)
        var baslangic: Int?
        if let s = c.sayac {
            // Çalışan sayacın duraklatmadan önceki kısmı da toplama girer
            if let b = s.baslangic { baslangic = Int(b.timeIntervalSince1970); bugunSn += Int(s.gecen(b)) } else { bugunSn += Int(s.gecen(simdi)) }
        }
        return Uye(avatar: u.string(forKey: "avatar") ?? Avatar.ilk, gun: depo.bugun,
                   bugunSn: bugunSn, acik: acik, kartta: kartta, ders: depo.dersAdi(c.sayac?.ders), baslangic: baslangic)
    }

    private func gonder(_ is: String, _ istek: Istek) async throws {
        odalar = try await Sunucu.gonder("oda/\(`is`)", istek, Yanit.self).odalar
        odadaMi = !odalar.isEmpty
        baglantiHatasi = nil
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

    func kur(_ ad: String, _ depo: Depo) async throws { try await gonder("kur", Istek(uye: uye(depo), ad: ad)) }
    func katil(_ kod: String, _ depo: Depo) async throws { try await gonder("katil", Istek(uye: uye(depo), kod: kod)) }
    func ayril(_ kod: String, _ depo: Depo) async throws { try await gonder("ayril", Istek(kod: kod, gun: depo.bugun)) }
}
