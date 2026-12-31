import Foundation
import Testing
import KiteCore
import KiteEngine

/// The test of the saved token, with a stand-in for Cloudflare and for the Keychain.
@Suite struct TokenTestTests {
    /// Answers each request for a record with the next of these statuses.
    private actor Cloudflare: HTTPTransport {
        private(set) var requests = 0
        private let statuses: [Int]
        init(_ statuses: Int...) { self.statuses = statuses }
        func send(_ request: URLRequest, limit: Int) async throws -> HTTPResponse {
            requests += 1
            guard requests <= statuses.count, let url = request.url,
                  let name = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "name" })?.value else {
                throw DDNSError.invalidResponse
            }
            let id = String(repeating: "b", count: 32)
            let body = """
                {"success":true,"result":[{"id":"\(id)","name":"\(name)","type":"A","content":"192.0.2.1"}],\
                "result_info":{"page":1,"total_pages":1,"count":1,"total_count":1}}
                """
            return HTTPResponse(data: Data(body.utf8), status: statuses[requests - 1])
        }
    }

    /// A store in a new temporary folder, with these records saved.
    private static func makeStore(records names: String...) throws -> SharedStore {
        let store = try SharedStore(directory: .temporaryDirectory.appending(path: "KiteCoreTests-\(UUID().uuidString)"))
        try store.save(settings(names))
        return store
    }
    private static func settings(_ names: [String]) -> Configuration {
        var settings = Configuration()
        settings.records = names.map {
            var record = RecordConfiguration()
            record.zoneID = String(repeating: "a", count: 32); record.name = $0
            return record
        }
        return settings
    }

    /// Another copy of Kite removed the last record and left the token, while this one still shows it.
    @Test func withoutASavedRecordNothingIsTested() async throws {
        let store = try Self.makeStore(records: "home.example.com")
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try store.save(Self.settings([]))
        let cloudflare = Cloudflare(200)
        var tokenWasRead = false
        let tested = try await store.testToken({ tokenWasRead = true; return "fixture" }, transport: cloudflare)
        #expect(!tested)
        #expect(!tokenWasRead)
        #expect(await cloudflare.requests == 0)
    }

    @Test func theTokenPassesOnceEveryRecordWasRead() async throws {
        let store = try Self.makeStore(records: "home.example.com", "office.example.com")
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let cloudflare = Cloudflare(200, 200)
        let tested = try await store.testToken({ "fixture" }, transport: cloudflare)
        #expect(tested)
        #expect(await cloudflare.requests == 2)
    }

    @Test func theTokenFailsWhenOneRecordCannotBeRead() async throws {
        let store = try Self.makeStore(records: "home.example.com", "office.example.com")
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let cloudflare = Cloudflare(200, 403)
        await #expect(throws: DDNSError.authentication) {
            try await store.testToken({ "fixture" }, transport: cloudflare)
        }
        #expect(await cloudflare.requests == 2)
    }

    /// Cloudflare's wait holds the next test back too, without another request.
    @Test func cloudflaresWaitIsKept() async throws {
        let store = try Self.makeStore(records: "home.example.com")
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let cloudflare = Cloudflare(429, 200)
        for _ in 1...2 {
            let error = await #expect(throws: DDNSError.self) {
                try await store.testToken({ "fixture" }, transport: cloudflare)
            }
            guard case .rateLimited(let until)? = error else { Issue.record("It didn't say to wait"); return }
            #expect(until > Date())
        }
        #expect(await cloudflare.requests == 1)
    }

    /// After the Mac's clock is set back, a wait that the later clock saved doesn't hold the test back.
    @Test func aWaitThatALaterClockSavedDoesNotStopTheTest() async throws {
        let store = try Self.makeStore(records: "home.example.com")
        defer { try? FileManager.default.removeItem(at: store.directory) }
        var status = UpdateStatus()
        status.lastCheck = Date(timeIntervalSinceNow: 3600); status.cooldownUntil = Date(timeIntervalSinceNow: 7200)
        try store.save(status)
        let tested = try await store.testToken({ "fixture" }, transport: Cloudflare(200))
        #expect(tested)
    }
}
