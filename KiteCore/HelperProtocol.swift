import Foundation
import XPC
import Synchronization
import KiteEngine

public struct HelperRequest: Codable, Sendable {
    public enum Command: String, Codable, Sendable { case status, check, cancel, reload }
    public var id: UUID
    public var command: Command
    public var revision: UUID?
    public init(_ command: Command, revision: UUID? = nil) { id = UUID(); self.command = command; self.revision = revision }

    /// Whether the helper does this, when the settings it reads have `revision`, or nil if it can't
    /// read them. It checks and reloads only for the settings the app meant.
    public func isAccepted(revision: UUID?) -> Bool {
        switch command {
        case .status, .cancel: true
        case .check, .reload: revision != nil && self.revision == revision
        }
    }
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

    /// Why the helper can't check, though it answers. It leaves out the settings' revision or the
    /// status only when it can't read them.
    public var problem: DDNSError? { revision == nil || status == nil ? .storage : nil }
}

extension UpdateStatus {
    /// Whether this is the result of a whole check of these settings that wasn't there in
    /// `earlier`. During a check the engine saves the records it has finished so far, under a new
    /// run ID, so a check has ended only once every enabled record has an outcome.
    public func isFinishedCheck(after earlier: UpdateStatus?, of configuration: Configuration) -> Bool {
        runID != nil && runID != earlier?.runID && configurationRevision == configuration.revision
            && outcomes.count >= configuration.records.count(where: \.enabled)
    }
}

public enum HelperClient {
    /// Asks the helper, and throws `DDNSError.helperUnavailable` if it doesn't answer, however XPC
    /// words that.
    public static func send(_ request: HelperRequest) async throws -> HelperReply {
        do { return try await exchange(request) }
        catch let error as DDNSError { throw error }
        catch let error as CancellationError { throw error }
        catch { throw DDNSError.helperUnavailable }
    }
    private static func exchange(_ request: HelperRequest) async throws -> HelperReply {
        let session = try XPCSession(machService: AppIdentity.service, options: .inactive,
                                    requirement: .isFromSameTeam(andMatchesSigningIdentifier: AppIdentity.helper))
        try session.activate()
        defer { session.cancel(reason: "Request finished") }
        let waiter = ReplyWaiter()
        let timeout = Task {
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            waiter.finish(.failure(DDNSError.helperUnavailable))
            session.cancel(reason: "Request timed out")
        }
        defer { timeout.cancel() }
        let reply = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                waiter.install(continuation)
                do { try session.send(request) { (result: Result<HelperReply, any Error>) in waiter.finish(result) } }
                catch { waiter.finish(.failure(error)) }
            }
        } onCancel: {
            waiter.finish(.failure(CancellationError()))
            session.cancel(reason: "Request cancelled")
        }
        guard reply.id == request.id else { throw DDNSError.helperUnavailable }
        return reply
    }
}

// XPC cancellation does not promise to invoke a pending reply handler. Resolve
// the waiter ourselves, exactly once, rather than awaiting an unbounded child.
private final class ReplyWaiter: Sendable {
    private struct State {
        var continuation: CheckedContinuation<HelperReply, any Error>?
        var result: Result<HelperReply, any Error>?
    }
    private let state = Mutex(State())
    func install(_ continuation: CheckedContinuation<HelperReply, any Error>) {
        let ready: Result<HelperReply, any Error>? = state.withLock { state in
            if let result = state.result { return result }
            state.continuation = continuation
            return nil
        }
        if let ready { continuation.resume(with: ready) }
    }
    func finish(_ result: Result<HelperReply, any Error>) {
        let continuation = state.withLock { state in
            guard state.result == nil else { return nil as CheckedContinuation<HelperReply, any Error>? }
            state.result = result
            let continuation = state.continuation; state.continuation = nil
            return continuation
        }
        continuation?.resume(with: result)
    }
}
