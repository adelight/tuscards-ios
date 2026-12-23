import Charts
import SwiftUI
import TusCekirdek

struct SayacEkrani: View {
    @Environment(Depo.self) private var depo
    @AppStorage("sayacDers") private var ders = ""
    @AppStorage("sayacHedef") private var hedef = 25

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 20) {
                        if let s = depo.calisma.sayac { calisan(s) } else { hazir }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .kutu()
                    hafta
                    Oturumlar()
                    dersler
                }
                .padding(16)
            }
            .background(Color.arka)
            .anaSayfa("Çalışma sayacı")
            .sensoryFeedback(.success, trigger: depo.calisma.toplamSaniye)
        }
    }

    // MARK: Sayaç

    private var hazir: some View {
        VStack(spacing: 20) {
            halka(oran: 0, yazi: hedef > 0 ? saatYazi(hedef * 60) : "00:00", alt: hedef > 0 ? "\(hedef) dakikalık odak" : "Serbest çalışma")
            Picker("Süre", selection: $hedef) {
                Text("Serbest").tag(0)
                Text("25 dk").tag(25)
                Text("50 dk").tag(50)
                Text("90 dk").tag(90)
            }
            .pickerStyle(.segmented)
            Picker("Ders", selection: $ders) {
                Text("Ders seçilmedi").tag("")
                ForEach(depo.dersler) { Text($0.ad).tag($0.kod) }
            }
            Button("Başla") { depo.sayacBasla(ders: ders.isEmpty ? nil : ders, hedef: hedef > 0 ? hedef : nil) }
                .buttonStyle(AnaDugme())
                .accessibilityIdentifier("sayacBasla")
        }
    }

    private func calisan(_ s: Calisma.Sayac) -> some View {
        VStack(spacing: 20) {
            TimelineView(.periodic(from: s.baslangic ?? .now, by: 1)) { z in
                let sn = s.gecen(max(z.date, .now)), top = s.hedef.map { Double($0) * 60 }
                halka(oran: top.map { sn / $0 } ?? 1,
                      yazi: saatYazi(top.map { Int(($0 - sn).rounded(.up)) } ?? Int(sn)),
                      alt: s.baslangic == nil ? "Duraklatıldı" : depo.dersAdi(s.ders) ?? "Çalışıyorsun")
            }
            HStack(spacing: 12) {
                Button(s.baslangic == nil ? "Devam et" : "Duraklat") { depo.sayacDurDevam() }
                    .buttonStyle(AnaDugme())
                    .accessibilityIdentifier("sayacDur")
                Button("Bitir") { depo.sayacBitir() }
                    .buttonStyle(AnaDugme(dolgu: .kirmiziDolgu, renk: .kirmizi))
                    .accessibilityIdentifier("sayacBitir")
            }
        }
    }

    private func halka(oran: Double, yazi: String, alt: String) -> some View {
        ZStack {
            Circle().stroke(Color.cizgi, lineWidth: 10)
            Circle().trim(from: 0, to: oran)
                .stroke(Color.yazi, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 4) {
                Text(yazi).font(.system(size: 44, weight: .semibold, design: .rounded)).monospacedDigit()
                    .accessibilityIdentifier("sure")
                Text(alt).font(.footnote).foregroundStyle(Color.soluk).lineLimit(1)
            }
            .padding(24)
            .minimumScaleFactor(0.6)
        }
        .frame(width: 220, height: 220)
    }

    // MARK: İstatistik

    private var hafta: some View {
        let bugun = depo.bugun
        let gunler = (0..<7).map { Gun.ekle(bugun, $0 - 6) }
        let toplam = gunler.reduce(0) { $0 + depo.calisma.saniye($1) }
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                deger("Bugün", sureYazi(depo.calisma.saniye(bugun)))
                Spacer()
                deger("Son 7 gün", sureYazi(toplam))
            }
            Chart(gunler, id: \.self) { g in
                BarMark(x: .value("Gün", g), y: .value("Dakika", Double(depo.calisma.saniye(g)) / 60), width: .ratio(0.55))
                    .foregroundStyle(g == bugun ? Color.yazi : Color.yazi.opacity(0.4))
                    .cornerRadius(4)
                    .accessibilityLabel(gunKisa(g))
                    .accessibilityValue(sureYazi(depo.calisma.saniye(g)))
            }
            .chartXAxis { AxisMarks { v in AxisValueLabel { if let g = v.as(String.self) { Text(gunKisa(g)) } } } }
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { AxisGridLine(); AxisValueLabel() } }
            .chartYScale(domain: 0...max(30, Double(gunler.map { depo.calisma.saniye($0) }.max() ?? 0) / 60))
            .frame(height: 130)
            Text("Dakika").font(.caption2).foregroundStyle(Color.soluk)
        }
        .padding(18)
        .kutu()
    }

    private func deger(_ ad: String, _ d: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(ad).font(.caption).foregroundStyle(Color.soluk)
            Text(d).font(.title3.bold())
        }
    }

    @ViewBuilder private var dersler: some View {
        let s = depo.calisma.dersSureleri().sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
        if !s.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Derslere göre").font(.headline)
                ForEach(s, id: \.key) { kod, sn in
                    HStack(spacing: 12) {
                        DersSimgesi(kod: kod, boy: 32)
                        Text(depo.dersAdi(kod) ?? kod).font(.subheadline)
                        Spacer()
                        Text(sureYazi(sn)).font(.subheadline).foregroundStyle(Color.soluk).monospacedDigit()
                    }
                }
            }
            .padding(18)
            .kutu()
        }
    }
}
