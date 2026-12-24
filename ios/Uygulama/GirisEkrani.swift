import AuthenticationServices
import SwiftUI
import TusCekirdek

enum AdDurumu: Equatable {
    case bos, kendi, bakiliyor, uygun, alinmis, baglantiYok

    /// kendi: ad değişmedi, gösterilecek sonuç yok. Bağlantı yoksa engellenmez: düğmeye basınca sunucu yine bakar
    var gecer: Bool { self == .uygun || self == .kendi || self == .baglantiYok }
}

/// Yazarken adın uygunluğuna bakar ve sonucu alanın içinde gösterir
struct KullaniciAdiAlani: View {
    @Environment(HesapDepo.self) private var hesap
    @Binding var ad: String
    @Binding var durum: AdDurumu

    var body: some View {
        HStack(spacing: 10) {
            TextField("kullanici_adi", text: $ad)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.username)
                .accessibilityIdentifier("adAlani")
                .onChange(of: ad) {
                    let t = String(ad.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }.prefix(15))
                    if t != ad { ad = t }
                    // Eski sonuç yeni yazıya ait görünmesin
                    durum = t.count < 3 ? .bos : t == hesap.hesap?.ad ? .kendi : .bakiliyor
                }
            sonuc.frame(minWidth: 24, minHeight: 24, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .kutu(nil, durum == .uygun ? .yesil : durum == .alinmis ? .kirmizi : .kenar)
        .animation(.spring(duration: 0.3, bounce: 0.4), value: durum)
        .sensoryFeedback(trigger: durum) { _, y in y == .alinmis ? .error : nil }
        // Yazmayı bırakınca sorulur; yeni harf gelince önceki soru iptal olur
        .task(id: ad) {
            // Duruma bakılmaz: ad tek seferde dolunca bu iş, yukarıdaki onChange'den önce başlayabiliyor
            let sorulan = ad
            guard sorulan.count >= 3, sorulan != hesap.hesap?.ad else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            do {
                let uygun = try await hesap.adUygun(sorulan)
                if sorulan == ad, !Task.isCancelled { durum = uygun ? .uygun : .alinmis }
            } catch is CancellationError {} catch { if sorulan == ad, !Task.isCancelled { durum = .baglantiYok } }
        }
    }

    @ViewBuilder private var sonuc: some View {
        switch durum {
        case .bos, .kendi: Text("\(ad.count)/15").font(.caption).foregroundStyle(Color.soluk).monospacedDigit()
        case .bakiliyor: ProgressView().controlSize(.small)
        case .uygun: isaret("checkmark.circle.fill", .yesil, "Uygun")
        case .alinmis:
            HStack(spacing: 6) {
                Text("Alınmış").font(.caption.weight(.medium)).foregroundStyle(Color.kirmizi).accessibilityHidden(true)
                isaret("xmark.circle.fill", .kirmizi, "Alınmış")
            }
        case .baglantiYok: isaret("wifi.slash", .soluk, "Bağlantı yok")
        }
    }

    private func isaret(_ resim: String, _ renk: Color, _ ad: String) -> some View {
        Image(systemName: resim).font(.title3).foregroundStyle(renk)
            .transition(.scale(scale: 0.3).combined(with: .opacity))
            .accessibilityLabel(ad)
            .accessibilityIdentifier("adDurumu")
    }
}

/// Altı haneli kod, her rakam ayrı kutuda. Üstte görünmeyen tek alan durur: yapıştırma ve klavyenin kod önerisi altı kutuyu birden doldurur
private struct KodKutulari: View {
    @Binding var kod: String
    var odakta: Bool
    var hatali: Bool
    var yanlis: Int
    var tamam: () -> Void

    var body: some View {
        let rakamlar = Array(kod)
        HStack(spacing: 8) {
            ForEach(0..<6, id: \.self) { i in
                let sirada = odakta && i == min(rakamlar.count, 5)
                ZStack {
                    if i < rakamlar.count {
                        Text(String(rakamlar[i])).font(.title.weight(.semibold)).monospacedDigit()
                            .transition(.scale(scale: 0.4).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 60)
                .kutu(nil, hatali ? .kirmizi : sirada ? .yazi : .yazi.opacity(0.18))
                .scaleEffect(sirada ? 1.05 : 1)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .animation(.spring(duration: 0.28, bounce: 0.45), value: kod)
        .animation(.snappy(duration: 0.2), value: odakta)
        .keyframeAnimator(initialValue: 0.0, trigger: yanlis) { v, x in v.offset(x: x) } keyframes: { _ in
            KeyframeTrack {
                LinearKeyframe(-10, duration: 0.06)
                LinearKeyframe(9, duration: 0.08)
                LinearKeyframe(-6, duration: 0.08)
                SpringKeyframe(0, duration: 0.25)
            }
        }
        .accessibilityHidden(true)
        .overlay {
            // Yazı çok küçük tutulur ki kutulara dokunmak imleci araya değil hep sona koysun
            TextField("", text: $kod)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .font(.system(size: 1))
                .foregroundStyle(.clear)
                .tint(.clear)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .accessibilityLabel("6 haneli kod")
                .accessibilityIdentifier("kodAlani")
                .onChange(of: kod) {
                    let t = String(kod.filter { $0.isASCII && $0.isNumber }.prefix(6))
                    if t != kod { kod = t } else if t.count == 6 { tamam() }
                }
        }
        .sensoryFeedback(.error, trigger: yanlis)
    }
}

struct GirisEkrani: View {
    @Environment(Depo.self) private var depo
    @Environment(HesapDepo.self) private var hesap
    @Environment(OdaDepo.self) private var odalar
    @State private var mail = ""
    @State private var kod = ""
    @State private var ad = ""
    @State private var adDurumu = AdDurumu.bos
    @State private var kodGitti = false
    @AppStorage("avatar") private var avatar = Avatar.ilk
    /// Yeni hesapta önce avatar, sonra kullanıcı adı seçilir
    @State private var avatarTamam = false
    @State private var tekrar = Date.distantPast
    @State private var hata: String?
    @State private var bekle = false
    /// Her reddedilen kodda artar, kutuları sallar
    @State private var yanlis = 0
    @State private var maille = false
    @State private var secenekler: HesapDepo.Secenekler?
    @State private var google = GoogleGirisi()
    /// Apple'a gönderilen isteğin tek kullanımlık anahtarı
    @State private var nonce = Rastgele.metin()
    @Environment(\.colorScheme) private var renk
    private enum Alan { case mail, kod, ad }
    @FocusState private var odak: Alan?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if hesap.hesap != nil { secilenAvatar } else {
                    Maskot(sahne: maille ? .mektup : .selam, en: maille ? 170 : 290)
                        .id(maille)
                        .frame(maxWidth: .infinity)
                        .padding(.top, maille ? 0 : 48)
                }
                if hesap.hesap != nil { if avatarTamam { adAdimi } else { avatarAdimi } } else if kodGitti { kodAdimi } else if maille { mailAdimi } else { ilkAdim }
                if let hata {
                    Text(hata).font(.footnote).foregroundStyle(Color.kirmizi).accessibilityIdentifier("girisHatasi")
                }
            }
            .padding(24)
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.arka)
        .animation(.easeOut(duration: 0.2), value: kodGitti)
        .animation(.snappy(duration: 0.3), value: maille)
        // Google düğmesi yalnızca sunucuda açıksa görünür; internet gelince yeniden sorulur
        .task(id: Ag.ortak.bagli) { if secenekler == nil { secenekler = try? await hesap.secenekler() } }
    }

    /// Avatar adımında büyük önizleme; ad adımında küçülür, dokununca avatara geri döner
    private var secilenAvatar: some View {
        Button { avatarTamam = false } label: {
            Avatar(kod: avatar, boy: avatarTamam ? 88 : 132, zemin: .arka)
                .id(avatar).transition(.scale(scale: 0.7).combined(with: .opacity))
        }
        .buttonStyle(BasincaKucul())
        .disabled(!avatarTamam || bekle)
        .accessibilityLabel("Profil fotoğrafını değiştir")
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
        .animation(.spring(duration: 0.4, bounce: 0.35), value: avatarTamam)
    }

    private func baslik(_ a: String, _ b: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(a).font(.title.bold())
            Text(b).font(.subheadline).foregroundStyle(Color.soluk)
        }
    }

    private func alan(_ a: Alan, _ v: some View) -> some View {
        v.focused($odak, equals: a).padding(.horizontal, 16).frame(minHeight: 52).kutu().onAppear { odak = a }
    }

    // MARK: Adımlar

    private var ilkAdim: some View {
        VStack(spacing: 12) {
            VStack(spacing: 6) {
                Text("TUS'a birlikte çalışalım").font(.title.bold())
                Text("İlerlemen hesabında durur, telefon değiştirsen de kaybolmaz.").font(.subheadline).foregroundStyle(Color.soluk)
            }
            .multilineTextAlignment(.center)
            .padding(.bottom, 14)
            SignInWithAppleButton(.continue) { r in
                nonce = Rastgele.metin()
                r.requestedScopes = [.email]
                r.nonce = Rastgele.ozet(nonce)
            } onCompletion: { apple($0) }
                .signInWithAppleButtonStyle(renk == .dark ? .white : .black)
                .id(renk)
                .frame(height: 52)
                .clipShape(Capsule())
                .accessibilityIdentifier("appleIleGir")
            if let istemci = secenekler?.google {
                yol("Google ile devam et", "googleIleGir") { Image("google").resizable().frame(width: 20, height: 20) } is: {
                    yap {
                        do {
                            let g = try await google.gir(istemci: istemci)
                            try await hesap.kimlikle("google", belge: g.belge, nonce: g.nonce, depo, odalar)
                        } catch is CancellationError {}
                    }
                }
            }
            yol("Mail ile devam et", "mailleGir") { Image(systemName: "envelope.fill").font(.subheadline) } is: { hata = nil; maille = true }
        }
        .disabled(bekle)
        .opacity(bekle ? 0.5 : 1)
        .frame(maxWidth: .infinity)
    }

    private func yol(_ ad: String, _ kimlik: String, @ViewBuilder simge: () -> some View, is islem: @escaping () -> Void) -> some View {
        Button(action: islem) {
            HStack(spacing: 8) {
                simge()
                Text(ad).font(.body.weight(.semibold))
            }
            .foregroundStyle(Color.yazi)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Color.kart, in: Capsule())
            .overlay { Capsule().strokeBorder(Color.yazi.opacity(0.16)) }
            .contentShape(Capsule())
        }
        .buttonStyle(SatirBasinci())
        .accessibilityIdentifier(kimlik)
    }

    private func apple(_ sonuc: Result<ASAuthorization, Error>) {
        switch sonuc {
        case .success(let y):
            guard let k = y.credential as? ASAuthorizationAppleIDCredential, let b = k.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else {
                return hata = "Apple girişi tamamlanamadı, yeniden dene."
            }
            let n = nonce
            yap { try await hesap.kimlikle("apple", belge: b, nonce: n, depo, odalar) }
        case .failure(let e):
            // Vazgeçince mesaj yok
            if (e as? ASAuthorizationError)?.code != .canceled { hata = "Apple girişi açılamadı. iPhone'unda Apple hesabının açık olduğuna bak." }
        }
    }

    private var mailAdimi: some View {
        Group {
            baslik("Mail adresin", "6 haneli bir kod göndereceğiz. Şifre yok. Hesabın yoksa otomatik açılır.")
            alan(.mail, TextField("Mail adresi", text: $mail, prompt: Text(verbatim: "mail@ornek.com"))
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .onSubmit(kodIste)
                .accessibilityIdentifier("mailAlani"))
            Button(bekle ? "Gönderiliyor…" : "Kod gönder", action: kodIste)
                .buttonStyle(AnaDugme())
                .disabled(bekle || !mail.contains("@"))
                .accessibilityIdentifier("kodGonder")
            Button("Diğer giriş yolları") { odak = nil; hata = nil; maille = false }.font(.footnote).disabled(bekle)
        }
    }

    private var kodAdimi: some View {
        Group {
            baslik("Kodu gir", "\(mail) adresine gönderdik. Gelmediyse spam klasörüne bak.")
            KodKutulari(kod: $kod, odakta: odak == .kod, hatali: hata != nil && kod.isEmpty, yanlis: yanlis, tamam: giris)
                .focused($odak, equals: .kod)
                .onAppear { odak = .kod }
            Button(bekle ? "Kontrol ediliyor…" : "Giriş yap", action: giris)
                .buttonStyle(AnaDugme())
                .disabled(bekle || kod.count < 6)
            TimelineView(.periodic(from: .now, by: 1)) { z in
                let kalan = Int(tekrar.timeIntervalSince(z.date).rounded(.up))
                HStack {
                    Button("Maili değiştir") { kodGitti = false; hata = nil; kod = "" }.disabled(bekle)
                    Spacer()
                    Button(kalan > 0 ? "Yeni kod (\(kalan))" : "Yeni kod gönder", action: kodIste).disabled(bekle || kalan > 0)
                }
                .font(.footnote)
            }
        }
    }

    private var avatarAdimi: some View {
        Group {
            baslik("Profil fotoğrafını seç", "Odalarda arkadaşların seni bununla görür. Sonradan değiştirebilirsin.")
            AvatarSecici(secili: $avatar)
            Button("Devam et") { avatarTamam = true }
                .buttonStyle(AnaDugme())
                .accessibilityIdentifier("avatarDevam")
        }
        // Herkes aynı avatarla başlamasın
        .task { if UserDefaults.standard.string(forKey: "avatar") == nil { avatar = Avatar.hepsi.randomElement()?.0 ?? Avatar.ilk } }
    }

    private var adAdimi: some View {
        Group {
            baslik("Kullanıcı adını seç", "3-15 karakter. Harf, rakam ve alt çizgi kullanabilirsin. Sonradan değiştirebilirsin.")
            KullaniciAdiAlani(ad: $ad, durum: $adDurumu)
                .focused($odak, equals: .ad)
                .onAppear { odak = .ad }
            Button("Devam et") {
                yap(klavyeKapat: true) {
                    do { try await hesap.adKoy(ad) } catch let e as SunucuHatasi where e.kod == 409 {
                        adDurumu = .alinmis
                        odak = .ad
                    }
                }
            }
                .buttonStyle(AnaDugme())
                .disabled(bekle || !adDurumu.gecer)
                .accessibilityIdentifier("adDevam")
        }
    }

    // MARK: İşler

    /// Klavye kapanırken ekran değişirse iOS klavyeyi açık bırakıyor; kapanması beklenir
    private func yap(klavyeKapat kapat: Bool = false, _ f: @escaping () async throws -> Void) {
        guard !bekle else { return }
        bekle = true
        hata = nil
        Task {
            if kapat {
                odak = nil
                try? await Task.sleep(for: .milliseconds(450))
            }
            do { try await f() } catch { hata = error.localizedDescription }
            bekle = false
        }
    }

    private func kodIste() {
        mail = mail.trimmingCharacters(in: .whitespacesAndNewlines)
        yap {
            try await hesap.kodIste(mail)
            kod = ""
            tekrar = Date().addingTimeInterval(60)
            kodGitti = true
        }
    }

    private func giris() {
        yap(klavyeKapat: true) {
            do { try await hesap.giris(mail, kod, depo, odalar) } catch { kod = ""; yanlis += 1; odak = .kod; throw error }
        }
    }
}

/// Geniş düğmeler basılınca az küçülür
private struct SatirBasinci: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}
