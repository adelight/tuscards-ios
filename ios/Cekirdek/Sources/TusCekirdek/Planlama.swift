import Foundation

// src/planlama.js dosyasının birebir karşılığı. İkisinin aynı sonucu verdiğini PlanlamaTestleri denetler;
// birinde yapılan değişiklik ötekine de yapılmalı.

/// seviye, sıradaki tekrar günü, son çalışılan gün
public struct Kayit: Codable, Hashable, Sendable {
    public var seviye: Int
    public var tarih: String
    public var son: String

    public init(seviye: Int, tarih: String, son: String) {
        self.seviye = seviye
        self.tarih = tarih
        self.son = son
    }
}

public struct GunlukPlan: Sendable {
    public var tekrar: [Kart] = []
    public var yeni: [Kart] = []
    public var calisilan = 0
    public var ertelenen = 0

    public init() {}
}

public enum Planlama {
    public static func cevapla(_ kayit: Kayit?, bildi: Bool, bugun: String, araliklar: [Int]) -> Kayit {
        if !bildi { return Kayit(seviye: 0, tarih: bugun, son: bugun) }
        // Günü gelmeden bilinen kart takvimi ilerletmez, yoksa aynı gün üst üste çalışınca aralık açılır
        if let k = kayit, k.tarih > bugun { return Kayit(seviye: k.seviye, tarih: k.tarih, son: bugun) }
        let seviye = min((kayit?.seviye ?? 0) + 1, araliklar.count)
        return Kayit(seviye: seviye, tarih: Gun.ekle(bugun, araliklar[seviye - 1]), son: bugun)
    }

    static func karma(_ id: String) -> UInt32 {
        var h: UInt32 = 2_166_136_261
        for c in id.utf16 { h = (h ^ UInt32(c)) &* 16_777_619 }
        h = (h ^ (h >> 15)) &* 2_246_822_507
        return h ^ (h >> 13)
    }

    /// Swift'in sort'u eşitlerin sırasını garanti etmez; JS garanti eder. Eşitlikte ilk sıra korunur.
    private static func sirala<A: Comparable>(_ liste: [Kart], _ anahtar: (Kart) -> A) -> [Kart] {
        let anahtarlar: [A] = liste.map(anahtar)
        let sira: [Int] = liste.indices.sorted { (x: Int, y: Int) -> Bool in
            anahtarlar[x] == anahtarlar[y] ? x < y : anahtarlar[x] < anahtarlar[y]
        }
        return sira.map { liste[$0] }
    }

    private final class Dal {
        let ad: String, yol: String
        var dallar: [Dal] = []
        var yer: [String: Int] = [:]
        var kartlar: [Kart] = []
        var bas = 0, kalan = 0
        init(ad: String, yol: String) { self.ad = ad; self.yol = yol }

        func dal(_ ad: String) -> Dal {
            if let i = yer[ad] { return dallar[i] }
            let d = Dal(ad: ad, yol: "\(yol)/\(ad)")
            yer[ad] = dallar.count
            dallar.append(d)
            return d
        }
    }

    /// Her adımda en az çalışılmış daldan bir kart alır. Dersler ağırlığına göre, altındaki dallar eşit gider.
    /// Adayların sırası önceliktir: aynı daldan önce listede önde olan seçilir.
    static func dengeliSec(_ adaylar: [Kart], _ n: Int, agirliklar: [String: Double],
                           sayac: [String: Int] = [:], derinlik: Int = 4) -> (secilen: [Kart], sayac: [String: Int]) {
        var say = sayac
        let kok = Dal(ad: "", yol: "")
        for k in adaylar {
            var d = kok
            d.kalan += 1
            for s in [k.ders, k.unite, k.konu, k.altKonu].prefix(derinlik) {
                d = d.dal(s)
                d.kalan += 1
            }
            d.kartlar.append(k)
        }
        var secilen: [Kart] = []
        while secilen.count < n, kok.kalan > 0 {
            var d = kok
            d.kalan -= 1
            while !d.dallar.isEmpty {
                var iyi: Dal?
                var puan = Double.infinity
                for x in d.dallar where x.kalan > 0 {
                    let p = (Double(say[x.yol] ?? 0) + 0.5) / (d === kok ? agirliklar[x.ad] ?? 1 : 1)
                    if p < puan { puan = p; iyi = x }
                }
                d = iyi!
                d.kalan -= 1
                say[d.yol, default: 0] += 1
            }
            secilen.append(d.kartlar[d.bas])
            d.bas += 1
        }
        return (secilen, say)
    }

    /// Aynı anahtarı mümkün olduğunca yan yana getirmez
    private static func yay(_ gruplar: [[Kart]]) -> [Kart] {
        let g = gruplar.filter { !$0.isEmpty }
        var yer = Array(repeating: 0, count: g.count)
        var sonuc: [Kart] = []
        var son = -1
        for _ in 0..<g.reduce(0, { $0 + $1.count }) {
            var iyi = -1
            for x in g.indices {
                let kalan = g[x].count - yer[x]
                if kalan > 0, x != son, iyi < 0 || kalan > g[iyi].count - yer[iyi] { iyi = x }
            }
            if iyi >= 0 { son = iyi }
            sonuc.append(g[son][yer[son]])
            yer[son] += 1
        }
        return sonuc
    }

    private static func grupla(_ liste: [Kart], _ f: (Kart) -> String) -> [[Kart]] {
        var yer: [String: Int] = [:]
        var sonuc: [[Kart]] = []
        for k in liste {
            let a = f(k)
            if let i = yer[a] { sonuc[i].append(k) } else {
                yer[a] = sonuc.count
                sonuc.append([k])
            }
        }
        return sonuc
    }

    public static func karistir(_ kartlar: [Kart], rnd: () -> Double = { Double.random(in: 0..<1) }) -> [Kart] {
        var a = kartlar
        for i in stride(from: a.count - 1, to: 0, by: -1) { a.swapAt(i, Int(rnd() * Double(i + 1))) }
        return yay(grupla(a) { "\($0.ders)/\($0.unite)" }.map { yay(grupla($0, \.altKonu)) })
    }

    /// Ders ve ünite dengesi son 7 güne, konu ve alt konu dengesi bütün geçmişe bakar
    static func calismaSayaci(_ kartlar: [Kart], _ ilerleme: [String: Kayit], _ bugun: String) -> [String: Int] {
        let sinir = Gun.ekle(bugun, -6)
        var say: [String: Int] = [:]
        for k in kartlar {
            guard let p = ilerleme[k.id] else { continue }
            let u = "/\(k.ders)/\(k.unite)"
            if p.son >= sinir {
                say["/\(k.ders)", default: 0] += 1
                say[u, default: 0] += 1
            }
            say["\(u)/\(k.konu)", default: 0] += 1
            say["\(u)/\(k.konu)/\(k.altKonu)", default: 0] += 1
        }
        return say
    }

    public static func gunlukPlan(kartlar: [Kart], ilerleme: [String: Kayit], agirliklar: [String: Double],
                                  hedef: Int, bugun: String) -> GunlukPlan {
        var bekleyen: [Kart] = [], yeniler: [Kart] = []
        var plan = GunlukPlan()
        for k in kartlar {
            guard let p = ilerleme[k.id] else { yeniler.append(k); continue }
            if p.tarih <= bugun { bekleyen.append(k) } else if p.son == bugun { plan.calisilan += 1 }
        }
        bekleyen = sirala(bekleyen) { ilerleme[$0.id]!.tarih }
        yeniler = sirala(yeniler) { karma($0.id) }
        let yer = max(0, hedef - plan.calisilan)
        // Yer yetmezse gecikenler ünitelere yayılır, ünite içinde en çok geciken önce gelir
        plan.tekrar = dengeliSec(bekleyen, yer, agirliklar: agirliklar, derinlik: 2).secilen
        // Bugün gelecek tekrarlar da günün dağılımına sayılır (son 7 günde zaten sayılmadıysa)
        var sayac = calismaSayaci(kartlar, ilerleme, bugun)
        let sinir = Gun.ekle(bugun, -6)
        for k in plan.tekrar where ilerleme[k.id]!.son < sinir {
            sayac["/\(k.ders)", default: 0] += 1
            sayac["/\(k.ders)/\(k.unite)", default: 0] += 1
        }
        plan.yeni = dengeliSec(yeniler, yer - plan.tekrar.count, agirliklar: agirliklar, sayac: sayac).secilen
        plan.ertelenen = bekleyen.count - plan.tekrar.count
        return plan
    }

    /// Ders ya da ünite seçilince: önce günü gelenler, sonra yeniler, sonra diğerleri; her biri kendi içinde dengeli
    public static func serbestDeste(kartlar: [Kart], ilerleme: [String: Kayit], agirliklar: [String: Double],
                                    sinir: Int, bugun: String) -> [Kart] {
        var gunu: [Kart] = [], yeni: [Kart] = [], diger: [Kart] = []
        for k in kartlar {
            guard let p = ilerleme[k.id] else { yeni.append(k); continue }
            if p.tarih <= bugun { gunu.append(k) } else { diger.append(k) }
        }
        var sonuc: [Kart] = []
        var sayac: [String: Int] = [:]
        for adaylar in [gunu, sirala(yeni) { karma($0.id) }, sirala(diger) { ilerleme[$0.id]!.tarih }] {
            let r = dengeliSec(adaylar, sinir - sonuc.count, agirliklar: agirliklar, sayac: sayac)
            sonuc += r.secilen
            sayac = r.sayac
        }
        return sonuc
    }
}
