import XCTest
@testable import TusCekirdek

final class EsitlemeTestleri: XCTestCase {
    private func k(_ s: Int, _ tarih: String, _ son: String) -> Kayit { Kayit(seviye: s, tarih: tarih, son: son) }

    private func veri(_ kartlar: [String: Kayit] = [:], pin: [String] = [], hedef: Int? = nil,
                      sure: [String: [String: Int]] = [:], cevap: [String: Int] = [:]) -> EsitVeri {
        var v = EsitVeri()
        v.kartlar = kartlar; v.pinler = pin; v.gunlukHedef = hedef; v.sureler = sure; v.cevaplar = cevap
        return v
    }

    func testIlkGiristeYerelKorunurYeniTelefonHesabiAlir() {
        let v = veri(["A": k(1, "2026-12-25", "2026-12-22")], pin: ["A"], hedef: 50, sure: ["g": ["BK": 60]], cevap: ["g": 3])
        XCTAssertEqual(EsitVeri.birlestir(taban: EsitVeri(), yerel: v, sunucu: EsitVeri()), v)
        XCTAssertEqual(EsitVeri.birlestir(taban: EsitVeri(), yerel: EsitVeri(), sunucu: v), v)
        XCTAssertEqual(EsitVeri.birlestir(taban: v, yerel: v, sunucu: v), v)
    }

    func testIkiTelefondaDegisen() {
        let x = k(1, "2026-12-20", "2026-12-17")
        let t = veri(["A": x, "B": x, "C": x, "D": x], pin: ["A", "B"], hedef: 20, sure: ["g": ["BK": 100]], cevap: ["g": 10])
        let y = veri(["A": k(2, "2026-12-29", "2026-12-22"), "B": x, "C": k(0, "2026-12-22", "2026-12-22"), "Y": x],
                     pin: ["B", "Y"], hedef: 20, sure: ["g": ["BK": 160, "PT": 5]], cevap: ["g": 12])
        let s = veri(["A": x, "B": k(2, "2026-12-28", "2026-12-21"), "C": k(2, "2026-12-29", "2026-12-22"), "D": x, "S": x],
                     pin: ["A", "B", "S"], hedef: 40, sure: ["g": ["BK": 130]], cevap: ["g": 11, "h": 1])
        let r = EsitVeri.birlestir(taban: t, yerel: y, sunucu: s)
        XCTAssertEqual(r.kartlar, ["A": y.kartlar["A"]!, "B": s.kartlar["B"]!, "C": y.kartlar["C"]!, "S": x, "Y": x]) // D burada geri alınmıştı
        XCTAssertEqual(r.pinler, ["B", "S", "Y"])
        XCTAssertEqual(r.gunlukHedef, 40)
        XCTAssertEqual(r.sureler, ["g": ["BK": 190, "PT": 5]])
        XCTAssertEqual(r.cevaplar, ["g": 13, "h": 1])
        // Öteki telefon aynı sonuca ulaşır ve tekrar birleştirmek bir şeyi değiştirmez
        XCTAssertEqual(EsitVeri.birlestir(taban: s, yerel: s, sunucu: r), r)
        XCTAssertEqual(EsitVeri.birlestir(taban: r, yerel: r, sunucu: r), r)
    }

    func testUygula() throws {
        var i = Ilerleme(), c = Calisma()
        let a = i.cevap("A", bildi: true, bugun: "2026-12-22", araliklar: [3])
        let b = i.cevap("B", bildi: true, bugun: "2026-12-22", araliklar: [3])
        c.basla(ders: "BK", hedef: nil, simdi: Date())
        var v = EsitVeri(i, c)
        v.kartlar["A"] = k(0, "2026-12-23", "2026-12-23")
        v.cevaplar = ["g": 4]
        i.uygula(v); c.uygula(v)
        XCTAssertEqual(EsitVeri(i, c), v)
        XCTAssertNotNil(c.sayac)
        XCTAssertFalse(i.geriAl(a))
        XCTAssertTrue(i.geriAl(b))
        XCTAssertEqual(try JSONDecoder().decode(EsitVeri.self, from: JSONEncoder().encode(v)), v)
    }
}
