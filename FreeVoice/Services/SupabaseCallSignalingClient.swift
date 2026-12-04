import Foundation
import Supabase

/// Supabase-backed signaling for the existing WebRTC coordinator.
/// Only the publishable key is used by the iOS client; RLS remains the authority.
@MainActor
final class SupabaseCallSignalingClient: CallSignalingClient {
    private let client: SupabaseClient
    private let localUserID: UUID

    private var channel: RealtimeChannelV2?
    private var listenerTask: Task<Void, Never>?
    private var callIDs: [UUID: Int64] = [:]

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

        let channel = await client.channel("freevoice-signals-\(localUserID.uuidString.lowercased())")
        let changes = await channel.postgresChange(
            InsertAction.self,
            schema: "public",
            table: "call_signals",
            filter: .eq("receiver_id", value: localUserID.uuidString)
        )

        await channel.subscribe()
        self.channel = channel
        onStateChanged?(.connected)

        listenerTask = Task { [weak self] in
            for await change in changes {
                guard !Task.isCancelled else { break }
                do {
                    let row = try change.decodeRecord(as: CallSignalRow.self, decoder: JSONDecoder())
                    guard let self else { break }
                    self.callIDs[row.signalData.callID] = row.callID
                    self.onMessage?(row.signalData)
                } catch {
                    self?.onError?(error.localizedDescription)
                }
            }
        }
    }

    func send(_ message: CallSignalMessage) async throws {
        guard let senderID = UUID(uuidString: message.senderID),
              let receiverID = UUID(uuidString: message.recipientID),
              senderID == localUserID,
              senderID != receiverID else {
            throw SupabaseCallSignalingError.invalidParticipant
        }

        let databaseCallID: Int64
        if let existingID = callIDs[message.callID] {
            databaseCallID = existingID
        } else if message.type == .invitation {
            let inserted: CallRecordID = try await client
                .from("calls")
                .insert(
                    CallRecordInsert(
                        callerID: senderID,
                        receiverID: receiverID,
                        clientCallID: message.callID
                    )
                )
                .select("id")
                .single()
                .execute()
                .value
            databaseCallID = inserted.id
            callIDs[message.callID] = inserted.id
        } else {
            let existing: CallRecordID = try await client
                .from("calls")
                .select("id")
                .eq("client_call_id", value: message.callID.uuidString)
                .single()
                .execute()
                .value
            databaseCallID = existing.id
            callIDs[message.callID] = existing.id
        }

        try await client
            .from("call_signals")
            .insert(
                CallSignalInsert(
                    callID: databaseCallID,
                    senderID: senderID,
                    receiverID: receiverID,
                    signalType: message.type.rawValue,
                    signalData: message
                )
            )
            .execute()
    }

    func disconnect() {
        listenerTask?.cancel()
        listenerTask = nil
        if let channel {
            Task { await channel.unsubscribe() }
        }
        channel = nil
        callIDs.removeAll()
        onStateChanged?(.disconnected)
    }
}

private struct CallRecordInsert: Encodable {
    let callerID: UUID
    let receiverID: UUID
    let clientCallID: UUID

    enum CodingKeys: String, CodingKey {
        case callerID = "caller_id"
        case receiverID = "receiver_id"
        case clientCallID = "client_call_id"
    }
}

private struct CallRecordID: Decodable {
    let id: Int64
}

private struct CallSignalInsert: Encodable {
    let callID: Int64
    let senderID: UUID
    let receiverID: UUID
    let signalType: String
    let signalData: CallSignalMessage

    enum CodingKeys: String, CodingKey {
        case callID = "call_id"
        case senderID = "sender_id"
        case receiverID = "receiver_id"
        case signalType = "signal_type"
        case signalData = "signal_data"
    }
}

private struct CallSignalRow: Decodable {
    let callID: Int64
    let signalData: CallSignalMessage

    enum CodingKeys: String, CodingKey {
        case callID = "call_id"
        case signalData = "signal_data"
    }
}

enum SupabaseCallSignalingError: LocalizedError {
    case invalidParticipant

    var errorDescription: String? {
        switch self {
        case .invalidParticipant:
            return "The call participants do not match the signed-in Supabase user."
        }
    }
}
