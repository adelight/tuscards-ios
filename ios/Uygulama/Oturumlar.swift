import SwiftUI
import TusCekirdek

/// Çalışma oturumları gün gün: net süre, saat aralığı, mola. Molalı oturuma dokununca dilimleri açılır
struct Oturumlar: View {
    @Environment(Depo.self) private var depo
    @State private var gunSayisi = 7
    /// Başlangıç halinin tersine çevrilen günler
    @State private var cevrilen: Set<String> = []
    @State private var acik: Set<String> = []

    var body: some View {
        // Çalışan sayaç dakikada bir tazelenir
        TimelineView(.periodic(from: .now, by: depo.calisma.sayac?.baslangic == nil ? 3600 : 30)) { z in
            let gunler = depo.calisma.oturumGunleri(max(z.date, .now))
            VStack(spacing: 10) {
                ForEach(gunler.prefix(gunSayisi)) { gun($0) }
                if gunler.count > gunSayisi {
                    Button("Daha eski günler") { withAnimation(.snappy) { gunSayisi += 14 } }
                        .buttonStyle(AnaDugme())
                        .accessibilityIdentifier("eskiGunler")
                }
            }
        }
    }

    /// Bugün açık, geçmiş günler kapalı gelir: yalnızca tarih ve süre. Dokununca oturumlar açılır
    private func gun(_ g: Calisma.OturumGunu) -> some View {
        let bugun = g.gun == depo.bugun, genis = bugun != cevrilen.contains(g.gun)
        return VStack(alignment: .leading, spacing: 14) {
            Button {
                withAnimation(.snappy) { if cevrilen.contains(g.gun) { cevrilen.remove(g.gun) } else { cevrilen.insert(g.gun) } }
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(bugun ? "Bugün" : gunYazi(g.gun)).font(.headline)
                        Text(uzunSure(g.oturumlar.reduce(g.ayrintisiz) { $0 + $1.oturum.saniye }))
                            .font(.subheadline).foregroundStyle(Color.soluk).monospacedDigit()
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Color.soluk)
                        .rotationEffect(.degrees(genis ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityValue(genis ? "Açık" : "Kapalı")
            .accessibilityIdentifier("gun-\(g.gun)")
            if genis {
                Group {
                    ForEach(g.oturumlar) { s in
                        Divider().overlay(Color.cizgi)
                        oturum(s)
                    }
                    if g.ayrintisiz > 0 {
                        Divider().overlay(Color.cizgi)
                        Text("\(uzunSure(g.ayrintisiz)) çalışmanın saatleri kayıtlı değil.")
                            .font(.footnote).foregroundStyle(Color.soluk)
                    }
                }
                .transition(.opacity)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kutu()
    }

    private func oturum(_ s: Calisma.OturumGunu.Sirali) -> some View {
        let o = s.oturum, suruyor = depo.calisma.sayac?.oturum == s.id, genis = acik.contains(s.id), detay = o.dilimler.count > 1
        return VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.snappy) { if genis { acik.remove(s.id) } else { acik.insert(s.id) } }
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text("Oturum \(s.no)").font(.caption.weight(.semibold)).foregroundStyle(Color.soluk)
                            if suruyor { Text("Sürüyor").font(.caption.weight(.semibold)).foregroundStyle(Color.yesil) }
                        }
                        Text(uzunSure(o.saniye)).font(.title3.weight(.semibold)).monospacedDigit()
                        Text("\(saat(o.bas))–\(suruyor ? "şimdi" : saat(o.bit)) · \(molaYazi(o))")
                            .font(.subheadline).foregroundStyle(Color.soluk).monospacedDigit()
                        let d = o.dersler.compactMap(depo.dersAdi)
                        if !d.isEmpty { Text(d.joined(separator: ", ")).font(.footnote).foregroundStyle(Color.soluk) }
                    }
                    Spacer(minLength: 0)
                    ForEach(o.dersler.prefix(3), id: \.self) { DersSimgesi(kod: $0, boy: 32) }
                    if detay {
                        Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Color.soluk)
                            .rotationEffect(.degrees(genis ? 180 : 0)).padding(.top, 9)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(detay) // disabled yazıyı soldurur
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("oturum-\(s.no)")
            if detay, genis { dilimler(o) }
        }
    }

    private func dilimler(_ o: Calisma.Oturum) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(o.dilimler.enumerated()), id: \.offset) { i, d in
                if i > 0 {
                    satir("Mola", "\(saat(o.dilimler[i - 1].bit))–\(saat(d.bas))", d.bas - o.dilimler[i - 1].bit).foregroundStyle(Color.soluk)
                }
                satir(depo.dersAdi(d.ders) ?? "Çalışma", "\(saat(d.bas))–\(saat(d.bit))", d.saniye)
            }
        }
        .font(.footnote)
        .padding(12)
        .background(Color.girdi, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .transition(.opacity)
    }

    private func satir(_ ad: String, _ aralik: String, _ sn: Int) -> some View {
        HStack {
            Text(ad).lineLimit(1)
            Spacer()
            Text("\(aralik) · \(sureYazi(sn))").monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Yazılar

    private func molaYazi(_ o: Calisma.Oturum) -> String {
        o.mola == 0 ? "mola yok" : o.molaDakika == 0 ? "1 dakikadan az mola" : "\(uzunSure(o.molaDakika * 60)) mola"
    }

    private func saat(_ t: Int) -> String {
        let p = Calendar.current.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: Double(t)))
        return String(format: "%02d.%02d", p.hour ?? 0, p.minute ?? 0)
    }

    /// 12203 → "3 saat 23 dakika"
    private func uzunSure(_ sn: Int) -> String {
        let s = sn / 3600, d = sn / 60 % 60
        if sn < 60 { return "\(sn) saniye" }
        return [s > 0 ? "\(s) saat" : nil, d > 0 ? "\(d) dakika" : nil].compactMap { $0 }.joined(separator: " ")
    }

    /// "2026-12-22" → "22 Aralık Salı"; başka yılsa yıl da yazılır
    private func gunYazi(_ g: String) -> String {
        let p = g.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return g }
        let ay = ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"][p[1] - 1]
        // 2024-01-01 pazartesiydi
        let hafta = ["Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi", "Pazar"][((Gun.fark("2024-01-01", g) % 7) + 7) % 7]
        return "\(p[2]) \(ay)\(depo.bugun.hasPrefix("\(p[0])-") ? "" : " \(p[0])") \(hafta)"
    }
}
