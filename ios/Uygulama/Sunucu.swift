import Foundation
import Security

struct SunucuHatasi: LocalizedError {
    var kod: Int
    var mesaj: String
    var errorDescription: String? { mesaj }
}

enum Sunucu {
    static let adres: URL = {
        #if DEBUG
        if let s = ProcessInfo.processInfo.environment["SUNUCU"], let u = URL(string: s) { return u }
        #endif
        return URL(string: "https://85.235.75.151")!
    }()

    /// Oturum sunucuda bitmişse çağrılır
    @MainActor static var oturumBitti: () -> Void = {}

    private struct HataYaniti: Decodable { var hata: String }

    @MainActor
    static func gonder<I: Encodable, Y: Decodable>(_ yol: String, _ istek: I, _ tur: Y.Type) async throws -> Y {
        #if DEBUG
        // Test: YAVAS=saniye her isteği bekletir ki yükleniyor görünümü yakalansın
        if let sn = ProcessInfo.processInfo.environment["YAVAS"].flatMap(Double.init) { try await Task.sleep(for: .seconds(sn)) }
        if Ag.ortak.zorlaKopuk { throw SunucuHatasi(kod: 0, mesaj: "Sunucuya ulaşılamadı. İnternetini kontrol et.") }
        #endif
        var r = URLRequest(url: adres.appending(path: "api/\(yol)"), timeoutInterval: 15)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "content-type")
        r.httpBody = try JSONEncoder().encode(istek)
        let veri: Data, cevap: URLResponse
        do { (veri, cevap) = try await URLSession.shared.data(for: r) } catch {
            if (error as? URLError)?.code == .cancelled { throw CancellationError() }
            throw SunucuHatasi(kod: 0, mesaj: "Sunucuya ulaşılamadı. İnternetini kontrol et.")
        }
        let kod = (cevap as? HTTPURLResponse)?.statusCode ?? 0
        if kod == 200, let y = try? JSONDecoder().decode(Y.self, from: veri) { return y }
        if kod == 401 { oturumBitti() }
        throw SunucuHatasi(kod: kod, mesaj: (try? JSONDecoder().decode(HataYaniti.self, from: veri))?.hata ?? "Sunucu şu an yanıt vermiyor, biraz sonra dene.")
    }
}

/// Oturum anahtarı yalnızca bu telefonun anahtarlığında durur, yedeklere girmez
enum Anahtarlik {
    private static let sorgu: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "tuscards", kSecAttrAccount: "jeton"]

    static var jeton: String? {
        var s = sorgu
        s[kSecReturnData] = true
        var v: CFTypeRef?
        guard SecItemCopyMatching(s as CFDictionary, &v) == errSecSuccess, let d = v as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func koy(_ jeton: String?) -> Bool {
        SecItemDelete(sorgu as CFDictionary)
        guard let jeton else { return true }
        var s = sorgu
        s[kSecValueData] = Data(jeton.utf8)
        s[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(s as CFDictionary, nil) == errSecSuccess
    }
}
