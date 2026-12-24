import SwiftUI

/// Gri yer tutucuların üstünden soldan sağa geçen hafif ışık
private struct Parilti: ViewModifier {
    @State private var gecti = false
    @Environment(\.accessibilityReduceMotion) private var sakin

    func body(content: Content) -> some View {
        content
            .overlay {
                if !sakin {
                    GeometryReader { a in
                        let en = a.size.width
                        LinearGradient(colors: [.clear, .yazi.opacity(0.11), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: en * 0.7)
                            .offset(x: gecti ? en : -en * 0.7)
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                }
            }
            .onAppear { withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { gecti = true } }
    }
}

/// Yüklenen içeriğin yeri. Çeyrek saniyeden kısa süren yüklemede hiç görünmez
struct Iskelet<Icerik: View>: View {
    @ViewBuilder var icerik: Icerik
    @State private var goster = false

    var body: some View {
        icerik
            .modifier(Parilti())
            .opacity(goster ? 1 : 0)
            .task {
                try? await Task.sleep(for: .milliseconds(250))
                if !Task.isCancelled { withAnimation(.easeOut(duration: 0.2)) { goster = true } }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Yükleniyor")
            .accessibilityIdentifier("iskelet")
    }
}

struct GriCizgi: View {
    var en: CGFloat?
    var boy: CGFloat = 12

    var body: some View {
        Capsule().fill(Color.iskelet).frame(width: en, height: boy).frame(maxWidth: en == nil ? .infinity : nil)
    }
}

/// Oda satırının ölçüleriyle aynı, içerik gelince yer oynamaz
struct OdaIskeleti: View {
    var adet = 4

    var body: some View {
        Iskelet {
            VStack(spacing: 12) {
                ForEach(0..<adet, id: \.self) { i in
                    HStack(spacing: 14) {
                        RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.iskelet).frame(width: 54, height: 54)
                        VStack(alignment: .leading, spacing: 9) {
                            GriCizgi(en: [130, 100, 150, 115][i % 4], boy: 13)
                            GriCizgi(en: [170, 140, 120, 160][i % 4], boy: 10)
                        }
                        Spacer(minLength: 0)
                        GriCizgi(en: 62, boy: 34)
                    }
                    .padding(14)
                    .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.iskelet) }
                }
            }
        }
    }
}

struct KisiIskeleti: View {
    var adet = 4

    var body: some View {
        Iskelet {
            VStack(spacing: 18) {
                ForEach(0..<adet, id: \.self) { i in
                    HStack(spacing: 12) {
                        Circle().fill(Color.iskelet).frame(width: 42, height: 42)
                        GriCizgi(en: [110, 85, 130, 95][i % 4])
                        Spacer(minLength: 0)
                        GriCizgi(en: 58)
                    }
                }
            }
            .padding(.horizontal, 14)
        }
    }
}

struct KursuIskeleti: View {
    var body: some View {
        VStack(spacing: 20) {
            Iskelet {
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach([(64.0, 76.0), (84, 96), (64, 62)], id: \.1) { avatar, kutu in
                        VStack(spacing: 10) {
                            Circle().fill(Color.iskelet).frame(width: avatar, height: avatar)
                            GriCizgi(en: 54, boy: 10)
                            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.iskelet).frame(height: kutu)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, 28)
            }
            KisiIskeleti(adet: 3)
        }
    }
}

/// Kartlar telefondan okunurken ana sayfanın yeri
struct AnaIskelet: View {
    var body: some View {
        VStack(spacing: 14) {
            Iskelet {
                VStack(spacing: 14) {
                    HStack { Circle().fill(Color.iskelet).frame(width: 36, height: 36); Spacer() }
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.iskelet).frame(height: 180)
                }
            }
            OdaIskeleti(adet: 6)
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
    }
}
