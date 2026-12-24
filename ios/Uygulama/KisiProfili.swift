import SwiftUI
import TusCekirdek

/// Profiline bakılan kişi; ayrıntı gelene kadar adı ve avatarı görünür
struct Kisi: Identifiable, Hashable {
    var ad: String
    var avatar: String?
    var id: String { ad }
}

/// Başkasının profili: şu an çalışıyor mu, bugün ve bu hafta ne kadar çalışmış, arkadaş ekleme
struct KisiProfili: View {
    let kisi: Kisi
    @Environment(Depo.self) private var depo
    @Environment(OdaDepo.self) private var odalar
    @Environment(\.dismiss) private var kapat
    @State private var profil: Profil?
    @State private var hata: String?
    @State private var bekle = false
    @State private var cikarSor = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    let hal = profil?.hal
                    VStack(spacing: 10) {
                        Avatar(kod: profil?.avatar ?? kisi.avatar, boy: 104, durum: hal?.cevrim, zemin: .arka)
                        Text(profil?.ad ?? kisi.ad).font(.title2.bold()).lineLimit(1).accessibilityIdentifier("kisiAdi")
                        if let hal {
                            Text(hal.cevrim == .calisiyor ? hal.ders.map { "\($0) çalışıyor" } ?? "Çalışıyor" : hal.cevrim?.ad ?? "Çevrimdışı")
                                .font(.subheadline.weight(.medium)).foregroundStyle(hal.cevrim?.renk ?? Color.soluk)
                                .accessibilityIdentifier("kisiDurumu")
                        }
                    }
                    if let hal { sureler(hal) } else if let profil {
                        Text(profil.bag == .arkadas ? "Henüz çalışma bilgisi yok." : "Çalışmasını arkadaşları ve aynı odadakiler görür.")
                            .font(.subheadline).foregroundStyle(Color.soluk).multilineTextAlignment(.center)
                    } else if hata == nil {
                        Iskelet { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.iskelet).frame(height: 84) }
                    }
                    if let hata { Text(hata).font(.footnote).foregroundStyle(Color.kirmizi).multilineTextAlignment(.center) }
                    if let profil { dugme(profil) }
                }
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Color.arka)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Bitti") { kapat() }.accessibilityIdentifier("kisiBitti") } }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.arka)
        .alert("\(kisi.ad) arkadaşlıktan çıkarılsın mı?", isPresented: $cikarSor) {
            Button("Çıkar", role: .destructive) { if let id = profil?.id { yap { try await odalar.arkadasSil(id) } } }
            Button("Vazgeç", role: .cancel) {}
        }
        .task {
            // Açık dururken yarım dakikada bir tazelenir
            while !Task.isCancelled {
                await tazele()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    private func sureler(_ h: Hal) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { z in
            let suren = h.suren(z.date), bugun = h.bugunSn + suren
            HStack(spacing: 0) {
                sure("Bugün", bugun > 0 ? sureYazi(bugun) : "Çalışmadı")
                Rectangle().fill(Color.cizgi).frame(width: 1, height: 40)
                sure("Bu hafta", sureYazi(h.haftaSn + suren))
            }
            .padding(.vertical, 18)
            .kutu()
        }
    }

    private func sure(_ ad: String, _ deger: String) -> some View {
        VStack(spacing: 3) {
            Text(deger).font(.title3.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(ad).font(.caption).foregroundStyle(Color.soluk)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func dugme(_ p: Profil) -> some View {
        Group {
            switch p.bag {
            case .ben: EmptyView()
            case .yok:
                Button { yap { try await odalar.arkadasEkle(p.ad) } } label: { Label("Arkadaş ekle", systemImage: "person.badge.plus") }
                    .accessibilityIdentifier("kisiEkle")
            case .giden:
                Button("İsteği geri çek") { yap { try await odalar.arkadasSil(p.id) } }.accessibilityIdentifier("kisiGeriCek")
            case .gelen:
                Button("Arkadaşlık isteğini kabul et") { yap { try await odalar.arkadasKabul(p.id) } }.accessibilityIdentifier("kisiKabul")
            case .arkadas:
                Button("Arkadaşlıktan çıkar") { cikarSor = true }.accessibilityIdentifier("kisiCikar")
            }
        }
        .buttonStyle(CamDugme(dolgu: .vurguDolgu, renk: .yazi))
        .disabled(bekle)
    }

    private func tazele() async {
        do {
            let p = try await odalar.profil(kisi.ad, depo)
            withAnimation(.snappy) { profil = p; hata = nil }
        } catch is CancellationError {} catch { hata = error.localizedDescription }
    }

    private func yap(_ f: @escaping () async throws -> Void) {
        guard !bekle else { return }
        bekle = true
        Task {
            do { try await f(); await tazele() } catch is CancellationError {} catch { hata = error.localizedDescription }
            bekle = false
        }
    }
}
