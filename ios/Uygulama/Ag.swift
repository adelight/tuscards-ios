import Network
import Observation
import SwiftUI

/// Telefonun internete bağlı olup olmadığı. Kısa kopmalar gösterilmez
@MainActor @Observable
final class Ag {
    static let ortak = Ag()

    private(set) var bagli = true
    /// Kopukluk bitince bir süre "yeniden bağlandın" görünür
    private(set) var yeniBaglandi = false
    @ObservationIgnored private let izleyici = NWPathMonitor()
    @ObservationIgnored private var bekleyen: Task<Void, Never>?
    /// Test, bağlantıyı koparabilsin
    @ObservationIgnored private(set) var zorlaKopuk = false

    @ObservationIgnored private var gosterim = 3.0

    private init() {
        #if DEBUG
        // KOPUK=saniye: açılıştan sonra o kadar süre internet yokmuş gibi davranır
        if let sn = ProcessInfo.processInfo.environment["KOPUK"].flatMap(Double.init) {
            zorlaKopuk = true
            bagli = false
            gosterim = 8 // test yavaş makinede de yakalasın
            Task {
                try? await Task.sleep(for: .seconds(sn))
                zorlaKopuk = false
                koy(true)
            }
            return
        }
        #endif
        izleyici.pathUpdateHandler = { [weak self] y in
            let var_ = y.status != .unsatisfied
            Task { @MainActor in self?.koy(var_) }
        }
        izleyici.start(queue: .global(qos: .utility))
    }

    private func koy(_ var_: Bool) {
        bekleyen?.cancel()
        guard var_ != bagli else { return }
        bekleyen = Task {
            if !var_ { try? await Task.sleep(for: .seconds(1)) }
            guard !Task.isCancelled else { return }
            withAnimation(.snappy(duration: 0.35)) { bagli = var_; yeniBaglandi = var_ }
        }
    }

    /// Süre yazı ekrana gelince başlar; o an ekran takılsa da okunacak kadar kalır
    func baglandiGoster() async {
        try? await Task.sleep(for: .seconds(gosterim))
        if !Task.isCancelled { withAnimation(.snappy(duration: 0.35)) { yeniBaglandi = false } }
    }
}

/// En üstte, bütün sayfaların üstünde. İçeriği aşağı iter, üstünü kapatmaz
struct BaglantiCubugu: View {
    let girisli: Bool
    private let ag = Ag.ortak

    var body: some View {
        if !ag.bagli || ag.yeniBaglandi {
            HStack(spacing: 10) {
                Image(systemName: ag.bagli ? "checkmark.circle.fill" : "wifi.slash").font(.subheadline.weight(.semibold))
                    .contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 1) {
                    Text(ag.bagli ? "Yeniden bağlandın" : "İnternete bağlı değilsin").font(.footnote.weight(.semibold))
                    if !ag.bagli {
                        Text(girisli ? "İlerlemen telefonda duruyor, bağlanınca hesabına kaydedilir." : "Giriş yapmak için internet gerekli.")
                            .font(.caption2).foregroundStyle(Color.soluk).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(ag.bagli ? Color.yesil : Color.yazi)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .background { (ag.bagli ? Color.yesilDolgu : Color.vurguDolgu).ignoresSafeArea(edges: .top) }
            .transition(.move(edge: .top).combined(with: .opacity))
            .task(id: ag.bagli) { if ag.bagli { await ag.baglandiGoster() } }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("baglantiCubugu")
        }
    }
}
