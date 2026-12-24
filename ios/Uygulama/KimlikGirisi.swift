import AuthenticationServices
import CryptoKit
import UIKit

/// Google ile giriş, Google'ın kendi giriş sayfasıyla yapılır; ek kütüphane yok. Kimliği sunucu doğrular (src/kimlik.js)
@MainActor
final class GoogleGirisi: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var oturum: ASWebAuthenticationSession?

    func presentationAnchor(for s: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
    }

    private struct Belge: Decodable { var id_token: String }

    /// Kullanıcı vazgeçerse CancellationError atar
    func gir(istemci: String) async throws -> (belge: String, nonce: String) {
        let nonce = Rastgele.metin(), dogrulayici = Rastgele.metin(), durum = Rastgele.metin()
        let sema = istemci.split(separator: ".").reversed().joined(separator: "."), donus = "\(sema):/oauth2redirect"
        var u = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        u.queryItems = [
            .init(name: "client_id", value: istemci), .init(name: "redirect_uri", value: donus), .init(name: "response_type", value: "code"),
            .init(name: "scope", value: "openid email"), .init(name: "nonce", value: Rastgele.ozet(nonce)), .init(name: "state", value: durum),
            .init(name: "code_challenge", value: Data(SHA256.hash(data: Data(dogrulayici.utf8))).url64), .init(name: "code_challenge_method", value: "S256"),
        ]
        let sayfa = u.url!
        let gelen: URL = try await withCheckedThrowingContinuation { c in
            let s = ASWebAuthenticationSession(url: sayfa, callbackURLScheme: sema) { url, hata in
                if let url { c.resume(returning: url) } else if (hata as? ASWebAuthenticationSessionError)?.code == .canceledLogin { c.resume(throwing: CancellationError()) } else {
                    c.resume(throwing: SunucuHatasi(kod: 0, mesaj: "Google sayfası açılamadı, yeniden dene."))
                }
            }
            s.presentationContextProvider = self
            oturum = s
            // Açılamazsa hata yukarıdaki yanıtla gelir
            s.start()
        }
        oturum = nil
        let q = URLComponents(url: gelen, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func al(_ ad: String) -> String? { q.first { $0.name == ad }?.value }
        if al("error") == "access_denied" { throw CancellationError() }
        guard al("state") == durum, let kod = al("code") else { throw SunucuHatasi(kod: 0, mesaj: "Google girişi tamamlanamadı, yeniden dene.") }

        var r = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!, timeoutInterval: 15)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "content-type")
        let serbest = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        r.httpBody = Data([("client_id", istemci), ("code", kod), ("code_verifier", dogrulayici), ("grant_type", "authorization_code"), ("redirect_uri", donus)]
            .map { "\($0)=\($1.addingPercentEncoding(withAllowedCharacters: serbest) ?? "")" }.joined(separator: "&").utf8)
        guard let (veri, _) = try? await URLSession.shared.data(for: r), let b = try? JSONDecoder().decode(Belge.self, from: veri) else {
            throw SunucuHatasi(kod: 0, mesaj: "Google girişi tamamlanamadı, yeniden dene.")
        }
        return (b.id_token, nonce)
    }
}

enum Rastgele {
    /// 32 rastgele bayt; sistem üreteci güvenlidir
    static func metin() -> String { Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }).url64 }
    static func ozet(_ s: String) -> String { SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined() }
}

private extension Data {
    var url64: String { base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
}
