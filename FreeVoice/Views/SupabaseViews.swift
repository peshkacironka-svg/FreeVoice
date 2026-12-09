import SwiftUI
import Supabase
import Contacts
import MessageUI
import UIKit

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
                            otp = String(newValue.filter(\.isNumber).prefix(6))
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

struct InternetCallHome: View {
    @StateObject private var manager: InternetCallManager

    init(client: SupabaseClient, userID: UUID) {
        _manager = StateObject(wrappedValue: InternetCallManager(client: client, userID: userID))
    }

    var body: some View {
        VStack(spacing: 14) {
            InternetCallPanel(manager: manager)
            ContactsDirectoryView(manager: manager)
        }
    }
}

struct InternetCallPanel: View {
    @ObservedObject var manager: InternetCallManager
    @State private var recipientEmail = ""
    @State private var isMuted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 10) {
                Image(systemName: "globe")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.green)
                    .frame(width: 38, height: 38)
                    .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Internet voice call")
                        .font(.headline)
                    Text("Free calls over the internet")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(manager.isConnected ? "Connected" : (manager.isSignalingReady ? "Ready" : "Connecting…"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(manager.isConnected ? .green : .secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background((manager.isConnected ? Color.green : Color.secondary).opacity(0.12), in: Capsule())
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
        .padding(18)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.primary.opacity(0.05), lineWidth: 1)
        }
    }
}

@MainActor
private struct ContactsDirectoryView: View {
    @ObservedObject var manager: InternetCallManager
    @Environment(\.scenePhase) private var scenePhase
    @State private var authorizationStatus = CNContactStore.authorizationStatus(for: .contacts)
    @State private var contacts: [LocalPhoneContact] = []
    @State private var searchText = ""
    @State private var isLoadingContacts = false
    @State private var isMatching = false
    @State private var hasCheckedMatches = false
    @State private var phoneMatches: [String: UUID] = [:]
    @State private var smsDraft: SMSDraft?
    @State private var errorMessage: String?

    private var hasContactsAccess: Bool {
        if authorizationStatus == .authorized { return true }
        if #available(iOS 18.0, *), authorizationStatus == .limited { return true }
        return false
    }

    private var filteredContacts: [LocalPhoneContact] {
        guard !searchText.isEmpty else { return contacts }
        return contacts.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
                || $0.phoneNumbers.contains { $0.localizedCaseInsensitiveContains(searchText) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.green)
                    .frame(width: 38, height: 38)
                    .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Contacts")
                        .font(.headline)
                    Text("Your people, one tap away")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if hasContactsAccess {
                    Text("\(contacts.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
                }
            }

            if hasContactsAccess {
                Text("Find friends already on FreeVoice. Your contacts are checked only when you choose to search; they are never saved to your account.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    findFreeVoiceFriends()
                } label: {
                    HStack {
                        if isMatching {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: "person.2.badge.magnifyingglass")
                        }
                        Text(isMatching ? "Checking contacts…" : "Find FreeVoice friends")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(isMatching || isLoadingContacts || contacts.isEmpty)

                if hasCheckedMatches {
                    let matchedUsers = Set(phoneMatches.values)
                    Text(matchedUsers.isEmpty
                         ? "No FreeVoice accounts found in your contacts yet."
                         : "\(matchedUsers.count) FreeVoice friend(s) found.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search contacts", text: $searchText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 11)
                .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 13, style: .continuous))

                if isLoadingContacts {
                    ProgressView("Loading iPhone contacts…")
                        .frame(maxWidth: .infinity)
                } else if contacts.isEmpty {
                    Text("No contacts with phone numbers were found.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredContacts) { contact in
                            contactRow(contact)
                            if contact.id != filteredContacts.last?.id {
                                Divider()
                            }
                        }
                    }
                }
            } else if authorizationStatus == .denied || authorizationStatus == .restricted {
                Text("Contacts access is disabled. Open iPhone Settings → Apps → FreeVoice → Contacts and allow access.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Open Settings") {
                    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                    UIApplication.shared.open(url)
                }
                .buttonStyle(.bordered)
            } else {
                Text("Allow FreeVoice to read your iPhone contacts so you can find friends and call them.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Allow access to contacts") {
                    requestContactsAccess()
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .padding(18)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.primary.opacity(0.05), lineWidth: 1)
        }
        .onAppear(perform: refreshAuthorization)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshAuthorization() }
        }
        .sheet(item: $smsDraft) { draft in
            SMSMessageComposer(draft: draft)
        }
    }

    @ViewBuilder
    private func contactRow(_ contact: LocalPhoneContact) -> some View {
        let matchedUserID = contact.phoneNumbers
            .compactMap { normalizedPhoneDigits($0) }
            .compactMap { phoneMatches[$0] }
            .first
        let firstPhoneDigits = contact.phoneNumbers.first.flatMap { normalizedPhoneDigits($0) }

        HStack(spacing: 10) {
            Image(systemName: "person.fill")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 40, height: 40)
                .background(Color(uiColor: .tertiarySystemFill), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(contact.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(contact.phoneNumbers.joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if let matchedUserID {
                Button {
                    Task { await manager.call(userID: matchedUserID, displayName: contact.name) }
                } label: {
                    Label("FreeVoice", systemImage: "phone.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(!manager.isSignalingReady || manager.isCalling)
            } else if hasCheckedMatches, firstPhoneDigits != nil {
                Button {
                    inviteBySMS(contact)
                } label: {
                    Label("Invite", systemImage: "message")
                }
                .buttonStyle(.bordered)
            }

            if let firstPhoneDigits, let url = URL(string: "tel:+\(firstPhoneDigits)") {
                Link(destination: url) {
                    Image(systemName: "phone")
                        .padding(8)
                }
                .accessibilityLabel("Call using your phone service")
            }
        }
        .padding(.vertical, 8)
    } 

    private func refreshAuthorization() {
        authorizationStatus = CNContactStore.authorizationStatus(for: .contacts)
        if hasContactsAccess {
            loadContacts()
        }
    }

    private func requestContactsAccess() {
        CNContactStore().requestAccess(for: .contacts) { granted, _ in
            DispatchQueue.main.async {
                authorizationStatus = CNContactStore.authorizationStatus(for: .contacts)
                if granted || hasContactsAccess {
                    loadContacts()
                }
            }
        }
    }

    private func loadContacts() {
        guard hasContactsAccess, !isLoadingContacts else { return }
        isLoadingContacts = true

        DispatchQueue.global(qos: .userInitiated).async {
            let keys: [CNKeyDescriptor] = [
                CNContactIdentifierKey as CNKeyDescriptor,
                CNContactGivenNameKey as CNKeyDescriptor,
                CNContactFamilyNameKey as CNKeyDescriptor,
                CNContactPhoneNumbersKey as CNKeyDescriptor
            ]
            let request = CNContactFetchRequest(keysToFetch: keys)
            request.sortOrder = .userDefault
            var loadedContacts: [LocalPhoneContact] = []

            do {
                try CNContactStore().enumerateContacts(with: request) { contact, _ in
                    let phoneNumbers = contact.phoneNumbers.map { $0.value.stringValue }
                    guard !phoneNumbers.isEmpty else { return }
                    // Avoid CNContactFormatter: it may access unrequested properties
                    // (such as middleName), raising an Objective-C exception.
                    let displayName = [contact.givenName, contact.familyName]
                        .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                        .joined(separator: " ")
                    let safeDisplayName = displayName.isEmpty
                        ? (phoneNumbers.first ?? "Unknown contact")
                        : displayName
                    loadedContacts.append(
                        LocalPhoneContact(
                            id: contact.identifier,
                            name: safeDisplayName,
                            phoneNumbers: phoneNumbers
                        )
                    )
                }
                loadedContacts.sort {
                    $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
                }
                DispatchQueue.main.async {
                    contacts = loadedContacts
                    isLoadingContacts = false
                    hasCheckedMatches = false
                    phoneMatches = [:]
                }
            } catch {
                DispatchQueue.main.async {
                    contacts = []
                    isLoadingContacts = false
                    errorMessage = "Could not read contacts: \(error.localizedDescription)"
                }
            }
        }
    }

    private func findFreeVoiceFriends() {
        guard !isMatching else { return }
        isMatching = true
        errorMessage = nil
        phoneMatches = [:]

        Task {
            do {
                let allNumbers = Set(contacts.flatMap(\.phoneNumbers).compactMap { normalizedPhoneDigits($0) })
                let numbers = Array(allNumbers)
                var foundMatches: [String: UUID] = [:]

                for start in stride(from: 0, to: numbers.count, by: 500) {
                    let end = min(start + 500, numbers.count)
                    let chunk = Array(numbers[start..<end])
                    let matches = try await manager.lookupUsersByPhone(chunk)
                    for match in matches {
                        foundMatches[match.phoneDigits] = match.userID
                    }
                }

                phoneMatches = foundMatches
                hasCheckedMatches = true
            } catch {
                errorMessage = "Could not check FreeVoice accounts: \(error.localizedDescription)"
            }
            isMatching = false
        }
    }

    private func inviteBySMS(_ contact: LocalPhoneContact) {
        guard let rawNumber = contact.phoneNumbers.first,
              let digits = normalizedPhoneDigits(rawNumber) else { return }
        guard MFMessageComposeViewController.canSendText() else {
            errorMessage = "SMS messaging is not available on this iPhone."
            return
        }
        smsDraft = SMSDraft(
            recipient: "+\(digits)",
            body: "Hi! I'm trying FreeVoice for voice calls. Would you like to try it with me?"
        )
    }

    private func normalizedPhoneDigits(_ rawNumber: String) -> String? {
        var digits = String(rawNumber.filter(\.isNumber))
        guard !digits.isEmpty else { return nil }

        if digits.hasPrefix("00") {
            digits = String(digits.dropFirst(2))
        } else if Locale.current.regionCode == "GR",
                  digits.count == 10,
                  (digits.hasPrefix("69") || digits.hasPrefix("2")) {
            digits = "30" + digits
        }
        return digits
    }
}

private struct LocalPhoneContact: Identifiable {
    let id: String
    let name: String
    let phoneNumbers: [String]
}

private struct SMSDraft: Identifiable {
    let id = UUID()
    let recipient: String
    let body: String
}

private struct SMSMessageComposer: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let draft: SMSDraft

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let controller = MFMessageComposeViewController()
        controller.recipients = [draft.recipient]
        controller.body = draft.body
        controller.messageComposeDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: MFMessageComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(dismiss: { dismiss() })
    }

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        private let dismiss: () -> Void

        init(dismiss: @escaping () -> Void) {
            self.dismiss = dismiss
        }

        func messageComposeViewController(
            _ controller: MFMessageComposeViewController,
            didFinishWith result: MessageComposeResult
        ) {
            dismiss()
        }
    }
}
