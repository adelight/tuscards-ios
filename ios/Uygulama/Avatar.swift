import SwiftUI

/// Kişinin o anki hali; rengi avatarın köşesindeki noktadır
enum Cevrim: String {
    case aktif, calisiyor

    var renk: Color { self == .aktif ? .yesil : .mavi }
    var ad: String { self == .aktif ? "Çevrimiçi" : "Çalışıyor" }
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
