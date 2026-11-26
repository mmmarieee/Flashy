import Foundation
import Observation
import Supabase

// The signed-in account: an email and a password, kept by Supabase Auth.
@Observable @MainActor
final class AccountModel {
    enum Phase: Equatable {
        case starting
        case signedOut
        case signedIn(UUID)
    }

    var phase: Phase = .starting
    var email: String?

    func start() async {
        guard Config.isConfigured else { phase = .signedOut; return }
        for await (_, session) in supabase.auth.authStateChanges {
            if let session {
                email = session.user.email
                phase = .signedIn(session.user.id)
            } else {
                email = nil
                phase = .signedOut
            }
        }
    }

    func signIn(email: String, password: String) async throws {
        _ = try await supabase.auth.signIn(email: email, password: password)
    }

    /// Returns false if Supabase still wants the email confirmed before signing in.
    func signUp(email: String, password: String) async throws -> Bool {
        let response = try await supabase.auth.signUp(email: email, password: password)
        return response.session != nil
    }

    func signOut() async {
        try? await supabase.auth.signOut()
    }
}
