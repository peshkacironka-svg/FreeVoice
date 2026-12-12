private enum FreeVoiceICEConfiguration {
    static var servers: [RTCIceServer] {
        var servers = [
            RTCIceServer(urlStrings: ["stun:stun.l.google.com:19302"])
        ]

        // TURN credentials are injected through the app's build configuration.
        // Never commit TURN credentials to the public repository.
        let urls = Bundle.main.object(forInfoDictionaryKey: "FreeVoiceTURNURLs") as? [String] ?? []
        let username = Bundle.main.object(forInfoDictionaryKey: "FreeVoiceTURNUsername") as? String ?? ""
        let credential = Bundle.main.object(forInfoDictionaryKey: "FreeVoiceTURNCredential") as? String ?? ""

        if !urls.isEmpty, !username.isEmpty, !credential.isEmpty {
            servers.append(RTCIceServer(
                urlStrings: urls,
                username: username,
                credential: credential
            ))
        }
        return servers
    }
}

import AVFoundation
import Combine
import Foundation
import Supabase
import WebRTC

struct PhoneAccountMatch: Decodable {
    let userID: UUID
    let phoneDigits: String

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case phoneDigits = "phone_digits"
    }
}

@MainActor
final class InternetCallManager: ObservableObject {
    @Published private(set) var incomingCaller: String?
    @Published private(set) var activeContact: String?
    @Published private(set) var isCalling = false
    @Published private(set) var isConnected = false
    @Published private(set) var isSignalingReady = false
    @Published var errorMessage: String?

    private let client: SupabaseClient
    private let signaling: SupabaseCallSignalingClient
    private let coordinator: WebRTCCallCoordinator

    init(client: SupabaseClient, userID: UUID) {
        self.client = client
        signaling = SupabaseCallSignalingClient(client: client, localUserID: userID)
        coordinator = WebRTCCallCoordinator(
            localUserID: userID.uuidString,
            signaling: signaling,
            iceServers: FreeVoiceICEConfiguration.servers
        )

        signaling.onStateChanged = { [weak self] state in
            self?.isSignalingReady = state == .connected
        }
        coordinator.onIncomingInvitation = { [weak self] invitation in
            self?.incomingCaller = invitation.displayName ?? invitation.callerID
        }
        coordinator.onConnectionStateChanged = { [weak self] state in
            self?.isConnected = state == .connected
            if state == .failed {
                self?.errorMessage = "The Internet call could not establish a media connection. A TURN relay may be needed on this network."
            }
        }
        coordinator.onRemoteAudioTrack = { track in
            track.isEnabled = true
        }
        coordinator.onCallEnded = { [weak self] in
            self?.incomingCaller = nil
            self?.activeContact = nil
            self?.isCalling = false
            self?.isConnected = false
            self?.deactivateAudio()
        }
        coordinator.onError = { [weak self] message in
            self?.errorMessage = message
        }

        Task {
            do {
                try await coordinator.connect()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func lookupUsersByPhone(_ phoneNumbers: [String]) async throws -> [PhoneAccountMatch] {
        guard !phoneNumbers.isEmpty else { return [] }
        return try await client
            .rpc("lookup_call_users_by_phone", params: ["input_phones": phoneNumbers])
            .execute()
            .value
    }

    func call(email: String) async {
        let cleanedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedEmail.isEmpty else { return }
        guard !isCalling else { return }
        guard isSignalingReady else {
            errorMessage = "FreeVoice is still connecting to the call service. Please try again in a moment."
            return
        }

        do {
            let recipientID: String = try await client
                .rpc("lookup_call_user_by_email", params: ["input_email": cleanedEmail])
                .execute()
                .value
            guard let userID = UUID(uuidString: recipientID) else {
                throw InternetCallError.userNotFound
            }
            await call(userID: userID, displayName: cleanedEmail)
        } catch {
            errorMessage = error.localizedDescription
            deactivateAudio()
        }
    }

    func call(userID: UUID, displayName: String) async {
        guard !isCalling else { return }
        guard isSignalingReady else {
            errorMessage = "FreeVoice is still connecting to the call service. Please try again in a moment."
            return
        }

        do {
            try await prepareAudio()
            try await coordinator.startOutgoingCall(to: userID.uuidString, displayName: displayName)
            activeContact = displayName
            isCalling = true
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            deactivateAudio()
        }
    }

    func accept() async {
        do {
            try await prepareAudio()
            try await coordinator.acceptIncomingCall()
            activeContact = incomingCaller
            incomingCaller = nil
            isCalling = true
        } catch {
            errorMessage = error.localizedDescription
            deactivateAudio()
        }
    }

    func reject() async {
        do {
            try await coordinator.rejectIncomingCall()
        } catch {
            errorMessage = error.localizedDescription
        }
        incomingCaller = nil
    }

    func endCall() async {
        await coordinator.endCall()
        incomingCaller = nil
        activeContact = nil
        isCalling = false
        isConnected = false
        deactivateAudio()
    }

    func setMuted(_ muted: Bool) {
        coordinator.setMicrophoneEnabled(!muted)
    }

    private func prepareAudio() async throws {
        let session = AVAudioSession.sharedInstance()
        let microphoneGranted = await withCheckedContinuation { continuation in
            session.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
        guard microphoneGranted else {
            throw InternetCallError.microphonePermissionDenied
        }
        try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetooth, .defaultToSpeaker])
        try session.setActive(true)
    }

    private func deactivateAudio() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

private enum InternetCallError: LocalizedError {
    case userNotFound
    case microphonePermissionDenied

    var errorDescription: String? {
        switch self {
        case .userNotFound:
            return "No FreeVoice account was found for that email address."
        case .microphonePermissionDenied:
            return "Microphone access is required for an Internet voice call. Enable it for FreeVoice in Settings."
        }
    }
}
