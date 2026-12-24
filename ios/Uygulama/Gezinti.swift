import Observation
import SwiftUI
import TusCekirdek

enum Sekme: String, CaseIterable, Identifiable {
    case kartlar = "Kartlar", sayac = "Sayaç", odalar = "Odalar", profil = "Profil", ayarlar = "Ayarlar"
    var id: String { rawValue }
    /// Kendi çizimimiz: Sekme/ad boş hali, Sekme/ad-dolu seçili hali
    var simge: String {
        switch self {
        case .kartlar: "Sekme/kartlar"
        case .sayac: "Sekme/sayac"
        case .odalar: "Sekme/odalar"
        case .profil: "Sekme/profil"
        case .ayarlar: "Sekme/ayarlar"
        }
    }
}

enum KartYolu: Hashable {
    case ders(Ders)
    case deste(Deste)
}

/// Hangi sekmede, ne kadar derinde olunduğu ve yan menünün açıklığı
@MainActor @Observable
final class Gezinti {
    static let menuEni: CGFloat = 300

    private(set) var sekme = Sekme.kartlar
    var kartYolu: [KartYolu] = []
    var odaYolu: [String] = []
    /// Yan menünün o anki kayması: 0 kapalı, menuEni açık. Parmağı bire bir izler
    var kayma: CGFloat = 0
    private(set) var menuAcik = false

    /// Kart çalışırken alt çubuk gizlenir
    var cubukGizli: Bool {
        guard sekme == .kartlar, case .deste = kartYolu.last else { return false }
        return true
    }

    /// Alt sayfadayken sağa çekmek geri gitmektir, menüyü açmaz
    var menuCekilebilir: Bool {
        switch sekme {
        case .kartlar: kartYolu.isEmpty
        case .odalar: odaYolu.isEmpty
        default: true
        }
    }

    /// Sayfa çekilirken çubuğun ne kadar eğileceği: -1 önceki, 1 sonraki sekme
    private(set) var surukleme: CGFloat = 0
    /// Uygulama önde mi. Sayfalar UIKit içinde durduğu için scenePhase onlara buradan geçer
    var onde = true
    /// Alt çubuğun penceredeki yeri; orada başlayan yatay hareket sayfayı değil çubuğu sürer
    @ObservationIgnored var cubuk = CGRect.zero
    @ObservationIgnored weak var sayfalar: SayfaDenetci?
    @ObservationIgnored private var menuCekiliyor = false
    @ObservationIgnored private var bosta = false

    private var sira: Int { Sekme.allCases.firstIndex(of: sekme) ?? 0 }

    func sec(_ s: Sekme) {
        if s == sekme {
            // Açık sekmeye yeniden basınca başa döner
            if s == .kartlar { kartYolu = [] }
            if s == .odalar { odaYolu = [] }
        } else {
            sekme = s
            sayfalar?.git(sira)
        }
        menu(false)
    }

    // MARK: Yatay çekme

    /// İlk sekmede sağa çekmek menüyü açar; onun dışında sayfalar kayar
    func cekmeBaslar(_ yon: CGFloat, _ yer: CGPoint) -> Bool {
        if !menuAcik, !cubukGizli, cubuk.contains(yer) { return false }
        if menuAcik {
            bosta = false
            menuCekiliyor = true
            return yon < 0
        }
        if !menuCekilebilir {
            // Alt sayfada sola çekmek boşa gider; yutulmazsa parmağın altındaki satır basılmış sayılır
            bosta = yon < 0 && !cubukGizli
            return bosta
        }
        bosta = false
        menuCekiliyor = sekme == .kartlar && yon > 0
        return true
    }

    func cek(_ x: CGFloat) {
        if bosta { return }
        if menuCekiliyor {
            kayma = min(Self.menuEni, max(0, (menuAcik ? Self.menuEni : 0) + x))
        } else if let s = sayfalar?.cek(x) { surukleme = s }
    }

    func birak(_ s: (x: CGFloat, hiz: CGFloat)?) {
        if bosta { return }
        if menuCekiliyor {
            guard let s else { return menu(menuAcik) }
            return menu(abs(s.hiz) > 300 ? s.hiz > 0 : kayma > Self.menuEni / 2)
        }
        var hedef = sira
        if let s, abs(surukleme) > 0.4 || (abs(s.hiz) > 350 && s.hiz * s.x > 0) { hedef += s.x < 0 ? 1 : -1 }
        hedef = min(Sekme.allCases.count - 1, max(0, hedef))
        sekme = Sekme.allCases[hedef]
        sayfalar?.git(hedef, hiz: s?.hiz ?? 0)
        withAnimation(.spring(duration: 0.45, bounce: 0.35)) { surukleme = 0 }
    }

    func menu(_ acik: Bool) {
        menuAcik = acik
        withAnimation(.snappy(duration: 0.3)) { kayma = acik ? Self.menuEni : 0 }
    }
}

// MARK: Alt çubuk

/// Yüzen cam çubuk. Dururken seçili sekme dolu bir kapsüldür. Basılı tutunca kapsül cam bir merceğe dönüşüp kalkar,
/// parmağı izler, altındakini büyütüp kenarlarında kırar; bırakınca en yakın sekmeye konar
struct AltCubuk: View {
    static let pay: CGFloat = 72
    /// Merceğin çubuktan taşabilmesi için çizim alanına eklenen pay
    private static let tasma: CGFloat = 16
    @Environment(Gezinti.self) private var g
    @Environment(\.colorScheme) private var renk
    @Namespace private var alan
    @State private var en: CGFloat = 0
    @State private var kalkik = false
    @State private var x: CGFloat = 0
    @State private var parmak: CGFloat = 0
    @State private var basma: Task<Void, Never>?
    /// Merceği bırakan dokunuş altındaki düğmeye de basmış sayılmasın
    @State private var sustur = Date.distantPast
    @Environment(OdaDepo.self) private var odalar
    @GestureState private var basili = false

    private var dilim: CGFloat { max(1, en) / CGFloat(Sekme.allCases.count) }
    private func sira(_ x: CGFloat) -> Int { min(Sekme.allCases.count - 1, max(0, Int(x / dilim))) }
    /// Mercek kalkıkken altındaki, değilken açık olan sekme
    private var gosterilen: Sekme { kalkik ? Sekme.allCases[sira(parmak)] : g.sekme }

    var body: some View {
        let hedef = gosterilen
        HStack(spacing: kalkik ? 0 : 2) {
            ForEach(Array(Sekme.allCases.enumerated()), id: \.element) { i, s in
                let secili = hedef == s, dolu = secili && !kalkik
                Button {
                    if !kalkik, Date() > sustur { g.sec(s) }
                } label: {
                    HStack(spacing: 0) {
                        ikon(s, secili).modifier(IkonYaklasma(g: g, i: i, secili: secili))
                            .overlay(alignment: .topTrailing) {
                                // Bekleyen arkadaşlık isteği
                                if s == .profil, odalar.arkadaslar?.gelen.isEmpty == false { Circle().fill(Color.kirmizi).frame(width: 8, height: 8).offset(x: 3, y: -2) }
                            }
                        if dolu { SekmeAdi(metin: s.rawValue).padding(.leading, 7).transition(.identity) }
                    }
                    .foregroundStyle(dolu ? Color.arkaTers : Color.yazi)
                    .padding(.horizontal, dolu ? 16 : 0)
                    .frame(maxWidth: dolu ? nil : .infinity)
                    .frame(height: 46)
                    .background { Color.clear.matchedGeometryEffect(id: s, in: alan) }
                    .contentShape(Capsule())
                }
                .buttonStyle(BasincaKucul())
                .accessibilityLabel(s.rawValue)
                .accessibilityAddTraits(secili ? .isSelected : [])
                .accessibilityIdentifier("sekme-\(s.rawValue)")
            }
        }
        .background {
            // Tek zemin sekmeden sekmeye kayar; sayfa çekilirken gidilen yöne uzar
            Capsule().fill(Color.yazi)
                .modifier(ZeminUzama(g: g))
                .matchedGeometryEffect(id: hedef, in: alan, isSource: false)
                .opacity(kalkik ? 0 : 1)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { en = $0 }
        .padding(Self.tasma)
        .modifier(MercekEtkisi(x: x + Self.tasma, guc: kalkik ? 1 : 0, boyut: mercekBoyu, y: 23 + Self.tasma,
                               zemin: renk == .dark ? Color(white: 0.30).opacity(0.35) : Color.white.opacity(0.22)))
        .padding(-Self.tasma)
        .simultaneousGesture(DragGesture(minimumDistance: 0)
            .updating($basili) { _, s, _ in s = true }
            .onChanged { h in izle(h) })
        .onChange(of: basili) { if !basili { birak() } }
        .padding(6)
        .background {
            Color.clear.cam()
                .overlay(alignment: .leading) {
                    // Merceğin altındaki gerçek cam, çubuktan biraz taşar
                    if kalkik {
                        Color.clear.frame(width: mercekBoyu.width, height: mercekBoyu.height).cam(saydam: true)
                            .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                            .offset(x: 6 + x - mercekBoyu.width / 2)
                            .transition(.scale(scale: 0.7).combined(with: .opacity))
                    }
                }
        }
        .scaleEffect(kalkik ? 1.03 : 1)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { g.cubuk = $0 }
        .padding(.horizontal, 20)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .animation(.spring(duration: 0.45, bounce: 0.3), value: g.sekme)
        .sensoryFeedback(.selection, trigger: hedef)
        .sensoryFeedback(.impact(weight: .light), trigger: kalkik) { _, y in y }
        #if DEBUG
        .task {
            // Ekran görüntüsü için mercek havada başlar
            guard let m = ProcessInfo.processInfo.environment["MERCEK"], let k = Double(m) else { return }
            try? await Task.sleep(for: .seconds(1))
            parmak = en * k
            x = parmak
            kalkik = true
        }
        #endif
    }

    // MARK: Mercek

    private var mercekBoyu: CGSize { CGSize(width: dilim * 1.42, height: 70) }

    private func izle(_ h: DragGesture.Value) {
        parmak = h.location.x
        if kalkik {
            withAnimation(.interactiveSpring(response: 0.2, dampingFraction: 0.78)) { x = kirp(parmak) }
        } else if abs(h.translation.width) > 8 {
            kaldir()
        } else if basma == nil {
            basma = Task {
                try? await Task.sleep(for: .milliseconds(180))
                if !Task.isCancelled { kaldir() }
            }
        }
    }

    private func kirp(_ v: CGFloat) -> CGFloat { min(max(0, en - dilim / 2), max(dilim / 2, v)) }

    private func kaldir() {
        guard !kalkik else { return }
        // Kapsülün olduğu yerden kalkıp parmağa gelir
        x = (CGFloat(Sekme.allCases.firstIndex(of: g.sekme) ?? 0) + 0.5) * dilim
        withAnimation(.spring(duration: 0.32, bounce: 0.35)) {
            kalkik = true
            x = kirp(parmak)
        }
    }

    private func birak() {
        basma?.cancel()
        basma = nil
        guard kalkik else { return }
        sustur = Date().addingTimeInterval(0.2)
        let yeni = gosterilen
        withAnimation(.spring(duration: 0.4, bounce: 0.3)) {
            x = (CGFloat(sira(parmak)) + 0.5) * dilim
            kalkik = false
            if yeni != g.sekme { g.sec(yeni) }
        }
    }

    // MARK: İkonlar

    private func ikon(_ s: Sekme, _ secili: Bool) -> some View {
        ZStack {
            Image(s.simge).resizable().opacity(secili ? 0 : 1)
            Image("\(s.simge)-dolu").resizable().opacity(secili ? 1 : 0).scaleEffect(secili ? 1 : 0.4)
        }
        .frame(width: 23, height: 23)
    }
}

/// Sayfa çekilirken kapsül gidilen yöne uzar. Ayrı durur ki her karede bütün çubuk yeniden kurulmasın
private struct ZeminUzama: ViewModifier {
    let g: Gezinti
    func body(content: Content) -> some View {
        content.scaleEffect(x: 1 + 0.16 * abs(g.surukleme), y: 1 - 0.10 * abs(g.surukleme), anchor: g.surukleme > 0 ? .leading : .trailing)
    }
}

/// Sayfa çekilirken sıradaki sekmenin ikonu büyümeye başlar
private struct IkonYaklasma: ViewModifier {
    let g: Gezinti
    let i: Int
    let secili: Bool
    func body(content: Content) -> some View {
        let su = Sekme.allCases.firstIndex(of: g.sekme) ?? 0
        let y = i == su + (g.surukleme > 0 ? 1 : -1) ? min(1, abs(g.surukleme)) : 0
        content.scaleEffect(1 + 0.22 * y).rotationEffect(.degrees(secili ? 0 : -8 * y))
    }
}

/// Merceğin yeri ve gücü kare kare canlansın diye Animatable
private struct MercekEtkisi: ViewModifier, Animatable {
    var x: CGFloat
    var guc: CGFloat
    var boyut: CGSize
    var y: CGFloat
    var zemin: Color

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(x, guc) }
        set { (x, guc) = (newValue.first, newValue.second) }
    }

    func body(content: Content) -> some View {
        let g = min(1, max(0, guc)), o = 0.75 + 0.25 * guc
        content.layerEffect(ShaderLibrary.mercek(.float2(x, y), .float2(boyut.width / 2 * o, boyut.height / 2 * o), .float(g), .color(zemin)),
                            maxSampleOffset: CGSize(width: 40, height: 40), isEnabled: g > 0.001)
    }
}

/// Sekmenin adı tek parça halinde geriden öne gelir
private struct SekmeAdi: View {
    let metin: String
    @State private var acik = false
    @Environment(\.accessibilityReduceMotion) private var sakin

    var body: some View {
        Text(metin)
            .font(.subheadline.weight(.semibold))
            .fixedSize()
            .scaleEffect(acik || sakin ? 1 : 0.55)
            .blur(radius: acik || sakin ? 0 : 4)
            .opacity(acik ? 1 : 0)
            .onAppear { withAnimation(.easeOut(duration: 0.26).delay(0.06)) { acik = true } }
    }
}

extension View {
    /// Yeni iOS'ta Liquid Glass, eskide buzlu cam
    @ViewBuilder func cam(saydam: Bool = false) -> some View {
        if #available(iOS 26.0, *) { glassEffect(saydam ? .clear : .regular, in: .capsule) } else {
            background(.ultraThinMaterial, in: Capsule()).overlay { Capsule().strokeBorder(Color.kenar) }
        }
    }
}

extension View {
    /// Sayfanın sonu yüzen çubuğun altında kalmasın
    func cubukPayi() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: AltCubuk.pay).allowsHitTesting(false) }
    }
}

struct BasincaKucul: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

// MARK: Yan menü

struct YanMenu: View {
    @Environment(Gezinti.self) private var g
    @Environment(Depo.self) private var depo
    @Environment(HesapDepo.self) private var hesap
    @AppStorage("tema") private var tema = Tema.sistem
    @Environment(\.colorScheme) private var renk

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { g.sec(.profil) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    BenimAvatarim(boy: 56, zemin: .arka)
                        .padding(.bottom, 6)
                    Text(hesap.hesap?.ad ?? "").font(.title3.bold()).foregroundStyle(Color.yazi)
                    Text(verbatim: "ID \(hesap.hesap?.id ?? 0)").font(.subheadline).foregroundStyle(Color.soluk).monospacedDigit()
                }
                .contentShape(Rectangle())
            }
            HStack(spacing: 16) {
                sayi("\(depo.seri)", "gün seri")
                sayi("\(depo.calisma.kartlar[depo.bugun] ?? 0)", "cevap bugün")
            }
            .padding(.vertical, 16)
            Divider().overlay(Color.cizgi).padding(.bottom, 10)
            ForEach([Sekme.profil, .kartlar, .sayac, .odalar, .ayarlar]) { s in
                Button { g.sec(s) } label: {
                    HStack(spacing: 20) {
                        Image(s.simge).resizable().frame(width: 25, height: 25)
                        Text(s.rawValue).font(.title3.bold())
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(Color.yazi)
                    .frame(minHeight: 54)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("menu-\(s.rawValue)")
            }
            Spacer()
            Button { tema = renk == .dark ? .acik : .koyu } label: {
                Image(systemName: renk == .dark ? "sun.max" : "moon")
                    .font(.system(size: 21, weight: .semibold)).foregroundStyle(Color.yazi)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(renk == .dark ? "Açık temaya geç" : "Koyu temaya geç")
        }
        .buttonStyle(BasincaKucul())
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .frame(width: Gezinti.menuEni, alignment: .leading)
        .frame(maxHeight: .infinity)
        .background(Color.arka)
    }

    private func sayi(_ n: String, _ ad: String) -> some View {
        HStack(spacing: 4) {
            Text(n).fontWeight(.bold)
            Text(ad).foregroundStyle(Color.soluk)
        }
        .font(.subheadline)
    }
}

/// İçeriği sağa iten X tarzı yan menü
struct Cekmece<Icerik: View>: View {
    @Environment(Gezinti.self) private var g
    @ViewBuilder var icerik: Icerik

    var body: some View {
        let oran = g.kayma / Gezinti.menuEni
        ZStack(alignment: .leading) {
            icerik
                .accessibilityHidden(g.menuAcik)
                .overlay {
                    Color.black.opacity(0.35 * oran).ignoresSafeArea()
                        .allowsHitTesting(g.menuAcik)
                        .onTapGesture { g.menu(false) }
                        .accessibilityHidden(true)
                }
                .overlay(alignment: .leading) {
                    Rectangle().fill(Color.kenar).frame(width: 0.5).ignoresSafeArea().opacity(oran)
                }
                .offset(x: g.kayma)
            YanMenu()
                .offset(x: g.kayma - Gezinti.menuEni)
                .accessibilityHidden(!g.menuAcik)
        }
        .background {
            YatayCekme(baslar: { g.cekmeBaslar($0, $1) }, degis: { g.cek($0) }, bitti: { g.birak($0) })
        }
        .background(Color.arka)
    }
}

// MARK: Sekme ana sayfası başlığı

private struct AnaSayfa: ViewModifier {
    @Environment(Gezinti.self) private var g
    let baslik: String

    func body(content: Content) -> some View {
        content
            .cubukPayi()
            .navigationTitle(baslik)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { dugme }
            }
    }

    private var dugme: some View {
        Button { g.menu(true) } label: {
            BenimAvatarim(boy: 32, zemin: .arka)
        }
        .accessibilityLabel("Menüyü aç")
        .accessibilityIdentifier("menuAc")
    }
}

extension View {
    func anaSayfa(_ baslik: String) -> some View { modifier(AnaSayfa(baslik: baslik)) }
}
