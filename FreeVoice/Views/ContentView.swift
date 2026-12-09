import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var callManager: CallManager
    @EnvironmentObject private var authManager: SupabaseAuthManager
    @State private var contactName = ""

    var body: some View {
        NavigationStack {
            ZStack {
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()

                if authManager.userID == nil {
                    SupabaseSignInView(authManager: authManager)
                } else if let call = callManager.activeCall {
                    ActiveCallView(call: call)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            header

                            if let userID = authManager.userID {
                                InternetCallHome(client: authManager.client, userID: userID)
                            }

                            nearbySection
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 14)
                        .padding(.bottom, 30)
                        .frame(maxWidth: 620)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .alert("FreeVoice", isPresented: errorIsPresented) {
                Button("OK", role: .cancel) {
                    callManager.dismissError()
                }
            } message: {
                Text(callManager.errorMessage ?? "An unexpected error occurred.")
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "waveform")
                .font(.system(size: 23, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(
                    LinearGradient(
                        colors: [Color.green, Color(red: 0.12, green: 0.62, blue: 0.43)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text("FreeVoice")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.primary)
                Text("Stay close. Talk for free.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                Task { await authManager.signOut() }
            } label: {
                Image(systemName: "rectangle.portrait.and.arrow.right")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 42, height: 42)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: Circle())
            }
            .accessibilityLabel("Sign out")
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { callManager.errorMessage != nil },
            set: { if !$0 { callManager.dismissError() } }
        )
    }

    private var nearbySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.green)
                    .frame(width: 38, height: 38)
                    .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 2) {
                    Text("Nearby calls")
                        .font(.headline)
                    Text("Call iPhones close to you")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Circle()
                    .fill(callManager.nearbyPeers.isEmpty ? Color.orange : Color.green)
                    .frame(width: 8, height: 8)
            }

            TextField("Your name (optional)", text: $contactName)
                .textContentType(.name)
                .textFieldStyle(.roundedBorder)

            if callManager.nearbyPeers.isEmpty {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Looking for nearby iPhones…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
            } else {
                ForEach(callManager.nearbyPeers, id: \.displayName) { peer in
                    Button {
                        callManager.startCall(with: peer)
                    } label: {
                        HStack {
                            Label(peer.displayName, systemImage: "person.crop.circle")
                            Spacer()
                            Image(systemName: "phone.fill")
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(13)
                        .background(Color.green.opacity(0.10), in: RoundedRectangle(cornerRadius: 13))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.green)
                }
            }

            Text("Both people need FreeVoice open and local-network access enabled.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.primary.opacity(0.05), lineWidth: 1)
        }
    }
}
