import SwiftUI
import Network
import MultipeerConnectivity

struct ContentView: View {
    @EnvironmentObject private var callManager: CallManager
    @EnvironmentObject private var authManager: SupabaseAuthManager

    var body: some View {
        NavigationStack {
            Group {
                if authManager.userID == nil {
                    SupabaseSignInView(authManager: authManager)
                } else if let call = callManager.activeCall {
                    ActiveCallView(call: call)
                } else if let userID = authManager.userID {
                    AuthenticatedDashboard(client: authManager.client, userID: userID)
                } else {
                    ProgressView("Loading FreeVoice…")
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .background(FreeVoiceStyle.background.ignoresSafeArea())
            .alert("FreeVoice", isPresented: Binding(
                get: { callManager.errorMessage != nil },
                set: { if !$0 { callManager.dismissError() } }
            )) {
                Button("OK", role: .cancel) { callManager.dismissError() }
            } message: {
                Text(callManager.errorMessage ?? "An unexpected error occurred.")
            }
        }
        .tint(FreeVoiceStyle.green)
    }
}

private struct AuthenticatedDashboard: View {
    @EnvironmentObject private var callManager: CallManager
    @ObservedObject private var authManager: SupabaseAuthManager
    @StateObject private var internetCallManager: InternetCallManager
    @StateObject private var networkMonitor = NetworkMonitor()
    @State private var selectedTab = 0
    @State private var searchText = ""

    init(client: SupabaseClient, userID: UUID) {
        _authManager = ObservedObject(wrappedValue: SupabaseAuthManager(client: client))
        _internetCallManager = StateObject(wrappedValue: InternetCallManager(client: client, userID: userID))
    }

    private var filteredPeers: [MCPeerID] {
        let peers = callManager.nearbyPeers
        guard !searchText.isEmpty else { return peers }
        return peers.filter { $0.displayName.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            homeView
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(0)

            callsView
                .tabItem { Label("Calls", systemImage: "clock") }
                .tag(1)

            contactsView
                .tabItem { Label("Contacts", systemImage: "person.2.fill") }
                .tag(2)

            moreView
                .tabItem { Label("More", systemImage: "ellipsis") }
                .tag(3)
        }
        .toolbarBackground(.visible, for: .tabBar)
        .toolbarBackground(.regularMaterial, for: .tabBar)
        .alert("Internet call", isPresented: Binding(
            get: { internetCallManager.errorMessage != nil },
            set: { if !$0 { internetCallManager.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { internetCallManager.errorMessage = nil }
        } message: {
            Text(internetCallManager.errorMessage ?? "The call could not be completed.")
        }
    }

    private var homeView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    Image(systemName: "phone.circle.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(FreeVoiceStyle.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("FreeVoice")
                            .font(.system(size: 27, weight: .bold, design: .rounded))
                            .foregroundStyle(FreeVoiceStyle.darkGreen)
                        Text("Talk freely, wherever you are")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        Task { await authManager.signOut() }
                    } label: {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                            .padding(11)
                            .background(.white, in: Circle())
                    }
                    .accessibilityLabel("Sign out")
                }
                .padding(.top, 10)

                internetStatusCard

                InternetCallPanel(manager: internetCallManager)

                HStack {
                    Text("Nearby iPhones")
                        .font(.headline)
                        .foregroundStyle(FreeVoiceStyle.darkGreen)
                    Spacer()
                    Button("See all") { selectedTab = 1 }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FreeVoiceStyle.green)
                }

                if callManager.nearbyPeers.isEmpty {
                    Label("No nearby devices found", systemImage: "antenna.radiowaves.left.and.right")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(.white, in: RoundedRectangle(cornerRadius: 16))
                } else {
                    ForEach(callManager.nearbyPeers.prefix(3), id: \.displayName) { peer in
                        peerRow(peer)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(FreeVoiceStyle.background.ignoresSafeArea())
    }

    private var internetStatusCard: some View {
        HStack(spacing: 14) {
            Image(systemName: networkMonitor.isConnected ? "wifi" : "wifi.slash")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 52)
            VStack(alignment: .leading, spacing: 4) {
                Text(networkMonitor.isConnected ? "Internet available" : "No Internet")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                Text(networkMonitor.isConnected ? "Wi-Fi or mobile data connected" : "Check your network connection")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.9))
            }
            Spacer()
            Image(systemName: networkMonitor.isConnected ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.title)
                .foregroundStyle(.white)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [FreeVoiceStyle.green, FreeVoiceStyle.darkGreen],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
    }

    private var callsView: some View {
        List {
            Section("Nearby iPhones") {
                if callManager.nearbyPeers.isEmpty {
                    ContentUnavailableView(
                        "No nearby devices",
                        systemImage: "wifi",
                        description: Text("Nearby discovery works when both iPhones are close and FreeVoice is open.")
                    )
                } else {
                    ForEach(callManager.nearbyPeers, id: \.displayName) { peer in
                        peerRow(peer)
                    }
                }
            }
            Section("Recent nearby calls") {
                if callManager.recentCalls.isEmpty {
                    Text("Your recent calls will appear here.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(callManager.recentCalls) { call in
                        Label(call.contactName, systemImage: "phone")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(FreeVoiceStyle.background)
    }

    private var contactsView: some View {
        ScrollView {
            VStack(spacing: 14) {
                ContactsDirectoryView(manager: internetCallManager)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Nearby devices")
                        .font(.headline)
                        .foregroundStyle(FreeVoiceStyle.darkGreen)
                    TextField("Search nearby iPhones", text: $searchText)
                        .textFieldStyle(.roundedBorder)
                    ForEach(filteredPeers, id: \.displayName) { peer in
                        peerRow(peer)
                    }
                    if filteredPeers.isEmpty {
                        Text("No nearby iPhones match your search.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(18)
                .background(.white, in: RoundedRectangle(cornerRadius: 20))
            }
            .padding(16)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(FreeVoiceStyle.background.ignoresSafeArea())
    }

    private func peerRow(_ peer: MCPeerID) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: 38))
                .foregroundStyle(FreeVoiceStyle.green.opacity(0.85))
            VStack(alignment: .leading, spacing: 3) {
                Text(peer.displayName).font(.headline)
                Label("Nearby", systemImage: "circle.fill")
                    .font(.caption)
                    .foregroundStyle(FreeVoiceStyle.green)
            }
            Spacer()
            Button {
                callManager.startCall(with: peer)
            } label: {
                Image(systemName: "phone.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(FreeVoiceStyle.green, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Call \(peer.displayName)")
        }
        .padding(12)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
    }

    private var moreView: some View {
        List {
            Section("Account") {
                Label("Signed in with your phone number", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(FreeVoiceStyle.darkGreen)
                Button(role: .destructive) {
                    Task { await authManager.signOut() }
                } label: {
                    Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                }
            }
            Section("Calling") {
                Label("Internet voice calls (WebRTC)", systemImage: "globe")
                Label("Nearby iPhone calls", systemImage: "dot.radiowaves.left.and.right")
                Label("Contacts matching", systemImage: "person.2")
            }
            Section("Messaging") {
                Label("SMS invitation through iPhone Messages", systemImage: "message")
            }
            Section {
                Text("Internet calling requires an active data connection. Incoming calls while the app is closed will be added with push notifications and CallKit.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(FreeVoiceStyle.background)
    }
}

private enum FreeVoiceStyle {
    static let green = Color(red: 0.05, green: 0.68, blue: 0.31)
    static let darkGreen = Color(red: 0.02, green: 0.34, blue: 0.20)
    static let background = Color(red: 0.96, green: 0.98, blue: 0.97)
}

@MainActor
private final class NetworkMonitor: ObservableObject {
    @Published private(set) var isConnected = false
    private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let connected = path.status == .satisfied
            DispatchQueue.main.async {
                self?.isConnected = connected
            }
        }
        monitor.start(queue: DispatchQueue(label: "FreeVoice.NetworkMonitor"))
    }

    deinit {
        monitor.cancel()
    }
}
