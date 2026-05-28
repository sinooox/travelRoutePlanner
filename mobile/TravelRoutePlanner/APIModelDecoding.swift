import Foundation

extension KeyedDecodingContainer {
    func decodeEither<T: Decodable>(_ type: T.Type, primary: Key, fallback: Key) throws -> T {
        if let value = try decodeIfPresent(type, forKey: primary) {
            return value
        }
        return try decode(type, forKey: fallback)
    }

    func decodeEitherIfPresent<T: Decodable>(_ type: T.Type, primary: Key, fallback: Key) throws -> T? {
        if let value = try decodeIfPresent(type, forKey: primary) {
            return value
        }
        return try decodeIfPresent(type, forKey: fallback)
    }
}
