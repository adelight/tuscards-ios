import SwiftUI
import UIKit

/// Alt çubuğun görünüşü; Ayarlar'dan seçilir
enum CubukTuru: String, CaseIterable, Identifiable {
    case standart, ozel
    var id: String { rawValue }
    var ad: String { self == .standart ? "Standart" : "Özel" }
}

/// iOS'un kendi sekme çubuğu: iOS 26'da sistemin Liquid Glass'ı, eskisinde klasik çubuk
struct SistemCubugu: View {
    @Environment(Gezinti.self) private var g
    @Environment(OdaDepo.self) private var odalar

    var body: some View {
        Cubuk(secili: g.sekme, istek: odalar.arkadaslar?.gelen.count ?? 0) { g.sec($0) }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { g.cubuk = $0 }
            .frame(maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea(edges: .bottom)
    }
}

private struct Cubuk: UIViewRepresentable {
    let secili: Sekme
    /// Bekleyen arkadaşlık isteği sayısı
    let istek: Int
    let sec: (Sekme) -> Void

    func makeCoordinator() -> Yonetici { Yonetici() }

    func makeUIView(context: Context) -> UITabBar {
        let c = UITabBar()
        c.items = Sekme.allCases.enumerated().map { i, s in
            let o = UITabBarItem(title: s.rawValue, image: UIImage(named: s.simge), selectedImage: UIImage(named: "\(s.simge)-dolu"))
            o.tag = i
            o.accessibilityIdentifier = "sekme-\(s.rawValue)"
            return o
        }
        c.tintColor = .label
        c.delegate = context.coordinator
        return c
    }

    func updateUIView(_ c: UITabBar, context: Context) {
        context.coordinator.sec = sec
        let o = c.items?.first { $0.tag == Sekme.allCases.firstIndex(of: secili) }
        if c.selectedItem !== o { c.selectedItem = o }
        let rozet = istek > 0 ? "\(istek)" : nil
        if let p = c.items?.first(where: { $0.tag == Sekme.allCases.firstIndex(of: .profil) }), p.badgeValue != rozet { p.badgeValue = rozet }
    }

    func sizeThatFits(_ oneri: ProposedViewSize, uiView: UITabBar, context: Context) -> CGSize? {
        let pencere = uiView.window ?? UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        return CGSize(width: oneri.width ?? pencere?.bounds.width ?? 390, height: 49 + (pencere?.safeAreaInsets.bottom ?? 34))
    }

    @MainActor final class Yonetici: NSObject, UITabBarDelegate {
        var sec: (Sekme) -> Void = { _ in }
        func tabBar(_ c: UITabBar, didSelect o: UITabBarItem) { sec(Sekme.allCases[o.tag]) }
    }
}
