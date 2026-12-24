import Foundation
import Observation
import TusCekirdek

/// Çalışılacak kartların nereden geldiği
enum Deste: Hashable {
    case gunluk
    case pin(ders: String)
    case ders(String, unite: String?)
}

/// Kartlar ve ilerleme. Ekranlar yalnızca bunu bilir.
@MainActor @Observable
final class Depo {
    enum Asama {
        case yukleniyor, hazir
        case kayitBozuk
        case hata(String)
    }

    private(set) var asama = Asama.yukleniyor
    private(set) var ilerleme = Ilerleme()
    private(set) var plan = GunlukPlan()
    private(set) var calisma = Calisma()
    private(set) var dersler: [Ders] = []
    var uyari: String?
    /// Her kayıtta artar; eşitleme bunu izler
    private(set) var degisim = 0

    @ObservationIgnored private var kartlar: [Kart] = []
    @ObservationIgnored private var byId: [String: Kart] = [:]
    @ObservationIgnored private var planNo = 0
    @ObservationIgnored private var sayilar: [String: Int] = [:]
    @ObservationIgnored private var agirliklar: [String: Double] = [:]
    @ObservationIgnored private(set) var ayarlar = Ayarlar(araliklar: [3, 7, 16, 35], gunlukHedef: 20, desteSiniri: 100)
    @ObservationIgnored private let yol = URL.applicationSupportDirectory.appending(path: "ilerleme.json")

    @ObservationIgnored private let disk = DiskYazici()
    @ObservationIgnored private let calismaYolu = URL.applicationSupportDirectory.appending(path: "calisma.json")

    var bugun: String { Gun.anahtar() }
    var hedef: Int { ilerleme.gunlukHedef ?? ayarlar.gunlukHedef }

    func yukle() async {
        guard case .yukleniyor = asama else { return }
        do {
            let (icerik, kimlikler, sayac) = try await Task.detached(priority: .userInitiated) {
                guard let u = Bundle.main.url(forResource: "icerik", withExtension: "json", subdirectory: "Veri") else {
                    throw CocoaError(.fileNoSuchFile)
                }
                let i = try JSONDecoder().decode(Icerik.self, from: Data(contentsOf: u))
                var n: [String: Int] = [:]
                for k in i.kartlar {
                    n[k.ders, default: 0] += 1
                    n["\(k.ders)/\(k.unite)", default: 0] += 1
                }
                return (i, Dictionary(uniqueKeysWithValues: i.kartlar.map { ($0.id, $0) }), n)
            }.value
            dersler = icerik.dersler
            ayarlar = icerik.ayarlar
            agirliklar = icerik.agirliklar
            kartlar = icerik.kartlar
            byId = kimlikler
            sayilar = sayac
        } catch {
            asama = .hata("Kartlar okunamadı: \(error.localizedDescription)")
            return
        }
        do { calisma = try Calisma.oku(calismaYolu) } catch {
            // Süreler okunamazsa kartlar yine açılır; bozuk dosya kenara konur
            let kopya = calismaYolu.deletingLastPathComponent().appending(path: "calisma-bozuk.json")
            try? FileManager.default.removeItem(at: kopya)
            try? FileManager.default.moveItem(at: calismaYolu, to: kopya)
            uyari = "Çalışma süreleri okunamadı, yeniden başlatıldı."
        }
        do {
            ilerleme = try Ilerleme.oku(yol)
            _ = await planla()
            hazirla()
        } catch {
            asama = .kayitBozuk
        }
    }

    private func hazirla() {
        #if DEBUG
        // Ekran görüntüsü için örnek oturumlar: dün ve önceki gün
        if ProcessInfo.processInfo.environment["ORNEK_OTURUM"] != nil, calisma.oturumlar.isEmpty {
            func an(_ gun: Int, _ s: Double, _ d: Double) -> Date {
                Calendar.current.startOfDay(for: .now).addingTimeInterval(Double(gun) * 86400 + s * 3600 + d * 60)
            }
            calismaDegistir { c in
                for (gun, ders, a) in [(-2, "PT", [(9.0, 5.0), (10, 40)]), (-1, "BK", [(10, 34), (11, 0), (11, 13), (11, 54)]),
                                       (-1, "AN", [(15, 43), (17, 0), (17, 20), (19, 26)])] {
                    c.basla(ders: ders, hedef: nil, simdi: an(gun, a[0].0, a[0].1))
                    if a.count > 2 { c.duraklat(an(gun, a[1].0, a[1].1)); c.devam(an(gun, a[2].0, a[2].1)) }
                    c.bitir(an(gun, a[a.count - 1].0, a[a.count - 1].1))
                }
            }
        }
        #endif
        asama = .hazir
        sayacTazele()
    }

    /// Günün planı: ana ekran açılınca ve uygulamaya dönünce yenilenir ki gün değişimi yakalansın
    func yenile() {
        guard case .hazir = asama else { return }
        sayacTazele()
        Task { _ = await planla() }
    }

    /// Bütün kartlar tarandığı için ekranı bekletmeden hesaplanır; arada yenisi istendiyse eskisi ekrana yazılmaz
    private func planla() async -> GunlukPlan {
        planNo += 1
        let no = planNo, k = kartlar, i = ilerleme.kartlar, a = agirliklar, h = hedef, b = bugun
        let p = await Task.detached(priority: .userInitiated) {
            Planlama.gunlukPlan(kartlar: k, ilerleme: i, agirliklar: a, hedef: h, bugun: b)
        }.value
        if no == planNo { plan = p }
        return p
    }

    /// Bellek hemen değişir, dosya arkadan yazılır. Yazılamazsa uyarır; sonraki kayıtta ya da eşitlemede yeniden denenir
    @discardableResult
    private func degistir<T>(_ f: (inout Ilerleme) -> T) -> T {
        let sonuc = f(&ilerleme)
        let i = ilerleme, y = yol
        kaydet(y) { try i.yaz(y) }
        return sonuc
    }

    private func kaydet(_ y: URL, _ f: @escaping @Sendable () throws -> Void) {
        disk.yaz(y, f) { e in Task { @MainActor [weak self] in self?.uyari = "Kaydedilemedi: \(e.localizedDescription)" } }
        degisim += 1
    }

    /// Uygulama arkaya geçerken bekleyen kayıt kalmasın
    func diskeYaz() { disk.bitsin() }

    /// Eşitleme bunu bekler: hesaba, telefonda kayıtlı olmayan ilerleme bildirilirse sonraki açılışta silinmiş sanılır
    func kaydedildi() async -> Bool { await disk.bitsinBekle() }

    // MARK: Kartlar

    func kartSayisi(_ ders: String, _ unite: String? = nil) -> Int {
        sayilar[unite.map { "\(ders)/\($0)" } ?? ders] ?? 0
    }

    /// Beğenilen kartlar; kayıtta ve sitede eski adıyla "pin" durur
    func pinliler(_ ders: String) -> [Kart] {
        ilerleme.pinler.compactMap { byId[$0] }.filter { $0.ders == ders }
    }

    func pinli(_ id: String) -> Bool { ilerleme.pinler.contains(id) }

    func ad(_ d: Deste) -> String {
        switch d {
        case .gunluk: "Bugün"
        case .pin: "Beğendiklerin"
        case .ders(let kod, let unite):
            dersler.first { $0.kod == kod }.map { d in unite.flatMap { u in d.uniteler.first { $0.kod == u }?.ad } ?? d.ad } ?? ""
        }
    }

    func kartlariSec(_ d: Deste) async -> [Kart] {
        let secilen: [Kart]
        switch d {
        case .gunluk:
            let p = await planla()
            secilen = p.tekrar + p.yeni
        case .pin(let ders):
            secilen = pinliler(ders)
        case .ders(let ders, let unite):
            let k = kartlar, i = ilerleme.kartlar, a = agirliklar, s = ayarlar.desteSiniri, b = bugun
            secilen = await Task.detached(priority: .userInitiated) {
                Planlama.serbestDeste(kartlar: k.filter { $0.ders == ders && (unite == nil || $0.unite == unite) },
                                      ilerleme: i, agirliklar: a, sinir: s, bugun: b)
            }.value
        }
        return Planlama.karistir(secilen)
    }

    /// Kart şimdi bilinirse kaç gün sonra gelecek
    func gunSonra(_ id: String) -> Int {
        let b = bugun
        return Gun.fark(b, Planlama.cevapla(ilerleme.kartlar[id], bildi: true, bugun: b, araliklar: ayarlar.araliklar).tarih)
    }

    // MARK: Kayıt

    func cevap(_ id: String, _ bildi: Bool) -> Int {
        let b = bugun, a = ayarlar.araliklar
        let islem = degistir { $0.cevap(id, bildi: bildi, bugun: b, araliklar: a) }
        calismaDegistir { $0.kartSay(b, 1) }
        return islem
    }

    func geriAl(_ islem: Int) -> Bool {
        guard degistir({ $0.geriAl(islem) }) else { return false }
        let b = bugun
        calismaDegistir { $0.kartSay(b, -1) }
        return true
    }

    func pinDegistir(_ id: String) {
        let yeni = !pinli(id)
        degistir { $0.pinle(id, yeni) }
    }

    func hedefKoy(_ n: Int) {
        degistir { $0.hedefKoy(n) }
        yenile()
    }

    // MARK: Çalışma sayacı

    @discardableResult
    private func calismaDegistir<T>(_ f: (inout Calisma) -> T) -> T {
        var yeni = calisma
        let sonuc = f(&yeni)
        guard yeni != calisma else { return sonuc }
        calisma = yeni
        let c = yeni, y = calismaYolu
        kaydet(y) { try c.yaz(y) }
        return sonuc
    }

    func sayacBasla(ders: String?, hedef: Int?) {
        calismaDegistir { $0.basla(ders: ders, hedef: hedef, simdi: Date()) }
        Bildirim.sayacKur(calisma.sayac)
    }

    func sayacDurDevam() {
        calismaDegistir { c in c.sayac?.baslangic == nil ? c.devam(Date()) : c.duraklat(Date()) }
        Bildirim.sayacKur(calisma.sayac)
    }

    func sayacBitir() {
        calismaDegistir { $0.bitir(Date()) }
        Bildirim.sayacKur(nil)
    }

    /// Hedefi dolan sayacı kaydeder
    func sayacTazele() { calismaDegistir { $0.tazele(Date()) } }

    // MARK: İstatistik

    var seri: Int { calisma.seri(bugun, ilerleme) }

    var calisilanGunler: Set<String> { calisma.calisilanGunler(ilerleme) }

    func dersAdi(_ kod: String?) -> String? { kod.flatMap { k in dersler.first { $0.kod == k }?.ad } }

    /// ders kodu → en az bir kez çalışılmış kart
    func calisilanKartlar() -> [String: Int] {
        ilerleme.kartlar.keys.reduce(into: [:]) { t, id in if let k = byId[id] { t[k.ders, default: 0] += 1 } }
    }

    // MARK: Hesap

    var esitVeri: EsitVeri { EsitVeri(ilerleme, calisma) }

    /// Hesaptan gelen birleşmiş hali yazar
    func uygula(_ v: EsitVeri) {
        degistir { $0.uygula(v) }
        calismaDegistir { $0.uygula(v) }
        yenile()
    }

    /// Hesaptan çıkınca telefonda önceki kişinin ilerlemesi kalmaz
    func sifirla() {
        Bildirim.sayacKur(nil)
        degistir { $0 = Ilerleme() }
        calismaDegistir { $0 = Calisma() }
        disk.bitsin()
        try? FileManager.default.removeItem(at: yol.deletingLastPathComponent().appending(path: "ilerleme-onceki.json"))
        yenile()
    }

    // MARK: Yedek

    /// Bozuk dosya silinmez, yanına kopyalanır
    private func eskiyiSakla() throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: yol.path) else { return }
        let kopya = yol.deletingLastPathComponent().appending(path: "ilerleme-onceki.json")
        if fm.fileExists(atPath: kopya.path) { try fm.removeItem(at: kopya) }
        try fm.copyItem(at: yol, to: kopya)
    }

    func koy(_ yeni: Yedek) {
        do {
            disk.bitsin()
            try eskiyiSakla()
            try disk.hemen(yol) { try yeni.ilerleme.yaz(yol) }
            ilerleme = yeni.ilerleme
            // Siteden gelen dosyada süre yoktur; o zaman telefondakiler kalır
            if let c = yeni.calisma {
                try disk.hemen(calismaYolu) { try c.yaz(calismaYolu) }
                calisma = c
                Bildirim.sayacKur(c.sayac)
            }
            degisim += 1
            hazirla()
            yenile()
        } catch { uyari = "Kaydedilemedi: \(error.localizedDescription)" }
    }

    func yedekOku(_ u: URL) -> Yedek? {
        let izin = u.startAccessingSecurityScopedResource()
        defer { if izin { u.stopAccessingSecurityScopedResource() } }
        do { return try Yedek.coz(Data(contentsOf: u)) } catch {
            uyari = error.localizedDescription
            return nil
        }
    }
}
