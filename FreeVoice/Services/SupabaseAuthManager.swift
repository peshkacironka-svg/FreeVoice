import Combine
import Foundation
import Supabase

@MainActor
final class SupabaseAuthManager: ObservableObject {
    let client: SupabaseClient

    @Published private(set) var userID: UUID?
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published var statusMessage: String?

    init(client: SupabaseClient = SupabaseConfiguration.client) {
        self.client = client
        Task { await restoreSession() }
    }

    func restoreSession() async {
        do {
            let session = try await client.auth.session
            userID = session.user.id
        } catch {
            userID = nil
        }
    }

    func signIn(email: String, password: String) async {
        isLoading = true
        defer { isLoading = false }
        errorMessage = nil
        statusMessage = nil

        do {
            let session = try await client.auth.signIn(email: email, password: password)
            userID = session.user.id
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signUp(email: String, password: String) async {
        isLoading = true
        defer { isLoading = false }
        errorMessage = nil
        statusMessage = nil

        do {
            let response = try await client.auth.signUp(email: email, password: password)
            if let session = response.session {
                userID = session.user.id
            } else {
                statusMessage = "Check your email to confirm the new account, then sign in."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signOut() async {
        do {
            try await client.auth.signOut()
            userID = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
