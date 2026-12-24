import SwiftUI
import TusCekirdek

/// Arkadaş ekleme, gelen istekler ve liste. Bir oda verilirse arkadaşlar o odaya davet edilir
struct ArkadaslarEkrani: View {
    var oda: Oda?
    @Environment(OdaDepo.self) private var odalar
    @Environment(\.dismiss) private var kapat
    @State private var ad = ""
    @State private var hata: String?
    @State private var bilgi: String?
    @State private var bekle = false
    @State private var davetli: Set<Int> = []
    @State private var silinecek: Arkadas?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ekleAlani
                    if let l = odalar.arkadaslar {
                        if !l.gelen.isEmpty { liste("Gelen istekler", l.gelen) { gelen($0) } }
                        if l.arkadaslar.isEmpty {
                            Text("Henüz arkadaşın yok. Kullanıcı adını yazıp ekle ya da odadaki birine dokun.")
                                .font(.subheadline).foregroundStyle(Color.soluk).padding(.vertical, 8)
                        } else {
                            liste(oda == nil ? "Arkadaşların" : "Davet et", l.arkadaslar) { arkadas($0) }
                        }
                        if !l.giden.isEmpty { liste("Cevap bekleyenler", l.giden) { giden($0) } }
                    } else if hata == nil { ProgressView().frame(maxWidth: .infinity) }
                    if let oda {
                        VStack(alignment: .leading, spacing: 8) {
                            ShareLink(item: "TUS çalışma odama katıl. Uygulamada Odalar → Kodla katıl: \(oda.kod)" + (oda.sifreli ? " (şifreyi bana sor)" : "")) {
                                Label("Kodu başka yerden gönder", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(CamDugme(dolgu: .vurguDolgu, renk: .yazi))
                            if oda.sifreli {
                                Text("Buradan davet ettiğin arkadaşın şifresiz girer. Kodla gelen şifreyi yazar.").font(.footnote).foregroundStyle(Color.soluk)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.arka)
            .navigationTitle(oda == nil ? "Arkadaşlar" : "Odaya davet et")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Bitti") { kapat() }.accessibilityIdentifier("arkadasBitti") } }
            .confirmationDialog("\(silinecek?.ad ?? "") arkadaşlıktan çıkarılsın mı?", isPresented: Binding(get: { silinecek != nil }, set: { if !$0 { silinecek = nil } }),
                                titleVisibility: .visible, presenting: silinecek) { k in
                Button("Çıkar", role: .destructive) { yap { try await odalar.arkadasSil(k.id) } }
            }
            .task { do { try await odalar.arkadasTazele() } catch is CancellationError {} catch { hata = error.localizedDescription } }
        }
    }

    private var ekleAlani: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                TextField("Kullanıcı adı", text: $ad)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.send)
                    .onSubmit(ekle)
                    .accessibilityIdentifier("arkadasAdi")
                    .onChange(of: ad) { if !ad.isEmpty { hata = nil; bilgi = nil } }
                Button("Ekle", action: ekle).buttonStyle(KapsulDugme()).disabled(bekle || ad.count < 3).accessibilityIdentifier("arkadasEkle")
            }
            .padding(.leading, 16).padding(.trailing, 7)
            .frame(minHeight: 52)
            .background { Color.clear.cam() }
            if let hata { Text(hata).font(.footnote).foregroundStyle(Color.kirmizi).padding(.leading, 16) }
            if let bilgi { Text(bilgi).font(.footnote).foregroundStyle(Color.soluk).padding(.leading, 16) }
        }
    }

    private func liste(_ baslik: String, _ l: [Arkadas], @ViewBuilder _ sag: @escaping (Arkadas) -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(baslik).font(.footnote.weight(.semibold)).foregroundStyle(Color.soluk)
            VStack(spacing: 0) {
                ForEach(l) { k in
                    HStack(spacing: 12) {
                        Avatar(kod: k.avatar, boy: 42)
                        Text(k.ad ?? "").font(.subheadline.weight(.semibold)).lineLimit(1)
                        Spacer(minLength: 8)
                        sag(k)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    if k.id != l.last?.id { Divider().overlay(Color.cizgi) }
                }
            }
            .kutu()
        }
    }

    // MARK: Satırların sağı

    private func gelen(_ k: Arkadas) -> some View {
        HStack(spacing: 8) {
            Button("Kabul et") { yap { try await odalar.arkadasKabul(k.id) } }.buttonStyle(KapsulDugme()).accessibilityIdentifier("kabul-\(k.ad ?? "")")
            Button("Reddet") { yap { try await odalar.arkadasSil(k.id) } }.buttonStyle(KapsulDugme(dolu: false))
        }
        .disabled(bekle)
    }

    @ViewBuilder private func arkadas(_ k: Arkadas) -> some View {
        if let oda {
            let odada = oda.uyeler.contains { $0.ad == k.ad }, gitti = davetli.contains(k.id)
            Button(odada ? "Odada" : gitti ? "Davet edildi" : "Davet et") { yap { try await odalar.davetEt(k.id, oda.kod); davetli.insert(k.id) } }
                .buttonStyle(KapsulDugme(dolu: !odada && !gitti))
                .disabled(bekle || odada || gitti)
                .accessibilityIdentifier("davet-\(k.ad ?? "")")
        } else {
            Menu { Button("Arkadaşlıktan çıkar", systemImage: "person.badge.minus", role: .destructive) { silinecek = k } } label: {
                Image(systemName: "ellipsis").foregroundStyle(Color.soluk).frame(width: 40, height: 36).contentShape(Rectangle())
            }
            .accessibilityLabel("\(k.ad ?? "") için seçenekler")
        }
    }

    private func giden(_ k: Arkadas) -> some View {
        Button("Geri çek") { yap { try await odalar.arkadasSil(k.id) } }.buttonStyle(KapsulDugme(dolu: false)).disabled(bekle)
    }

    // MARK: İşler

    private func ekle() {
        let a = ad.trimmingCharacters(in: .whitespacesAndNewlines)
        guard a.count >= 3 else { return }
        yap {
            try await odalar.arkadasEkle(a)
            ad = ""
            bilgi = odalar.arkadaslar?.giden.contains { $0.ad?.lowercased() == a.lowercased() } == true ? "İstek gönderildi." : "Artık arkadaşsınız."
        }
    }

    private func yap(_ f: @escaping () async throws -> Void) {
        guard !bekle else { return }
        bekle = true
        hata = nil
        bilgi = nil
        Task {
            do { try await f() } catch is CancellationError {} catch { hata = error.localizedDescription }
            bekle = false
        }
    }
}

/// Satır içindeki küçük düğme
struct KapsulDugme: ButtonStyle {
    @Environment(\.isEnabled) private var acik
    var dolu = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.footnote.weight(.semibold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(dolu ? Color.arkaTers : Color.yazi)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(dolu ? Color.yazi : Color.vurguDolgu, in: Capsule())
            .opacity(acik ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

/// Oda şifresi arkadaşlar arasında söylenir; yazarken görünür ki yanlış yazılmasın
struct SifreAlani: View {
    @Binding var sifre: String
    var kutulu = true
    var yer = "Oda şifresi"

    var body: some View {
        let alan = HStack(spacing: 10) {
            Image(systemName: "lock").foregroundStyle(Color.soluk)
            TextField(yer, text: $sifre)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("odaSifre")
                .onChange(of: sifre) {
                    let t = String(sifre.filter { !$0.isWhitespace }.prefix(10))
                    if t != sifre { sifre = t }
                }
            Text("\(sifre.count)/10").font(.caption).foregroundStyle(Color.soluk).monospacedDigit()
        }
        if kutulu { alan.padding(.horizontal, 16).frame(minHeight: 52).kutu() } else { alan }
    }
}

struct DavetKarti: View {
    let davet: Davet
    let girildi: (String) -> Void
    @Environment(Depo.self) private var depo
    @Environment(OdaDepo.self) private var odalar
    @State private var bekle = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "envelope.open.fill").font(.title3)
                .frame(width: 46, height: 46)
                .background(Color.vurguDolgu, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(davet.ad).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text("\(davet.kimden) seni çağırıyor · \(davet.sayi) kişi").font(.caption).foregroundStyle(Color.soluk).lineLimit(2)
            }
            Spacer(minLength: 4)
            Button("Katıl") { yap { if let k = try await odalar.katil(davet.kod, depo) { girildi(k) } } }
                .buttonStyle(KapsulDugme()).accessibilityIdentifier("davetKatil")
            Button { yap { try await odalar.davetSil(davet.kod, depo) } } label: {
                Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(Color.soluk).frame(width: 30, height: 36).contentShape(Rectangle())
            }
            .accessibilityLabel("Daveti reddet")
        }
        .disabled(bekle)
        .padding(12)
        .kutu(nil, .yazi.opacity(0.35))
    }

    private func yap(_ f: @escaping () async throws -> Void) {
        bekle = true
        Task {
            do { try await f() } catch is CancellationError {} catch { depo.uyari = error.localizedDescription }
            bekle = false
        }
    }
}
