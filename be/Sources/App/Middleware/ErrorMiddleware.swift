import Vapor

struct APIError: Error {
    let responseStatus: HTTPResponseStatus
    let code: String
    let message: String

    init(_ status: HTTPResponseStatus, code: String, message: String) {
        self.responseStatus = status
        self.code = code
        self.message = message
    }
}

extension APIError: AbortError {
    var reason: String { message }
    var status: HTTPStatus { responseStatus }
}

struct ErrorMiddleware: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        do {
            return try await next.respond(to: request)
        } catch let error as APIError {
            let body = ErrorResponse(error: ErrorBody(code: error.code, message: error.message))
            let data = try JSONEncoder().encode(body)
            var headers = HTTPHeaders()
            headers.replaceOrAdd(name: .contentType, value: "application/json; charset=utf-8")
            return Response(status: error.responseStatus, headers: headers, body: .init(data: data))
        } catch let error as any AbortError {
            let body = ErrorResponse(error: ErrorBody(code: "abort", message: error.reason))
            let data = try JSONEncoder().encode(body)
            var headers = HTTPHeaders()
            headers.replaceOrAdd(name: .contentType, value: "application/json; charset=utf-8")
            return Response(status: error.status, headers: headers, body: .init(data: data))
        } catch {
            request.logger.report(error: error)
            let body = ErrorResponse(error: ErrorBody(code: "internal_error", message: "An unexpected error occurred"))
            let data = try JSONEncoder().encode(body)
            var headers = HTTPHeaders()
            headers.replaceOrAdd(name: .contentType, value: "application/json; charset=utf-8")
            return Response(status: .internalServerError, headers: headers, body: .init(data: data))
        }
    }
}

struct ErrorResponse: Content {
    let error: ErrorBody
}

struct ErrorBody: Content {
    let code: String
    let message: String
}
