import Foundation
import XPC

public struct HelperRequest: Codable, Sendable {
    public enum Command: String, Codable, Sendable { case status, check, cancel, reload }
    public var id: UUID
    public var command: Command
    public var revision: UUID?
    public init(_ command: Command, revision: UUID? = nil) { id = UUID(); self.command = command; self.revision = revision }
}

public struct HelperReply: Codable, Sendable {
    public var id: UUID
    public var accepted: Bool
    public var revision: UUID?
    public var status: UpdateStatus?
    public var credentialAvailable: Bool
    public init(id: UUID, accepted: Bool, revision: UUID?, status: UpdateStatus?, credentialAvailable: Bool) {
        self.id = id; self.accepted = accepted; self.revision = revision; self.status = status
        self.credentialAvailable = credentialAvailable
    }
}

public enum HelperClient {
    public static func send(_ request: HelperRequest) async throws -> HelperReply {
        let session = try XPCSession(machService: AppIdentity.service, options: .inactive,
                                    requirement: .isFromSameTeam(andMatchesSigningIdentifier: AppIdentity.helper))
        try session.activate()
        defer { session.cancel(reason: "Request finished") }
        return try await withThrowingTaskGroup(of: HelperReply.self) { group in
            group.addTask {
                try await withTaskCancellationHandler {
                    try await withCheckedThrowingContinuation { continuation in
                        do {
                            try session.send(request) { (result: Result<HelperReply, any Error>) in
                                continuation.resume(with: result)
                            }
                        } catch { continuation.resume(throwing: error) }
                    }
                } onCancel: { session.cancel(reason: "Request cancelled") }
            }
            group.addTask { try await Task.sleep(for: .seconds(5)); throw DDNSError.helperUnavailable }
            defer { group.cancelAll() }
            guard let reply = try await group.next(), reply.id == request.id else { throw DDNSError.helperUnavailable }
            return reply
        }
    }
}
