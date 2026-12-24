import SwiftUI

/// Uygulamanın maskotu doktor panda (Gorseller/Maskotlar). Her sahne iki katmandır: arkadaki renkli leke ve nefes alan panda
struct Maskot: View {
    enum Sahne: String { case selam, mektup, arkadas, oda, kursu, sohbet, kopuk, bitti, saskin }
    let sahne: Sahne
    var en: CGFloat = 220
    @State private var geldi = false
    @State private var nefes = false
    @Environment(\.accessibilityReduceMotion) private var sakin

    var body: some View {
        ZStack {
            Image("Maskotlar/\(sahne.rawValue)-arka").resizable()
                .scaleEffect(geldi ? 1 : 0.85)
            Image("Maskotlar/\(sahne.rawValue)").resizable()
                .scaleEffect(x: 1, y: nefes ? 1.022 : 1, anchor: .bottom)
                .scaleEffect(geldi ? 1 : 0.6, anchor: .bottom)
        }
        .frame(width: en, height: en * 200 / 240)
        .opacity(geldi ? 1 : 0)
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(sakin ? nil : .spring(duration: 0.55, bounce: 0.42)) { geldi = true }
            if !sakin { withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true).delay(0.6)) { nefes = true } }
        }
    }
}

/// Gösterilecek bir şey yokken: maskot, kısa başlık ve ne yapılacağı
struct BosEkran<Eylem: View>: View {
    let sahne: Maskot.Sahne
    let baslik: String
    var metin: String?
    @ViewBuilder var eylem: Eylem

    var body: some View {
        VStack(spacing: 14) {
            Maskot(sahne: sahne)
            VStack(spacing: 6) {
                Text(baslik).font(.title3.bold())
                if let metin { Text(metin).font(.subheadline).foregroundStyle(Color.soluk) }
            }
            .multilineTextAlignment(.center)
            eylem
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }
}

extension BosEkran where Eylem == EmptyView {
    init(sahne: Maskot.Sahne, baslik: String, metin: String? = nil) { self.init(sahne: sahne, baslik: baslik, metin: metin) { EmptyView() } }
}
