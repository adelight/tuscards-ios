import SwiftUI
import TusCekirdek
import UniformTypeIdentifiers

struct AyarlarEkrani: View {
    @Environment(Depo.self) private var depo
    @AppStorage("tema") private var tema = Tema.sistem
    @AppStorage("sonGorulme") private var sonGorulme = true
    @AppStorage("hatirlatma") private var hatirlatma = false
    @AppStorage("hatirlatmaDakika") private var dakika = 20 * 60
    @AppStorage("odaBildirimi") private var odaBildirimi = true
    @State private var disari = false
    @State private var iceri = false
    @State private var gelen: Yedek?
    @Environment(HesapDepo.self) private var hesap
    @Environment(OdaDepo.self) private var odalar
    @State private var cikisSor = false
    @State private var zorlaSor = false
    @State private var silSor = false
    @State private var bekle = false

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        Picker("Tema", selection: $tema) { ForEach(Tema.allCases) { Text($0.ad).tag($0) } }
                            .pickerStyle(.segmented)
                            .accessibilityIdentifier("tema")
                    } header: { Text("Görünüm") } footer: { Text("Sistem seçiliyken iPhone'un ayarına uyar.") }
                    Section("Çalışma") {
                        Stepper("Günlük hedef: \(depo.hedef) kart", value: Binding(get: { depo.hedef }, set: { depo.hedefKoy($0) }), in: 5...500, step: 5)
                        Toggle("Günlük hatırlatma", isOn: $hatirlatma).tint(.yazi.opacity(0.45))
                        if hatirlatma { DatePicker("Saat", selection: saat, displayedComponents: .hourAndMinute) }
                    }
                    Section {
                        Toggle("Oda bildirimleri", isOn: $odaBildirimi).tint(.yazi.opacity(0.45)).accessibilityIdentifier("odaBildirimi")
                    } footer: {
                        Text("Odandaki biri günde 2, 4 ve 6 saati geçince ya da seni alkışlayınca haber gelir. Günde en çok 2 bildirim, 22.00-09.00 arası hiç gelmez. Her odayı ayrıca zilden kapatabilirsin.")
                    }
                    Section {
                        Toggle("Son görülme", isOn: $sonGorulme).tint(.yazi.opacity(0.45)).accessibilityIdentifier("sonGorulme")
                    } header: { Text("Gizlilik") } footer: {
                        Text("Kapatırsan ne zaman girdiğini kimse görmez, sen yokken yalnızca \"Çevrimdışı\" yazar.")
                    }
                    Section {
                        Button("Yedek al") { disari = true }
                        Button("Yedekten yükle") { iceri = true }
                    } header: { Text("İlerleme") } footer: {
                        Text("\(depo.ilerleme.kartlar.count) kart çalışıldı, \(depo.ilerleme.pinler.count) kart beğenildi. Sitedeki ilerleme.json dosyası da buradan yüklenebilir.")
                    }
                    Section {
                        LabeledContent("Mail", value: hesap.hesap?.mail ?? "")
                        LabeledContent("Hesap ID") { Text(verbatim: "\(hesap.hesap?.id ?? 0)").textSelection(.enabled) }
                        Button("Çıkış yap") { cikisSor = true }.accessibilityIdentifier("cikis")
                            .confirmationDialog("Çıkış yapılsın mı?", isPresented: $cikisSor, titleVisibility: .visible) {
                                Button("Çık", role: .destructive) { cik(zorla: false) }
                            } message: { Text("İlerlemen hesabında kalır, yeniden girince geri gelir.") }
                        Button("Hesabı sil", role: .destructive) { silSor = true }.accessibilityIdentifier("hesapSil")
                            .confirmationDialog("Hesabın kalıcı olarak silinsin mi?", isPresented: $silSor, titleVisibility: .visible) {
                                Button("Hesabı ve ilerlemeyi sil", role: .destructive) { calistir { try await hesap.sil(depo, odalar) } }
                            } message: { Text("Kullanıcı adın, ilerlemen ve odaların silinir, geri getirilemez. Saklamak istersen önce yedek al.") }
                    } header: { Text("Hesap") } footer: { Text(hesap.esitDurumu) }
                    .disabled(bekle)
                    Section("Hakkında") {
                        LabeledContent("Sürüm", value: surum)
                        LabeledContent("Kart sayısı", value: "\(depo.dersler.reduce(0) { $0 + depo.kartSayisi($1.kod) })")
                    }
                }
                .listRowBackground(Color.kart)
                .listRowSeparatorTint(.cizgi)
            }
            .scrollContentBackground(.hidden)
            .background(Color.arka)
            .anaSayfa("Ayarlar")
        }
        .alert("Son ilerlemen gönderilemedi", isPresented: $zorlaSor) {
            Button("Yine de çık", role: .destructive) { cik(zorla: true) }
            Button("Vazgeç", role: .cancel) {}
        } message: { Text("İnternet yokken çıkarsan henüz eşitlenmeyen cevapların kaybolur.") }
        .onChange(of: odaBildirimi) {
            Task {
                guard odaBildirimi else { return await Bildirim.adresBildir(nil) }
                if await Bildirim.izinIste() { await Bildirim.kaydol(sor: false) } else {
                    odaBildirimi = false
                    depo.uyari = "Bildirim izni kapalı. iPhone'da Ayarlar → Bildirimler → TUS yolundan açabilirsin."
                }
            }
        }
        .onChange(of: sonGorulme) { Task { await odalar.bildir(depo) } }
        .onChange(of: hatirlatma) { Task { await kur() } }
        .onChange(of: dakika) { Task { await kur() } }
        .fileExporter(isPresented: $disari, document: YedekDosyasi(yedek: Yedek(ilerleme: depo.ilerleme, calisma: depo.calisma)),
                      contentType: .json, defaultFilename: "tus-ilerleme-\(depo.bugun)") { r in
            if case .failure(let e) = r { depo.uyari = e.localizedDescription }
        }
        .fileImporter(isPresented: $iceri, allowedContentTypes: [.json]) { r in
            if case .success(let u) = r { gelen = depo.yedekOku(u) }
        }
        // Sayfaya bağlı confirmationDialog iOS 26'da ortada balon olur; o yüzden alert
        .alert("Telefondaki ilerlemenin yerine geçsin mi?",
               isPresented: Binding(get: { gelen != nil }, set: { if !$0 { gelen = nil } }), presenting: gelen) { g in
            Button("Vazgeç", role: .cancel) {}
            Button("Yükle", role: .destructive) { depo.koy(g) }
        } message: { g in
            Text("Yedekte \(g.ilerleme.kartlar.count) kart var. Telefonda şu an \(depo.ilerleme.kartlar.count) kart kayıtlı.")
        }
    }

    private func cik(zorla: Bool) {
        calistir {
            do { try await hesap.cikis(depo, odalar, zorla: zorla) } catch { zorlaSor = true }
        }
    }

    private func calistir(_ f: @escaping () async throws -> Void) {
        bekle = true
        Task {
            do { try await f() } catch { depo.uyari = error.localizedDescription }
            bekle = false
        }
    }

    private var surum: String {
        let i = Bundle.main.infoDictionary
        return "\(i?["CFBundleShortVersionString"] ?? "") (\(i?["CFBundleVersion"] ?? ""))"
    }

    private var saat: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: dakika / 60, minute: dakika % 60, second: 0, of: Date()) ?? Date()
        } set: {
            let p = Calendar.current.dateComponents([.hour, .minute], from: $0)
            dakika = (p.hour ?? 20) * 60 + (p.minute ?? 0)
        }
    }

    private func kur() async {
        do {
            if hatirlatma, !(await Bildirim.izinIste()) {
                hatirlatma = false
                depo.uyari = "Bildirim izni kapalı. iPhone'da Ayarlar → Bildirimler → TUS yolundan açabilirsin."
            }
            try await Bildirim.gunlukKur(dakika: hatirlatma ? dakika : nil)
        } catch {
            hatirlatma = false
            depo.uyari = "Hatırlatma kurulamadı: \(error.localizedDescription)"
        }
    }
}

private struct YedekDosyasi: FileDocument {
    static let readableContentTypes = [UTType.json]
    var yedek: Yedek

    init(yedek: Yedek) { self.yedek = yedek }
    init(configuration: ReadConfiguration) throws {
        yedek = try Yedek.coz(configuration.file.regularFileContents ?? Data())
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try yedek.veri())
    }
}
