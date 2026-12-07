import Foundation

public enum AppIdentity {
    public static let app = "com.fahlsing.DDNS"
    public static let helper = "com.fahlsing.DDNS.Helper"
    public static let group = "PUT2KYMV2W.com.fahlsing.DDNS.shared"
    public static let keychain = "PUT2KYMV2W.com.fahlsing.DDNS"
    public static let service = group + ".helper"
    public static let agentPlist = helper + ".plist"
}

public enum RecordType: String, Codable, CaseIterable, Sendable { case A, AAAA }

public struct RecordConfiguration: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var zoneID = ""
    public var name = ""
    public var type: RecordType = .A
    public var enabled = true
    public init() {}

    public func validated() throws -> Self {
        var result = self
        result.zoneID = zoneID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard result.zoneID.count == 32, result.zoneID.allSatisfy({ $0.isHexDigit && $0.isASCII }) else {
            throw DDNSError.invalidConfiguration("Enter the 32-character Cloudflare zone ID.")
        }
        result.name = try DNSName.normalize(name)
        return result
    }
}

public enum DNSName {
    public static func normalize(_ input: String) throws -> String {
        var name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.hasSuffix(".") { name.removeLast() }
        // Foundation applies IDNA to the host; reject URL syntax before parsing.
        guard !name.isEmpty, !name.contains(where: { "/:@?#%\\".contains($0) || $0.isWhitespace }),
              let url = URL(string: "https://" + name),
              let host = URLComponents(url: url, resolvingAgainstBaseURL: false)?.encodedHost,
              !host.isEmpty else { throw DDNSError.invalidConfiguration("Enter an exact DNS name.") }
        let normalized = host.lowercased()
        let labels = normalized.split(separator: ".", omittingEmptySubsequences: false)
        guard normalized.utf8.count <= 253, labels.count >= 2,
              labels.allSatisfy({ label in
                  (1...63).contains(label.utf8.count) && label.first != "-" && label.last != "-"
                  && label.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
              }) else { throw DDNSError.invalidConfiguration("Enter a valid full DNS name, such as home.example.com.") }
        return normalized
    }
}

/// The network that "Designated network only" allows. The interface and its
/// router's hardware address tell networks apart without the Wi-Fi name, which
/// macOS reveals only to a process with Location access; the background helper
/// can't get that permission, so a match must not depend on it.
public struct NetworkBinding: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case wifi, ethernet }
    public var kind: Kind
    public var interface: String
    public var routerHardwareAddress: String
    public init(kind: Kind, interface: String, routerHardwareAddress: String) {
        self.kind = kind; self.interface = interface; self.routerHardwareAddress = routerHardwareAddress
    }
}

public enum NetworkPolicy: Codable, Equatable, Sendable {
    case followCurrent
    case designated(NetworkBinding)
}

public struct Configuration: Codable, Equatable, Sendable {
    public var schemaVersion = 1
    public var revision = UUID()
    public var updateIntervalSeconds = 300
    public var backgroundUpdatesRequested = false
    public var networkPolicy: NetworkPolicy = .followCurrent
    public var dryRun = false
    public var records: [RecordConfiguration] = []
    public init() {}

    public func validated() throws -> Self {
        guard schemaVersion == 1 else { throw DDNSError.unsupportedSchema }
        guard (60...86400).contains(updateIntervalSeconds), records.count <= 100 else {
            throw DDNSError.invalidConfiguration("Use an interval from 60 to 86,400 seconds and at most 100 records.")
        }
        var result = self
        result.records = try records.map { try $0.validated() }
        let keys = result.records.map { "\($0.zoneID)/\($0.name)/\($0.type.rawValue)" }
        guard Set(keys).count == keys.count, Set(records.map(\.id)).count == records.count else {
            throw DDNSError.invalidConfiguration("Each zone, name and record type can appear only once.")
        }
        if case .designated(let binding) = networkPolicy {
            guard !binding.interface.isEmpty, !binding.routerHardwareAddress.isEmpty else {
                throw DDNSError.invalidConfiguration("Choose an identifiable network before restricting updates.")
            }
        }
        return result
    }
}

public enum DDNSError: Error, LocalizedError, Equatable, Sendable {
    case invalidConfiguration(String), unsupportedSchema, storage, busy, missingToken, keychain(Int32)
    case invalidAddress, invalidResponse, tooManyRecords, recordMissing, identityChanged, authentication
    case http(Int), rateLimited(Date), networkChanged, paused(String), timeout, helperUnavailable

    public var errorDescription: String? {
        switch self {
        case .invalidConfiguration(let text), .paused(let text): text
        case .unsupportedSchema: "These settings were saved by an unsupported app version. They have been preserved."
        case .storage: "The shared settings could not be read or saved. Updates have stopped."
        case .busy: "Another check or settings change is still finishing. Try again shortly."
        case .missingToken: "Add a Cloudflare API token in Settings."
        case .keychain: "The token is unavailable in Keychain. Unlock your keychain or replace the token."
        case .invalidAddress: "The address service did not return a public address of the expected type."
        case .invalidResponse: "The service returned an incomplete or unexpected response."
        case .tooManyRecords: "More than one matching DNS record exists. Choose an unambiguous record."
        case .recordMissing: "No matching DNS record exists in this zone."
        case .identityChanged: "The DNS record changed during this check. No further changes were made."
        case .authentication: "Cloudflare rejected the token or its permissions. Check access to this zone."
        case .http(let code): "The service returned HTTP \(code)."
        case .rateLimited: "Cloudflare asked us to wait. Checks will resume after its cooldown."
        case .networkChanged: "The connection changed. Waiting for a fresh check."
        case .timeout: "The check exceeded its time limit."
        case .helperUnavailable: "Background updates are enabled, but the helper is not responding."
        }
    }
}

public func safeDescription(_ error: any Error) -> String {
    if let error = error as? DDNSError { return error.localizedDescription }
    if error is CancellationError { return "The check was cancelled; a submitted change may still have completed." }
    // Never persist HTTP bodies, arbitrary NSError text, or Keychain data.
    if error is URLError { return "A secure connection could not be completed. Check your internet connection." }
    return "The operation could not be completed. Try again or review your settings."
}
