import ActivityKit
import Foundation
import TusCekirdek

/// Çalışan sayacı Dynamic Island'da ve kilit ekranında gösterir. Süreyi iOS kendisi sayar, uygulamanın açık kalması gerekmez
@MainActor
enum Canli {
    private static var son: Task<Void, Never>?

    static func esitle(_ s: Calisma.Sayac?, ders: String?) {
        // Peş peşe başlat/bitir isteklerinde sıra bozulmasın
        let onceki = son
        son = Task {
            await onceki?.value
            await yap(s, ders)
        }
    }

    private static func yap(_ s: Calisma.Sayac?, _ ders: String?) async {
        let acik = Activity<SayacEtkinligi>.activities.filter { $0.activityState == .active || $0.activityState == .stale }
        guard let s else {
            for a in acik { await a.end(nil, dismissalPolicy: .immediate) }
            return
        }
        let gecen = s.gecen(Date()), hedef = s.hedef.map { Double($0) * 60 }
        let bas = Date().addingTimeInterval(-gecen)
        let durum = SayacEtkinligi.ContentState(
            ders: ders, baslangic: bas, bitis: bas.addingTimeInterval(hedef ?? Calisma.enUzun), sureli: hedef != nil,
            duran: s.baslangic == nil ? saatYazi(hedef.map { Int(($0 - gecen).rounded(.up)) } ?? Int(gecen)) : nil)
        let icerik = ActivityContent(state: durum, staleDate: s.baslangic != nil && hedef != nil ? durum.bitis : nil)
        if let a = acik.first {
            await a.update(icerik)
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            _ = try? Activity.request(attributes: SayacEtkinligi(), content: icerik)
        }
    }
}
