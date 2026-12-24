import Foundation
import Observation
import TusCekirdek
import UIKit
import UserNotifications

enum Bildirim {
    private static var merkez: UNUserNotificationCenter { .current() }

    static func izinIste() async -> Bool {
        (try? await merkez.requestAuthorization(options: [.alert, .sound])) == true
    }

    static func gunlukKur(dakika: Int?) async throws {
        merkez.removePendingNotificationRequests(withIdentifiers: ["gunluk"])
        guard let dakika else { return }
        let i = UNMutableNotificationContent()
        i.title = "TUS kartları"
        i.body = "Bugünün kartları seni bekliyor."
        i.sound = .default
        let t = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: dakika / 60, minute: dakika % 60), repeats: true)
        try await merkez.add(UNNotificationRequest(identifier: "gunluk", content: i, trigger: t))
    }

    /// Süreli sayaç dolunca haber verir. İzin yoksa sayaç yine çalışır, yalnızca bildirim gelmez
    static func sayacKur(_ sayac: Calisma.Sayac?) {
        merkez.removePendingNotificationRequests(withIdentifiers: ["sayac"])
        guard let hedef = sayac?.hedef, let kalan = sayac?.bitis?.timeIntervalSinceNow, kalan > 1 else { return }
        Task {
            guard await izinIste() else { return }
            let i = UNMutableNotificationContent()
            i.title = "\(hedef) dakika doldu"
            i.body = "Süren kaydedildi. Kısa bir mola ver."
            i.sound = .default
            try? await merkez.add(UNNotificationRequest(identifier: "sayac", content: i,
                                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: kalan, repeats: false)))
        }
    }

    // MARK: Oda bildirimleri (sunucudan gelir, src/telefon.js)

    static var odaAcik: Bool { UserDefaults.standard.object(forKey: "odaBildirimi") as? Bool ?? true }

    private struct Istek: Encodable { var jeton = Anahtarlik.jeton; var belirtec: String?; var kod: String?; var uyeId: String? }
    private struct Bos: Decodable {}

    /// Telefonu Apple'a kaydeder; adres temsilciye gelir. İzin yalnızca bir odası olana sorulur
    @MainActor static func kaydol(sor: Bool) async {
        guard odaAcik, Anahtarlik.jeton != nil else { return }
        #if DEBUG
        // Simülatör testinde izin penceresi ekranı kapatmasın
        if ProcessInfo.processInfo.environment["SUNUCU"] != nil { return }
        #endif
        let durum = await merkez.notificationSettings().authorizationStatus
        if durum == .notDetermined { guard sor, await izinIste() else { return } } else if durum == .denied { return }
        UIApplication.shared.registerForRemoteNotifications()
    }

    @MainActor static func adresBildir(_ veri: Data?) async {
        guard Anahtarlik.jeton != nil else { return }
        _ = try? await Sunucu.gonder("hesap/telefon", Istek(belirtec: veri?.map { String(format: "%02x", $0) }.joined()), Bos.self)
    }

    @MainActor static func alkisla(_ kod: String, _ uyeId: String) async {
        _ = try? await Sunucu.gonder("oda/alkis", Istek(kod: kod, uyeId: uyeId), Bos.self)
    }
}

/// Dokunulan bildirimin açacağı oda
@MainActor @Observable
final class BildirimYolu {
    static let ortak = BildirimYolu()
    var oda: String?
}

final class Temsilci: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let m = UNUserNotificationCenter.current()
        m.delegate = self
        m.setNotificationCategories([UNNotificationCategory(identifier: "esik", actions: [
            UNNotificationAction(identifier: "alkis", title: "Alkışla", options: [], icon: UNNotificationActionIcon(systemImageName: "hands.clap")),
        ], intentIdentifiers: [])])
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { await Bildirim.adresBildir(deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("Bildirim kaydı olmadı: \(error.localizedDescription)")
    }

    /// Uygulama açıkken bildirim ekrana düşmez
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [] }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let v = response.notification.request.content.userInfo
        if response.actionIdentifier == "alkis" {
            for a in v["alkis"] as? [[String: String]] ?? [] {
                if let kod = a["kod"], let uye = a["uye"] { await Bildirim.alkisla(kod, uye) }
            }
        } else if response.actionIdentifier == UNNotificationDefaultActionIdentifier, let oda = v["oda"] as? String {
            await MainActor.run { BildirimYolu.ortak.oda = oda }
        }
    }
}
