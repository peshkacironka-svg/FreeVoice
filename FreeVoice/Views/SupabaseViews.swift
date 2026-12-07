import SwiftUI
import Supabase

private enum SignInField: Hashable {
    case phone
    case otp
}

struct SupabaseSignInView: View {
    @ObservedObject var authManager: SupabaseAuthManager
    @State private var phone = ""
    @State private var otp = ""
    @State private var hasSentCode = false
    @FocusState private var focusedField: SignInField?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "waveform")
                    .font(.system(size: 56))
                    .foregroundStyle(.green)

                Text("FreeVoice Internet Calls")
                    .font(.title2.weight(.semibold))

                Text("Sign in or create an account with your mobile number")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                TextField("Phone number (e.g. +30 69…)", text: $phone)
                    .keyboardType(.phonePad)
                    .textContentType(.telephoneNumber)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .focused($focusedField, equals: .phone)
                    .disabled(hasSentCode)

                if hasSentCode {
                    TextField("6-digit SMS code", text: $otp)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .textFieldStyle(.roundedBorder)
                        .focused($focusedField, equals: .otp)
                        .onChange(of: otp) { _, newValue in
                            otp = String(newValue.filter(\\.isNumber).prefix(6))
                        }
                }

                if let message = authManager.statusMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                if let error = authManager.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                }

                if hasSentCode {
                    Button("Verify code and sign in") {
                        focusedField = nil
                        Task { await authManager.verifyPhoneOTP(phone: phone, token: otp) }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .disabled(authManager.isLoading || otp.count != 6)

                    Button("Use a different phone number") {
                        focusedField = nil
                        hasSentCode = false
                        otp = ""
                        authManager.clearMessages()
                    }
                    .font(.footnote)
                    .disabled(authManager.isLoading)
                } else {
                    Button("Send SMS code") {
                        focusedField = nil
                        Task {
                            let sent = await authManager.sendPhoneOTP(phone: phone)
                            if sent { hasSentCode = true }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .disabled(authManager.isLoading || phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if authManager.isLoading {
                    ProgressView()
                }

                Text("Enter your number in international format, including the country code. A new number will automatically create an account.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding()
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    focusedField = nil
                }
            }
        }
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
                Text("Incoming call from \\(caller)")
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
