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

    func sendPhoneOTP(phone: String) async -> Bool {
        let normalizedPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalizedPhone.hasPrefix("+"),
              normalizedPhone.filter(\.isNumber).count >= 8,
              normalizedPhone.filter(\.isNumber).count <= 15 else {
            errorMessage = "Enter a valid phone number in international format, for example +3069…"
            return false
        }

        isLoading = true
        defer { isLoading = false }
        errorMessage = nil
        statusMessage = nil

        do {
            try await client.auth.signInWithOTP(phone: normalizedPhone)
            statusMessage = "SMS code sent. Enter the 6-digit code to continue."
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func verifyPhoneOTP(phone: String, token: String) async {
        let normalizedPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        isLoading = true
        defer { isLoading = false }
        errorMessage = nil
        statusMessage = nil

        do {
            let session = try await client.auth.verifyOTP(
                phone: normalizedPhone,
                token: token,
                type: .sms
            )
            userID = session.user.id
            statusMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clearMessages() {
        errorMessage = nil
        statusMessage = nil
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
