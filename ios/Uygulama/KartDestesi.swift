import SwiftUI
import TusCekirdek

/// Üstteki kartı parmakla atılan deste: sola Bildim, sağa Bilemedim
struct KartDestesi: View {
    let oturum: Oturum
    /// Üstteki kartın kimliği; değişince yeni kart gelir
    let anahtar: String
    let cekim: Cekim
    let ac: () -> Void
    let sec: (String) -> Void
    /// Bildi mi ve parmağın bıraktığı andaki hızı
    let at: (Bool, CGFloat) -> Void

    var body: some View {
        let d = oturum.durum
        ZStack {
            // En arkada yalnızca kenarı görünen kâğıt
            if d.sira.count - d.yer > 2 {
                KartKagidi().scaleEffect(0.9, anchor: .bottom).offset(y: 18).opacity(0.55)
            }
            Group {
                if d.yer + 1 < d.sira.count {
                    KartGorunumu(kart: oturum.kart(d.sira[d.yer + 1]), acilan: 0, sik: nil, acildi: false, altta: true, ac: {}, sec: { _ in })
                } else if !d.tekrar.isEmpty || cekim.yon > 0 {
                    // Tekrar turu karışık gelir, sıradaki kart henüz belli değil
                    KartKagidi()
                }
            }
            .modifier(AltHareket(c: cekim))
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityHidden(true)

            // Atılan kart aynı görünüm olarak kalır, yalnızca hareketi kendine geçer
            ForEach([Ust(id: anahtar, kart: oturum.simdiki, acilan: d.acilan, sik: d.sik, acildi: oturum.acildi)]
                    + cekim.ucanlar.reversed().map { Ust(id: $0.id, kart: $0.kart, acilan: $0.acilan, sik: $0.sik, acildi: true, ucan: $0) }) { u in
                KartGorunumu(kart: u.kart, acilan: u.acilan, sik: u.sik, acildi: u.acildi, altta: false, ac: ac, sec: sec)
                    .modifier(UstHareket(c: cekim, ucan: u.ucan))
                    .allowsHitTesting(u.ucan == nil)
                    .accessibilityHidden(u.ucan != nil)
                    .transition(.identity)
                    .onAppear { if u.ucan == nil { cekim.yerles() } }
            }
        }
        .padding(.bottom, 20)
        .background {
            YatayCekme(baslar: { _, yer in yer.x > 24 && !cekim.ucuyor }, degis: { x in
                // Cevap açılmadan ya da yanlış şıkta Bildim'e çekince kart direnir
                let o = olur(x < 0)
                cekim.x = o ? x : x * 0.16
                cekim.vurguNo += 1
                cekim.vurgu = o ? min(1, max(-1, x / 130)) : 0
                let y = abs(cekim.x) > Cekim.esik ? (cekim.x > 0 ? 1 : -1) : 0
                if y != cekim.yon { cekim.yon = y }
            }, bitti: { s in
                if let s, olur(s.x < 0), abs(s.x) > Cekim.esik || (abs(s.hiz) > 800 && s.hiz * s.x > 0 && abs(s.x) > 30) {
                    at(s.x < 0, s.hiz)
                } else { cekim.don() }
            })
        }
        .background { IcerikGeriKapat() }
        .sensoryFeedback(.impact(weight: .light), trigger: cekim.yon) { _, y in y != 0 }
    }

    private func olur(_ bildi: Bool) -> Bool { bildi ? oturum.bildimSecilebilir : oturum.acildi }
}

private struct Ust: Identifiable {
    let id: String
    let kart: Kart
    let acilan: Int
    let sik: String?
    let acildi: Bool
    var ucan: Ucan?
}

/// Atılmış, ekrandan çıkmakta olan kart
@MainActor @Observable
final class Ucan: Identifiable {
    let id: String
    let kart: Kart
    let acilan: Int
    let sik: String?
    var x: CGFloat = 0

    init(id: String, kart: Kart, acilan: Int, sik: String?) {
        (self.id, self.kart, self.acilan, self.sik) = (id, kart, acilan, sik)
    }
}

/// Kartın anlık yeri. Ayrı tutulur ki parmak hareket ederken kartın içi yeniden çizilmesin
@MainActor @Observable
final class Cekim {
    static let esik: CGFloat = 105
    var x: CGFloat = 0
    /// Bırakılırsa ne olacağı: -1 bildim, 1 bilemedim, 0 geri döner
    var yon = 0
    var ucuyor = false
    /// Köşe ışığı ve butonların gücü: -1 bildim, 1 bilemedim
    var vurgu: CGFloat = 0
    /// Yeni kart yerine otururken 1'den 0'a iner
    private(set) var gelis: CGFloat = 0
    private(set) var ucanlar: [Ucan] = []
    /// Parmak yeni kartı tuttuysa önceki atışın ışığı onunkini ezmesin
    @ObservationIgnored var vurguNo = 0
    @ObservationIgnored private var sonYer: CGFloat = 640
    @ObservationIgnored private var geliyor = false

    init() {
        #if DEBUG
        // Ekran görüntüsü testi kartı çekilmiş halde gösterebilsin
        if let s = ProcessInfo.processInfo.environment["KAYMA"], let k = Double(s) {
            x = k
            vurgu = min(1, max(-1, k / 130))
        }
        #endif
    }

    func don() {
        yon = 0
        withAnimation(.spring(duration: 0.35, bounce: 0.3)) {
            x = 0
            vurgu = 0
        }
    }

    /// Kart parmağın bıraktığı hızla sürer; butonla atılınca hız 0'dır
    private func ucus(_ hiz: CGFloat) -> Animation {
        .easeOut(duration: min(0.26, max(0.13, 1.6 * (640 - abs(x)) / max(1, abs(hiz)))))
    }

    /// Kart uçarken sıradaki hemen yerine geçer ve tutulabilir
    func at(_ u: Ucan, bildi: Bool, hiz: CGFloat, degistir: () -> Void) {
        sonYer = bildi ? -640 : 640
        // Hepsi aynı anda değişmeli: uçan kart, ekranda durduğu yerden canlanır
        withAnimation(ucus(hiz)) {
            gelis = 1 - min(1, abs(x) / 260)
            u.x = sonYer
            ucanlar.append(u)
            x = 0
            yon = 0
            degistir()
        } completion: { [self] in ucanlar.removeAll { $0 === u } }
        vurguNo += 1
        let no = vurguNo
        withAnimation(.easeOut(duration: 0.12)) { vurgu = bildi ? -1 : 1 } completion: { [self] in
            if no == vurguNo { withAnimation(.spring(duration: 0.4, bounce: 0.4)) { vurgu = 0 } }
        }
    }

    /// Üstteki kart ekrana girince
    func yerles() {
        withAnimation(.spring(duration: 0.35, bounce: 0.25)) {
            gelis = 0
            if geliyor { x = 0 }
        }
        geliyor = false
    }

    /// Geri alınan kart gittiği taraftan döner; hâlâ uçuyorsa havadan geri gelir
    func geriGetir(_ degistir: () -> Void) {
        if ucanlar.isEmpty {
            geliyor = true
            gelis = 0
            x = sonYer
            degistir()
        } else {
            withAnimation(.spring(duration: 0.35, bounce: 0.25)) {
                ucanlar = []
                gelis = 0
                x = 0
                degistir()
            }
        }
    }

    /// Destenin son kartı
    func ucur(bildi: Bool, hiz: CGFloat, sonra: @escaping () -> Void) {
        ucuyor = true
        sonYer = bildi ? -640 : 640
        withAnimation(ucus(hiz)) {
            x = bildi ? -640 : 640
            vurgu = bildi ? -1 : 1
        } completion: { [self] in
            sonra()
            x = 0
            yon = 0
            ucuyor = false
            withAnimation(.spring(duration: 0.4, bounce: 0.4)) { vurgu = 0 }
        }
    }
}

private struct UstHareket: ViewModifier {
    let c: Cekim
    let ucan: Ucan?

    func body(content: Content) -> some View {
        let x = ucan?.x ?? c.x, g = ucan == nil ? c.gelis : 0
        content
            .overlay { RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.arka.opacity(0.45 * g)).allowsHitTesting(false) }
            .scaleEffect(1 - 0.05 * g, anchor: .bottom)
            .rotationEffect(.degrees(min(16, max(-16, x / 20))), anchor: .bottom)
            .offset(x: x, y: abs(x) * 0.05 + 10 * g)
    }
}

/// Üstteki uzaklaştıkça alttaki kart büyüyüp yerine geçer
private struct AltHareket: ViewModifier {
    let c: Cekim

    func body(content: Content) -> some View {
        let o = min(1, abs(c.x) / 260)
        content
            .overlay { RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.arka.opacity(0.45 * (1 - o))) }
            .scaleEffect(0.95 + 0.05 * o, anchor: .bottom)
            .offset(y: 10 * (1 - o))
    }
}

/// Kartın kâğıdı: koyu temada düz siyah, açık temada beyaz
struct KartKagidi: View {
    var body: some View {
        let s = RoundedRectangle(cornerRadius: 28, style: .continuous)
        s.fill(LinearGradient(colors: [.kagitUst, .kagitAlt], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay { s.strokeBorder(Color.yazi.opacity(0.15), lineWidth: 1) }
            .shadow(color: .black.opacity(0.14), radius: 12, y: 6)
    }
}

/// Kartın gittiği taraftaki alt köşeden yayılan hafif ışık: solda yeşil, sağda kırmızı
struct KoseIsigi: View {
    let c: Cekim

    var body: some View {
        ZStack {
            isik(.yesil, .bottomLeading).opacity(max(0, -c.vurgu))
            isik(.kirmizi, .bottomTrailing).opacity(max(0, c.vurgu))
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func isik(_ r: Color, _ kose: UnitPoint) -> some View {
        RadialGradient(colors: [r.opacity(0.42), r.opacity(0.14), .clear], center: kose, startRadius: 0, endRadius: 480)
    }
}

/// Kart kendi tarafına gelirken buton büyür, öteki küçülüp söner
struct DugmeVurgusu: ViewModifier {
    let c: Cekim
    let sag: Bool

    func body(content: Content) -> some View {
        let v = sag ? c.vurgu : -c.vurgu
        content
            .scaleEffect(v > 0 ? 1 + 0.09 * v : 1 + 0.08 * v)
            .brightness(max(0, v) * 0.08)
            .opacity(1 + 0.5 * min(0, v))
            .zIndex(v)
    }
}
