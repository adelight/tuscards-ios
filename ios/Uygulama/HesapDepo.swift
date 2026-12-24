import Foundation
import Observation
import TusCekirdek
import UIKit

struct Hesap: Codable, Hashable {
    var id: Int
    var mail: String
    var ad: String?
    var avatar: String?
}

/// Apple, Google ya da mail koduyla giriş ve ilerlemenin hesapla eşitlenmesi (src/hesap.js). Giriş yapıldıktan sonra uygulama internetsiz de çalışır.
@MainActor @Observable
final class HesapDepo {
    /// Sunucuyla en son aynı olunan hal; birleştirme buna göre yapılır
    private struct Esit: Codable {
        var hesap: Int
        var surum = 0
        var taban = EsitVeri()
        /// Yanıtı henüz gelmemiş yazma
        var damga: String?
        var giden: EsitVeri?
    }

    private(set) var hesap: Hesap? {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(hesap), forKey: "hesap") }
    }
    private(set) var esitDurumu = ""
    @ObservationIgnored private var suren: Task<Void, Error>?
    @ObservationIgnored private let yol = URL.applicationSupportDirectory.appending(path: "esitleme.json")

    init() {
        if Anahtarlik.jeton != nil, let v = UserDefaults.standard.data(forKey: "hesap") {
            hesap = try? JSONDecoder().decode(Hesap.self, from: v)
        }
        Sunucu.oturumBitti = { [weak self] in
            _ = Anahtarlik.koy(nil)
            self?.hesap = nil
        }
    }

    // MARK: Giriş

    private struct Istek: Encodable { var jeton: String?; var mail: String?; var kod: String?; var ad: String?; var avatar: String? }
    private struct Tamam: Decodable { var tamam: Bool }
    private struct HesapYaniti: Decodable { var hesap: Hesap; var jeton: String? }

    func kodIste(_ mail: String) async throws {
        _ = try await Sunucu.gonder("hesap/kod", Istek(mail: mail), Tamam.self)
    }

    struct Secenekler: Decodable { var apple: Bool; var google: String? }
    /// Sunucuda açık olan giriş yolları; google istemci kimliğidir
    func secenekler() async throws -> Secenekler { try await Sunucu.gonder("hesap/secenekler", Istek(), Secenekler.self) }

    private struct KimlikIstegi: Encodable { var saglayici: String; var belge: String; var nonce: String }
    func kimlikle(_ saglayici: String, belge: String, nonce: String, _ depo: Depo, _ odalar: OdaDepo) async throws {
        try girildi(await Sunucu.gonder("hesap/kimlikle", KimlikIstegi(saglayici: saglayici, belge: belge, nonce: nonce), HesapYaniti.self), depo, odalar)
    }

    func giris(_ mail: String, _ kod: String, _ depo: Depo, _ odalar: OdaDepo) async throws {
        try girildi(await Sunucu.gonder("hesap/giris", Istek(mail: mail, kod: kod), HesapYaniti.self), depo, odalar)
    }

    private func girildi(_ y: HesapYaniti, _ depo: Depo, _ odalar: OdaDepo) throws {
        guard Anahtarlik.koy(y.jeton) else { throw SunucuHatasi(kod: 0, mesaj: "Giriş telefona kaydedilemedi, yeniden dene.") }
        // Telefonda başka bir hesabın ilerlemesi duruyorsa bu hesaba karışmaz. Hesapsız ilerleme ise taşınır
        if let e = esitOku(), e.hesap != y.hesap.id { depo.sifirla() }
        if esitOku()?.hesap != y.hesap.id { try esitYaz(Esit(hesap: y.hesap.id)) }
        if let a = y.hesap.avatar { UserDefaults.standard.set(a, forKey: "avatar") }
        odalar.girisYapildi()
        hesap = y.hesap
    }

    func adKoy(_ ad: String) async throws {
        hesap = try await Sunucu.gonder("hesap/ad", Istek(jeton: Anahtarlik.jeton, ad: ad), HesapYaniti.self).hesap
    }

    /// Avatar hesapta da durur ki başka telefonda aynısı gelsin. Ulaşılamazsa sonraki eşitlemede yeniden denenir
    func avatarBildir() async {
        guard let h = hesap, h.ad != nil, let a = UserDefaults.standard.string(forKey: "avatar"), a != h.avatar else { return }
        guard let y = try? await Sunucu.gonder("hesap/avatar", Istek(jeton: Anahtarlik.jeton, avatar: a), HesapYaniti.self).hesap else { return }
        if hesap?.id == y.id { hesap?.avatar = y.avatar }
    }

    private struct Uygun: Decodable { var uygun: Bool }
    func adUygun(_ ad: String) async throws -> Bool {
        try await Sunucu.gonder("hesap/ad-uygun", Istek(jeton: Anahtarlik.jeton, ad: ad), Uygun.self).uygun
    }

    func cikis(_ depo: Depo, _ odalar: OdaDepo, zorla: Bool) async throws {
        if !zorla { try await esitleVeBekle(depo) }
        _ = try? await Sunucu.gonder("hesap/cikis", Istek(jeton: Anahtarlik.jeton), Tamam.self)
        temizle(depo, odalar)
    }

    func sil(_ depo: Depo, _ odalar: OdaDepo) async throws {
        _ = try? await suren?.value
        _ = try await Sunucu.gonder("hesap/sil", Istek(jeton: Anahtarlik.jeton), Tamam.self)
        temizle(depo, odalar)
    }

    private func temizle(_ depo: Depo, _ odalar: OdaDepo) {
        _ = Anahtarlik.koy(nil)
        hesap = nil
        esitDurumu = ""
        UserDefaults.standard.removeObject(forKey: "avatar")
        try? FileManager.default.removeItem(at: yol)
        depo.sifirla()
        odalar.sifirla()
    }

    // MARK: Eşitleme

    private struct EsitIstek: Encodable { var jeton: String?; var surum: Int; var icerik: EsitVeri?; var damga: String? }
    private struct EsitYanit: Decodable { var surum: Int; var icerik: EsitVeri?; var damga: String?; var yazildi: Bool }

    private func esitOku() -> Esit? { (try? Data(contentsOf: yol)).flatMap { try? JSONDecoder().decode(Esit.self, from: $0) } }
    private func esitYaz(_ e: Esit) throws {
        try FileManager.default.createDirectory(at: yol.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(e).write(to: yol, options: .atomic)
    }

    func esitle(_ depo: Depo) async { try? await esitleVeBekle(depo) }

    /// Uygulama arka plana geçerken son cevapları göndermek için kısa süre ister
    func arkadaEsitle(_ depo: Depo, _ odalar: OdaDepo) {
        let u = UIApplication.shared
        var no = UIBackgroundTaskIdentifier.invalid
        let bitir = { if no != .invalid { u.endBackgroundTask(no); no = .invalid } }
        no = u.beginBackgroundTask(expirationHandler: bitir)
        Task {
            // Odalarda hemen çevrimdışı görünsün
            async let o: Void = odalar.bildir(depo)
            await esitle(depo)
            await o
            bitir()
        }
    }

    private func esitleVeBekle(_ depo: Depo) async throws {
        // Aynı anda tek eşitleme yürür; süren varsa bitince bir kez daha bakılır
        while let s = suren { _ = try? await s.value }
        guard hesap?.ad != nil, case .hazir = depo.asama else { return }
        // İşin kendisi biterken temizler: dışarıda temizlenirse bekleyen, bitmiş işi görüp sonsuza dek döner ve ekran donar
        let t = Task {
            defer { self.suren = nil }
            try await self.yurut(depo)
        }
        suren = t
        do {
            try await t.value
            esitDurumu = "İlerlemen hesabınla eşit. Son eşitleme \(Date().formatted(date: .omitted, time: .shortened))."
        } catch {
            esitDurumu = "Henüz eşitlenmedi: \(error.localizedDescription)"
            throw error
        }
    }

    private func yurut(_ depo: Depo) async throws {
        await avatarBildir()
        guard let id = hesap?.id else { return }
        var e = esitOku() ?? Esit(hesap: id)
        if e.hesap != id { e = Esit(hesap: id) }
        for _ in 0..<5 {
            let yerel = depo.esitVeri
            guard await depo.kaydedildi() else { throw SunucuHatasi(kod: 0, mesaj: "Telefona kaydedilemedi.") }
            guard hesap?.id == id else { return }
            let yaz = yerel != e.taban || e.giden != nil
            // Önceki yazmanın yanıtı gelmediyse önce ne olduğu sorulur
            let sor = e.giden != nil
            if yaz, !sor {
                e.damga = UUID().uuidString
                e.giden = yerel
                try esitYaz(e)
            }
            let y = try await Sunucu.gonder("hesap/esitle", EsitIstek(jeton: Anahtarlik.jeton, surum: e.surum, icerik: yaz && !sor ? yerel : nil,
                                                                     damga: e.damga), EsitYanit.self)
            guard hesap?.id == id else { return }
            if y.yazildi || (y.damga != nil && y.damga == e.damga) {
                e.taban = e.giden ?? e.taban
            } else if let s = y.icerik {
                depo.uygula(EsitVeri.birlestir(taban: e.taban, yerel: depo.esitVeri, sunucu: s))
                guard await depo.kaydedildi() else { throw SunucuHatasi(kod: 0, mesaj: "Telefona kaydedilemedi.") }
                guard hesap?.id == id else { return }
                e.taban = s
            } else if y.surum == 0 {
                e.taban = EsitVeri()
            }
            e.surum = y.surum
            e.damga = nil
            e.giden = nil
            try esitYaz(e)
            if depo.esitVeri == e.taban { return }
        }
    }
}
