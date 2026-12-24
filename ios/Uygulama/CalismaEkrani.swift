import SwiftUI
import TusCekirdek

struct CalismaEkrani: View {
    @Environment(Depo.self) private var depo
    @Environment(\.dismiss) private var kapat
    let deste: Deste
    @State private var oturum: Oturum?
    @State private var bos = false
    @State private var cekim = Cekim()

    var body: some View {
        Group {
            if let o = oturum {
                if o.durum.bitti { sonuc(o) } else { calisma(o) }
            } else if bos {
                BosEkran(sahne: .bitti, baslik: "Çalışılacak kart yok").frame(maxHeight: .infinity)
            } else {
                Color.arka
            }
        }
        .background(Color.arka)
        .navigationTitle(depo.ad(deste))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Geri al", systemImage: "arrow.uturn.backward") { geriAl() }
                    .disabled(oturum?.sonIslem == nil)
                    .accessibilityIdentifier("geriAl")
            }
        }
        .task { if oturum == nil { await basla() } }
    }

    private func basla() async {
        oturum = Oturum(await depo.kartlariSec(deste))
        bos = oturum == nil
    }

    // Atılan kart kendi başına uçar, sıradaki o an tutulabilir. Son kartta ise sonuç, kart ekrandan çıkınca gelir
    private func cevapla(_ bildi: Bool, _ hiz: CGFloat) {
        guard let o = oturum, !cekim.ucuyor, o.acildi, !bildi || o.bildimSecilebilir else { return cekim.don() }
        var yeni = o
        yeni.cevapla(bildi, islem: depo.cevap(o.simdiki.id, bildi))
        if yeni.durum.bitti {
            cekim.ucur(bildi: bildi, hiz: hiz) { oturum = yeni }
        } else {
            cekim.at(Ucan(id: anahtar(o.durum), kart: o.simdiki, acilan: o.durum.acilan, sik: o.durum.sik), bildi: bildi, hiz: hiz) { oturum = yeni }
        }
    }

    private func geriAl() {
        guard !cekim.ucuyor, let islem = oturum?.sonIslem, depo.geriAl(islem) else { return }
        cekim.geriGetir { oturum?.geriAl() }
    }

    private func anahtar(_ d: Oturum.Durum) -> String { "\(d.tur)-\(d.yer)" }

    // MARK: Kart

    private func calisma(_ o: Oturum) -> some View {
        let d = o.durum, k = o.simdiki
        return VStack(spacing: 10) {
            HStack {
                if d.tur > 1 {
                    Text("Tekrar turu \(d.tur - 1)").foregroundStyle(Color.kirmizi)
                }
                Spacer()
                Text("\(d.yer + 1) / \(d.sira.count)").foregroundStyle(Color.soluk).monospacedDigit()
                    .accessibilityIdentifier("sayac")
            }
            .font(.caption.weight(.medium))
            CubukCizgisi(sonuclar: d.sonuclar, toplam: d.sira.count)
            KartDestesi(oturum: o, anahtar: anahtar(d), cekim: cekim,
                        ac: { if !cekim.ucuyor { oturum?.ac() } }, sec: { if !cekim.ucuyor { oturum?.sec($0) } }, at: cevapla)
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 12) {
                Button { cevapla(true, 0) } label: { yazi("Bildim", "\(depo.gunSonra(k.id)) gün sonra hatırlat") }
                    .buttonStyle(CamDugme(dolgu: .yesilDolgu, renk: .yesil))
                    .disabled(!o.bildimSecilebilir)
                    .accessibilityIdentifier("bildim")
                    .modifier(DugmeVurgusu(c: cekim, sag: false))
                Button { cevapla(false, 0) } label: { yazi("Bilemedim", "Tur sonunda hatırlat") }
                    .buttonStyle(CamDugme(dolgu: .kirmiziDolgu, renk: .kirmizi))
                    .disabled(!o.acildi)
                    .accessibilityIdentifier("bilemedim")
                    .modifier(DugmeVurgusu(c: cekim, sag: true))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .overlay { KoseIsigi(c: cekim) }
        .sensoryFeedback(.selection, trigger: d.acilan)
    }

    private func yazi(_ a: String, _ b: String) -> some View {
        VStack(spacing: 1) {
            Text(a)
            Text(b).font(.caption2).fontWeight(.regular).opacity(0.85)
        }
    }

    // MARK: Sonuç

    private func sonuc(_ o: Oturum) -> some View {
        let d = o.durum
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Maskot(sahne: .bitti, en: 200).frame(maxWidth: .infinity)
                Text("Tur tamamlandı").font(.title.bold())
                Text(d.kacan.isEmpty ? "Hepsini ilk seferde bildin."
                     : "Bilemediğin kartlar sen bilene kadar tekrar geldi. \(d.tur - 1) tekrar turu yaptın.")
                    .font(.subheadline).foregroundStyle(Color.soluk)
                HStack(spacing: 10) {
                    sayi(d.bilinen.count, "Toplam", .yazi)
                    sayi(d.bilinen.count - d.kacan.count, "İlk seferde", .yesil)
                    sayi(d.kacan.count, "Bilemedin", .kirmizi)
                }
                .padding(.vertical, 8)
                if !d.kacan.isEmpty {
                    Text("İlk seferde bilemediklerin").font(.headline)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(d.kacan, id: \.self) { id in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(o.kart(id).soru).font(.subheadline)
                                Text(id).font(.caption2).foregroundStyle(Color.soluk)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            if id != d.kacan.last { Divider().overlay(Color.cizgi) }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .kutu()
                }
                if deste != .gunluk {
                    Button("Yeniden başla") { Task { await basla() } }.buttonStyle(AnaDugme(dolgu: .girdi, renk: .yazi))
                }
                Button("Bitir") { kapat() }.buttonStyle(AnaDugme(dolgu: .kart, renk: .yazi))
            }
            .padding(16)
        }
    }

    private func sayi(_ n: Int, _ ad: String, _ renk: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(n)").font(.title.bold()).foregroundStyle(renk)
            Text(ad).font(.caption).foregroundStyle(Color.soluk)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kutu()
    }
}

/// Her soru bir parça: bilinen yeşil, bilinmeyen kırmızı, sıradaki beyaz
private struct CubukCizgisi: View {
    var sonuclar: [Bool]
    var toplam: Int

    var body: some View {
        Canvas { c, b in
            let ara: CGFloat = toplam > 60 ? 1 : 2
            let en = max(0.5, (b.width - ara * CGFloat(toplam - 1)) / CGFloat(toplam))
            for i in 0..<toplam {
                let renk: Color = i < sonuclar.count ? (sonuclar[i] ? .yesil : .kirmizi) : i == sonuclar.count ? .yazi.opacity(0.55) : .cizgi
                c.fill(Path(CGRect(x: CGFloat(i) * (en + ara), y: 0, width: en, height: b.height)), with: .color(renk))
            }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }
}
