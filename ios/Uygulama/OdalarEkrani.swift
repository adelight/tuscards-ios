import SwiftUI
import TusCekirdek

struct OdalarEkrani: View {
    private enum Giris: String, Identifiable { case kur, katil; var id: String { rawValue } }

    @Environment(Depo.self) private var depo
    @Environment(OdaDepo.self) private var odalar
    @Environment(Gezinti.self) private var g
    @State private var giris: Giris?

    var body: some View {
        @Bindable var g = g
        NavigationStack(path: $g.odaYolu) {
            ScrollView {
                VStack(spacing: 12) {
                    if let h = odalar.baglantiHatasi {
                        Label(h, systemImage: "wifi.slash").font(.footnote).foregroundStyle(Color.kirmizi)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if odalar.odalar.isEmpty { bos } else {
                        ForEach(odalar.odalar) { o in
                            NavigationLink(value: o.kod) { satir(o) }.buttonStyle(.plain)
                        }
                    }
                    HStack(spacing: 12) {
                        Button("Oda kur") { giris = .kur }.buttonStyle(AnaDugme()).accessibilityIdentifier("odaKur")
                        Button("Kodla katıl") { giris = .katil }.buttonStyle(AnaDugme(dolgu: .kart, renk: .yazi)).accessibilityIdentifier("odaKatil")
                    }
                    .padding(.top, 8)
                }
                .padding(16)
            }
            .refreshable { await odalar.bildir(depo) }
            .background(Color.arka)
            .anaSayfa("Çalışma odaları")
            .navigationDestination(for: String.self) { OdaEkrani(kod: $0) }
            .sheet(item: $giris) { OdaGirisi(kur: $0 == .kur) }
        }
        // Sekme açıkken tazelenir, başka sekmeye geçince durur
        .task(id: g.onde && g.sekme == .odalar) {
            guard g.onde, g.sekme == .odalar else { return }
            while !Task.isCancelled {
                await odalar.bildir(depo)
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }

    private var bos: some View {
        ContentUnavailableView {
            Label("Birlikte çalışın", systemImage: "person.3")
        } description: {
            Text("Bir oda kur, kodunu arkadaşlarına gönder. Kimin o an çalıştığını ve bugün ne kadar çalıştığını görürsünüz.")
        }
        .padding(.vertical, 24)
    }

    private func satir(_ o: Oda) -> some View {
        let calisan = o.uyeler.filter { $0.cevrim == .calisiyor }.count
        let cevrimici = o.uyeler.filter { $0.cevrim != nil }.count
        return HStack(spacing: 12) {
            HStack(spacing: -6) {
                ForEach(o.uyeler.prefix(3)) { u in
                    Avatar(kod: u.avatar, boy: 36, durum: u.cevrim)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(o.ad).font(.subheadline.weight(.semibold))
                Text(o.uyeler.count == 1 ? "Şimdilik yalnız sen varsın" : "\(o.uyeler.count) kişi" + (calisan > 0 ? " · \(calisan) kişi çalışıyor" : cevrimici > 0 ? " · \(cevrimici) çevrimiçi" : ""))
                    .font(.caption).foregroundStyle(o.uyeler.count == 1 ? Color.soluk : calisan > 0 ? Color.mavi : cevrimici > 0 ? Color.yesil : Color.soluk)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.soluk)
        }
        .padding(14)
        .kutu()
        .contentShape(Rectangle())
    }
}

private struct OdaGirisi: View {
    let kur: Bool
    @Environment(Depo.self) private var depo
    @Environment(OdaDepo.self) private var odalar
    @Environment(\.dismiss) private var kapat
    @State private var metin = ""
    @State private var hata: String?
    @State private var bekle = false

    private func kirp(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if kur {
                        TextField("Oda adı", text: $metin).accessibilityIdentifier("odaMetni")
                    } else {
                        TextField("6 haneli kod", text: $metin)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .font(.body.monospaced())
                            .accessibilityIdentifier("odaMetni")
                    }
                }
                Section {} footer: {
                    Text("Odadakiler kullanıcı adını, avatarını, çevrimiçi olup olmadığını, çalıştığın dersi ve bugünkü çalışma süreni görür. Odadan çıkınca bu bilgiler silinir.")
                }
                .onChange(of: metin) {
                    hata = nil
                    let t = kur ? String(metin.prefix(30)) : String(metin.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(6))
                    if t != metin { metin = t }
                }
                if let hata { Text(hata).foregroundStyle(Color.kirmizi) }
            }
            .navigationTitle(kur ? "Oda kur" : "Odaya katıl")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { kapat() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(kur ? "Kur" : "Katıl") { gonder() }
                        .disabled(bekle || (kur ? kirp(metin).isEmpty : metin.count != 6))
                        .accessibilityIdentifier("odaGonder")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func gonder() {
        bekle = true
        hata = nil
        Task {
            do {
                if kur { try await odalar.kur(kirp(metin), depo) } else { try await odalar.katil(metin, depo) }
                kapat()
            } catch { hata = error.localizedDescription }
            bekle = false
        }
    }
}

private struct OdaEkrani: View {
    let kod: String
    @Environment(Depo.self) private var depo
    @Environment(OdaDepo.self) private var odalar
    @Environment(\.dismiss) private var kapat
    @State private var ayril = false

    var body: some View {
        ScrollView {
            if let o = odalar.odalar.first(where: { $0.kod == kod }) {
                VStack(spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Oda kodu").font(.caption).foregroundStyle(Color.soluk)
                            Text(kod).font(.title2.bold().monospaced()).textSelection(.enabled).accessibilityIdentifier("odaKodu")
                        }
                        Spacer()
                        ShareLink(item: "TUS çalışma odama katıl. Uygulamada Odalar → Kodla katıl: \(kod)") {
                            Label("Davet et", systemImage: "square.and.arrow.up")
                        }
                    }
                    .padding(18)
                    .kutu()

                    TimelineView(.periodic(from: .now, by: 1)) { z in
                        let sirali = o.uyeler.sorted { ($0.toplam(z.date), $1.ad) > ($1.toplam(z.date), $0.ad) }
                        VStack(spacing: 0) {
                            ForEach(sirali) { u in
                                uye(u, z.date)
                                if u.id != sirali.last?.id { Divider().overlay(Color.cizgi) }
                            }
                        }
                        .kutu()
                    }

                    if depo.calisma.sayac == nil {
                        Text("Sayaç sekmesinden süreyi başlatınca odada çalışıyor görünürsün.")
                            .font(.footnote).foregroundStyle(Color.soluk)
                    }
                    Button("Odadan ayrıl") { ayril = true }
                        .buttonStyle(AnaDugme(dolgu: .kirmiziDolgu, renk: .kirmizi))
                        .accessibilityIdentifier("odadanAyril")
                }
                .padding(16)
                .navigationTitle(o.ad)
            }
        }
        .refreshable { await odalar.bildir(depo) }
        .background(Color.arka)
        .cubukPayi()
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Odadan ayrılınsın mı?", isPresented: $ayril, titleVisibility: .visible) {
            Button("Ayrıl", role: .destructive) {
                Task {
                    do { try await odalar.ayril(kod, depo); kapat() } catch { depo.uyari = error.localizedDescription }
                }
            }
        }
    }

    private func uye(_ u: Oda.Uye, _ t: Date) -> some View {
        HStack(spacing: 12) {
            Avatar(kod: u.avatar, boy: 44, durum: u.cevrim)
            VStack(alignment: .leading, spacing: 2) {
                Text(u.ben ? "\(u.ad) (sen)" : u.ad).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(u.baslangic != nil ? u.ders ?? "Çalışıyor" : u.cevrim == .calisiyor ? "Kart çalışıyor" : u.cevrim?.ad ?? "Çevrimdışı")
                    .font(.caption).foregroundStyle(u.cevrim?.renk ?? Color.soluk).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(saatYazi(u.toplam(t))).font(.subheadline.weight(.medium)).monospacedDigit()
                .foregroundStyle(u.baslangic == nil ? Color.soluk : Color.yazi)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}
