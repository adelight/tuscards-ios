import Foundation

/// Günler sitedeki gibi "2026-12-22" biçiminde yazı olarak tutulur; alfabetik sıra tarih sırasıdır.
public enum Gun {
    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }()

    private static func yaz(_ t: Date, _ c: Calendar) -> String {
        let p = c.dateComponents([.year, .month, .day], from: t)
        func iki(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
        return "\(p.year!)-\(iki(p.month!))-\(iki(p.day!))"
    }

    private static func oku(_ gun: String) -> Date? {
        let p = gun.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return utc.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    public static func gecerli(_ gun: String) -> Bool { oku(gun).map { yaz($0, utc) == gun } ?? false }

    public static func anahtar(_ t: Date = Date(), dilim: TimeZone = .current) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = dilim
        return yaz(t, c)
    }

    public static func ekle(_ gun: String, _ n: Int) -> String {
        guard let t = oku(gun) else { return gun }
        return yaz(t.addingTimeInterval(Double(n) * 86400), utc)
    }

    public static func fark(_ a: String, _ b: String) -> Int {
        guard let x = oku(a), let y = oku(b) else { return 0 }
        return Int((y.timeIntervalSince(x) / 86400).rounded())
    }
}
