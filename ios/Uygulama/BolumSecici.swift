import SwiftUI

/// Sayfanın üstündeki sekmeler (Odalar ve Profil)
protocol SayfaBolumu: RawRepresentable<String>, CaseIterable, Identifiable, Hashable {
    var resim: String { get }
}

/// Alt çubukla aynı dil: cam kapsülün içinde kayan dolu zemin
struct BolumSecici<B: SayfaBolumu>: View {
    @Binding var secili: B
    /// Bekleyen bir şey olan bölümde kırmızı nokta
    var nokta: B?
    var secildi: () -> Void = {}
    @Namespace private var alan

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(B.allCases)) { b in
                let bu = b == secili
                Button {
                    secildi()
                    withAnimation(.spring(duration: 0.38, bounce: 0.28)) { secili = b }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: b.resim).symbolVariant(bu ? .fill : .none).font(.footnote.weight(.semibold))
                        Text(b.rawValue).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        if b == nokta { Circle().fill(Color.kirmizi).frame(width: 8, height: 8).transition(.scale).accessibilityLabel("bekleyen var") }
                    }
                    .foregroundStyle(bu ? Color.arkaTers : Color.yazi)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background { if bu { Capsule().fill(Color.yazi).matchedGeometryEffect(id: "zemin", in: alan) } }
                    .contentShape(Capsule())
                }
                .buttonStyle(BasincaKucul())
                .accessibilityAddTraits(bu ? .isSelected : [])
                .accessibilityIdentifier("bolum-\(b.rawValue)")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(5)
        .background { Color.clear.cam() }
        .sensoryFeedback(.selection, trigger: secili)
    }
}
