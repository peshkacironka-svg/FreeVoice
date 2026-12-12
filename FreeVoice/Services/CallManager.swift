import AVFoundation
import Combine
import Foundation
import MultipeerConnectivity

@MainActor
final class CallManager: ObservableObject {
    @Published private(set) var activeCall: CallSession?
    @Published private(set) var recentCalls: [CallSession] = []
    @Published private(set) var nearbyPeers: [MCPeerID] = []
    @Published var errorMessage: String?

    private let nearbyAudio: CallTransport = NearbyAudioService()
    private var activePeer: MCPeerID?
    private var outgoingTimeoutTask: Task<Void, Never>?
    private let callTone = CallTonePlayer()

    init() {
        nearbyAudio.onPeersChanged = { [weak self] peers in
            Task { @MainActor in self?.nearbyPeers = peers }
        }
        nearbyAudio.onIncomingCall = { [weak self] peer in
            Task { @MainActor in
                guard let self else { return }
                guard self.activeCall == nil else {
                    self.nearbyAudio.rejectIncomingCall()
                    return
                }
                self.activePeer = peer
                self.activeCall = CallSession(contactName: peer.displayName, status: .incoming)
                self.callTone.play()
            }
        }
        nearbyAudio.onConnected = { [weak self] peer in
            Task { @MainActor in
                guard let self, self.activePeer == peer, var call = self.activeCall else { return }
                self.outgoingTimeoutTask?.cancel()
                self.outgoingTimeoutTask = nil
                self.callTone.stop()
                call.status = .connected
                self.activeCall = call
            }
        }
        nearbyAudio.onDisconnected = { [weak self] peer in
            Task { @MainActor in
                guard let self, self.activePeer == peer, let call = self.activeCall else { return }
                self.outgoingTimeoutTask?.cancel()
                self.outgoingTimeoutTask = nil
                self.callTone.stop()
                if call.status == .connected {
                    self.recordCompletedCall(call)
                } else if call.status == .outgoing {
                    self.errorMessage = "The nearby call did not connect. The other iPhone may have declined or disconnected."
                }
                self.activeCall = nil
                self.activePeer = nil
            }
        }
        nearbyAudio.onError = { [weak self] message in
            Task { @MainActor in self?.errorMessage = message }
        }
        nearbyAudio.startDiscovery()
    }

    func startCall(with peer: MCPeerID) {
        guard activeCall == nil else { return }
        let call = CallSession(contactName: peer.displayName, status: .outgoing)
        activeCall = call
        activePeer = peer
        callTone.play()

        nearbyAudio.requestMicrophonePermission { [weak self] granted in
            Task { @MainActor in
                guard let self,
                      self.activeCall?.id == call.id,
                      self.activeCall?.status == .outgoing else { return }
                guard granted else {
                    self.finishCurrentCall()
                    self.errorMessage = "Microphone access is required to make a voice call. Enable it for FreeVoice in Settings."
                    return
                }
                self.nearbyAudio.invite(peer)
                self.startOutgoingTimeout(for: call, peer: peer)
            }
        }
    }

    func acceptCall() {
        guard let call = activeCall, call.status == .incoming else { return }
        nearbyAudio.requestMicrophonePermission { [weak self] granted in
            Task { @MainActor in
                guard let self,
                      self.activeCall?.id == call.id,
                      self.activeCall?.status == .incoming else { return }
                guard granted else {
                    self.nearbyAudio.rejectIncomingCall()
                    self.activeCall = nil
                    self.activePeer = nil
                    self.errorMessage = "Microphone access is required to answer. Enable it for FreeVoice in Settings."
                    return
                }
                self.callTone.stop()
                self.nearbyAudio.acceptIncomingCall()
            }
        }
    }

    func toggleMute() {
        guard var call = activeCall else { return }
        call.isMuted.toggle()
        nearbyAudio.setMuted(call.isMuted)
        activeCall = call
    }

    func toggleSpeaker() {
        guard var call = activeCall else { return }
        call.isSpeakerEnabled.toggle()
        nearbyAudio.setSpeakerEnabled(call.isSpeakerEnabled)
        activeCall = call
    }

    func endCall() {
        guard activeCall != nil else { return }
        finishCurrentCall()
    }

    func dismissError() {
        errorMessage = nil
    }

    private func startOutgoingTimeout(for call: CallSession, peer: MCPeerID) {
        outgoingTimeoutTask?.cancel()
        outgoingTimeoutTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: 35_000_000_000)
            } catch {
                return
            }
            guard let self,
                  self.activeCall?.id == call.id,
                  self.activeCall?.status == .outgoing,
                  self.activePeer == peer else { return }
            self.finishCurrentCall()
            self.errorMessage = "No answer from the nearby iPhone. The invitation timed out."
        }
    }

    private func finishCurrentCall() {
        outgoingTimeoutTask?.cancel()
        outgoingTimeoutTask = nil
        callTone.stop()
        if let peer = activePeer {
            nearbyAudio.endCall(with: peer)
        } else {
            nearbyAudio.endCall(with: nil)
        }
        activeCall = nil
        activePeer = nil
    }

    private func recordCompletedCall(_ call: CallSession) {
        recentCalls.insert(
            CallSession(
                contactName: call.contactName,
                status: .idle,
                isMuted: call.isMuted,
                isSpeakerEnabled: call.isSpeakerEnabled
            ),
            at: 0
        )
    }
}


/// Plays a local audible ring while a nearby call is waiting for an answer.
/// The short WAV is generated in memory, so no external sound asset is required.
private final class CallTonePlayer {
    private var player: AVAudioPlayer?

    func play() {
        guard player?.isPlaying != true,
              let data = Self.makeRingToneWAV(),
              let audioPlayer = try? AVAudioPlayer(data: data) else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        audioPlayer.numberOfLoops = -1
        audioPlayer.prepareToPlay()
        guard audioPlayer.play() else { return }
        player = audioPlayer
    }

    func stop() {
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private static func makeRingToneWAV() -> Data? {
        let sampleRate: UInt32 = 44_100
        let seconds = 2.0
        let frameCount = Int(Double(sampleRate) * seconds)
        let bytesPerSample: UInt16 = 2
        let dataSize = UInt32(frameCount * Int(bytesPerSample))
        var wav = Data()
        wav.append(contentsOf: Array("RIFF".utf8))
        wav.appendLE(UInt32(36) + dataSize)
        wav.append(contentsOf: Array("WAVEfmt ".utf8))
        wav.appendLE(UInt32(16))
        wav.appendLE(UInt16(1))
        wav.appendLE(UInt16(1))
        wav.appendLE(sampleRate)
        wav.appendLE(sampleRate * UInt32(bytesPerSample))
        wav.appendLE(bytesPerSample)
        wav.appendLE(UInt16(16))
        wav.append(contentsOf: Array("data".utf8))
        wav.appendLE(dataSize)

        for frame in 0..<frameCount {
            let time = Double(frame) / Double(sampleRate)
            let phase = time.truncatingRemainder(dividingBy: 2.0)
            let isTone = phase < 0.45 || (phase >= 0.65 && phase < 1.10)
            let frequency = phase < 0.65 ? 440.0 : 480.0
            let fade = min(1.0, phase * 30.0, max(0.0, (2.0 - phase) * 30.0))
            let sample = isTone ? sin(2.0 * Double.pi * frequency * time) * 0.18 * fade : 0.0
            let value = Int16(max(-1.0, min(1.0, sample)) * Double(Int16.max))
            wav.appendLE(UInt16(bitPattern: value))
        }
        return wav
    }
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { append(contentsOf: $0) }
    }
}
