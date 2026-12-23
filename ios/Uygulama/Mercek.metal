#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// Alt çubuktaki cam mercek: ortası büyütür, kenarı içindekini büker ve ışığı renklerine ayırır.
/// merkez ve yari nokta cinsindendir; guc 0'da hiçbir şey değişmez. zemin çubuğun rengi, alfası camın doluluğu (SwiftUI rengi alfayla çarpılmış verir)
[[ stitchable ]] half4 mercek(float2 yer, SwiftUI::Layer katman, float2 merkez, float2 yari, float guc, half4 zemin) {
    half4 asil = katman.sample(yer);
    float2 p = yer - merkez;
    // Kapsüle uzaklık: içeride eksi
    float r = yari.y;
    float2 govde = float2(clamp(p.x, -(yari.x - r), yari.x - r), 0);
    float2 fark = p - govde;
    float boy = length(fark), d = boy - r;
    if (guc <= 0.001 || d > 1.0) return asil;

    float2 yon = boy > 0.001 ? fark / boy : float2(0);
    // Kenardaki 16 noktalık şeritte kırılma hızla artar
    float t = pow(clamp(1.0 + d / 16.0, 0.0, 1.0), 2.2) * guc;
    float2 duz = merkez + p / (1.0 + 0.14 * guc);
    // Dikeyde az bükülür; yoksa üst ve alt kenarda ikonun yansıması leke gibi durur
    float2 buk = yon * t * float2(26.0, 9.0);
    half4 k = katman.sample(duz - buk * 0.82);
    half4 y = katman.sample(duz - buk);
    half4 m = katman.sample(duz - buk * 1.20);

    half3 ortu = half3(k.a, y.a, m.a);
    half3 renk = half3(k.r, y.g, m.b) + zemin.rgb * half(guc) * (1.0h - ortu);
    half a = max(max(ortu.r, max(ortu.g, ortu.b)), zemin.a * half(guc));

    // Kenar parıltısı: sol üst ve sağ altta güçlü, hafif gökkuşağı
    float cizgi = smoothstep(-2.6, -0.8, d) * guc;
    float isik = 0.25 + 0.75 * abs(dot(yon, normalize(float2(-0.6, -0.8))));
    half3 parilti = half3(0.75h + 0.25h * half(yon.x), 0.85h, 0.75h - 0.25h * half(yon.x)) * half(cizgi * isik * 0.55);
    // İnce koyu hat, açık temada camın sınırını belli eder
    a = a + (1.0h - a) * half(cizgi * 0.16);
    renk = renk * (1.0h - half(cizgi * isik * 0.55)) + parilti;
    a = max(a, half(cizgi * isik * 0.55));

    // Dış kenar yumuşar
    half kap = half(1.0 - smoothstep(-0.5, 0.5, d));
    return mix(asil, half4(renk, a), kap);
}
