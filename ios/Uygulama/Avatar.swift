import SwiftUI

/// Kişinin o anki hali; rengi avatarın köşesindeki noktadır
enum Cevrim: String {
    case aktif, calisiyor, kart

    /// Sunucu kart çözeni de "calisiyor" sayar, ayrımı kartta yapar: sayaç açıksa kartta false gelir
    init?(_ durum: String?, kartta: Bool?) {
        guard let d = durum.flatMap(Cevrim.init(rawValue:)) else { return nil }
        self = d == .calisiyor && kartta == true ? .kart : d
    }

    var calisir: Bool { self != .aktif }
    var renk: Color { self == .aktif ? .yesil : .mavi }
    var ad: String { switch self { case .aktif: "Çevrimiçi"; case .calisiyor: "Çalışıyor"; case .kart: "Kart çözüyor" } }
}

/// Kişinin adının altındaki yazı. son: en son görüldüğü an, 0 ise gizli
func durumYazisi(_ c: Cevrim?, ders: String?, son: Int) -> String {
    if let c { return c == .calisiyor ? ders.map { "\($0) çalışıyor" } ?? c.ad : c.ad }
    guard son > 0 else { return "Çevrimdışı" }
    let t = Calendar.current
    let gun = max(0, t.dateComponents([.day], from: t.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(son))), to: t.startOfDay(for: .now)).day ?? 0)
    let ne = switch gun {
    case 0: "Yakınlarda"
    case 1: "Dün"
    case ...7: "\(gun) gün önce"
    case ...29: "\(gun / 7) hafta önce"
    case ...364: "\(min(11, gun / 30)) ay önce"
    default: "\(gun / 365) yıl önce"
    }
    return "\(ne) çevrimiçiydi"
}

/// Kendi çizimlerimiz (Gorseller/Avatarlar). Tanınmayan ad ilk avatara düşer
struct Avatar: View {
    static let hepsi = [("kedi", "Doktor kedi"), ("iskelet", "İskelet"), ("kopekbaligi", "Maskeli köpek balığı"), ("beyin", "Gözlüklü beyin"),
                        ("panda", "Doktor panda"), ("kalp", "Kalp"), ("baykus", "Mezun baykuş"),
                        ("kurbaga", "Cerrah kurbağa"), ("mikrop", "Mikrop"), ("kan", "Vampir kan damlası"), ("enjektor", "Kahraman enjektör"),
                        ("bobrek", "Kovboy böbrek"), ("mide", "Şef mide"), ("akciger", "Müzik dinleyen akciğer"), ("goz", "Beyefendi göz"),
                        ("hap", "Ninja hap"), ("noron", "Elektrikli nöron"), ("kemik", "Punk kemik"), ("yilan", "Hemşire yılan"),
                        ("termometre", "Ateşli termometre")]
    static let ilk = "kedi"

    var kod: String?
    var boy: CGFloat
    var durum: Cevrim?
    /// Noktanın çevresindeki boşluğun rengi: arkadaki zemin
    var zemin: Color = .kart

    var body: some View {
        let nokta = boy > 80 ? boy * 0.18 : max(10, boy * 0.25)
        Image("Avatarlar/\(Self.hepsi.first { $0.0 == kod }?.0 ?? Self.ilk)")
            .resizable()
            .frame(width: boy, height: boy)
            .clipShape(Circle())
            .overlay(alignment: .bottomTrailing) {
                if let durum {
                    Circle().fill(durum == .aktif ? Color.cevrimici : .mavi).frame(width: nokta, height: nokta)
                        .padding(max(1.5, nokta * 0.16)).background(zemin, in: Circle())
                        .offset(x: nokta * 0.12, y: nokta * 0.12)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.35, bounce: 0.4), value: durum)
            .accessibilityHidden(true)
    }
}

/// Telefonun sahibinin avatarı ve hali
struct BenimAvatarim: View {
    @Environment(Depo.self) private var depo
    @Environment(OdaDepo.self) private var odalar
    @AppStorage("avatar") private var kod = Avatar.ilk
    var boy: CGFloat
    var zemin: Color = .kart

    var body: some View { Avatar(kod: kod, boy: boy, durum: odalar.benim(depo), zemin: zemin) }
}

/// Bütün avatarlar; kayıtta ve profili düzenlerken
struct AvatarSecici: View {
    @Binding var secili: String

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(), count: 5), spacing: 14) {
            ForEach(Avatar.hepsi, id: \.0) { kod, ad in
                Button { withAnimation(.spring(duration: 0.35, bounce: 0.4)) { secili = kod } } label: {
                    Avatar(kod: kod, boy: 54).padding(4)
                        .overlay { Circle().strokeBorder(Color.yazi, lineWidth: 2.5).opacity(kod == secili ? 1 : 0) }
                }
                .buttonStyle(BasincaKucul())
                .accessibilityLabel(ad)
                .accessibilityAddTraits(kod == secili ? .isSelected : [])
                .accessibilityIdentifier("avatar-\(kod)")
            }
        }
        .sensoryFeedback(.selection, trigger: secili)
    }
}
