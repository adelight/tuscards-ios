import SwiftUI
import TusCekirdek

/// Kapalı odanın sayfasındaki sohbet satırı: son mesaj ve okunmamış noktası
struct SohbetSatiri: View {
    let oda: Oda
    @AppStorage private var gorulen: String
    @State private var acik = false

    init(oda: Oda) {
        self.oda = oda
        _gorulen = AppStorage(wrappedValue: "", "sohbet-\(oda.kod)")
    }

    var body: some View {
        let m = oda.sonMesaj, yeni = m.map { !$0.ben && $0.id != gorulen } ?? false
        Button { acik = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "bubble.left.and.bubble.right.fill").font(.body)
                    .frame(width: 46, height: 46)
                    .background(Color.vurguDolgu, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sohbet").font(.subheadline.weight(.semibold))
                    Text(m.map { "\($0.ben ? "Sen" : $0.ad): \($0.metin)" } ?? "10 dakika çalışana 1 mesaj hakkı")
                        .font(.caption).fontWeight(yeni ? .semibold : .regular).foregroundStyle(yeni ? Color.yazi : Color.soluk).lineLimit(1)
                }
                Spacer(minLength: 4)
                if yeni { Circle().fill(Color.kirmizi).frame(width: 9, height: 9).accessibilityLabel("Yeni mesaj") }
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.soluk).accessibilityHidden(true)
            }
            .padding(12)
            .kutu()
            .contentShape(Rectangle())
        }
        .buttonStyle(BasincaKucul())
        .accessibilityIdentifier("sohbet")
        .sheet(isPresented: $acik) { SohbetEkrani(oda: oda) { gorulen = $0 } }
    }
}

/// Mesaj hakkı sayaçla çalışarak kazanılır (src/odalar.js)
struct SohbetEkrani: View {
    let oda: Oda
    let goruldu: (String) -> Void
    @Environment(Depo.self) private var depo
    @Environment(OdaDepo.self) private var odalar
    @Environment(\.dismiss) private var kapat
    @State private var sohbet: Sohbet?
    @State private var metin = ""
    @State private var hata: String?
    @State private var bekle = false
    @State private var bakilan: Kisi?
    private static let sinir = 120

    var body: some View {
        NavigationStack {
            Group {
                if let s = sohbet {
                    if s.mesajlar.isEmpty {
                        ContentUnavailableView("İlk mesajı sen yaz", systemImage: "bubble.left.and.bubble.right",
                                               description: Text("Sayaçla her 10 dakika çalışana 1 mesaj hakkı. Her gün 1 hak da bedava."))
                    } else { liste(s.mesajlar) }
                } else if hata == nil {
                    KisiIskeleti(adet: 5).padding(.top, 24).frame(maxHeight: .infinity, alignment: .top)
                } else { Color.clear }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.arka)
            .safeAreaInset(edge: .bottom, spacing: 0) { alt }
            .navigationTitle(oda.ad)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Bitti") { kapat() }.accessibilityIdentifier("sohbetBitti") } }
        }
        .presentationBackground(Color.arka)
        .sheet(item: $bakilan) { KisiProfili(kisi: $0) }
        .task {
            // Süre önce bildirilir ki yeni kazanılan hak hemen görünsün
            await odalar.bildir(depo)
            while !Task.isCancelled {
                if !bekle {
                    do { let y = try await odalar.sohbet(oda.kod); if !bekle { koy(y) }; hata = nil } catch is CancellationError {} catch { hata = error.localizedDescription }
                }
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    private func liste(_ l: [Sohbet.Mesaj]) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(l.enumerated()), id: \.element.id) { i, m in
                    // Aynı kişinin art arda yazdıkları tek başlık altında toplanır
                    let ilk = i == 0 || l[i - 1].uye != m.uye || m.an - l[i - 1].an > 600
                    balon(m, ilk: ilk).padding(.top, ilk ? 14 : 3)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 14).padding(.bottom, 12)
        }
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
    }

    private func balon(_ m: Sohbet.Mesaj, ilk: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            if m.ben { Spacer(minLength: 56) } else if ilk {
                Button { bakilan = Kisi(ad: m.ad, avatar: m.avatar) } label: { Avatar(kod: m.avatar, boy: 34) }
                    .buttonStyle(.plain).accessibilityLabel("\(m.ad) profili")
            } else { Color.clear.frame(width: 34, height: 1) }
            VStack(alignment: m.ben ? .trailing : .leading, spacing: 4) {
                if ilk {
                    Text((m.ben ? "" : "\(m.ad) · ") + zaman(m.an)).font(.caption2).foregroundStyle(Color.soluk).padding(.horizontal, 4)
                }
                Text(m.metin).font(.subheadline)
                    .foregroundStyle(m.ben ? Color.arkaTers : Color.yazi)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(m.ben ? Color.yazi : Color.vurguDolgu, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .contextMenu {
                        if m.ben {
                            Button("Sil", systemImage: "trash", role: .destructive) { yap { try await odalar.mesajSil(oda.kod, m.id) } }
                        } else {
                            Button("Şikayet et ve gizle", systemImage: "flag", role: .destructive) { yap { try await odalar.mesajSikayet(oda.kod, m.id) } }
                        }
                    }
            }
            if !m.ben { Spacer(minLength: 40) }
        }
    }

    // MARK: Yazma

    private var alt: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let hata { Text(hata).font(.caption).foregroundStyle(Color.kirmizi).padding(.horizontal, 6) }
            if let s = sohbet {
                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        ForEach(0..<s.hakSiniri, id: \.self) { Capsule().fill($0 < s.hak ? Color.yazi : Color.iskelet).frame(width: 14, height: 5) }
                    }
                    Text(hakYazisi(s)).font(.caption).foregroundStyle(Color.soluk).contentTransition(.numericText())
                    Spacer(minLength: 0)
                    if metin.count > 90 { Text("\(metin.count)/\(Self.sinir)").font(.caption).monospacedDigit().foregroundStyle(Color.soluk) }
                }
                .padding(.horizontal, 6)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("mesajHakki")
            }
            let hakVar = (sohbet?.hak ?? 0) > 0
            HStack(spacing: 8) {
                TextField(sohbet == nil || hakVar ? "Mesaj yaz" : "Hak kazanınca yazabilirsin", text: $metin)
                    .submitLabel(.send)
                    .onSubmit(gonder)
                    .disabled(!hakVar)
                    .accessibilityIdentifier("mesajMetni")
                    .onChange(of: metin) { if metin.count > Self.sinir { metin = String(metin.prefix(Self.sinir)) } }
                Button(action: gonder) {
                    Image(systemName: "arrow.up").font(.subheadline.weight(.bold)).foregroundStyle(Color.arkaTers)
                        .frame(width: 36, height: 36).background(Color.yazi, in: Circle())
                }
                .buttonStyle(BasincaKucul())
                .disabled(!hakVar || bekle || bos)
                .opacity(!hakVar || bos ? 0.3 : 1)
                .accessibilityLabel("Gönder")
                .accessibilityIdentifier("mesajGonder")
            }
            .padding(.leading, 18).padding(.trailing, 7)
            .frame(minHeight: 50)
            .background { Color.clear.cam() }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(Color.arka)
        .animation(.snappy, value: sohbet?.hak)
        .sensoryFeedback(.impact(weight: .light), trigger: sohbet?.mesajlar.last?.id)
    }

    private var bos: Bool { metin.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func hakYazisi(_ s: Sohbet) -> String {
        if s.hak >= s.hakSiniri { return "\(s.hak) mesaj hakkın var, kutu dolu" }
        let dk = max(1, (s.kalanSn + 59) / 60)
        return s.hak > 0 ? "\(s.hak) mesaj hakkın var" : "\(dk) dakika daha çalış, 1 hak gelsin"
    }

    private func zaman(_ an: Int) -> String {
        let t = Date(timeIntervalSince1970: TimeInterval(an)), tr = Locale(identifier: "tr")
        return Calendar.current.isDateInToday(t) ? t.formatted(.dateTime.hour().minute().locale(tr)) : t.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(tr))
    }

    private func koy(_ s: Sohbet) {
        withAnimation(sohbet == nil ? nil : .snappy) { sohbet = s }
        if let id = s.mesajlar.last?.id { goruldu(id) }
    }

    private func gonder() {
        let m = metin
        guard !bos, !bekle, (sohbet?.hak ?? 0) > 0 else { return }
        metin = ""
        yap(olmazsa: { if metin.isEmpty { metin = m } }) { try await odalar.mesajYaz(oda.kod, m) }
    }

    private func yap(olmazsa: @escaping () -> Void = {}, _ f: @escaping () async throws -> Sohbet) {
        guard !bekle else { return }
        bekle = true
        hata = nil
        Task {
            do { koy(try await f()) } catch { olmazsa(); if !(error is CancellationError) { hata = error.localizedDescription } }
            bekle = false
        }
    }
}
