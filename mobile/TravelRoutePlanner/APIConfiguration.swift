import Foundation

/// Matches backend README: Docker maps API to host `127.0.0.1:8080`, JSON API under `/api/v1`.
enum APIConfiguration {
    static let hostBase = URL(string: "http://127.0.0.1:8080")!
    static let apiV1Base = URL(string: "http://127.0.0.1:8080/api/v1")!
}
