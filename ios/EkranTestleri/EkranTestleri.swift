import XCTest

/// Uygulamayı simülatörde gezer ve her ekranın görüntüsünü alır
final class EkranTestleri: XCTestCase {
    private let app = XCUIApplication()

    private func cek(_ ad: String) {
        let e = XCTAttachment(screenshot: app.screenshot())
        e.name = ad
        e.lifetime = .keepAlways
        add(e)
    }

    /// Uygulamanın dışı dahil bütün ekran
    private func ekran(_ ad: String) {
        let e = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        e.name = ad
        e.lifetime = .keepAlways
        add(e)
    }

    private func bas(_ id: String) {
        let b = app.buttons[id].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 10), id)
        b.tap()
    }

    /// Uygulamayı geçici sunucuyla açar, giriş yapılmamışsa yapar
    private func ac() {
        app.launchEnvironment["SUNUCU"] = "http://127.0.0.1:4100"
        app.launch()
        let mail = app.textFields["mailAlani"], ana = app.buttons["bugunBasla"]
        for _ in 0..<60 where !mail.exists && !ana.exists { sleep(1) }
        if mail.exists { giris("deneme@ornek.com", ad: "deneme_1") }
        XCTAssertTrue(ana.waitForExistence(timeout: 20))
    }

    private func giris(_ mail: String, ad: String, cekim: Bool = false) {
        if cekim { cek("18-giris-mail") }
        yaz("mailAlani", mail)
        bas("kodGonder")
        XCTAssertTrue(app.textFields["kodAlani"].waitForExistence(timeout: 15))
        if cekim {
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3), "kod ekranında klavye açılmadı")
            cek("19-giris-kod")
            yaz("kodAlani", "987")
            cek("19-giris-kod-yarim")
            yaz("kodAlani", "654")
            XCTAssertTrue(app.staticTexts["Kod yanlış"].waitForExistence(timeout: 10))
            cek("19-giris-kod-yanlis")
        }
        yaz("kodAlani", "123456")
        let alan = app.textFields["adAlani"], ana = app.buttons["bugunBasla"], avatar = app.buttons["avatarDevam"]
        for _ in 0..<20 where !avatar.exists && !ana.exists { sleep(1) }
        if avatar.exists {
            bas("avatar-panda")
            sleep(1)
            if cekim { cek("36-giris-avatar") }
            bas("avatarDevam")
            if cekim {
                yaz("adAlani", "admin") // yasak ad hep alınmış sayılır
                adBekle("Alınmış")
                XCTAssertFalse(app.buttons["adDevam"].isEnabled)
                cek("20-giris-ad-alinmis")
                alan.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5))
            }
            yaz("adAlani", ad)
            adBekle("Uygun")
            if cekim { cek("20-giris-ad") }
            bas("adDevam")
        }
        XCTAssertTrue(ana.waitForExistence(timeout: 20))
        for _ in 0..<5 where app.keyboards.count > 0 { sleep(1) }
        XCTAssertEqual(app.keyboards.count, 0, "girişten sonra klavye açık kaldı")
    }

    private func adBekle(_ ad: String) {
        let i = app.images.matching(NSPredicate(format: "identifier == 'adDurumu' AND label == %@", ad)).firstMatch
        XCTAssertTrue(i.waitForExistence(timeout: 10), "ad durumu \(ad) olmadı")
    }

    private func ayarBas(_ id: String, onay: String) {
        sekme("Ayarlar")
        for _ in 0..<4 where !(app.buttons[id].exists && app.buttons[id].isHittable) { app.swipeUp() }
        bas(id)
        let b = app.buttons[onay].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 5), onay)
        b.tap()
        XCTAssertTrue(app.textFields["mailAlani"].waitForExistence(timeout: 30))
    }

    /// Çıkıp girince ilerleme hesaptan geri gelir; hesap silinince yeni hesap boş başlar
    func testHesap() {
        continueAfterFailure = false
        ac()
        bas("bugunBasla")
        XCTAssertTrue(app.buttons["bilemedim"].waitForExistence(timeout: 10))
        if app.buttons["sik-A"].exists { app.buttons["sik-A"].tap() } else {
            for _ in 0..<8 where !app.buttons["bilemedim"].isEnabled { app.buttons["cevap-0"].tap() }
        }
        bas("pin")
        bas("bilemedim")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        sekme("Ayarlar")
        let ozet = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'kart çalışıldı'")).firstMatch
        XCTAssertTrue(ozet.waitForExistence(timeout: 10))
        let onceki = ozet.label
        XCTAssertFalse(onceki.hasPrefix("0 kart"), onceki)
        cek("21-ayarlar-hesap")

        ayarBas("cikis", onay: "Çık")
        giris("deneme@ornek.com", ad: "olmamali", cekim: true)
        sekme("Ayarlar")
        let geldi = app.staticTexts.matching(NSPredicate(format: "label == %@", onceki)).firstMatch
        XCTAssertTrue(geldi.waitForExistence(timeout: 15), "ilerleme geri gelmedi: \(onceki)")
        sekme("Profil")
        XCTAssertEqual(app.staticTexts["profilAdi"].label, "deneme_1")
        cek("22-profil-hesap")

        ayarBas("hesapSil", onay: "Hesabı ve ilerlemeyi sil")
        giris("yeni@ornek.com", ad: "deneme_2", cekim: true)
        sekme("Ayarlar")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '0 kart çalışıldı'")).firstMatch.waitForExistence(timeout: 10))
    }

    /// Yan menü: butonla ve çekerek açılır, kart satırında çekmek dersi açmaz
    func testMenu() {
        continueAfterFailure = false
        ac()
        bas("menuAc")
        let ayar = app.buttons["menu-Ayarlar"]
        XCTAssertTrue(ayar.waitForExistence(timeout: 5))
        sleep(1)
        cek("25-menu")
        ayar.tap()
        XCTAssertTrue(app.buttons["Yedek al"].waitForExistence(timeout: 5))
        sekme("Kartlar")
        let satir = app.buttons["ders-AN"]
        XCTAssertTrue(satir.waitForExistence(timeout: 5))
        satir.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: satir.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        XCTAssertTrue(ayar.waitForExistence(timeout: 5), "çekince menü açılmadı")
        XCTAssertFalse(app.staticTexts["Üniteler"].exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertTrue(satir.waitForExistence(timeout: 5))
        app.swipeUp()
        app.swipeDown()
        satir.tap()
        XCTAssertTrue(app.staticTexts["Üniteler"].waitForExistence(timeout: 5))
        sekme("Kartlar")
        XCTAssertTrue(app.buttons["bugunBasla"].waitForExistence(timeout: 5), "sekmeye yeniden basınca başa dönmedi")
    }

    /// Kartı atmak: kapalı kart gitmez, açılınca sola Bildim, sağa Bilemedim
    func testKaydirma() {
        continueAfterFailure = false
        ac()
        bas("bugunBasla")
        XCTAssertTrue(app.staticTexts["1 / 20"].waitForExistence(timeout: 10))
        kaydir(0.8, 0.1)
        kaydir(0.2, 0.95)
        XCTAssertTrue(app.staticTexts["1 / 20"].exists, "cevap açılmadan kart gitti")
        cevabiAc()
        kaydir(0.6, 0.5)
        XCTAssertTrue(app.staticTexts["1 / 20"].exists, "az çekince kart geri dönmedi")
        kaydir(0.2, 0.95)
        XCTAssertTrue(app.staticTexts["2 / 20"].waitForExistence(timeout: 5), "sağa atınca gitmedi")
        for n in 2...12 {
            cevabiAc()
            let olur = app.buttons["bildim"].isEnabled
            kaydir(0.8, 0.1)
            if olur {
                XCTAssertTrue(app.staticTexts["\(n + 1) / 20"].waitForExistence(timeout: 5), "sola atınca gitmedi")
                bas("geriAl")
                XCTAssertTrue(app.staticTexts["\(n) / 20"].waitForExistence(timeout: 5))
                XCTAssertTrue(app.buttons["bildim"].frame.midX < app.buttons["bilemedim"].frame.midX, "Bildim solda değil")
                bas("bildim")
                XCTAssertTrue(app.staticTexts["\(n + 1) / 20"].waitForExistence(timeout: 5))
                app.navigationBars.buttons.element(boundBy: 0).tap()
                XCTAssertTrue(app.buttons["bugunBasla"].waitForExistence(timeout: 5))
                app.terminate()
                for (ad, x) in [("26-saga", "120"), ("27-sola", "-120")] {
                    app.launchEnvironment["KAYMA"] = x
                    ac()
                    bas("bugunBasla")
                    XCTAssertTrue(app.staticTexts["sayac"].waitForExistence(timeout: 10))
                    cek(ad)
                    app.terminate()
                }
                return
            }
            XCTAssertTrue(app.staticTexts["\(n) / 20"].exists, "yanlış şık Bildim sayıldı")
            bas("bilemedim")
            XCTAssertTrue(app.staticTexts["\(n + 1) / 20"].waitForExistence(timeout: 5))
        }
        XCTFail("Bildim denebilecek kart gelmedi")
    }

    private func cevabiAc() {
        if app.buttons["sik-A"].exists { app.buttons["sik-A"].tap() } else {
            for _ in 0..<8 where !app.buttons["bilemedim"].isEnabled { app.buttons["cevap-0"].tap() }
        }
    }

    private func kaydir(_ a: CGFloat, _ b: CGFloat, hiz: XCUIGestureVelocity = 400) {
        app.coordinate(withNormalizedOffset: CGVector(dx: a, dy: 0.7))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: b, dy: 0.7)), withVelocity: hiz, thenHoldForDuration: 0.1)
        sleep(1)
    }

    /// Sayfalar arasında kaydırma: sırayla ilerler, geri gelir, az çekince yerinde kalır, alt sayfada çalışmaz
    func testSayfaKaydirma() {
        continueAfterFailure = false
        ac()
        let sira = ["Kartlar", "Sayaç", "Odalar", "Profil", "Ayarlar"]
        func secili(_ ad: String) { XCTAssertTrue(app.buttons["sekme-\(ad)"].firstMatch.isSelected, "\(ad) seçili değil") }
        secili("Kartlar")
        kaydir(0.6, 0.45, hiz: 100) // yavaş ve az: yerine döner
        secili("Kartlar")
        for ad in sira.dropFirst() { kaydir(0.85, 0.15); secili(ad); cek("28-kaydir-\(ad)") }
        kaydir(0.85, 0.15)
        secili("Ayarlar")
        XCTAssertTrue(app.buttons["Yedek al"].isHittable)
        for ad in sira.dropLast().reversed() { kaydir(0.15, 0.85); secili(ad) }
        XCTAssertTrue(app.buttons["bugunBasla"].isHittable)
        XCTAssertFalse(app.staticTexts["Üniteler"].exists, "kaydırırken ders açıldı")
        bas("sekme-Profil")
        sleep(1)
        XCTAssertTrue(app.staticTexts["profilAdi"].isHittable)
        bas("sekme-Kartlar")
        sleep(1)
        bas("ders-BK")
        XCTAssertTrue(app.staticTexts["Üniteler"].waitForExistence(timeout: 5))
        kaydir(0.85, 0.15)
        secili("Kartlar")
        XCTAssertTrue(app.staticTexts["Üniteler"].exists)
        // Sistem çubuğu: açık sekmeye basınca başa döner, sürükleyince parmağın altındaki açılır
        bas("sekme-Kartlar")
        XCTAssertTrue(app.buttons["bugunBasla"].waitForExistence(timeout: 5), "açık sekmeye basınca başa dönmedi")
        app.buttons["sekme-Kartlar"].firstMatch.press(forDuration: 0.5, thenDragTo: app.buttons["sekme-Profil"].firstMatch, withVelocity: 300, thenHoldForDuration: 0.3)
        sleep(1)
        cek("65-sistem-surukle")
        // Çubuk Ayarlar'dan değişir
        bas("sekme-Ayarlar")
        app.segmentedControls["cubukTuru"].buttons["Özel"].tap()
        sleep(1)
        cek("66-cubuk-ozel")
        bas("sekme-Profil")
        XCTAssertTrue(app.staticTexts["profilAdi"].waitForExistence(timeout: 5))
        bas("sekme-Ayarlar")
        app.segmentedControls["cubukTuru"].buttons["Standart"].tap()
        sleep(1)
        secili("Ayarlar")
        app.terminate()
        app.launchArguments = ["-tema", "koyu"]
        ac()
        sleep(1)
        cek("67-sistem-koyu")
        bas("bugunBasla")
        XCTAssertTrue(app.staticTexts["1 / 20"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["sekme-Kartlar"].exists, "kart çalışırken çubuk duruyor")
    }

    /// Alt çubukta basılı tutup sürüklemek parmağın altındaki sekmeyi açar
    func testCubukSurukle() {
        continueAfterFailure = false
        app.launchArguments = ["-cubuk", "ozel"]
        ac()
        func surukle(_ a: String, _ b: String) {
            app.buttons["sekme-\(a)"].press(forDuration: 0.5, thenDragTo: app.buttons["sekme-\(b)"], withVelocity: 300, thenHoldForDuration: 0.3)
            sleep(1)
        }
        surukle("Kartlar", "Profil")
        XCTAssertTrue(app.buttons["sekme-Profil"].isSelected)
        XCTAssertTrue(app.staticTexts["profilAdi"].isHittable)
        cek("32-profil")
        surukle("Profil", "Sayaç")
        XCTAssertTrue(app.buttons["sekme-Sayaç"].isSelected)
        surukle("Sayaç", "Kartlar")
        XCTAssertTrue(app.buttons["bugunBasla"].isHittable, "çubukta çekmek menüyü açtı")
        bas("sekme-Profil")
        bas("profilDuzenle")
        sleep(1)
        XCTAssertFalse(app.images["adDurumu"].exists, "ad değişmeden sonuç gösterildi")
        bas("avatar-kan")
        bas("profilVazgec")
        bas("profilDuzenle")
        XCTAssertTrue(app.buttons["avatar-kan"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["avatar-kan"].isSelected, "Vazgeç avatarı kaydetti")
        bas("avatar-enjektor")
        sleep(1)
        cek("33-profil-duzenle")
        yaz("adAlani", "x")
        adBekle("Uygun")
        app.textFields["adAlani"].typeText(XCUIKeyboardKey.delete.rawValue)
        sleep(1)
        XCTAssertFalse(app.images["adDurumu"].exists)
        bas("profilBitti")
        sleep(1)
        cek("34-profil-yeni")
        app.terminate()
        for (i, (m, tema)) in [("0.3", "acik"), ("0.43", "acik"), ("0.3", "koyu"), ("0.43", "koyu")].enumerated() {
            app.launchEnvironment["MERCEK"] = m
            app.launchArguments = ["-tema", tema, "-cubuk", "ozel"]
            ac()
            sleep(3)
            cek("35-mercek-\(i)")
            app.terminate()
        }
    }

    func testGezinti() {
        continueAfterFailure = false
        ac()
        sekme("Ayarlar")
        app.buttons["Koyu"].tap()
        sekme("Kartlar")
        cek("1-ana")

        bas("bugunBasla")
        XCTAssertTrue(app.staticTexts["sayac"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["sayac"].label, "1 / 20")
        cek("2-kart-kapali")
        XCTAssertFalse(app.buttons["bilemedim"].isEnabled)

        var acikGoruldu = false, sikliGoruldu = false
        for n in 1...20 {
            let sikli = app.buttons["sik-A"].exists
            if sikli { app.buttons["sik-A"].tap() } else {
                for _ in 0..<8 where !app.buttons["bilemedim"].isEnabled { app.buttons["cevap-0"].tap() }
            }
            XCTAssertTrue(app.buttons["bilemedim"].isEnabled)
            if sikli, !sikliGoruldu { cek("4-sikli-acik"); sikliGoruldu = true }
            if !sikli, !acikGoruldu { cek("3-kart-acik"); acikGoruldu = true }
            if n == 1 {
                bas("bilemedim")
                XCTAssertTrue(app.staticTexts["2 / 20"].waitForExistence(timeout: 5))
                bas("geriAl")
                XCTAssertTrue(app.staticTexts["1 / 20"].waitForExistence(timeout: 5))
                bas("pin")
            }
            if acikGoruldu && sikliGoruldu { break }
            bas("bilemedim")
            XCTAssertTrue(app.staticTexts["\(n + 1) / 20"].waitForExistence(timeout: 5))
        }
        app.navigationBars.buttons.element(boundBy: 0).tap()

        bas("ders-BK")
        XCTAssertTrue(app.staticTexts["Üniteler"].waitForExistence(timeout: 10))
        cek("5-ders")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        sekme("Ayarlar")
        XCTAssertTrue(app.buttons["Yedek al"].waitForExistence(timeout: 10))
        cek("6-ayarlar")
        for (ad, no) in [("Sayaç", 15), ("Odalar", 16), ("Profil", 17)] { sekme(ad); cek("\(no)-koyu") }
    }

    private func sekme(_ ad: String) {
        let b = app.buttons["sekme-\(ad)"].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 10), ad)
        b.tap()
    }

    /// Açık temada sayaç, profil ve sunucuda bir oda: kurar, çalışır görünür, ayrılınca oda silinir
    /// Oturum geçmişi: net süre, saat aralığı, mola; duraklatılan sayaç tek oturum olur
    func testOturumlar() {
        continueAfterFailure = false
        app.launchEnvironment["ORNEK_OTURUM"] = "1"
        ac()
        sekme("Sayaç")
        bas("sayacBasla")
        sleep(3)
        bas("sayacDur")
        sleep(3)
        bas("sayacDur")
        sleep(3)
        app.swipeUp()
        cek("29-oturum-suruyor")
        XCTAssertTrue(app.staticTexts["Sürüyor"].exists || app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sürüyor'")).firstMatch.exists)
        app.swipeDown()
        bas("sayacBitir")
        XCTAssertTrue(app.buttons["sayacBasla"].waitForExistence(timeout: 5))
        let gun = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'gun-' AND value == 'Kapalı'")).firstMatch
        for _ in 0..<4 where !(gun.exists && gun.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS '15.43–19.26'")).firstMatch.exists, "geçmiş gün açık geldi")
        cek("30-gunler-kapali")
        gun.tap()
        sleep(1)
        let ornek = app.buttons.matching(NSPredicate(format: "label CONTAINS '15.43–19.26 · 20 dakika mola' AND label CONTAINS '3 saat 23 dakika'")).firstMatch
        for _ in 0..<4 where !ornek.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(ornek.isHittable, "örnek oturum yok")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS '10.34–11.54 · 13 dakika mola' AND label CONTAINS '1 saat 7 dakika'")).firstMatch.exists)
        ornek.tap()
        sleep(1)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '17.00–17.20'")).firstMatch.exists, "mola ayrıntısı açılmadı")
        cek("30-oturumlar")
        app.swipeUp()
        cek("31-oturumlar-alt")
    }

    /// Sunucuya hesapsız eski sürüm gibi istek atar: başkalarının odaları
    @discardableResult
    private func oda(_ is: String, _ veri: [String: Any]) -> [String: Any] { sunucu("oda/\(`is`)", veri) }

    private func sunucu(_ yol: String, _ veri: [String: Any]) -> [String: Any] {
        var r = URLRequest(url: URL(string: "http://127.0.0.1:4100/api/\(yol)")!)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "content-type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: veri)
        var y: [String: Any] = [:]
        let bitti = expectation(description: "oda")
        URLSession.shared.dataTask(with: r) { d, _, _ in
            y = d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
            bitti.fulfill()
        }.resume()
        wait(for: [bitti], timeout: 10)
        return y
    }

    /// Keşfet, arama, açık odaya katılma ve şampiyonlar
    func testOdalar() {
        continueAfterFailure = false
        let gun = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: Date()) }()
        func kisi(_ n: Int, _ ad: String, _ avatar: String, _ dk: Int, _ ders: String? = nil) -> [String: Any] {
            var u: [String: Any] = ["ad": ad, "avatar": avatar, "gun": gun, "bugunSn": dk * 60, "haftaSn": dk * 200, "aySn": dk * 500, "acik": true]
            if let ders { u["ders"] = ders; u["baslangic"] = Int(Date().timeIntervalSince1970) - 600 }
            return ["cihaz": String(repeating: "\(n)", count: 36), "uye": u]
        }
        let ada = kisi(1, "dr_ada", "baykus", 95, "Anatomi"), can = kisi(2, "can", "kurbaga", 140), ece = kisi(3, "ece_k", "kalp", 40, "Patoloji"), efe = kisi(4, "efe", "noron", 20)
        func kur(_ k: [String: Any], _ ad: String, _ aciklama: String, _ girenler: [[String: Any]]) {
            let kod = oda("kur", k.merging(["ad": ad, "aciklama": aciklama, "herkese": true]) { a, _ in a })["kod"] as? String
            XCTAssertNotNil(kod)
            for g in girenler { oda("katil", g.merging(["kod": kod ?? ""]) { a, _ in a }) }
        }
        kur(ada, "Mart TUS 70+", "Her sabah 7'de masa başındayız", [can, ece, efe])
        // Hesabı olan bir üye: profili açılabilir
        _ = sunucu("hesap/kod", ["mail": "ece@ornek.com"])
        let jeton = sunucu("hesap/giris", ["mail": "ece@ornek.com", "kod": "123456"])["jeton"] as? String ?? ""
        _ = sunucu("hesap/ad", ["jeton": jeton, "ad": "dr_ece"])
        _ = sunucu("hesap/avatar", ["jeton": jeton, "avatar": "kalp"])
        let mk = ((oda("kesfet", ada)["liste"] as? [[String: Any]])?.first { $0["ad"] as? String == "Mart TUS 70+" })?["kod"] as? String ?? ""
        oda("katil", ["jeton": jeton, "kod": mk, "uye": ["avatar": "kalp", "gun": gun, "bugunSn": 5400, "haftaSn": 30000, "aySn": 90000, "acik": true,
                                                      "ders": "Dahiliye", "baslangic": Int(Date().timeIntervalSince1970) - 600] as [String: Any]])
        kur(can, "Gece kuşları", "22.00'den sonra çalışanlar", [ada])
        kur(efe, "Dahiliye kampı", "", [])

        ac()
        sekme("Odalar")
        // Önceki test hesabı bir odaya soktuysa sayfa Odalarım ile açılır
        bas("bolum-Keşfet")
        let mart = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Mart TUS 70+'")).firstMatch
        let kamp = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Dahiliye kampı'")).firstMatch
        XCTAssertTrue(mart.waitForExistence(timeout: 20))
        sleep(1)
        cek("37-kesfet")
        yaz("odaAra", "sabah")
        for _ in 0..<10 where kamp.exists { sleep(1) }
        XCTAssertTrue(mart.exists && !kamp.exists, "arama süzmedi")
        cek("38-kesfet-arama")
        mart.tap()
        XCTAssertTrue(app.buttons["acikOdaKatil"].waitForExistence(timeout: 5))
        sleep(1)
        cek("39-oda-onizleme")
        bas("acikOdaKatil")
        XCTAssertTrue(app.staticTexts["odaKodu"].waitForExistence(timeout: 20), "katılınca oda açılmadı")
        sleep(1)
        // İsme dokununca profil açılır
        bas("uye-dr_ece")
        bas("kisiEkle")
        XCTAssertTrue(app.buttons["kisiGeriCek"].waitForExistence(timeout: 10), "istek gitmedi")
        XCTAssertTrue(app.staticTexts["kisiDurumu"].label.contains("Dahiliye"), "ne çalıştığı görünmüyor")
        sleep(1)
        cek("59-kisi-profili")
        bas("kisiBitti")
        XCTAssertEqual(app.buttons["zil"].label, "Oda bildirimleri kapalı", "açık odada zil kapalı başlamalı")
        bas("zil")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == 'Oda bildirimleri açık'")).firstMatch.waitForExistence(timeout: 5), "zil açılmadı")
        bas("alkis-can")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == 'can alkışlandı'")).firstMatch.waitForExistence(timeout: 5), "alkış gitmedi")
        sleep(1)
        cek("40-oda")
        app.buttons["Bu ay"].tap()
        sleep(1)
        cek("41-oda-ay")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(mart.waitForExistence(timeout: 5))
        cek("42-odalarim")
        bas("bolum-Şampiyonlar")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'dr_ada'")).firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        cek("43-sampiyonlar")
        bas("bolum-Keşfet")
        bas("odaKur")
        yaz("odaMetni", "Benim odam")
        cek("44-oda-kur")
    }

    /// İnternetsiz: çubuk görünür, kartlar çalışır, odalar kapanır; bağlanınca çubuk gider. Sonra yavaş bağlantıda gri yer tutucular
    func testInternetsiz() {
        continueAfterFailure = false
        ac()
        app.terminate()
        app.launchEnvironment["KOPUK"] = "45"
        app.launch()
        XCTAssertTrue(app.buttons["bugunBasla"].waitForExistence(timeout: 30))
        let cubuk = app.descendants(matching: .any)["baglantiCubugu"].firstMatch
        XCTAssertTrue(cubuk.waitForExistence(timeout: 5), "internetsiz çubuğu yok")
        cek("52-internetsiz-ana")
        sekme("Odalar")
        XCTAssertTrue(app.buttons["Kartlara git"].waitForExistence(timeout: 5))
        sleep(1)
        cek("53-internetsiz-odalar")
        app.buttons["Kartlara git"].tap()
        bas("bugunBasla")
        XCTAssertTrue(app.buttons["bilemedim"].waitForExistence(timeout: 10))
        cevabiAc()
        cek("54-internetsiz-kart")
        bas("bilemedim")
        XCTAssertTrue(app.staticTexts["2 / 20"].waitForExistence(timeout: 5), "internetsiz kart geçmedi")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Yeniden bağlandın'")).firstMatch.waitForExistence(timeout: 60), "bağlanınca haber vermedi")
        sleep(1)
        cek("55-baglandi")
        for _ in 0..<20 where cubuk.exists { sleep(1) }
        XCTAssertFalse(cubuk.exists, "çubuk kalkmadı")

        app.terminate()
        app.launchEnvironment["KOPUK"] = nil
        app.launchEnvironment["YAVAS"] = "6"
        app.launch()
        sekme("Odalar")
        let iskelet = app.descendants(matching: .any)["iskelet"].firstMatch
        XCTAssertTrue(iskelet.waitForExistence(timeout: 5), "yer tutucu yok")
        sleep(1)
        cek("56-iskelet-kesfet")
        bas("bolum-Şampiyonlar")
        sleep(1)
        cek("57-iskelet-kursu")
        for _ in 0..<40 where iskelet.exists { sleep(1) }
        XCTAssertFalse(iskelet.exists, "yer tutucu içerik gelince kalkmadı")
    }

    /// Şifreli oda, arkadaşlık ve davet: karşı taraf sunucuya doğrudan konuşan ikinci bir hesaptır
    func testArkadas() {
        continueAfterFailure = false
        ac()
        _ = sunucu("hesap/kod", ["mail": "ada@ornek.com"])
        let jeton = sunucu("hesap/giris", ["mail": "ada@ornek.com", "kod": "123456"])["jeton"] as? String ?? ""
        _ = sunucu("hesap/ad", ["jeton": jeton, "ad": "dr_ada"])
        _ = sunucu("hesap/avatar", ["jeton": jeton, "avatar": "baykus"])
        let uye: [String: Any] = ["gun": "2026-12-24", "bugunSn": 0, "avatar": "baykus"]
        let kilitli = oda("kur", ["jeton": jeton, "ad": "Kilitli oda", "sifre": "tus2027", "uye": uye])["kod"] as? String ?? ""
        let davetli = oda("kur", ["jeton": jeton, "ad": "Davetli oda", "sifre": "tus2027", "uye": uye])["kod"] as? String ?? ""
        XCTAssertFalse(kilitli.isEmpty || davetli.isEmpty)
        _ = sunucu("arkadas/ekle", ["jeton": jeton, "ad": "deneme_1"])

        // Listeden şifreyle girilir
        sekme("Odalar")
        let satir = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Kilitli oda'")).firstMatch
        XCTAssertTrue(satir.waitForExistence(timeout: 20))
        sleep(1)
        cek("45-kesfet-kilitli")
        satir.tap()
        yaz("odaSifre", "yanlis1")
        bas("acikOdaKatil")
        XCTAssertTrue(app.staticTexts["Şifre yanlış"].waitForExistence(timeout: 10))
        cek("46-sifre-yanlis")
        app.textFields["odaSifre"].typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 7) + "tus2027")
        bas("acikOdaKatil")
        XCTAssertTrue(app.staticTexts["odaKodu"].waitForExistence(timeout: 20), "doğru şifreyle girilmedi")
        // Sohbet: gelen mesaj okunur, bedava hakla yazılır, ikinci mesaj için çalışmak gerekir
        XCTAssertNotNil(oda("mesaj", ["jeton": jeton, "kod": kilitli, "metin": "Hoş geldin, akşam 8'de başlıyoruz"])["hak"])
        bas("sohbet")
        XCTAssertTrue(app.staticTexts["Hoş geldin, akşam 8'de başlıyoruz"].waitForExistence(timeout: 10), "gelen mesaj görünmedi")
        cek("60-sohbet")
        yaz("mesajMetni", "Geldim, anatomiyle basliyorum")
        bas("mesajGonder")
        XCTAssertTrue(app.staticTexts["Geldim, anatomiyle basliyorum"].waitForExistence(timeout: 10), "mesaj gitmedi")
        for _ in 0..<10 where app.textFields["mesajMetni"].isEnabled { sleep(1) }
        XCTAssertFalse(app.textFields["mesajMetni"].isEnabled, "hak bitince yazılabiliyor")
        sleep(1)
        cek("61-sohbet-hak-bitti")
        bas("sohbetBitti")
        XCTAssertTrue(app.staticTexts["odaKodu"].waitForExistence(timeout: 5))
        sleep(1)
        cek("62-oda-sohbetli")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Gelen istek Profil sayfasında kabul edilir
        sekme("Profil")
        sleep(1)
        cek("63-profil-istek-var")
        bas("bolum-Arkadaşlar")
        XCTAssertTrue(app.buttons["kabul-dr_ada"].waitForExistence(timeout: 10))
        sleep(1)
        cek("47-istek")
        bas("kabul-dr_ada")
        XCTAssertTrue(app.staticTexts["Arkadaşların"].waitForExistence(timeout: 10))
        yaz("arkadasAdi", "yok_boyle")
        bas("arkadasEkle")
        XCTAssertTrue(app.staticTexts["Bu adda biri yok"].waitForExistence(timeout: 10))
        cek("48-arkadaslar")
        // Arkadaşın profili
        bas("kisi-dr_ada")
        XCTAssertTrue(app.buttons["kisiCikar"].waitForExistence(timeout: 10), "arkadaş profili açılmadı")
        sleep(1)
        cek("58-arkadas-profili")
        bas("kisiBitti")
        sleep(1)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "profil kapanınca klavye geri geldi")
        sekme("Odalar")

        // Davetle şifresiz girilir
        let ben = (sunucu("arkadas/liste", ["jeton": jeton])["arkadaslar"] as? [[String: Any]])?.first?["id"] as? Int ?? 0
        XCTAssertEqual(oda("davet", ["jeton": jeton, "kod": davetli, "id": ben])["tamam"] as? Bool, true)
        XCTAssertTrue(app.buttons["davetKatil"].waitForExistence(timeout: 40), "davet görünmedi")
        cek("49-davet")
        bas("davetKatil")
        XCTAssertTrue(app.staticTexts["odaKodu"].waitForExistence(timeout: 20), "davetle girilmedi")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Kendi şifreli odasına arkadaşını çağırır
        bas("odaKur")
        yaz("odaMetni", "Bizim oda")
        app.buttons["Şifresi olan"].tap()
        yaz("odaSifre", "abc")
        XCTAssertFalse(app.buttons["odaGonder"].isEnabled, "kısa şifre kabul edildi")
        app.textFields["odaSifre"].typeText("12345")
        cek("50-sifreli-kur")
        bas("odaGonder")
        bas("davetEt")
        bas("davet-dr_ada")
        XCTAssertTrue(app.buttons["Davet edildi"].waitForExistence(timeout: 10))
        cek("51-davet-et")
        XCTAssertEqual((oda("durum", ["jeton": jeton, "uye": uye])["davetler"] as? [[String: Any]])?.first?["ad"] as? String, "Bizim oda")
    }

    func testSayacOdaProfil() {
        continueAfterFailure = false
        ac()
        sekme("Ayarlar")
        app.buttons["Açık"].tap()
        cek("7-acik-ayarlar")
        sekme("Kartlar")
        cek("8-acik-ana")
        bas("bugunBasla")
        XCTAssertTrue(app.buttons["bilemedim"].waitForExistence(timeout: 10))
        if app.buttons["sik-A"].exists { app.buttons["sik-A"].tap() } else {
            for _ in 0..<8 where !app.buttons["bilemedim"].isEnabled { app.buttons["cevap-0"].tap() }
        }
        cek("9-acik-kart")
        bas("bilemedim")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        sekme("Odalar")
        cek("10-odalar-bos")
        bas("odaKur")
        yaz("odaMetni", "Test odası")
        bas("odaGonder")
        // Kurulan oda kendiliğinden açılır
        XCTAssertTrue(app.staticTexts["odaKodu"].waitForExistence(timeout: 20))
        let oda = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Test odası'")).firstMatch
        // Kendi odasına yeniden katılamaz
        let kod = app.staticTexts["odaKodu"].label
        app.navigationBars.buttons.element(boundBy: 0).tap()
        bas("odaKatil")
        yaz("odaMetni", kod)
        bas("odaGonder")
        XCTAssertTrue(app.staticTexts["Zaten bu odadasın"].waitForExistence(timeout: 10))
        app.buttons["Vazgeç"].tap()

        addUIInterruptionMonitor(withDescription: "bildirim izni") { u in
            for ad in ["Allow", "İzin Ver"] where u.buttons[ad].exists { u.buttons[ad].tap(); return true }
            return false
        }
        sekme("Sayaç")
        bas("sayacBasla")
        XCTAssertTrue(app.buttons["sayacDur"].waitForExistence(timeout: 5))
        sleep(3)
        app.staticTexts["sure"].tap()
        cek("11-sayac")
        // Dynamic Island: ana ekrana çıkınca küçük, basılı tutunca büyük görünür
        XCUIDevice.shared.press(.home)
        sleep(3)
        ekran("23-ada")
        let yay = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        yay.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.035)).press(forDuration: 1.2)
        sleep(1)
        ekran("24-ada-acik")
        app.activate()
        XCTAssertTrue(app.buttons["sayacDur"].waitForExistence(timeout: 10))
        sekme("Odalar")
        oda.tap()
        XCTAssertTrue(app.staticTexts["odaKodu"].waitForExistence(timeout: 10))
        sleep(2)
        cek("12-oda")
        bas("odadanAyril")
        app.buttons["Ayrıl"].tap()
        XCTAssertTrue(app.buttons["odaKur"].waitForExistence(timeout: 20))
        XCTAssertFalse(oda.exists)

        sekme("Sayaç")
        bas("sayacBitir")
        XCTAssertTrue(app.buttons["sayacBasla"].waitForExistence(timeout: 5))
        cek("13-sayac-bitti")
        sekme("Profil")
        cek("14-profil")
        bas("bolum-Arkadaşlar")
        XCTAssertTrue(app.textFields["arkadasAdi"].waitForExistence(timeout: 5))
        sleep(1)
        cek("64-arkadaslar-bos")
    }

    private func yaz(_ id: String, _ metin: String) {
        let a = app.textFields[id]
        XCTAssertTrue(a.waitForExistence(timeout: 10), id)
        a.tap()
        a.typeText(metin)
    }
}
