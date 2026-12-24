import SwiftUI
import TusCekirdek

struct AnaEkran: View {
    @Environment(Depo.self) private var depo
    @Environment(Gezinti.self) private var g

    var body: some View {
        @Bindable var g = g
        NavigationStack(path: $g.kartYolu) {
            ScrollView {
                VStack(spacing: 12) {
                    bugun.padding(.bottom, 12)
                    ForEach(depo.dersler) { d in
                        let n = depo.kartSayisi(d.kod)
                        NavigationLink(value: KartYolu.ders(d)) {
                            Satir(ad: d.ad, alt: n > 0 ? "\(n) kart · \(d.uniteler.count) ünite" : "Yakında", kod: d.kod)
                        }
                        .disabled(n == 0)
                        .accessibilityIdentifier("ders-\(d.kod)")
                    }
                }
                .buttonStyle(.plain)
                .padding(16)
            }
            .background(Color.arka)
            .anaSayfa("TUS kartları")
            .navigationDestination(for: KartYolu.self) { y in
                switch y {
                case .ders(let d): DersEkrani(ders: d)
                case .deste(let d): CalismaEkrani(deste: d)
                }
            }
            .onAppear { depo.yenile() }
        }
    }

    private var bugun: some View {
        let p = depo.plan, n = p.tekrar.count + p.yeni.count
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Bugünün tekrarı").font(.headline)
                Text(n > 0 ? "\(p.tekrar.count) tekrar · \(p.yeni.count) yeni kart" : p.calisilan > 0 ? "Bugünlük tamam" : "Bugün için kart yok")
                    .font(.footnote).foregroundStyle(Color.soluk)
            }
            Stepper(value: Binding(get: { depo.hedef }, set: { depo.hedefKoy($0) }), in: 5...500, step: 5) {
                Text("Günlük hedef: **\(depo.hedef)**").font(.subheadline).monospacedDigit()
            }
            NavigationLink(value: KartYolu.deste(.gunluk)) { Text(n > 0 ? "\(n) kartı çalış" : "Bugünlük bitti") }
                .buttonStyle(AnaDugme())
                .disabled(n == 0)
                .accessibilityIdentifier("bugunBasla")
            if p.ertelenen > 0 {
                Text("\(p.ertelenen) tekrar günlük hedefe sığmadı, sonraki güne kalacak.")
                    .font(.footnote).foregroundStyle(Color.soluk)
            }
        }
        .padding(18)
        .kutu()
    }
}

struct Satir: View {
    var ad: String
    var alt: String
    var kod: String?
    @Environment(\.isEnabled) private var acik

    var body: some View {
        HStack(spacing: 12) {
            if let kod { DersSimgesi(kod: kod) }
            VStack(alignment: .leading, spacing: 3) {
                Text(ad).font(.subheadline.weight(.semibold))
                Text(alt).font(.caption).foregroundStyle(Color.soluk)
            }
            Spacer(minLength: 0)
            if acik { Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.soluk) }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(minHeight: 60)
        .kutu()
        .contentShape(Rectangle())
        .opacity(acik ? 1 : 0.45)
    }
}

struct DersEkrani: View {
    @Environment(Depo.self) private var depo
    let ders: Ders

    var body: some View {
        let n = depo.kartSayisi(ders.kod), pin = depo.pinliler(ders.kod).count, sinir = depo.ayarlar.desteSiniri
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("\(n) kart. Hepsini ya da tek bir üniteyi çalış." + (n > sinir ? " Bir turda en fazla \(sinir) kart gelir." : ""))
                    .font(.footnote).foregroundStyle(Color.soluk)
                NavigationLink("Tümünü çalış", value: KartYolu.deste(.ders(ders.kod, unite: nil)))
                    .buttonStyle(AnaDugme())
                    .padding(.vertical, 6)
                NavigationLink(value: KartYolu.deste(.pin(ders: ders.kod))) {
                    Satir(ad: "Beğendiklerin", alt: pin > 0 ? "\(pin) kart" : "Kartın köşesindeki kalbe basınca burada toplanır")
                }
                .disabled(pin == 0)
                Text("Üniteler").font(.headline).padding(.top, 12)
                ForEach(ders.uniteler) { u in
                    let k = depo.kartSayisi(ders.kod, u.kod)
                    NavigationLink(value: KartYolu.deste(.ders(ders.kod, unite: u.kod))) {
                        Satir(ad: u.ad, alt: k > 0 ? "\(k) kart" : "Yakında")
                    }
                    .disabled(k == 0)
                }
            }
            .buttonStyle(.plain)
            .padding(16)
        }
        .background(Color.arka)
        .cubukPayi()
        .navigationTitle(ders.ad)
        .navigationBarTitleDisplayMode(.inline)
    }
}
