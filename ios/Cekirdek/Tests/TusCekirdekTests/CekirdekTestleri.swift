import XCTest
@testable import TusCekirdek

private struct Ornek: Decodable {
    struct K: Decodable { var id, ders, unite, konu, altKonu: String }
    struct C: Decodable {
        var id: String, bildi: Bool
        init(from d: Decoder) throws {
            var u = try d.unkeyedContainer()
            id = try u.decode(String.self)
            bildi = try u.decode(Bool.self)
        }
    }
    struct D: Decodable {
        var bugun, ders: String
        var hedef, calisilan, ertelenen: Int
        var tekrar, yeni, deste, karisik: [String]
        var cevaplar: [C]
    }
    var agirliklar: [String: Double]
    var araliklar: [Int]
    var kartlar: [K]
    var durumlar: [D]
    var sonIlerleme: [String: Kayit]
}

private func kart(_ id: String, ders: String = "BK", unite: String = "u", konu: String = "k", altKonu: String = "a",
                  cevap: Int = 2, dogru: String? = nil) -> Kart {
    Kart(id: id, tip: dogru == nil ? "acik" : "test", ders: ders, unite: unite, konu: konu, altKonu: altKonu, yol: [], soru: id,
         cevaplar: dogru == nil ? (0..<cevap).map { Cevap(etiket: "e\($0)", cevap: "c\($0)") } : [],
         siklar: dogru == nil ? nil : ["1", "2", "3", "4", "5"], dogru: dogru, notlar: [])
}

final class PlanlamaTestleri: XCTestCase {
    func testSiteIleAyniSonuc() throws {
        let yol = Bundle.module.url(forResource: "planlama", withExtension: "json", subdirectory: "Ornek")!
        let o = try JSONDecoder().decode(Ornek.self, from: Data(contentsOf: yol))
        let kartlar = o.kartlar.map { kart($0.id, ders: $0.ders, unite: $0.unite, konu: $0.konu, altKonu: $0.altKonu) }
        var ilerleme: [String: Kayit] = [:]
        XCTAssertEqual(o.durumlar.count, 40)
        for (n, d) in o.durumlar.enumerated() {
            let p = Planlama.gunlukPlan(kartlar: kartlar, ilerleme: ilerleme, agirliklar: o.agirliklar, hedef: d.hedef, bugun: d.bugun)
            XCTAssertEqual(p.tekrar.map(\.id), d.tekrar, d.bugun)
            XCTAssertEqual(p.yeni.map(\.id), d.yeni, d.bugun)
            XCTAssertEqual(p.calisilan, d.calisilan)
            XCTAssertEqual(p.ertelenen, d.ertelenen)
            let s = Planlama.serbestDeste(kartlar: kartlar.filter { $0.ders == d.ders }, ilerleme: ilerleme,
                                          agirliklar: o.agirliklar, sinir: 30, bugun: d.bugun)
            XCTAssertEqual(s.map(\.id), d.deste, d.bugun)
            var t = n + 1
            let k = Planlama.karistir(p.tekrar + p.yeni) { t = t * 48271 % 2_147_483_647; return Double(t) / 2_147_483_647 }
            XCTAssertEqual(k.map(\.id), d.karisik, d.bugun)
            for c in d.cevaplar {
                ilerleme[c.id] = Planlama.cevapla(ilerleme[c.id], bildi: c.bildi, bugun: d.bugun, araliklar: o.araliklar)
            }
        }
        XCTAssertEqual(ilerleme, o.sonIlerleme)
    }

    func testGun() {
        XCTAssertEqual(Gun.ekle("2026-12-30", 3), "2027-01-02")
        XCTAssertEqual(Gun.ekle("2028-03-01", -1), "2028-02-29")
        XCTAssertEqual(Gun.fark("2026-12-22", "2027-01-26"), 35)
        XCTAssertFalse(Gun.gecerli("2026-02-30"))
        let geceYarisi = Date(timeIntervalSince1970: 1797888600) // 21 Aralık 2026 21:30 UTC
        XCTAssertEqual(Gun.anahtar(geceYarisi, dilim: TimeZone(identifier: "Europe/Istanbul")!), "2026-12-22")
    }
}

final class IlerlemeTestleri: XCTestCase {
    let ar = [3, 7, 16, 35], bugun = "2026-12-22"

    func testGeriAl() {
        var i = Ilerleme()
        let a = i.cevap("X", bildi: false, bugun: bugun, araliklar: ar)
        let b = i.cevap("X", bildi: true, bugun: bugun, araliklar: ar)
        XCTAssertEqual(i.kartlar["X"]?.tarih, "2026-12-25")
        XCTAssertFalse(i.geriAl(a))
        XCTAssertTrue(i.geriAl(b))
        XCTAssertEqual(i.kartlar["X"]?.seviye, 0)
        XCTAssertTrue(i.geriAl(a))
        XCTAssertNil(i.kartlar["X"])
        XCTAssertFalse(i.geriAl(a))
    }

    func testSiteDosyasi() throws {
        let site = #"{"kartlar":{"BK-KH-0023":{"seviye":1,"tarih":"2026-12-24","son":"2026-12-21"}},"pinler":["BK-KH-0023"],"gecmis":[{"islem":1,"id":"BK-KH-0023","onceki":null}],"sayac":1,"gunlukHedef":null}"#
        let i = try Ilerleme.coz(Data(site.utf8))
        XCTAssertEqual(i.kartlar.count, 1)
        XCTAssertNil(i.gunlukHedef)
        XCTAssertEqual(try Ilerleme.coz(i.veri()), i)
        for bozuk in ["{}", "[]", "", #"{"kartlar":{"X":{"seviye":1,"tarih":"dün","son":"2026-12-21"}},"pinler":[],"gecmis":[],"sayac":0}"#] {
            XCTAssertThrowsError(try Ilerleme.coz(Data(bozuk.utf8)))
        }
    }

    func testBozukDosyaninUzerineYazilmaz() throws {
        let yol = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)/i.json")
        XCTAssertEqual(try Ilerleme.oku(yol), Ilerleme())
        var i = Ilerleme()
        i.pinle("A", true)
        try i.yaz(yol)
        XCTAssertEqual(try Ilerleme.oku(yol), i)
        try Data("bozuk".utf8).write(to: yol)
        XCTAssertThrowsError(try Ilerleme.oku(yol))
    }
}

final class OturumTestleri: XCTestCase {
    func testTur() {
        var o = Oturum([kart("A"), kart("B", dogru: "C")])!
        o.cevapla(true, islem: 1) // cevaplar açılmadan sayılmaz
        XCTAssertEqual(o.durum.yer, 0)
        o.ac(); XCTAssertFalse(o.acildi)
        o.ac(); XCTAssertTrue(o.bildimSecilebilir)
        o.cevapla(true, islem: 1)
        XCTAssertEqual(o.simdiki.id, "B")
        o.ac(); XCTAssertFalse(o.acildi)
        o.sec("A"); o.sec("C")
        XCTAssertEqual(o.durum.sik, "A")
        XCTAssertFalse(o.bildimSecilebilir)
        o.cevapla(true, islem: 2)
        XCTAssertEqual(o.durum.yer, 1)
        o.cevapla(false, islem: 2)
        XCTAssertEqual(o.durum.tur, 2)
        XCTAssertEqual(o.durum.sira, ["B"])
        o.geriAl()
        XCTAssertEqual(o.durum.tur, 1)
        XCTAssertEqual(o.durum.sik, "A")
        XCTAssertEqual(o.sonIslem, 1)
        o.cevapla(false, islem: 3)
        o.sec("C"); o.cevapla(true, islem: 4)
        XCTAssertTrue(o.durum.bitti)
        XCTAssertEqual(o.durum.kacan, ["B"])
        XCTAssertEqual(o.durum.bilinen, ["A", "B"])
        o.geriAl()
        XCTAssertFalse(o.durum.bitti)
        XCTAssertNil(Oturum([]))
    }
}

/// Gerçek kart dosyası varsa (npm run ios-veri) uygulamanın onu okuyabildiğini denetler
final class IcerikTestleri: XCTestCase {
    func testGercekVeri() throws {
        let yol = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../Uygulama/Veri/icerik.json").standardizedFileURL
        guard FileManager.default.fileExists(atPath: yol.path) else { throw XCTSkip("icerik.json üretilmemiş") }
        let i = try JSONDecoder().decode(Icerik.self, from: Data(contentsOf: yol))
        XCTAssertGreaterThan(i.kartlar.count, 7000)
        let dersler = Set(i.dersler.map(\.kod))
        XCTAssertTrue(i.kartlar.allSatisfy { dersler.contains($0.ders) && $0.adim > 0 && $0.yol.count == 4 })
        let p = Planlama.gunlukPlan(kartlar: i.kartlar, ilerleme: [:], agirliklar: i.agirliklar, hedef: 20, bugun: "2026-12-22")
        XCTAssertEqual(p.yeni.count, 20)
    }
}
