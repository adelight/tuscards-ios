import XCTest
@testable import TusCekirdek

final class CalismaTestleri: XCTestCase {
    let utc = TimeZone(secondsFromGMT: 0)!
    let t = Date(timeIntervalSince1970: 1_797_888_600) // 2026-12-21 21:30 UTC

    func testDuraklatDevamBitir() {
        var c = Calisma()
        c.basla(ders: "BK", hedef: nil, simdi: t)
        c.basla(ders: "PT", hedef: 25, simdi: t) // çalışan sayacın üstüne başlamaz
        c.duraklat(t + 100)
        c.duraklat(t + 500)
        XCTAssertEqual(c.sayac?.gecen(t + 900), 100)
        c.devam(t + 1000)
        XCTAssertEqual(c.bitir(t + 1060, dilim: utc), 160)
        XCTAssertNil(c.sayac)
        XCTAssertEqual(c.sureler, ["2026-12-21": ["BK": 160]])
        XCTAssertEqual(c.bitir(t, dilim: utc), 0)
    }

    func testHedefUygulamaKapaliykenDolar() {
        var c = Calisma()
        c.basla(ders: nil, hedef: 25, simdi: t)
        XCTAssertFalse(c.tazele(t + 1499, dilim: utc))
        XCTAssertTrue(c.tazele(t + 90_000, dilim: utc)) // ertesi gün açıldı
        XCTAssertEqual(c.saniye("2026-12-21"), 1500)
        XCTAssertEqual(c.dersSureleri(), [:])
        c.basla(ders: "BK", hedef: nil, simdi: t)
        XCTAssertTrue(c.tazele(t + 90_000, dilim: utc)) // unutulan serbest sayaç
        XCTAssertEqual(c.dersSureleri(), ["BK": 43_200])
    }

    func testSeriVeKartSayisi() {
        var c = Calisma(), i = Ilerleme()
        XCTAssertEqual(c.seri("2026-12-22", i), 0)
        _ = i.cevap("X", bildi: true, bugun: "2026-12-20", araliklar: [3])
        c.kartSay("2026-12-21", 2)
        XCTAssertEqual(c.seri("2026-12-22", i), 2)
        c.kartSay("2026-12-22", 1)
        XCTAssertEqual(c.seri("2026-12-22", i), 3)
        c.kartSay("2026-12-22", -1)
        c.kartSay("2026-12-22", -1)
        XCTAssertNil(c.kartlar["2026-12-22"])
        XCTAssertEqual(c.seri("2026-12-24", i), 0)
    }

    func testYedek() throws {
        var c = Calisma(), i = Ilerleme()
        c.basla(ders: "BK", hedef: nil, simdi: t)
        c.bitir(t + 60, dilim: utc)
        i.pinle("A", true)
        let y = Yedek(ilerleme: i, calisma: c)
        XCTAssertEqual(try Yedek.coz(y.veri()), y)
        XCTAssertEqual(try Ilerleme.coz(y.veri()), i) // eski biçimi okuyan da açar
        XCTAssertNil(try Yedek.coz(i.veri()).calisma)
        XCTAssertThrowsError(try Yedek.coz(Data("{}".utf8)))
    }

    // MARK: Oturumlar

    private func an(_ g: String, _ s: String) -> Date {
        let p = s.split(separator: ":").map { Double($0)! }
        return Date(timeIntervalSince1970: Double(Gun.fark("1970-01-01", g)) * 86400 + p[0] * 3600 + p[1] * 60 + (p.count > 2 ? p[2] : 0))
    }

    /// Kullanıcının verdiği örnek
    func testOturumMola() {
        let g = "2026-12-22"
        var c = Calisma()
        c.basla(ders: "BK", hedef: nil, simdi: an(g, "10:34"))
        c.duraklat(an(g, "11:00")); c.devam(an(g, "11:13"))
        c.bitir(an(g, "11:54"), dilim: utc)
        c.basla(ders: nil, hedef: nil, simdi: an(g, "15:43:40"))
        c.duraklat(an(g, "17:00:10")); c.devam(an(g, "17:20:20"))
        // Duraklatılmışken bitirince son bekleme mola sayılmaz
        c.duraklat(an(g, "19:26:50"))
        c.bitir(an(g, "20:30"), dilim: utc)
        let r = c.oturumGunleri(an(g, "21:00"), dilim: utc)
        XCTAssertEqual(r.map(\.gun), [g])
        XCTAssertEqual(r[0].oturumlar.map(\.no), [2, 1])
        XCTAssertEqual(r[0].oturumlar.map(\.oturum.dakika), [203, 67])
        XCTAssertEqual(r[0].oturumlar.map(\.oturum.molaDakika), [20, 13])
        XCTAssertEqual(r[0].oturumlar[1].oturum.dersler, ["BK"])
        XCTAssertEqual(r[0].ayrintisiz, 0)
        XCTAssertEqual(c.saniye(g), r[0].oturumlar.reduce(0) { $0 + $1.oturum.saniye })
    }

    /// Hedefi dolunca kısa moladan sonra aynı oturum sürer; elle bitirince ya da uzun arada yenisi açılır
    func testOturumSurer() {
        let g = "2026-12-22"
        var c = Calisma()
        c.basla(ders: "BK", hedef: 25, simdi: an(g, "10:00"))
        XCTAssertTrue(c.tazele(an(g, "10:28"), dilim: utc))
        c.basla(ders: "AN", hedef: 25, simdi: an(g, "10:30"))
        XCTAssertEqual(c.oturumGunleri(an(g, "10:40"), dilim: utc)[0].oturumlar.count, 1)
        XCTAssertTrue(c.tazele(an(g, "12:00"), dilim: utc))
        XCTAssertEqual(c.oturumlar.count, 1)
        let o = c.oturumlar.values.first!
        XCTAssertEqual([o.dakika, o.molaDakika], [50, 5])
        XCTAssertEqual(o.dersler, ["BK", "AN"])
        c.basla(ders: nil, hedef: 25, simdi: an(g, "11:26"))
        c.bitir(an(g, "11:36"), dilim: utc)
        XCTAssertEqual(c.oturumlar.count, 2)
        c.basla(ders: nil, hedef: 25, simdi: an(g, "11:37"))
        c.bitir(an(g, "11:40"), dilim: utc)
        XCTAssertEqual(c.oturumlar.count, 3)
    }

    /// Gece yarısından sonra süren hedefli çalışma öteki güne yazılır, toplamlar tutar
    func testOturumGeceYarisi() {
        var c = Calisma()
        c.basla(ders: nil, hedef: 25, simdi: an("2026-12-22", "23:30"))
        XCTAssertTrue(c.tazele(an("2026-12-22", "23:55"), dilim: utc))
        c.basla(ders: nil, hedef: 25, simdi: an("2026-12-23", "00:00"))
        XCTAssertTrue(c.tazele(an("2026-12-23", "00:25"), dilim: utc))
        let r = c.oturumGunleri(an("2026-12-23", "01:00"), dilim: utc)
        XCTAssertEqual(r.map(\.gun), ["2026-12-23", "2026-12-22"])
        for x in r { XCTAssertEqual(x.oturumlar.count, 1); XCTAssertEqual(c.saniye(x.gun), 1500); XCTAssertEqual(x.ayrintisiz, 0) }
    }

    /// Önceki sürümün dosyası, sayaç çalışırken güncellenmiş olsa da okunur
    func testEskiDosya() throws {
        let t = an("2026-12-22", "10:00").timeIntervalSinceReferenceDate
        let eski = #"{"sayac":{"ders":"BK","baslangic":\#(t),"birikmis":600},"sureler":{"2026-12-21":{"-":3600}},"kartlar":{"2026-12-21":5}}"#
        var c = try JSONDecoder().decode(Calisma.self, from: Data(eski.utf8))
        c.bitir(an("2026-12-22", "10:20"), dilim: utc)
        let r = c.oturumGunleri(an("2026-12-22", "11:00"), dilim: utc)
        XCTAssertEqual(r[0].oturumlar[0].oturum.dakika, 30)
        XCTAssertEqual(r[0].ayrintisiz, 0)
        XCTAssertEqual([r[1].oturumlar.count, r[1].ayrintisiz], [0, 3600])
        XCTAssertEqual(try JSONDecoder().decode(Calisma.self, from: JSONEncoder().encode(c)), c)
    }

    func testOturumEsitleme() throws {
        let g = "2026-12-22"
        func tel(_ s: String, _ dk: Int) -> Calisma {
            var c = Calisma()
            c.basla(ders: nil, hedef: nil, simdi: an(g, s))
            c.bitir(an(g, s).addingTimeInterval(Double(dk) * 60), dilim: utc)
            return c
        }
        let a = EsitVeri(Ilerleme(), tel("10:00", 20)), b = EsitVeri(Ilerleme(), tel("14:00", 40))
        let r = EsitVeri.birlestir(taban: EsitVeri(), yerel: a, sunucu: b)
        XCTAssertEqual(r.oturumlar?.count, 2)
        XCTAssertEqual(r.sureler[g]?["-"], 3600)
        // Eski sürüm oturumları düşürüp yazarsa telefondakiler kaybolmaz
        var eski = r; eski.oturumlar = nil
        XCTAssertEqual(EsitVeri.birlestir(taban: r, yerel: r, sunucu: eski), r)
        XCTAssertNil(try JSONDecoder().decode(EsitVeri.self, from: JSONEncoder().encode(eski)).oturumlar)
        var c = Calisma(); c.uygula(r)
        XCTAssertEqual(EsitVeri(Ilerleme(), c), r)
    }
}
