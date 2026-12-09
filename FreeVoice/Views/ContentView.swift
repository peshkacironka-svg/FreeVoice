import SwiftUI
import Contacts

struct ContentView: View {
    @EnvironmentObject private var callManager: CallManager
    @EnvironmentObject private var authManager: SupabaseAuthManager
    @State private var contactName = ""
    @State private var contactsAccessStatus: CNAuthorizationStatus = CNContactStore.authorizationStatus(for: .contacts)
    @State private var contactsCount = 0

    var body: some View {
        NavigationStack {
            Group {
                if authManager.userID == nil {
                    SupabaseSignInView(authManager: authManager)
                } else if let call = callManager.activeCall {
                    ActiveCallView(call: call)
                } else {
                    VStack(spacing: 18) {
                        if let userID = authManager.userID {
                            InternetCallPanel(client: authManager.client, userID: userID)
                        }
                        Divider()
                            .padding(.horizontal)
                        contactsAccessSection
                        Divider()
                            .padding(.horizontal)
                        contactPicker
                    }
                }
            }
            .navigationTitle("FreeVoice")
            .toolbar {
                if authManager.userID != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Sign out") {
                            Task { await authManager.signOut() }
                        }
                    }
                }
            }
            .alert("FreeVoice", isPresented: errorIsPresented) {
                Button("OK", role: .cancel) {
                    callManager.dismissError()
                }
            } message: {
                Text(callManager.errorMessage ?? "An unexpected error occurred.")
            }
        }
        .onAppear {
            refreshContactsAccess()
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { callManager.errorMessage != nil },
            set: { if !$0 { callManager.dismissError() } }
        )
    }

    private var contactsAccessSection: some View {
        VStack(spacing: 8) {
            Label("Phone contacts", systemImage: "person.crop.circle")
                .font(.headline)

            if contactsAccessStatus == .authorized {
                Label("Contacts access enabled", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text("\(contactsCount) contacts found on this iPhone.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if contactsAccessStatus == .denied || contactsAccessStatus == .restricted {
                Text("Contacts access is off. Open iPhone Settings > Privacy & Security > Contacts > FreeVoice to allow access.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            } else {
                Button(action: requestContactsAccess) {
                    Label("Allow FreeVoice to access contacts", systemImage: "person.crop.circle.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }

            Text("Contacts are read on this iPhone only. FreeVoice does not upload them.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal)
    }

    private func refreshContactsAccess() {
        contactsAccessStatus = CNContactStore.authorizationStatus(for: .contacts)
        if contactsAccessStatus == .authorized {
            loadContactsCount()
        }
    }

    private func requestContactsAccess() {
        let store = CNContactStore()
        store.requestAccess(for: .contacts) { granted, _ in
            DispatchQueue.main.async {
                contactsAccessStatus = CNContactStore.authorizationStatus(for: .contacts)
                if granted {
                    loadContactsCount()
                }
            }
        }
    }

    private func loadContactsCount() {
        DispatchQueue.global(qos: .userInitiated).async {
            let store = CNContactStore()
            let request = CNContactFetchRequest(keysToFetch: [CNContactIdentifierKey as CNKeyDescriptor])
            var count = 0

            do {
                try store.enumerateContacts(with: request) { _, _ in
                    count += 1
                }
                DispatchQueue.main.async {
                    contactsCount = count
                }
            } catch {
                DispatchQueue.main.async {
                    contactsCount = 0
                }
            }
        }
    }

    private var contactPicker: some View {
        VStack(spacing: 20) {
            Image(systemName: "phone.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.green)

            Text("Nearby iPhone calls")
                .font(.title3.weight(.semibold))

            TextField("Your name (optional)", text: $contactName)
                .textFieldStyle(.roundedBorder)
                .textContentType(.name)
                .padding(.horizontal)

            if callManager.nearbyPeers.isEmpty {
                ProgressView("Looking for nearby iPhones…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Nearby iPhones")
                        .font(.headline)

                    ForEach(callManager.nearbyPeers, id: \.displayName) { peer in
                        Button {
                            callManager.startCall(with: peer)
                        } label: {
                            Label(peer.displayName, systemImage: "phone.fill")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.green)
                    }
                }
                .padding(.horizontal)
            }

            Text("Nearby calls still work as before. Both people need this app open and local-network access enabled.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
        .padding()
    }
}
