import SwiftUI
import TusCekirdek

private enum ProfilBolumu: String, SayfaBolumu {
    case profilim = "Profilim", arkadaslar = "Arkadaşlar"
    var id: Self { self }
    var resim: String { switch self { case .profilim: "person"; case .arkadaslar: "person.2" } }
}

struct ProfilEkrani: View {
    @Environment(Depo.self) private var depo
    @Environment(HesapDepo.self) private var hesap
    @Environment(OdaDepo.self) private var odalar
    @Environment(Gezinti.self) private var g
    @State private var duzenle = false
    @State private var bolum = ProfilBolumu.profilim

    var body: some View {
        let acik = g.onde && g.sekme == .profil && Ag.ortak.bagli
        let calisilan = depo.calisilanKartlar()
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    BolumSecici(secili: $bolum, nokta: odalar.arkadaslar?.gelen.isEmpty == false ? .arkadaslar : nil)
                    switch bolum {
                    case .profilim:
                        kimlik
                        seri
                        toplamlar(calisilan.values.reduce(0, +))
                        dersler(calisilan)
                    case .arkadaslar:
                        ArkadasPaneli().padding(.top, 4)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.arka)
            .anaSayfa("Profil")
            .sheet(isPresented: $duzenle) { ProfilDuzenle() }
        }
        .task(id: acik) {
            while acik, !Task.isCancelled {
                try? await odalar.arkadasTazele()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    private var kimlik: some View {
        let durum = odalar.benim(depo)
        return Button { duzenle = true } label: {
            VStack(spacing: 12) {
                BenimAvatarim(boy: 104, zemin: .arka)
                VStack(spacing: 4) {
                    Text(hesap.hesap?.ad ?? "").font(.title2.bold()).accessibilityIdentifier("profilAdi")
                    HStack(spacing: 6) {
                        Text(durum?.ad ?? "Çevrimdışı").foregroundStyle(durum?.renk ?? Color.soluk).fontWeight(.medium)
                        Text(verbatim: "·  ID \(hesap.hesap?.id ?? 0)").monospacedDigit().foregroundStyle(Color.soluk)
                    }
                    .font(.footnote)
                }
                Label("Profili düzenle", systemImage: "pencil").font(.footnote.weight(.semibold))
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Color.vurguDolgu, in: Capsule())
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("profilDuzenle")
    }

    // MARK: Seri ve bugün

    private var seri: some View {
        let bugun = depo.bugun, cevap = depo.calisma.kartlar[bugun] ?? 0, hedef = max(1, depo.hedef)
        let gunler = (0..<7).map { Gun.ekle(bugun, $0 - 6) }, calisilan = depo.calisilanGunler
        return VStack(spacing: 20) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(depo.seri)").font(.system(size: 52, weight: .bold, design: .rounded)).contentTransition(.numericText())
                        Image(systemName: "flame.fill").font(.title2).opacity(depo.seri > 0 ? 1 : 0.25)
                    }
                    Text("günlük seri").font(.subheadline).foregroundStyle(Color.soluk)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                ZStack {
                    Circle().stroke(Color.cizgi, lineWidth: 9)
                    Circle().trim(from: 0, to: min(1, Double(cevap) / Double(hedef)))
                        .stroke(Color.yazi, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.spring(duration: 0.6), value: cevap)
                    VStack(spacing: 0) {
                        Text("\(cevap)").font(.title2.bold()).monospacedDigit().contentTransition(.numericText())
                        Text("bugün / \(hedef)").font(.caption2).foregroundStyle(Color.soluk)
                    }
                    .lineLimit(1).minimumScaleFactor(0.6).padding(14)
                }
                .frame(width: 104, height: 104)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Bugün \(cevap) kart, hedef \(hedef)")
            }
            HStack(spacing: 0) {
                ForEach(gunler, id: \.self) { g in
                    let var_ = calisilan.contains(g)
                    VStack(spacing: 7) {
                        Text(gunKisa(g)).font(.caption2.weight(g == bugun ? .bold : .regular)).foregroundStyle(g == bugun ? Color.yazi : Color.soluk)
                        ZStack {
                            Circle().fill(var_ ? Color.yazi : .clear)
                            if var_ { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(Color.arkaTers) } else {
                                Circle().strokeBorder(g == bugun ? Color.yazi.opacity(0.6) : Color.cizgi, style: StrokeStyle(lineWidth: 1.5, dash: g == bugun ? [4, 3] : []))
                            }
                        }
                        .frame(width: 32, height: 32)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(gunKisa(g)), \(var_ ? "çalışıldı" : "çalışılmadı")")
                }
            }
        }
        .padding(20)
        .kutu()
    }

    private func toplamlar(_ kart: Int) -> some View {
        HStack(spacing: 0) {
            toplam("Çalışılan kart", kart.formatted(.number.locale(Locale(identifier: "tr"))))
            Rectangle().fill(Color.cizgi).frame(width: 1, height: 40)
            toplam("Toplam süre", sureYazi(depo.calisma.toplamSaniye))
        }
        .padding(.vertical, 18)
        .kutu()
    }

    private func toplam(_ ad: String, _ deger: String) -> some View {
        VStack(spacing: 3) {
            Text(deger).font(.title3.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(ad).font(.caption).foregroundStyle(Color.soluk)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func dersler(_ calisilan: [String: Int]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Derslerdeki ilerlemen").font(.headline)
            ForEach(depo.dersler) { d in
                let n = calisilan[d.kod] ?? 0, t = depo.kartSayisi(d.kod)
                HStack(spacing: 12) {
                    DersSimgesi(kod: d.kod, boy: 32)
                    VStack(spacing: 6) {
                        HStack {
                            Text(d.ad).font(.subheadline)
                            Spacer()
                            Text("\(n) / \(t)").font(.caption).foregroundStyle(Color.soluk).monospacedDigit()
                        }
                        ProgressView(value: Double(min(n, t)), total: Double(max(1, t))).tint(Color.ders(d.kod))
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(18)
        .kutu()
    }
}

struct ProfilDuzenle: View {
    @Environment(\.dismiss) private var kapat
    @Environment(Depo.self) private var depo
    @Environment(OdaDepo.self) private var odalar
    @Environment(HesapDepo.self) private var hesap
    @AppStorage("avatar") private var kayitli = Avatar.ilk
    /// Bitti'ye basılınca kaydedilir, Vazgeç hiçbir şeyi değiştirmez
    @State private var avatar = Avatar.ilk
    @State private var yeniAd = ""
    @State private var adDurumu = AdDurumu.bos
    @State private var bekle = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Avatar(kod: avatar, boy: 120).id(avatar).transition(.scale(scale: 0.7).combined(with: .opacity)).padding(.top, 12)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Kullanıcı adı").font(.footnote.weight(.semibold)).foregroundStyle(Color.soluk)
                        KullaniciAdiAlani(ad: $yeniAd, durum: $adDurumu)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Avatar").font(.footnote.weight(.semibold)).foregroundStyle(Color.soluk)
                        AvatarSecici(secili: $avatar)
                    }
                    Text("Çalışma odalarında arkadaşların adını, avatarını ve çevrimiçi olup olmadığını görür.")
                        .font(.footnote).foregroundStyle(Color.soluk).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.arka)
            .navigationTitle("Profilini düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") { kapat() }.accessibilityIdentifier("profilVazgec")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bitti") { bitir() }.disabled(bekle || !adDurumu.gecer).accessibilityIdentifier("profilBitti")
                }
            }
            .onAppear {
                yeniAd = hesap.hesap?.ad ?? ""
                avatar = kayitli
            }
        }
    }

    private func kaydet() {
        kayitli = avatar
        kapat()
        Task {
            await hesap.avatarBildir()
            await odalar.bildir(depo)
        }
    }

    private func bitir() {
        guard yeniAd != hesap.hesap?.ad else { return kaydet() }
        bekle = true
        Task {
            do { try await hesap.adKoy(yeniAd); kaydet() } catch { adDurumu = (error as? SunucuHatasi)?.kod == 409 ? .alinmis : .baglantiYok }
            bekle = false
        }
    }
}
