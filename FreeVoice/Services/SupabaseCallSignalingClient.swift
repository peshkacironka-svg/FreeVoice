import Foundation
import Supabase

/// Authenticated signaling backed by the call_sessions/call_signals schema.
/// WebRTC media is peer-to-peer; Supabase carries only call state and SDP/ICE.
@MainActor
final class SupabaseCallSignalingClient: CallSignalingClient {
    private let client: SupabaseClient
    private let localUserID: UUID

    private var channel: RealtimeChannelV2?
    private var listenerTasks: [Task<Void, Never>] = []

    var onMessage: ((CallSignalMessage) -> Void)?
    var onStateChanged: ((CallSignalingState) -> Void)?
    var onError: ((String) -> Void)?

    init(client: SupabaseClient, localUserID: UUID) {
        self.client = client
        self.localUserID = localUserID
    }

    func connect() async throws {
        guard channel == nil else { return }
        onStateChanged?(.connecting)

        let channel = await client.channel("freevoice-call-events-\(localUserID.uuidString.lowercased())")

        // Register every Postgres Changes stream before subscribing.
        let incomingCalls = await channel.postgresChange(
            InsertAction.self,
            schema: "public",
            table: "call_sessions",
            filter: .eq("callee_id", value: localUserID.uuidString)
        )
        let outgoingCallUpdates = await channel.postgresChange(
            UpdateAction.self,
            schema: "public",
            table: "call_sessions",
            filter: .eq("caller_id", value: localUserID.uuidString)
        )
        let incomingSignals = await channel.postgresChange(
            InsertAction.self,
            schema: "public",
            table: "call_signals",
            filter: .eq("recipient_id", value: localUserID.uuidString)
        )

        await channel.subscribe()
        self.channel = channel
        onStateChanged?(.connected)

        listenerTasks = [
            Task { [weak self] in
                for await change in incomingCalls {
                    guard !Task.isCancelled, let self else { break }
                    do {
                        let row = try change.decodeRecord(as: CallSessionRow.self, decoder: JSONDecoder())
                        self.onMessage?(CallSignalMessage(
                            callID: row.id,
                            senderID: row.callerID.uuidString,
                            recipientID: row.calleeID.uuidString,
                            type: .invitation
                        ))
                    } catch {
                        self.onError?(error.localizedDescription)
                    }
                }
            },
            Task { [weak self] in
                for await change in outgoingCallUpdates {
                    guard !Task.isCancelled, let self else { break }
                    do {
                        let row = try change.decodeRecord(as: CallSessionRow.self, decoder: JSONDecoder())
                        let type: CallSignalType
                        switch row.status {
                        case "accepted": type = .accepted
                        case "rejected", "missed": type = .rejected
                        default: continue
                        }
                        self.onMessage?(CallSignalMessage(
                            callID: row.id,
                            senderID: row.calleeID.uuidString,
                            recipientID: row.callerID.uuidString,
                            type: type
                        ))
                    } catch {
                        self.onError?(error.localizedDescription)
                    }
                }
            },
            Task { [weak self] in
                for await change in incomingSignals {
                    guard !Task.isCancelled, let self else { break }
                    do {
                        let row = try change.decodeRecord(as: CallSignalRow.self, decoder: JSONDecoder())
                        self.onMessage?(row.payload)
                    } catch {
                        self.onError?(error.localizedDescription)
                    }
                }
            }
        ]
    }

    func send(_ message: CallSignalMessage) async throws {
        guard let senderID = UUID(uuidString: message.senderID),
              let recipientID = UUID(uuidString: message.recipientID),
              senderID == localUserID,
              senderID != recipientID else {
            throw SupabaseCallSignalingError.invalidParticipant
        }

        switch message.type {
        case .invitation:
            try await client
                .from("call_sessions")
                .insert(CallSessionInsert(
                    id: message.callID,
                    callerID: senderID,
                    calleeID: recipientID
                ))
                .execute()

        case .accepted, .rejected:
            let status = message.type == .accepted ? "accepted" : "rejected"
            try await client
                .from("call_sessions")
                .update(CallSessionStatusUpdate(
                    status: status,
                    answeredAt: message.type == .accepted ? Date() : nil
                ))
                .eq("id", value: message.callID.uuidString)
                .execute()

        case .offer, .answer, .iceCandidate, .ended:
            let kind: String
            switch message.type {
            case .offer: kind = "offer"
            case .answer: kind = "answer"
            case .iceCandidate: kind = "ice_candidate"
            case .ended: kind = "hangup"
            default: throw SupabaseCallSignalingError.unsupportedSignal
            }

            try await client
                .from("call_signals")
                .insert(CallSignalInsert(
                    callID: message.callID,
                    senderID: senderID,
                    recipientID: recipientID,
                    kind: kind,
                    payload: message
                ))
                .execute()
        }
    }

    func disconnect() {
        listenerTasks.forEach { $0.cancel() }
        listenerTasks.removeAll()
        if let channel {
            Task { await channel.unsubscribe() }
        }
        channel = nil
        onStateChanged?(.disconnected)
    }
}

private struct CallSessionInsert: Encodable {
    let id: UUID
    let callerID: UUID
    let calleeID: UUID

    enum CodingKeys: String, CodingKey {
        case id
        case callerID = "caller_id"
        case calleeID = "callee_id"
    }
}

private struct CallSessionStatusUpdate: Encodable {
    let status: String
    let answeredAt: Date?

    enum CodingKeys: String, CodingKey {
        case status
        case answeredAt = "answered_at"
    }
}

private struct CallSessionRow: Decodable {
    let id: UUID
    let callerID: UUID
    let calleeID: UUID
    let status: String

    enum CodingKeys: String, CodingKey {
        case id
        case callerID = "caller_id"
        case calleeID = "callee_id"
        case status
    }
}

private struct CallSignalInsert: Encodable {
    let callID: UUID
    let senderID: UUID
    let recipientID: UUID
    let kind: String
    let payload: CallSignalMessage

    enum CodingKeys: String, CodingKey {
        case callID = "call_id"
        case senderID = "sender_id"
        case recipientID = "recipient_id"
        case kind
        case payload
    }
}

private struct CallSignalRow: Decodable {
    let payload: CallSignalMessage
}

enum SupabaseCallSignalingError: LocalizedError {
    case invalidParticipant
    case unsupportedSignal

    var errorDescription: String? {
        switch self {
        case .invalidParticipant:
            return "The call participants do not match the signed-in Supabase user."
        case .unsupportedSignal:
            return "This call signal is not supported by the configured database schema."
        }
    }
}
