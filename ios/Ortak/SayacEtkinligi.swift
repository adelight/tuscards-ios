import ActivityKit
import Foundation

/// Uygulama ile Dynamic Island eklentisinin paylaştığı sayaç bilgisi
struct SayacEtkinligi: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var ders: String?
        /// Duraklamalar düşülmüş başlangıç: şimdi - başlangıç = çalışılan süre
        var baslangic: Date
        var bitis: Date
        /// Süreli sayaç geri sayar, serbest sayaç ileri sayar
        var sureli: Bool
        /// Duraklatılmışsa ekranda sabit duran süre
        var duran: String?
    }
}
