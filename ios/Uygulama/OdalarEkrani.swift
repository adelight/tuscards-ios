import SwiftUI
import TusCekirdek

struct OdalarEkrani: View {
    private enum Sayfa: Hashable, Identifiable {
        case kur, katil, bak(AcikOda), arkadaslar
        var id: Self { self }
    }
    /// Bunlardan biri değişince liste yeniden istenir
    private struct Istenen: Equatable { var acik: Bool; var bagli: Bool; var bolum: Bolum; var ara: String; var donem: Donem }

    @Environment(Depo.self) private var depo
    @Environment(OdaDepo.self) private var odalar
    @Environment(Gezinti.self) private var g
    @State private var sayfa: Sayfa?
    @State private var bolum = Bolum.kesfet
    @State private var bolumSecildi = false
    @State private var ara = ""
    @State private var donem = Donem.hafta
    @State private var acikOdalar: [AcikOda]?
    /// Dönem değişince eskisi elde durur ki geri dönünce beklenmesin
    @State private var sampiyonlar: [Donem: [Sampiyon]] = [:]
    @State private var hata: String?
    /// Kurulan ya da girilen oda, sayfa kapanınca açılır
    @State private var acilacak: String?
    @FocusState private var araniyor: Bool

    var body: some View {
        @Bindable var g = g
        let acik = g.onde && g.sekme == .odalar, bagli = Ag.ortak.bagli
        NavigationStack(path: $g.odaYolu) {
            ScrollView {
                if !bagli { internetYok } else { VStack(spacing: 20) {
                    BolumSecici(secili: $bolum) { bolumSecildi = true; araniyor = false }
                    if let h = hata ?? odalar.baglantiHatasi {
                        Label(h, systemImage: "wifi.slash").font(.footnote).foregroundStyle(Color.kirmizi)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(odalar.davetler) { DavetKarti(davet: $0) { kod in bolum = .benim; g.odaYolu = [kod] } }
                    switch bolum {
                    case .kesfet: kesfet
                    case .benim: benim
                    case .sampiyonlar: SampiyonListesi(liste: sampiyonlar[donem], donem: $donem)
                    }
                }
                .padding(16) }
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await tazele() }
            .background(Color.arka)
            .anaSayfa("Çalışma odaları")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { sayfa = .arkadaslar } label: {
                        Image(systemName: "person.badge.plus")
                            .overlay(alignment: .topTrailing) {
                                if odalar.arkadaslar?.gelen.isEmpty == false { Circle().fill(Color.kirmizi).frame(width: 8, height: 8).offset(x: 1, y: 1) }
                            }
                    }
                    .disabled(!bagli)
                    .accessibilityLabel(odalar.arkadaslar?.gelen.isEmpty == false ? "Arkadaşlar, bekleyen istek var" : "Arkadaşlar")
                    .accessibilityIdentifier("arkadaslar")
                }
            }
            .navigationDestination(for: String.self) { OdaEkrani(kod: $0) }
            .sheet(item: $sayfa, onDismiss: {
                guard let k = acilacak else { return }
                acilacak = nil
                bolum = .benim
                g.odaYolu = [k]
            }) { s in
                switch s {
                case .kur: OdaGirisi(kur: true) { acilacak = $0 }
                case .katil: OdaGirisi(kur: false) { acilacak = $0 }
                case .bak(let o): OdaOnizleme(oda: o) { acilacak = $0 }
                case .arkadaslar: ArkadaslarEkrani()
                }
            }
        }
        // Odası olan kendi odalarıyla, olmayan açık odalarla başlar
        .onChange(of: acik) { if acik, !bolumSecildi, !odalar.odalar.isEmpty { bolum = .benim } }
        .onChange(of: bagli) {
            hata = nil
            if !bagli { sayfa = nil; g.odaYolu = [] }
        }
        // Sekme açıkken tazelenir, başka sekmeye geçince durur
        .task(id: Istenen(acik: acik, bagli: bagli, bolum: bolum, ara: ara, donem: donem)) {
            guard acik, bagli else { return }
            if bolum == .kesfet, acikOdalar != nil, !ara.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
            while !Task.isCancelled {
                await tazele()
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }

    private func tazele() async {
        await odalar.bildir(depo, zorla: true)
        try? await odalar.arkadasTazele()
        do {
            switch bolum {
            case .kesfet:
                let l = try await odalar.kesfet(ara, depo)
                if !Task.isCancelled { withAnimation(.snappy) { acikOdalar = l } }
            case .sampiyonlar:
                let l = try await odalar.sampiyonlar(donem, depo)
                if !Task.isCancelled { withAnimation(.snappy) { sampiyonlar[donem] = l } }
            case .benim: break
            }
            hata = nil
        } catch is CancellationError {} catch { if !Task.isCancelled { hata = error.localizedDescription } }
    }

    private var internetYok: some View {
        ContentUnavailableView {
            Label("Odalar için internet gerekli", systemImage: "wifi.slash")
        } description: {
            Text("Kartların internetsiz de çalışır. Bağlanınca odalar kendiliğinden gelir.")
        } actions: {
            Button("Kartlara git") { g.sec(.kartlar) }.buttonStyle(KapsulDugme())
        }
        .padding(.top, 80)
    }

    // MARK: Keşfet

    private var kesfet: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: -12) {
                    ForEach(["panda", "beyin", "baykus", "kalp", "kurbaga"], id: \.self) { Avatar(kod: $0, boy: 44).padding(2).background(Color.kart, in: Circle()) }
                }
                .accessibilityHidden(true)
                Text("Birlikte çalışmak daha kolay").font(.title2.bold())
                Text("Bir odaya katıl ya da kendi odanı kur. Kim çalışıyor, bugün, bu hafta ve bu ay ne kadar çalışmış, birlikte görün.")
                    .font(.subheadline).foregroundStyle(Color.soluk).fixedSize(horizontal: false, vertical: true)
                dugmeler.padding(.top, 6)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .kutu()

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.soluk)
                TextField("Oda ara", text: $ara)
                    .focused($araniyor)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .accessibilityIdentifier("odaAra")
                if !ara.isEmpty {
                    Button { ara = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.soluk) }
                        .accessibilityLabel("Aramayı temizle")
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .background { Color.clear.cam() }

            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Odalar").font(.title3.bold())
                    Text("Katılmak için bir odaya dokun").font(.footnote).foregroundStyle(Color.soluk)
                }
                if let l = acikOdalar {
                    ForEach(l) { o in
                        Button { if o.benim { g.odaYolu = [o.kod] } else { araniyor = false; sayfa = .bak(o) } } label: { AcikOdaSatiri(oda: o) }
                            .buttonStyle(SatirDugmesi())
                    }
                    if l.isEmpty {
                        Text(ara.isEmpty ? "Henüz oda yok. İlkini sen kur." : "Bu aramaya uyan oda yok.")
                            .font(.subheadline).foregroundStyle(Color.soluk).frame(maxWidth: .infinity).padding(.vertical, 28)
                    }
                } else if hata == nil {
                    OdaIskeleti()
                }
            }
        }
    }

    private var dugmeler: some View {
        HStack(spacing: 12) {
            Button { sayfa = .kur } label: { Label("Oda kur", systemImage: "plus") }
                .buttonStyle(CamDugme(dolgu: .vurguDolgu, renk: .yazi)).accessibilityIdentifier("odaKur")
            Button("Kodla katıl") { sayfa = .katil }
                .buttonStyle(CamDugme(dolgu: .kart, renk: .yazi)).accessibilityIdentifier("odaKatil")
        }
    }

    // MARK: Odalarım

    private var benim: some View {
        VStack(spacing: 12) {
            if odalar.odalar.isEmpty, !odalar.yuklendi, odalar.baglantiHatasi == nil { OdaIskeleti(adet: 2) } else if odalar.odalar.isEmpty {
                ContentUnavailableView("Henüz bir odan yok", systemImage: "person.3",
                                       description: Text("Oda kur, arkadaşının davetiyle gir ya da Keşfet'ten bir odaya katıl."))
                    .padding(.vertical, 24)
            }
            ForEach(odalar.odalar) { o in
                NavigationLink(value: o.kod) { satir(o) }.buttonStyle(SatirDugmesi())
            }
            dugmeler.padding(.top, 8)
        }
    }

    private func satir(_ o: Oda) -> some View {
        let calisan = o.uyeler.filter { $0.cevrim == .calisiyor }.count
        let cevrimici = o.uyeler.filter { $0.cevrim != nil }.count
        return HStack(spacing: 14) {
            OdaKaresi(avatarlar: o.uyeler.sorted { ($0.cevrim != nil ? 1 : 0) > ($1.cevrim != nil ? 1 : 0) }.prefix(4).map { $0.avatar ?? "" })
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(o.ad).font(.subheadline.weight(.semibold)).lineLimit(1)
                    if !o.herkese { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(Color.soluk).accessibilityLabel("Şifreli") }
                }
                Text(o.uyeler.count == 1 ? "Şimdilik yalnız sen varsın" : "\(o.uyeler.count) kişi" + (calisan > 0 ? " · \(calisan) kişi çalışıyor" : cevrimici > 0 ? " · \(cevrimici) çevrimiçi" : ""))
                    .font(.caption).foregroundStyle(o.uyeler.count == 1 ? Color.soluk : calisan > 0 ? Color.mavi : cevrimici > 0 ? Color.yesil : Color.soluk)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.soluk)
        }
        .padding(14)
        .kutu()
        .contentShape(Rectangle())
    }
}

// MARK: Parçalar

private enum Bolum: String, CaseIterable, Identifiable {
    case kesfet = "Keşfet", benim = "Odalarım", sampiyonlar = "Şampiyonlar"
    var id: Self { self }
    var resim: String { switch self { case .kesfet: "safari"; case .benim: "person.2"; case .sampiyonlar: "crown" } }
}

/// Alt çubukla aynı dil: cam kapsülün içinde kayan dolu zemin
private struct BolumSecici: View {
    @Binding var secili: Bolum
    let secildi: () -> Void
    @Namespace private var alan

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Bolum.allCases) { b in
                let bu = b == secili
                Button {
                    secildi()
                    withAnimation(.spring(duration: 0.38, bounce: 0.28)) { secili = b }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: b.resim).symbolVariant(bu ? .fill : .none).font(.footnote.weight(.semibold))
                        Text(b.rawValue).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(bu ? Color.arkaTers : Color.yazi)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background { if bu { Capsule().fill(Color.yazi).matchedGeometryEffect(id: "zemin", in: alan) } }
                    .contentShape(Capsule())
                }
                .buttonStyle(BasincaKucul())
                .accessibilityAddTraits(bu ? .isSelected : [])
                .accessibilityIdentifier("bolum-\(b.rawValue)")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(5)
        .background { Color.clear.cam() }
        .sensoryFeedback(.selection, trigger: secili)
    }
}

private struct SatirDugmesi: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

/// Odanın resmi, içindeki avatarlardan oluşur
private struct OdaKaresi: View {
    let avatarlar: [String]
    var kilitli = false
    var boy: CGFloat = 54

    var body: some View {
        let tek = avatarlar.count < 2, k = tek ? boy * 0.72 : boy * 0.4
        Group {
            if kilitli { Image(systemName: "lock.fill").font(.system(size: boy * 0.36, weight: .semibold)) } else {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(k), spacing: 3), count: tek ? 1 : 2), spacing: 3) {
                    ForEach(Array(avatarlar.prefix(4).enumerated()), id: \.offset) { Avatar(kod: $1, boy: k) }
                }
            }
        }
        .frame(width: boy, height: boy)
        .background(Color.vurguDolgu, in: RoundedRectangle(cornerRadius: boy * 0.3, style: .continuous))
        .accessibilityHidden(true)
    }
}

private struct UyeSayisi: View {
    let oda: AcikOda

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "person.2.fill")
            Text(oda.dolu ? "\(oda.sayi) kişi · kontenjan dolu" : "\(oda.sayi)/\(oda.sinir) kişi")
            if oda.calisan > 0 { Text("· \(oda.calisan) çalışıyor").foregroundStyle(Color.mavi) }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(oda.dolu ? Color.kirmizi : Color.soluk)
    }
}

private struct AcikOdaSatiri: View {
    let oda: AcikOda

    var body: some View {
        HStack(spacing: 14) {
            OdaKaresi(avatarlar: oda.avatarlar, kilitli: oda.sifreli)
            VStack(alignment: .leading, spacing: 4) {
                Text(oda.ad).font(.subheadline.weight(.semibold)).lineLimit(2)
                if !oda.aciklama.isEmpty { Text(oda.aciklama).font(.caption).foregroundStyle(Color.soluk).lineLimit(2) }
                UyeSayisi(oda: oda)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            let girilir = !oda.benim && !oda.dolu
            Text(oda.benim ? "Aç" : oda.dolu ? "Dolu" : "Katıl")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(girilir ? Color.arkaTers : oda.benim ? Color.yazi : Color.soluk)
                .padding(.horizontal, 16).padding(.vertical, 9)
                .background(girilir ? Color.yazi : Color.vurguDolgu, in: Capsule())
        }
        .padding(14)
        .kutu()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Katılmadan önce odayı ve başkalarının ne göreceğini gösterir
private struct OdaOnizleme: View {
    let oda: AcikOda
    let girildi: (String) -> Void
    @State private var sifre = ""
    @FocusState private var odak: Bool
    @Environment(Depo.self) private var depo
    @Environment(OdaDepo.self) private var odalar
    @Environment(\.dismiss) private var kapat
    @State private var bekle = false
    @State private var hata: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    OdaKaresi(avatarlar: oda.avatarlar, kilitli: oda.sifreli, boy: 92)
                    Text(oda.ad).font(.title2.bold())
                    if !oda.aciklama.isEmpty { Text(oda.aciklama).font(.subheadline).foregroundStyle(Color.soluk) }
                    UyeSayisi(oda: oda)
                    if oda.sifreli {
                        SifreAlani(sifre: $sifre).focused($odak).onSubmit { if sifre.count >= 5 { katil() } }
                    }
                    Text(oda.sifreli ? "Üyeler kullanıcı adını, avatarını, çevrimiçi olup olmadığını, çalıştığın dersi ve çalışma süreni görür. Odadan çıkınca bu bilgiler silinir." : "Herkese açık oda. Üyeleri kullanıcı adını, avatarını, çevrimiçi olup olmadığını, çalıştığın dersi ve çalışma süreni görür. Adın, avatarın ve süren Şampiyonlar'da herkese görünür. Odadan çıkınca bu bilgiler silinir.")
                        .font(.footnote).foregroundStyle(Color.soluk).padding(.top, 6)
                    if let hata { Text(hata).font(.footnote).foregroundStyle(Color.kirmizi) }
                    Button(oda.dolu ? "Oda dolu" : bekle ? "Katılıyorsun…" : "Odaya katıl") { katil() }
                        .buttonStyle(CamDugme(dolgu: .vurguDolgu, renk: .yazi))
                        .disabled(bekle || oda.dolu || (oda.sifreli && sifre.count < 5))
                        .accessibilityIdentifier("acikOdaKatil")
                }
                .multilineTextAlignment(.center)
                .padding(24)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { kapat() } }
                ToolbarItem(placement: .primaryAction) { SikayetMenusu(kod: oda.kod) }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func katil() {
        bekle = true
        hata = nil
        Task {
            do {
                if let k = try await odalar.katil(oda.kod, sifre: oda.sifreli ? sifre : nil, depo) { girildi(k) }
                kapat()
            } catch { hata = error.localizedDescription }
            bekle = false
        }
    }
}

private struct SikayetMenusu: View {
    let kod: String
    @Environment(OdaDepo.self) private var odalar
    @State private var sonuc: String?

    var body: some View {
        Menu {
            Button("Uygunsuz odayı şikayet et", systemImage: "flag", role: .destructive) {
                Task {
                    do { try await odalar.sikayet(kod); sonuc = "Şikayetin alındı, teşekkürler." } catch { sonuc = error.localizedDescription }
                }
            }
        } label: { Image(systemName: "ellipsis") }
            .accessibilityLabel("Diğer")
            .alert(sonuc ?? "", isPresented: Binding(get: { sonuc != nil }, set: { if !$0 { sonuc = nil } })) { Button("Tamam") {} }
    }
}

private struct DonemSecici: View {
    @Binding var donem: Donem

    var body: some View {
        Picker("Dönem", selection: $donem) { ForEach(Donem.allCases) { Text($0.ad).tag($0) } }.pickerStyle(.segmented)
    }
}

// MARK: Şampiyonlar

private struct SampiyonListesi: View {
    let liste: [Sampiyon]?
    @Binding var donem: Donem

    var body: some View {
        VStack(spacing: 20) {
            DonemSecici(donem: $donem)
            if let l = liste {
                if l.isEmpty {
                    ContentUnavailableView("Kürsü boş", systemImage: "crown",
                                           description: Text("\(donem.ad) henüz kimse çalışmamış. Sayacı başlat, ilk sen ol."))
                        .padding(.vertical, 24)
                } else {
                    TimelineView(.periodic(from: .now, by: 1)) { z in
                        VStack(spacing: 20) {
                            HStack(alignment: .bottom, spacing: 8) {
                                ForEach([2, 1, 3], id: \.self) { n in
                                    if let u = l.first(where: { $0.sira == n }) { kursu(u, z.date) } else { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                                }
                            }
                            let kalan = l.filter { $0.sira > 3 }
                            if !kalan.isEmpty {
                                VStack(spacing: 0) {
                                    ForEach(kalan) { u in
                                        satir(u, z.date)
                                        if u.id != kalan.last?.id { Divider().overlay(Color.cizgi) }
                                    }
                                }
                                .kutu()
                            }
                        }
                    }
                }
                Text("Açık odalardakiler ve senin odalarındakiler sıralanır.")
                    .font(.footnote).foregroundStyle(Color.soluk)
            } else {
                KursuIskeleti()
            }
        }
    }

    private func kursu(_ u: Sampiyon, _ t: Date) -> some View {
        let bir = u.sira == 1
        return VStack(spacing: 6) {
            Image(systemName: "crown.fill").font(.title3).opacity(bir ? 1 : 0).accessibilityHidden(true)
            Avatar(kod: u.avatar, boy: bir ? 84 : 64, durum: u.durum.flatMap(Cevrim.init(rawValue:)), zemin: .arka)
            Text(u.ben ? "Sen" : u.ad).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            VStack(spacing: 2) {
                Text("\(u.sira)").font(.title2.bold())
                Text(saatYazi(u.toplam(t))).font(.caption).monospacedDigit().foregroundStyle(Color.soluk)
            }
            .frame(maxWidth: .infinity, minHeight: bir ? 96 : u.sira == 2 ? 76 : 62)
            .kutu(u.ben ? .vurguDolgu : nil)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func satir(_ u: Sampiyon, _ t: Date) -> some View {
        HStack(spacing: 12) {
            Text("\(u.sira)").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Color.soluk).frame(minWidth: 24)
            Avatar(kod: u.avatar, boy: 38, durum: u.durum.flatMap(Cevrim.init(rawValue:)))
            Text(u.ben ? "\(u.ad) (sen)" : u.ad).font(.subheadline.weight(.semibold)).lineLimit(1)
            Spacer(minLength: 8)
            Text(saatYazi(u.toplam(t))).font(.subheadline.weight(.medium)).monospacedDigit()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(u.ben ? Color.vurguDolgu : .clear)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Kurma ve kodla girme

private struct OdaGirisi: View {
    let kur: Bool
    let girildi: (String) -> Void
    @Environment(Depo.self) private var depo
    @Environment(OdaDepo.self) private var odalar
    @Environment(\.dismiss) private var kapat
    @State private var metin = ""
    @State private var aciklama = ""
    @State private var herkese = true
    @State private var sifre = ""
    /// Koda ait oda şifreliyse sorulur
    @State private var sifreGerek = false
    @State private var hata: String?
    @State private var bekle = false

    private func kirp(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if kur {
                        TextField("Oda adı", text: $metin).accessibilityIdentifier("odaMetni")
                        TextField("Kısa açıklama (isteğe bağlı)", text: $aciklama).accessibilityIdentifier("odaAciklama")
                            .onChange(of: aciklama) { if aciklama.count > 80 { aciklama = String(aciklama.prefix(80)) } }
                    } else {
                        TextField("6 haneli kod", text: $metin)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .font(.body.monospaced())
                            .accessibilityIdentifier("odaMetni")
                        if sifreGerek { SifreAlani(sifre: $sifre, kutulu: false) }
                    }
                }
                if kur {
                    Section {
                        Picker("Kim katılabilir", selection: $herkese) {
                            Text("Herkes").tag(true)
                            Text("Şifresi olan").tag(false)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("odaHerkese")
                        if !herkese { SifreAlani(sifre: $sifre, kutulu: false, yer: "5-10 karakterlik şifre") }
                    } header: { Text("Kim katılabilir?") } footer: {
                        Text(herkese ? "Oda Keşfet'te görünür, isteyen katılır. Üyelerinin adı, avatarı ve süresi Şampiyonlar'da herkese görünür." : "Odanın adı Keşfet'te kilitli görünür. Şifreyi bilen ya da davet ettiğin arkadaşın girer.")
                    }
                }
                Section {} footer: {
                    Text("Odadakiler kullanıcı adını, avatarını, çevrimiçi olup olmadığını, çalıştığın dersi ve çalışma süreni görür. Odadan çıkınca bu bilgiler silinir.")
                }
                .onChange(of: metin) {
                    hata = nil
                    sifreGerek = false
                    let t = kur ? String(metin.prefix(30)) : String(metin.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(6))
                    if t != metin { metin = t }
                }
                if let hata { Text(hata).foregroundStyle(Color.kirmizi) }
            }
            .navigationTitle(kur ? "Oda kur" : "Odaya katıl")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { kapat() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(kur ? "Kur" : "Katıl") { gonder() }
                        .disabled(bekle || (kur ? kirp(metin).isEmpty : metin.count != 6) || ((kur ? !herkese : sifreGerek) && sifre.count < 5))
                        .accessibilityIdentifier("odaGonder")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func gonder() {
        bekle = true
        hata = nil
        Task {
            do {
                let k = kur ? try await odalar.kur(kirp(metin), aciklama: kirp(aciklama), sifre: herkese ? nil : sifre, depo)
                    : try await odalar.katil(metin, sifre: sifreGerek ? sifre : nil, depo)
                if let k { girildi(k) }
                kapat()
            } catch let e as SunucuHatasi where !kur && e.kod == 403 && !sifreGerek { sifreGerek = true } catch { hata = error.localizedDescription }
            bekle = false
        }
    }
}

private struct OdaEkrani: View {
    let kod: String
    @Environment(Depo.self) private var depo
    @Environment(OdaDepo.self) private var odalar
    @Environment(\.dismiss) private var kapat
    @State private var ayril = false
    @State private var donem = Donem.bugun
    @State private var davet = false
    @State private var eklenecek: Oda.Uye?

    var body: some View {
        ScrollView {
            if let o = odalar.odalar.first(where: { $0.kod == kod }) {
                VStack(spacing: 16) {
                    if !o.aciklama.isEmpty { Text(o.aciklama).font(.subheadline).foregroundStyle(Color.soluk).frame(maxWidth: .infinity, alignment: .leading) }
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Oda kodu").font(.caption).foregroundStyle(Color.soluk)
                            Text(kod).font(.title2.bold().monospaced()).textSelection(.enabled).accessibilityIdentifier("odaKodu")
                        }
                        Spacer()
                        Button { davet = true } label: { Label("Davet et", systemImage: "person.badge.plus") }
                            .accessibilityIdentifier("davetEt")
                    }
                    .padding(18)
                    .kutu()

                    DonemSecici(donem: $donem)
                    TimelineView(.periodic(from: .now, by: 1)) { z in
                        let sirali = o.uyeler.sorted { ($0.toplam(donem, z.date), $1.ad) > ($1.toplam(donem, z.date), $0.ad) }
                        VStack(spacing: 0) {
                            ForEach(sirali) { u in
                                HStack(spacing: 0) {
                                    Button { eklenecek = u } label: { uye(u, z.date).contentShape(Rectangle()) }
                                        .buttonStyle(.plain)
                                        .allowsHitTesting(!u.ben && !arkadasMi(u)) // disabled satırı soldurur
                                        .accessibilityHint(u.ben || arkadasMi(u) ? "" : "Arkadaş ekle")
                                    alkis(u, calisti: u.toplam(.bugun, z.date) > 0)
                                }
                                if u.id != sirali.last?.id { Divider().overlay(Color.cizgi) }
                            }
                        }
                        .kutu()
                    }

                    if depo.calisma.sayac == nil {
                        Text("Sayaç sekmesinden süreyi başlatınca odada çalışıyor görünürsün.")
                            .font(.footnote).foregroundStyle(Color.soluk)
                    }
                    Button("Odadan ayrıl") { ayril = true }
                        .buttonStyle(AnaDugme(dolgu: .kirmiziDolgu, renk: .kirmizi))
                        .accessibilityIdentifier("odadanAyril")
                }
                .padding(16)
                .navigationTitle(o.ad)
                .sheet(isPresented: $davet) { ArkadaslarEkrani(oda: o) }
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button { dene { try await odalar.zil(kod, !o.zil, depo); if odalar.odalar.first(where: { $0.kod == kod })?.zil == true { await Bildirim.kaydol(sor: true) } } } label: {
                            Image(systemName: o.zil ? "bell.fill" : "bell.slash").contentTransition(.symbolEffect(.replace))
                        }
                        .accessibilityLabel(o.zil ? "Oda bildirimleri açık" : "Oda bildirimleri kapalı")
                        .accessibilityIdentifier("zil")
                    }
                    if o.herkese { ToolbarItem(placement: .primaryAction) { SikayetMenusu(kod: kod) } }
                }
            }
        }
        .refreshable { await odalar.bildir(depo) }
        .background(Color.arka)
        .cubukPayi()
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(eklenecek?.ad ?? "", isPresented: Binding(get: { eklenecek != nil }, set: { if !$0 { eklenecek = nil } }), titleVisibility: .visible, presenting: eklenecek) { u in
            Button("Arkadaş ekle") {
                Task {
                    do { try await odalar.arkadasEkle(u.ad) } catch { depo.uyari = error.localizedDescription }
                }
            }
        }
        .confirmationDialog("Odadan ayrılınsın mı?", isPresented: $ayril, titleVisibility: .visible) {
            Button("Ayrıl", role: .destructive) {
                Task {
                    do { try await odalar.ayril(kod, depo); kapat() } catch { depo.uyari = error.localizedDescription }
                }
            }
        }
    }

    private func dene(_ f: @escaping () async throws -> Void) {
        Task { do { try await f() } catch { depo.uyari = error.localizedDescription } }
    }

    /// Bugün çalışan arkadaşı alkışlama; kendi satırında yalnızca aldığı alkış sayısı görünür
    @ViewBuilder private func alkis(_ u: Oda.Uye, calisti: Bool) -> some View {
        if u.ben ? u.alkis > 0 : calisti {
            Button { dene { try await odalar.alkisla(kod, u.id, depo) } } label: {
                HStack(spacing: 4) {
                    Image(systemName: u.alkisladim || u.ben ? "hands.clap.fill" : "hands.clap").symbolEffect(.bounce, value: u.alkis)
                    if u.alkis > 0 { Text("\(u.alkis)").font(.caption.weight(.semibold)).monospacedDigit().contentTransition(.numericText()) }
                }
                .foregroundStyle(u.alkisladim ? Color.yazi : Color.soluk)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(!u.ben && !u.alkisladim)
            .animation(.snappy, value: u.alkis)
            .sensoryFeedback(.success, trigger: u.alkisladim) { $1 }
            .padding(.trailing, 8)
            .accessibilityLabel(u.ben ? "\(u.alkis) alkış aldın" : u.alkisladim ? "\(u.ad) alkışlandı" : "\(u.ad) için alkış")
            .accessibilityIdentifier("alkis-\(u.ad)")
        }
    }

    private func arkadasMi(_ u: Oda.Uye) -> Bool {
        odalar.arkadaslar.map { l in (l.arkadaslar + l.giden).contains { $0.ad == u.ad } } ?? false
    }

    private func uye(_ u: Oda.Uye, _ t: Date) -> some View {
        HStack(spacing: 12) {
            Avatar(kod: u.avatar, boy: 44, durum: u.cevrim)
            VStack(alignment: .leading, spacing: 2) {
                Text(u.ben ? "\(u.ad) (sen)" : u.ad).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(u.baslangic != nil ? u.ders ?? "Çalışıyor" : u.cevrim == .calisiyor ? "Kart çalışıyor" : u.cevrim?.ad ?? "Çevrimdışı")
                    .font(.caption).foregroundStyle(u.cevrim?.renk ?? Color.soluk).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(saatYazi(u.toplam(donem, t))).font(.subheadline.weight(.medium)).monospacedDigit()
                .foregroundStyle(u.baslangic == nil ? Color.soluk : Color.yazi)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}
