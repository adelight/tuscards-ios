import SwiftUI
import TusCekirdek

@main
struct TusUygulamasi: App {
    @UIApplicationDelegateAdaptor(Temsilci.self) private var temsilci
    @State private var depo = Depo()
    @State private var odalar = OdaDepo()
    @State private var hesap = HesapDepo()
    @AppStorage("tema") private var tema = Tema.sistem
    @Environment(\.scenePhase) private var evre

    private func canli() {
        guard case .hazir = depo.asama else { return }
        Canli.esitle(depo.calisma.sayac, ders: depo.dersAdi(depo.calisma.sayac?.ders))
    }

    var body: some Scene {
        WindowGroup {
            Kok()
                .environment(depo)
                .environment(odalar)
                .environment(hesap)
                .tint(.yazi)
                .scrollIndicators(.hidden)
                .task {
                    await depo.yukle()
                    canli()
                }
                .onChange(of: depo.calisma.sayac) { canli() }
                .onAppear { tema.uygula() }
                .onChange(of: tema) { tema.uygula() }
                .onChange(of: evre) {
                    if evre != .active { depo.diskeYaz() }
                    if evre == .active {
                        tema.uygula()
                        odalar.acik = true
                        depo.yenile()
                        Task { await hesap.esitle(depo) }
                    } else if evre == .background {
                        odalar.acik = false
                        hesap.arkadaEsitle(depo, odalar)
                    }
                }
        }
    }
}

private struct Kok: View {
    @Environment(Depo.self) private var depo
    @Environment(HesapDepo.self) private var hesap
    @State private var dosyaSec = false
    @State private var sifirla = false

    var body: some View {
        let girisli = hesap.hesap?.ad != nil
        VStack(spacing: 0) {
            BaglantiCubugu(girisli: girisli)
            asama.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.arka)
        .alert("Bir sorun oldu", isPresented: Binding(get: { depo.uyari != nil }, set: { if !$0 { depo.uyari = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: { Text(depo.uyari ?? "") }
    }

    private var asama: some View {
        Group {
            switch depo.asama {
            case .yukleniyor:
                AnaIskelet()
            case .hata(let m):
                ContentUnavailableView("Açılamadı", systemImage: "exclamationmark.triangle", description: Text(m))
            case .kayitBozuk:
                bozuk
            case .hazir:
                if hesap.hesap?.ad != nil { Sekmeler() } else { GirisEkrani() }
            }
        }
    }

    private var bozuk: some View {
        ContentUnavailableView {
            Label("İlerleme okunamadı", systemImage: "exclamationmark.triangle")
        } description: {
            Text("Kayıt dosyası bozulmuş. Yedeğin varsa yükle. Bozuk dosya silinmez, kopyası saklanır.")
        } actions: {
            Button("Yedekten yükle") { dosyaSec = true }
            Button("Sıfırdan başla", role: .destructive) { sifirla = true }
        }
        .fileImporter(isPresented: $dosyaSec, allowedContentTypes: [.json]) { r in
            if case .success(let u) = r, let y = depo.yedekOku(u) { depo.koy(y) }
        }
        .alert("İlerleme sıfırlansın mı?", isPresented: $sifirla) {
            Button("Vazgeç", role: .cancel) {}
            Button("Sıfırla", role: .destructive) { depo.koy(Yedek(ilerleme: Ilerleme(), calisma: nil)) }
        }
    }
}

private struct Sekmeler: View {
    @Environment(Depo.self) private var depo
    @Environment(OdaDepo.self) private var odalar
    @Environment(HesapDepo.self) private var hesap
    @State private var g = Gezinti()
    @AppStorage("cubuk") private var cubuk = CubukTuru.standart
    @Environment(\.scenePhase) private var evre

    @ViewBuilder private func ekran(_ s: Sekme) -> some View {
        switch s {
        case .kartlar: AnaEkran()
        case .sayac: SayacEkrani()
        case .odalar: OdalarEkrani()
        case .profil: ProfilEkrani()
        case .ayarlar: AyarlarEkrani()
        }
    }

    var body: some View {
        Cekmece {
            ZStack(alignment: .bottom) {
                Sayfalar(g: g) { s in
                    AnyView(ekran(s)
                        .environment(depo).environment(odalar).environment(hesap).environment(g)
                        .tint(.yazi)
                        .scrollIndicators(.hidden))
                }
                .ignoresSafeArea()
                if !g.cubukGizli {
                    switch cubuk {
                    case .standart: SistemCubugu().transition(.offset(y: 120).combined(with: .opacity))
                    case .ozel: AltCubuk().transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .ignoresSafeArea(.keyboard)
            .animation(.snappy(duration: 0.25), value: g.cubukGizli)
        }
        .environment(g)
        .onChange(of: evre, initial: true) { g.onde = evre == .active }
        .onChange(of: g.cubukGizli) {
            odalar.kartta = g.cubukGizli
            Task { await odalar.bildir(depo) }
        }
        // Uygulama öndeyken odalara yarım dakikada bir "buradayım" der; susunca sunucu çevrimdışı sayar
        .task(id: evre == .active) {
            // Gelen istek noktası ve arkadaşı olanın hali için
            if evre == .active { try? await odalar.arkadasTazele() }
            while evre == .active, !Task.isCancelled {
                await odalar.bildir(depo)
                try? await Task.sleep(for: .seconds(30))
            }
        }
        // Odası olan bildirim alabilir; izin ilk odada bir kez sorulur
        .task(id: odalar.odalar.isEmpty) { await Bildirim.kaydol(sor: !odalar.odalar.isEmpty) }
        .onChange(of: BildirimYolu.ortak.oda, initial: true) {
            guard let kod = BildirimYolu.ortak.oda else { return }
            BildirimYolu.ortak.oda = nil
            g.sec(.odalar)
            g.odaYolu = [kod]
        }
        .onOpenURL { if $0.host() == "sayac" { g.sec(.sayac) } }
        // Bağlantı gelir gelmez biriken ilerleme gider
        .onChange(of: Ag.ortak.bagli) {
            guard Ag.ortak.bagli else { return }
            Task { await hesap.esitle(depo); await odalar.bildir(depo) }
        }
        // Açılışta hemen, sonra her değişiklikten 10 saniye sonra eşitlenir
        .task { await hesap.esitle(depo) }
        .task(id: depo.degisim) {
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled { Task { await hesap.esitle(depo) } }
        }
        // Süreli sayaç hangi sekmede olursa olsun dolunca kaydedilir
        .task(id: depo.calisma.sayac) {
            guard let b = depo.calisma.sayac?.bitis else { return }
            try? await Task.sleep(for: .seconds(max(0, b.timeIntervalSinceNow) + 0.2))
            if !Task.isCancelled { depo.sayacTazele() }
        }
        .onChange(of: depo.calisma.sayac) { Task { await odalar.bildir(depo) } }
    }
}
