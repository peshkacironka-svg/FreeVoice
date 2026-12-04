import SwiftUI
import Supabase

struct SupabaseSignInView: View {
    @ObservedObject var authManager: SupabaseAuthManager
    @State private var email = ""
    @State private var password = ""
    @State private var isCreatingAccount = false

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "waveform")
                .font(.system(size: 56))
                .foregroundStyle(.green)

            Text("FreeVoice Internet Calls")
                .font(.title2.weight(.semibold))

            TextField("Email", text: $email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)

            SecureField("Password", text: $password)
                .textContentType(isCreatingAccount ? .newPassword : .password)
                .textFieldStyle(.roundedBorder)

            if let message = authManager.statusMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let error = authManager.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            Button(isCreatingAccount ? "Create account" : "Sign in") {
                Task {
                    if isCreatingAccount {
                        await authManager.signUp(email: email, password: password)
                    } else {
                        await authManager.signIn(email: email, password: password)
                    }
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .disabled(authManager.isLoading || email.isEmpty || password.isEmpty)

            Button(isCreatingAccount ? "I already have an account" : "Create a new account") {
                isCreatingAccount.toggle()
                authManager.errorMessage = nil
                authManager.statusMessage = nil
            }
            .font(.footnote)
        }
        .padding()
    }
}

struct InternetCallPanel: View {
    @StateObject private var manager: InternetCallManager
    @State private var recipientEmail = ""
    @State private var isMuted = false

    init(client: SupabaseClient, userID: UUID) {
        _manager = StateObject(wrappedValue: InternetCallManager(client: client, userID: userID))
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "globe")
                    .foregroundStyle(.green)
                Text("Internet voice call")
                    .font(.headline)
                Spacer()
                Text(manager.isConnected ? "Connected" : (manager.isSignalingReady ? "Ready" : "Connecting…"))
                    .font(.caption)
                    .foregroundStyle(manager.isConnected ? .green : .secondary)
            }

            if let caller = manager.incomingCaller {
                Text("Incoming call from \(caller)")
                    .font(.subheadline.weight(.medium))
                HStack {
                    Button("Accept") {
                        Task { await manager.accept() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)

                    Button("Decline", role: .destructive) {
                        Task { await manager.reject() }
                    }
                    .buttonStyle(.bordered)
                }
            } else if manager.isCalling {
                Text(manager.activeContact ?? "FreeVoice call")
                    .font(.subheadline.weight(.medium))
                Text(manager.isConnected ? "You are connected" : "Calling…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                HStack {
                    Button(isMuted ? "Unmute" : "Mute") {
                        isMuted.toggle()
                        manager.setMuted(isMuted)
                    }
                    .buttonStyle(.bordered)

                    Button("End call", role: .destructive) {
                        Task {
                            await manager.endCall()
                            isMuted = false
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                TextField("Other person's account email", text: $recipientEmail)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder)

                Button("Call by email") {
                    Task { await manager.call(email: recipientEmail) }
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(!manager.isSignalingReady || recipientEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if let error = manager.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Text("Both people need a FreeVoice account and an Internet connection. Some networks may require a TURN relay.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }
}
