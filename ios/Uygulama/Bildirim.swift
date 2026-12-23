import Foundation
import TusCekirdek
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
}
