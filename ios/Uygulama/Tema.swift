import SwiftUI
import TusCekirdek
import UIKit

extension Color {
    private static func iki(_ acik: UInt32, _ koyu: UInt32, acikA: Double = 1, koyuA: Double = 1) -> Color {
        func r(_ h: UInt32, _ a: Double) -> UIColor {
            UIColor(red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255, alpha: a)
        }
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? r(koyu, koyuA) : r(acik, acikA) })
    }

    // Koyu renkler sitedeki index.html ile aynı
    static let arka = iki(0xF2F2F7, 0x000000)
    static let kart = iki(0xFFFFFF, 0x101010)
    static let kartAlt = iki(0xF7F8FB, 0x030303)
    static let kartUst = iki(0xFFFFFF, 0x17181A)
    static let kagitUst = iki(0xFFFFFF, 0x000000)
    static let kagitAlt = iki(0xF8F9FC, 0x000000)
    /// Kartta açılan cevabın kutusu
    static let girdi = iki(0x000000, 0xFFFFFF, acikA: 0.05, koyuA: 0.12)
    static let yazi = iki(0x000000, 0xFFFFFF)
    static let kenar = iki(0x000000, 0xFFFFFF, acikA: 0.07, koyuA: 0.09)
    static let cizgi = iki(0xDCDCE1, 0x222222)
    static let soluk = iki(0x000000, 0xFFFFFF, acikA: 0.56, koyuA: 0.55)
    /// Yazı renginde zemin üstündeki yazı
    static let arkaTers = iki(0xFFFFFF, 0x000000)
    /// Tek vurgu rengi yazının rengidir: koyuda beyaz, açıkta siyah. Yeşil ve kırmızı yalnızca doğru/yanlış anlatır
    static let vurguDolgu = iki(0x000000, 0xFFFFFF, acikA: 0.06, koyuA: 0.12)
    /// Yüklenirken içeriğin yerini tutan gri
    static let iskelet = iki(0x000000, 0xFFFFFF, acikA: 0.08, koyuA: 0.13)
    static let kirmizi = iki(0xC62828, 0xFF7474)
    static let kirmiziDolgu = iki(0xE53935, 0xD04141, acikA: 0.10, koyuA: 0.24)
    static let yesil = iki(0x1B7A34, 0x6BCA79)
    /// Avatar noktası; yazı yeşilinden canlıdır
    static let cevrimici = iki(0x2DC653, 0x4CD964)
    /// Yalnızca çalışan kişinin noktasında
    static let mavi = iki(0x1F6FEB, 0x4C9BFF)
    /// Yalnızca beğenilen kartın kalbinde
    static let pembe = iki(0xFF3B7F, 0xFF5C98)
    static let yesilDolgu = iki(0x2EA84C, 0x5FCF71, acikA: 0.12, koyuA: 0.18)

    /// Derslerin kendi renkleri: simgelerde ve ilerleme çubuklarında
    static func ders(_ kod: String) -> Color {
        switch kod {
        case "BK": .teal
        case "AN": .brown
        case "HE": .purple
        case "FZ": .red
        case "MB": .green
        case "PT": .indigo
        case "FR": .orange
        case "DH": .blue
        case "PD": .cyan
        case "GC": .mint
        case "KD": .pink
        default: .purple
        }
    }
}

enum Tema: String, CaseIterable, Identifiable {
    case sistem, acik, koyu
    var id: String { rawValue }
    var ad: String {
        switch self {
        case .sistem: "Sistem"
        case .acik: "Açık"
        case .koyu: "Koyu"
        }
    }

    /// Pencereye doğrudan yazılır: preferredColorScheme "Sistem"e dönüşte açık sayfalarda eski temada kalabiliyor
    @MainActor func uygula() {
        let stil: UIUserInterfaceStyle = self == .acik ? .light : self == .koyu ? .dark : .unspecified
        for case let s as UIWindowScene in UIApplication.shared.connectedScenes {
            for p in s.windows { p.overrideUserInterfaceStyle = stil }
        }
    }
}

struct DersSimgesi: View {
    var kod: String
    var boy: CGFloat = 40

    var body: some View {
        Image("Dersler/\(kod)")
            .resizable()
            .scaledToFit()
            .frame(width: boy * 0.6, height: boy * 0.6)
            .frame(width: boy, height: boy)
            .foregroundStyle(Color.ders(kod))
            .background(Color.ders(kod).opacity(0.14), in: RoundedRectangle(cornerRadius: boy * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

extension View {
    /// Sol üstten sağ alta hafifçe kararan, yumuşak köşeli kutu
    func kutu(_ dolgu: Color? = nil, _ kenar: Color = .kenar, kesik: Bool = false) -> some View {
        let sekil = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let renkler = dolgu.map { [$0, $0.opacity(0.45)] } ?? [.kartUst, .kartAlt]
        return background(LinearGradient(colors: renkler, startPoint: .topLeading, endPoint: .bottomTrailing), in: sekil)
            .overlay {
                sekil
                    .strokeBorder(kenar, style: StrokeStyle(lineWidth: 1, dash: kesik ? [4, 3] : []))
            }
    }
}

struct AnaDugme: ButtonStyle {
    @Environment(\.isEnabled) private var acik
    var dolgu: Color = .vurguDolgu
    var renk: Color = .yazi

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(renk)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 50)
            .kutu(dolgu, renk.opacity(0.3))
            .contentShape(Rectangle())
            .opacity(acik ? 1 : 0.35)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

/// AnaDugme'nin camlısı: renkler ve kenar aynı, altından geçen kart camda kırılır
struct CamDugme: ButtonStyle {
    @Environment(\.isEnabled) private var acik
    let dolgu: Color
    let renk: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(renk)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 50)
            .modifier(CamKutu(dolgu: dolgu, kenar: renk.opacity(0.3), canli: acik))
            .contentShape(Rectangle())
            .opacity(acik ? 1 : 0.35)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

private struct CamKutu: ViewModifier {
    let dolgu: Color
    let kenar: Color
    let canli: Bool

    func body(content: Content) -> some View {
        let sekil = RoundedRectangle(cornerRadius: 16, style: .continuous)
        if #available(iOS 26.0, *) {
            content.kutu(dolgu, kenar).glassEffect(.regular.interactive(canli), in: sekil)
        } else {
            content.kutu(dolgu, kenar).background(.ultraThinMaterial, in: sekil)
        }
    }
}

/// 3725 → "1 sa 2 dk"
func sureYazi(_ sn: Int) -> String {
    let dk = sn / 60
    return dk >= 60 ? "\(dk / 60) sa \(dk % 60) dk" : dk == 0 && sn > 0 ? "\(sn) sn" : "\(dk) dk"
}

/// 3725 → "1:02:05"
func saatYazi(_ sn: Int) -> String {
    let s = sn / 3600, d = sn / 60 % 60, n = sn % 60
    return s > 0 ? String(format: "%d:%02d:%02d", s, d, n) : String(format: "%02d:%02d", d, n)
}

/// "2026-12-23" → "Çar"
func gunKisa(_ g: String) -> String {
    // 2024-01-01 pazartesiydi
    ["Pzt", "Sal", "Çar", "Per", "Cum", "Cmt", "Paz"][((Gun.fark("2024-01-01", g) % 7) + 7) % 7]
}
