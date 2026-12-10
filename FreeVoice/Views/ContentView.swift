import SwiftUI
import Network
import MultipeerConnectivity

struct ContentView: View {
    @EnvironmentObject private var callManager: CallManager
    @StateObject private var networkMonitor = NetworkMonitor()
    @State private var selectedTab = 0
    @State private var searchText = ""
    @State private var showingSMSNotice = false

    private var filteredPeers: [MCPeerID] {
        let peers = callManager.nearbyPeers
        guard !searchText.isEmpty else { return peers }
        return peers.filter { $0.displayName.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let call = callManager.activeCall {
                    ActiveCallView(call: call)
                } else {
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
                    .tint(FreeVoiceStyle.green)
                }
            }
            .navigationTitle("FreeVoice")
            .navigationBarTitleDisplayMode(.inline)
            .alert("FreeVoice", isPresented: errorIsPresented) {
                Button("OK", role: .cancel) { callManager.dismissError() }
            } message: {
                Text(callManager.errorMessage ?? "An unexpected error occurred.")
            }
            .alert("SMS", isPresented: $showingSMSNotice) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("Text messaging is not connected yet. FreeVoice currently supports nearby iPhone voice calls.")
            }
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { callManager.errorMessage != nil },
            set: { if !$0 { callManager.dismissError() } }
        )
    }

    private var homeView: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack(spacing: 10) {
                    Image(systemName: "phone.circle.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(FreeVoiceStyle.green)
                    Text("FreeVoice")
                        .font(.system(size: 27, weight: .bold, design: .rounded))
                        .foregroundStyle(FreeVoiceStyle.darkGreen)
                    Spacer()
                    Image(systemName: "gearshape.fill")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 8)

                internetStatusCard

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    dashboardTile("Make a Call", subtitle: "Talk for free", icon: "phone.fill") {
                        selectedTab = 1
                    }
                    dashboardTile("Contacts", subtitle: "Find nearby iPhones", icon: "person.2.fill") {
                        selectedTab = 2
                    }
                    dashboardTile("Send SMS", subtitle: "Messaging", icon: "message.fill") {
                        showingSMSNotice = true
                    }
                    dashboardTile("Nearby", subtitle: "\(callManager.nearbyPeers.count) devices found", icon: "location.fill") {
                        selectedTab = 1
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    Label("My Account", systemImage: "person.fill")
                        .font(.headline)
                        .foregroundStyle(FreeVoiceStyle.darkGreen)

                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.title)
                            .foregroundStyle(.white)
                            .padding(10)
                            .background(FreeVoiceStyle.green, in: Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text("FreeVoice Member")
                                .font(.headline)
                            Text("Your nearby calling is ready")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .background(.white, in: RoundedRectangle(cornerRadius: 18))
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text("Stay connected with FreeVoice!")
                    .font(.system(.headline, design: .rounded).italic())
                    .foregroundStyle(FreeVoiceStyle.green)
                    .padding(.vertical, 8)
            }
            .padding(16)
        }
        .background(FreeVoiceStyle.background.ignoresSafeArea())
    }

    private var internetStatusCard: some View {
        HStack(spacing: 14) {
            Image(systemName: networkMonitor.isConnected ? "wifi" : "wifi.slash")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 54)
            VStack(alignment: .leading, spacing: 4) {
                Text(networkMonitor.isConnected ? "Connected" : "No Internet")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                Text(networkMonitor.isConnected ? "Internet connection is available" : "Check your Wi-Fi or mobile data")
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
            LinearGradient(colors: [FreeVoiceStyle.green, FreeVoiceStyle.darkGreen],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 22)
        )
    }

    private func dashboardTile(_ title: String, subtitle: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(FreeVoiceStyle.green)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 8)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 128)
            .background(.white, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(FreeVoiceStyle.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var callsView: some View {
        List {
            Section("Nearby iPhones") {
                if callManager.nearbyPeers.isEmpty {
                    ContentUnavailableView("No devices found", systemImage: "wifi", description: Text("Keep FreeVoice open on another nearby iPhone to discover it."))
                } else {
                    ForEach(callManager.nearbyPeers, id: \.displayName) { peer in
                        peerRow(peer)
                    }
                }
            }

            Section("Recent Calls") {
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
        .navigationTitle("Calls")
    }

    private var contactsView: some View {
        List {
            Section {
                TextField("Search nearby devices…", text: $searchText)
            }
            Section("FreeVoice Nearby") {
                if filteredPeers.isEmpty {
                    ContentUnavailableView(
                        callManager.nearbyPeers.isEmpty ? "No contacts online" : "No matches",
                        systemImage: "person.2",
                        description: Text("Nearby iPhones running FreeVoice will appear here.")
                    )
                } else {
                    ForEach(filteredPeers, id: \.displayName) { peer in
                        peerRow(peer)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Contacts")
    }

    private func peerRow(_ peer: MCPeerID) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: 42))
                .foregroundStyle(FreeVoiceStyle.green.opacity(0.85))
            VStack(alignment: .leading, spacing: 4) {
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
        .padding(.vertical, 4)
    }

    private var moreView: some View {
        List {
            Section("My Account") {
                Label("FreeVoice Member", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(FreeVoiceStyle.darkGreen)
                Label("Internet status: \(networkMonitor.isConnected ? "Connected" : "Offline")",
                      systemImage: networkMonitor.isConnected ? "wifi" : "wifi.slash")
            }
            Section("App") {
                Label("Nearby voice calls", systemImage: "phone.fill")
                Label("Contacts on nearby devices", systemImage: "person.2.fill")
                Label("SMS messaging (not connected)", systemImage: "message")
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("More")
    }
}

private struct FreeVoiceStyle {
    static let green = Color(red: 0.05, green: 0.68, blue: 0.31)
    static let darkGreen = Color(red: 0.02, green: 0.34, blue: 0.20)
    static let background = Color(red: 0.96, green: 0.98, blue: 0.97)
    static let border = Color(red: 0.88, green: 0.92, blue: 0.89)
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
