import SwiftUI
import MultipeerConnectivity

struct ContentView: View {
    @EnvironmentObject private var callManager: CallManager
    @State private var selectedTab: AppTab = .home
    @State private var searchText = ""

    var body: some View {
        Group {
            if let call = callManager.activeCall {
                ActiveCallView(call: call)
                    .tint(FreeVoicePalette.blue)
            } else {
                TabView(selection: $selectedTab) {
                    NavigationStack {
                        homeView
                            .toolbar(.hidden, for: .navigationBar)
                    }
                    .tabItem {
                        Label("Home", systemImage: "house.fill")
                    }
                    .tag(AppTab.home)

                    NavigationStack {
                        callsView
                            .navigationTitle("Calls")
                    }
                    .tabItem {
                        Label("Calls", systemImage: "phone.fill")
                    }
                    .badge(callManager.recentCalls.count)
                    .tag(AppTab.calls)

                    NavigationStack {
                        contactsView
                            .navigationTitle("Contacts")
                    }
                    .tabItem {
                        Label("Contacts", systemImage: "person.2.fill")
                    }
                    .badge(callManager.nearbyPeers.count)
                    .tag(AppTab.contacts)

                    NavigationStack {
                        moreView
                            .navigationTitle("More")
                    }
                    .tabItem {
                        Label("More", systemImage: "ellipsis")
                    }
                    .tag(AppTab.more)
                }
                .tint(FreeVoicePalette.blue)
            }
        }
        .alert("FreeVoice", isPresented: errorIsPresented) {
            Button("OK", role: .cancel) {
                callManager.dismissError()
            }
        } message: {
            Text(callManager.errorMessage ?? "An unexpected error occurred.")
        }
        .preferredColorScheme(.light)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FreeVoicePalette.background.ignoresSafeArea())
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { callManager.errorMessage != nil },
            set: { if !$0 { callManager.dismissError() } }
        )
    }

    private var filteredPeers: [MCPeerID] {
        let peers = callManager.nearbyPeers
        guard !searchText.isEmpty else { return peers }
        return peers.filter { $0.displayName.localizedCaseInsensitiveContains(searchText) }
    }

    private var homeView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(FreeVoicePalette.blue.gradient)
                        Image(systemName: "waveform")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 50, height: 50)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("FreeVoice")
                            .font(.system(size: 25, weight: .bold, design: .rounded))
                            .foregroundStyle(FreeVoicePalette.ink)
                        Text("Stay close. Talk freely.")
                            .font(.subheadline)
                            .foregroundStyle(FreeVoicePalette.secondary)
                    }
                    Spacer()
                    Image(systemName: "ellipsis")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(FreeVoicePalette.ink)
                        .frame(width: 42, height: 42)
                        .background(.white, in: Circle())
                }
                .padding(.top, 8)

                HStack(spacing: 12) {
                    statCard(
                        title: "Nearby",
                        value: "\(callManager.nearbyPeers.count)",
                        symbol: "person.2.fill"
                    )
                    statCard(
                        title: "Recent calls",
                        value: "\(callManager.recentCalls.count)",
                        symbol: "phone.arrow.up.right"
                    )
                }

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Nearby iPhones")
                            .font(.title3.bold())
                            .foregroundStyle(FreeVoicePalette.ink)
                        Spacer()
                        Text("\(callManager.nearbyPeers.count) found")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FreeVoicePalette.blue)
                    }

                    if callManager.nearbyPeers.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .font(.system(size: 34))
                                .foregroundStyle(FreeVoicePalette.blue)
                            Text("Searching for nearby iPhones")
                                .font(.headline)
                                .foregroundStyle(FreeVoicePalette.ink)
                            Text("Keep FreeVoice open on both iPhones and allow Local Network access.")
                                .font(.subheadline)
                                .foregroundStyle(FreeVoicePalette.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 30)
                        .padding(.horizontal, 18)
                        .background(.white, in: RoundedRectangle(cornerRadius: 20))
                        .overlay {
                            RoundedRectangle(cornerRadius: 20)
                                .stroke(FreeVoicePalette.line, lineWidth: 1)
                        }
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(callManager.nearbyPeers.enumerated()), id: \.element.displayName) { index, peer in
                                peerRow(peer)
                                if index < callManager.nearbyPeers.count - 1 {
                                    Divider().padding(.leading, 68)
                                }
                            }
                        }
                        .background(.white, in: RoundedRectangle(cornerRadius: 20))
                        .overlay {
                            RoundedRectangle(cornerRadius: 20)
                                .stroke(FreeVoicePalette.line, lineWidth: 1)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Label("How it works", systemImage: "info.circle.fill")
                        .font(.headline)
                        .foregroundStyle(FreeVoicePalette.ink)
                    Text("FreeVoice currently makes voice calls between iPhones that are physically nearby. Both people need the app open.")
                        .font(.subheadline)
                        .foregroundStyle(FreeVoicePalette.secondary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FreeVoicePalette.paleBlue, in: RoundedRectangle(cornerRadius: 18))
            }
            .padding(16)
        }
        .background(FreeVoicePalette.background.ignoresSafeArea())
    }

    private func statCard(title: String, value: String, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(FreeVoicePalette.blue)
                .frame(width: 42, height: 42)
                .background(FreeVoicePalette.paleBlue, in: RoundedRectangle(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.title2.bold().monospacedDigit())
                    .foregroundStyle(FreeVoicePalette.ink)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(FreeVoicePalette.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(FreeVoicePalette.line, lineWidth: 1)
        }
    }

    private func peerRow(_ peer: MCPeerID) -> some View {
        Button {
            callManager.startCall(with: peer)
        } label: {
            HStack(spacing: 13) {
                ZStack {
                    Circle().fill(FreeVoicePalette.paleBlue)
                    Image(systemName: "person.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(FreeVoicePalette.blue)
                }
                .frame(width: 46, height: 46)

                VStack(alignment: .leading, spacing: 4) {
                    Text(peer.displayName)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(FreeVoicePalette.ink)
                    Label("Available nearby", systemImage: "circle.fill")
                        .font(.caption)
                        .foregroundStyle(FreeVoicePalette.secondary)
                        .labelStyle(AvailabilityLabelStyle())
                }

                Spacer()

                Image(systemName: "phone.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(FreeVoicePalette.blue, in: Circle())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Call \(peer.displayName)")
    }

    private var callsView: some View {
        Group {
            if callManager.recentCalls.isEmpty {
                emptyState(
                    symbol: "phone",
                    title: "No recent calls",
                    message: "Your completed FreeVoice calls will appear here."
                )
            } else {
                List {
                    Section {
                        ForEach(callManager.recentCalls) { call in
                            HStack(spacing: 13) {
                                Image(systemName: "phone.arrow.up.right")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(FreeVoicePalette.blue)
                                    .frame(width: 42, height: 42)
                                    .background(FreeVoicePalette.paleBlue, in: Circle())
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(call.contactName)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(FreeVoicePalette.ink)
                                    Text("Completed call")
                                        .font(.caption)
                                        .foregroundStyle(FreeVoicePalette.secondary)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 4)
                        }
                    } header: {
                        Text("\(callManager.recentCalls.count) recent calls")
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .background(FreeVoicePalette.background)
    }

    private var contactsView: some View {
        Group {
            if callManager.nearbyPeers.isEmpty {
                emptyState(
                    symbol: "person.2",
                    title: "No nearby contacts",
                    message: "Nearby iPhones will appear here when they open FreeVoice."
                )
            } else {
                List {
                    Section {
                        ForEach(filteredPeers, id: \.displayName) { peer in
                            peerRow(peer)
                                .listRowInsets(EdgeInsets())
                        }
                    } header: {
                        Text("\(callManager.nearbyPeers.count) nearby")
                    }
                }
                .listStyle(.insetGrouped)
                .searchable(text: $searchText, prompt: "Search nearby iPhones")
            }
        }
        .background(FreeVoicePalette.background)
    }

    private var moreView: some View {
        List {
            Section("FreeVoice") {
                Label("Voice calls between nearby iPhones", systemImage: "waveform")
                Label("Blue theme", systemImage: "paintpalette.fill")
            }
            Section("Permissions") {
                Label("Microphone access is needed for calls", systemImage: "mic.fill")
                Label("Local Network access is needed to find nearby iPhones", systemImage: "wifi")
            }
        }
        .listStyle(.insetGrouped)
    }

    private func emptyState(symbol: String, title: String, message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 42))
                .foregroundStyle(FreeVoicePalette.blue)
            Text(title)
                .font(.title3.bold())
                .foregroundStyle(FreeVoicePalette.ink)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(FreeVoicePalette.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FreeVoicePalette.background)
    }
}

private enum AppTab: Hashable {
    case home
    case calls
    case contacts
    case more
}

private enum FreeVoicePalette {
    static let blue = Color(red: 0.12, green: 0.48, blue: 0.91)
    static let paleBlue = Color(red: 0.89, green: 0.94, blue: 1.00)
    static let background = Color(red: 0.96, green: 0.98, blue: 1.00)
    static let ink = Color(red: 0.08, green: 0.13, blue: 0.21)
    static let secondary = Color(red: 0.39, green: 0.45, blue: 0.54)
    static let line = Color(red: 0.85, green: 0.89, blue: 0.95)
}

private struct AvailabilityLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon
                .font(.system(size: 6))
                .foregroundStyle(Color.green)
            configuration.title
        }
    }
}
