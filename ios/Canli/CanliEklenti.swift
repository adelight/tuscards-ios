import ActivityKit
import SwiftUI
import WidgetKit

@main
struct CanliEklenti: WidgetBundle {
    var body: some Widget { SayacCanli() }
}

struct SayacCanli: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SayacEtkinligi.self) { c in
            HStack(spacing: 14) {
                Halka(durum: c.state, bitti: c.isStale).frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.state.ders ?? "Çalışma").font(.headline).lineLimit(1)
                    Text(aciklama(c.state, c.isStale)).font(.caption).foregroundStyle(.white.opacity(0.6))
                }
                Spacer(minLength: 8)
                Sure(durum: c.state, bitti: c.isStale).font(.system(size: 34, weight: .semibold, design: .rounded))
                    .frame(maxWidth: 140, alignment: .trailing)
            }
            .foregroundStyle(.white)
            .padding(18)
            .background(LinearGradient(colors: [Color(white: 0.12), .black], startPoint: .topLeading, endPoint: .bottomTrailing))
            .activityBackgroundTint(.black)
            .activitySystemActionForegroundColor(.white)
            .widgetURL(URL(string: "tuscards://sayac"))
        } dynamicIsland: { c in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Halka(durum: c.state, bitti: c.isStale).frame(width: 42, height: 42).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Sure(durum: c.state, bitti: c.isStale).font(.system(size: 28, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white).frame(maxWidth: 110, minHeight: 42, alignment: .trailing).padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(c.state.ders ?? "Çalışma").font(.headline).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(aciklama(c.state, c.isStale)).font(.caption).foregroundStyle(.white.opacity(0.6))
                    }
                    .padding(.horizontal, 6).padding(.top, 6)
                }
            } compactLeading: {
                Image(systemName: simge(c.state, c.isStale)).foregroundStyle(Color.white)
            } compactTrailing: {
                Sure(durum: c.state, bitti: c.isStale).font(.caption.weight(.semibold)).foregroundStyle(Color.white)
                    .frame(maxWidth: c.state.sureli ? 46 : 54)
            } minimal: {
                Image(systemName: simge(c.state, c.isStale)).foregroundStyle(Color.white)
            }
            .widgetURL(URL(string: "tuscards://sayac"))
            .keylineTint(Color.white)
        }
    }

    private func aciklama(_ d: SayacEtkinligi.ContentState, _ bitti: Bool) -> String {
        bitti ? "Süre doldu" : d.duran != nil ? "Duraklatıldı" : d.sureli ? "Kalan süre" : "Çalışıyorsun"
    }

    private func simge(_ d: SayacEtkinligi.ContentState, _ bitti: Bool) -> String {
        bitti ? "checkmark.circle.fill" : d.duran != nil ? "pause.fill" : "stopwatch.fill"
    }
}

private struct Sure: View {
    var durum: SayacEtkinligi.ContentState
    var bitti: Bool

    var body: some View {
        Group {
            if bitti { Text("00:00") } else if let d = durum.duran { Text(d) } else {
                Text(timerInterval: durum.baslangic...durum.bitis, countsDown: durum.sureli)
            }
        }
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

private struct Halka: View {
    var durum: SayacEtkinligi.ContentState
    var bitti: Bool

    var body: some View {
        ZStack {
            if durum.sureli, durum.duran == nil, !bitti {
                ProgressView(timerInterval: durum.baslangic...durum.bitis, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .progressViewStyle(.circular)
                    .tint(Color.white)
            } else {
                Circle().stroke(Color.white.opacity(0.3), lineWidth: 4)
            }
            Image(systemName: bitti ? "checkmark" : durum.duran != nil ? "pause.fill" : "stopwatch.fill")
                .font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.white)
        }
    }
}
