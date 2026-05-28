import Foundation

struct APIErrorEnvelope: Codable, Sendable {
    let error: APIErrorBody
}

struct APIErrorBody: Codable, Sendable {
    let code: String
    let message: String
}

enum APIClientError: LocalizedError {
    case invalidURL
    case noData
    case httpStatus(Int, APIErrorBody?)
    case decoding(underlying: Error, bodySnippet: String?)
    case missingRefreshToken
    case sessionEnded
    case transport(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid URL"
        case .noData: return "Empty response"
        case let .httpStatus(code, body):
            if let body { return "[\(code)] \(body.code): \(body.message)" }
            return "HTTP \(code)"
        case let .decoding(err, _): return "Decoding failed: \(err.localizedDescription)"
        case .missingRefreshToken: return "Session expired. Please sign in again."
        case .sessionEnded: return "Session ended"
        case let .transport(err): return "Network: \(err.localizedDescription)"
        }
    }

    var apiCode: String? {
        if case let .httpStatus(_, body) = self { return body?.code }
        return nil
    }
}
