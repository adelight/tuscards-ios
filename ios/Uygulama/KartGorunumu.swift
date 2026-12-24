import SwiftUI
import TusCekirdek

struct KartGorunumu: View {
    @Environment(Depo.self) private var depo
    let kart: Kart
    let acilan: Int
    let sik: String?
    let acildi: Bool
    /// Destede alttaki kart: kaydırılmaz, yalnızca görünür
    let altta: Bool
    let ac: () -> Void
    let sec: (String) -> Void

    var body: some View {
        GeometryReader { b in
            if altta {
                icerik(b.size.height).fixedSize(horizontal: false, vertical: true)
                    .frame(width: b.size.width, height: b.size.height, alignment: .top)
            } else {
                ScrollView { icerik(b.size.height) }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .background { KartKagidi() }
    }

    private func icerik(_ boy: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            baslik
            Text(kart.vaka ?? kart.soru).font(kart.vaka == nil ? .title2.bold() : .body)
                .fixedSize(horizontal: false, vertical: true)
            if kart.vaka != nil { Text(kart.soru).font(.headline) }
            if let g = kart.gorsel, let r = resim(g.dosya) {
                Image(uiImage: r).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityLabel(g.alt)
            }
            if let s = kart.siklar { siklar(s) }
            ForEach(Array(kart.cevaplar.enumerated()), id: \.offset) { i, c in cevap(i, c) }
            if acildi { aciklama }
            Spacer(minLength: 0)
            HStack {
                Text(kart.id).monospacedDigit()
                Spacer(minLength: 8)
                if acildi, let k = kart.kaynak { Text("\(k.dosya), s. \(k.sayfa)").lineLimit(1) }
            }
            .font(.caption2).foregroundStyle(Color.soluk)
        }
        .padding(22)
        .frame(maxWidth: .infinity, minHeight: boy, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture(perform: ac)
    }

    private var baslik: some View {
        // Konu adı şıklı soruda ipucu verir, cevaplanınca açılır
        let yol = kart.siklar != nil && !acildi ? Array(kart.yol.prefix(2)) : kart.yol
        let p = depo.pinli(kart.id)
        return HStack(alignment: .top, spacing: 12) {
            DersSimgesi(kod: kart.ders, boy: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(yol.first ?? "").font(.subheadline.weight(.semibold)).foregroundStyle(Color.yazi)
                Text(yol.dropFirst().joined(separator: " → ")).font(.caption).foregroundStyle(Color.soluk)
            }
            Spacer(minLength: 0)
            Button { depo.pinDegistir(kart.id) } label: {
                Image(systemName: p ? "heart.fill" : "heart")
                    .font(.title3)
                    .foregroundStyle(p ? Color.pembe : Color.soluk)
                    .symbolEffect(.bounce, value: p)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .padding(-8)
            .accessibilityLabel(p ? "Beğeniyi kaldır" : "Beğen")
            .accessibilityIdentifier(altta ? "" : "begen")
            .sensoryFeedback(.impact(weight: .light), trigger: p)
        }
    }

    private func cevap(_ i: Int, _ c: Cevap) -> some View {
        let acik = i < acilan
        return VStack(alignment: .leading, spacing: 8) {
            if let e = c.etiket { Text(e).font(.subheadline.weight(.medium)) }
            Button(action: ac) {
                Group {
                    if acik { Text(c.cevap).fontWeight(.medium).foregroundStyle(Color.yazi) } else {
                        Text("Cevabı açmak için dokun").italic().foregroundStyle(Color.soluk)
                    }
                }
                .font(.subheadline)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .kutu(acik ? .girdi : .clear, .yazi.opacity(acik ? 0.22 : 0.16), kesik: !acik)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(altta ? "" : "cevap-\(i)")
        }
    }

    private func siklar(_ s: [String]) -> some View {
        VStack(spacing: 9) {
            ForEach(Array(zip(["A", "B", "C", "D", "E"], s)), id: \.0) { h, metin in
                let dogru = acildi && h == kart.dogru, yanlis = acildi && h == sik && h != kart.dogru
                let renk: Color = dogru ? .yesil : yanlis ? .kirmizi : .yazi
                Button { sec(h) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(h).fontWeight(.semibold).opacity(dogru || yanlis ? 1 : 0.5)
                        Text(metin).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if dogru { Image(systemName: "checkmark") } else if yanlis { Image(systemName: "xmark") }
                    }
                    .font(.subheadline)
                    .foregroundStyle(renk)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .kutu(dogru ? .yesilDolgu : yanlis ? .kirmiziDolgu : .clear, dogru || yanlis ? renk.opacity(0.5) : .kenar)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .allowsHitTesting(!acildi)
                .accessibilityIdentifier(altta ? "" : "sik-\(h)")
            }
        }
    }

    @ViewBuilder private var aciklama: some View {
        if let a = kart.aciklama {
            Text(a).font(.footnote).foregroundStyle(Color.yazi.opacity(0.75))
        }
        if !kart.notlar.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(kart.notlar, id: \.self) { Text($0) }
            }
            .font(.footnote)
            .foregroundStyle(Color.yazi.opacity(0.85))
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.girdi, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private static let resimler = NSCache<NSString, UIImage>()

    /// Kart her çizildiğinde diskten okunmasın
    private func resim(_ dosya: String) -> UIImage? {
        if let r = Self.resimler.object(forKey: dosya as NSString) { return r }
        guard let u = Bundle.main.resourceURL, let r = UIImage(contentsOfFile: u.appending(path: "Veri/gorseller/\(dosya)").path) else { return nil }
        Self.resimler.setObject(r, forKey: dosya as NSString)
        return r
    }
}
