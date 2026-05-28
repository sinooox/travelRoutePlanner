import SwiftUI

@MainActor
final class AppController: ObservableObject {
    let client: APIClient

    enum Phase: Equatable {
        case bootstrapping
        case guest
        case authenticated
    }

    @Published private(set) var phase: Phase = .bootstrapping

    init(client: APIClient = APIClient()) {
        self.client = client
    }

    func bootstrap() async {
        phase = .bootstrapping
        if client.hasStoredSession() {
            do {
                try await client.ensureFreshAccessToken()
                _ = try await client.me()
                phase = .authenticated
            } catch {
                await client.clearSession()
                phase = .guest
            }
        } else {
            phase = .guest
        }
    }

    func markAuthenticated() {
        phase = .authenticated
    }

    func markGuest() async {
        await client.clearSession()
        phase = .guest
    }
}
