import Foundation

enum JWTExpiration {
    /// Reads `exp` claim (seconds since 1970) without verifying the signature — used only to refresh before expiry.
    static func expirationDate(accessToken: String) -> Date? {
        let parts = accessToken.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var payload = String(parts[1])
        let padding = 4 - payload.count % 4
        if padding < 4 { payload += String(repeating: "=", count: padding) }
        payload = payload.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        guard let data = Data(base64Encoded: payload),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let exp = obj["exp"] as? Double
        else { return nil }
        return Date(timeIntervalSince1970: exp)
    }
}
