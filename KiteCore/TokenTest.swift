import Foundation
import KiteEngine

extension SharedStore {
    /// Tests the saved token by reading every saved record. It changes no DNS.
    ///
    /// It goes by the records in the store, which another copy of Kite may have changed since the
    /// app read them. False means that none is saved: the token wasn't read and nothing was tested.
    public func testToken(_ token: () throws -> String = { try CredentialStore().read() },
                          transport: any HTTPTransport = SystemHTTPTransport()) async throws -> Bool {
        let lock = try self.lock(); defer { withExtendedLifetime(lock) {} }
        let records = try self.configuration().records
        guard !records.isEmpty else { return false }
        var status = try self.status()
        if let cooldown = status.cooldownUntil, cooldown > Date() { throw DDNSError.rateLimited(cooldown) }
        let client = CloudflareClient(token: try token(), transport: transport)
        let context = PassContext()
        do {
            for record in records { try await client.checkRecordAccess(record, context: context) }
        } catch DDNSError.rateLimited(let until) {
            status.cooldownUntil = until; try save(status)
            throw DDNSError.rateLimited(until)
        }
        return true
    }
}
