import Foundation

public struct RecordOutcome: Codable, Identifiable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable { case unchanged, updated, preview, failed }
    public var id: UUID
    public var kind: Kind
    public var message: String
    public var address: String?
    public init(id: UUID, kind: Kind, message: String, address: String? = nil) {
        self.id = id; self.kind = kind; self.message = message; self.address = address
    }
}

public struct UpdateStatus: Codable, Sendable {
    public var schemaVersion = 1
    public var configurationRevision: UUID?
    public var runID: UUID?
    public var lastCheck: Date?
    public var lastSuccessfulCheck: Date?
    public var lastUpdate: Date?
    public var nextDue: Date?
    public var cooldownUntil: Date?
    public var blockedRevision: UUID?
    public var summary = "Add a token and DNS records to get started."
    public var outcomes: [RecordOutcome] = []
    public init() {}
}
