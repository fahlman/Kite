import Foundation
import KiteCore
import KiteEngine

// The core saves and sends typed reasons. These turn them into the app's words,
// from its String Catalog, so translations cover them and saved results appear
// in the current language.

extension DDNSError {
    var message: LocalizedStringResource {
        switch self {
        case .invalidConfiguration(let problem): problem.message
        case .paused(let reason): reason.message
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
        case .http: "The service returned an error. If this continues, check your settings."
        case .rateLimited: "Kite was asked to slow down. Checks resume when the wait is over."
        case .networkChanged: "The connection changed. Waiting for a fresh check."
        case .timeout: "The check exceeded its time limit."
        case .helperUnavailable: "Background updates are enabled, but the helper is not responding."
        case .cancelled: "The check was cancelled; a submitted change may still have completed."
        case .connection: "A secure connection could not be completed. Check your internet connection."
        case .unexpected: "The operation could not be completed. Try again or review your settings."
        }
    }
}

extension ConfigurationProblem {
    var message: LocalizedStringResource {
        switch self {
        case .zoneID: "Enter the 32-character Cloudflare zone ID."
        case .dnsName: "Enter an exact DNS name."
        case .fullDNSName: "Enter a valid full DNS name, such as home.example.com."
        // Written as the interval's field shows it, so the translations don't write it themselves.
        case .limits: "Use an interval from 60 to \(86_400.formatted()) seconds and at most 100 records."
        case .duplicateRecord: "Each zone, name and record type can appear only once."
        case .noNetworkChosen: "Choose an identifiable network before restricting updates."
        case .tokenFormat: "Paste a single API token without spaces."
        }
    }
}

extension PauseReason {
    var message: LocalizedStringResource {
        switch self {
        case .sleeping: "Updates pause while your Mac sleeps."
        case .offline: "Waiting for an internet connection."
        case .awayFromDesignatedNetwork: "Updates are paused away from your designated network."
        case .unidentifiableConnection: "This connection cannot be identified reliably. A VPN or another route may be active."
        case .noIPv4Router: "The network has no identifiable IPv4 router. Restricted updates remain paused."
        case .splitConnection: "IPv4 and IPv6 use different or unidentified connections."
        case .ambiguousConnection: "The active connection is ambiguous. Restricted updates remain paused."
        case .unidentifiedRouter: "The router could not be identified. Restricted updates remain paused; try again after using this connection."
        }
    }
}

extension NetworkBinding.Kind {
    var name: LocalizedStringResource {
        switch self {
        case .wifi: "Wi-Fi"
        case .ethernet: "Ethernet"
        }
    }
}

extension RecordOutcome.Result {
    var message: LocalizedStringResource {
        switch self {
        case .unchanged: "Already matches"
        case .preview: "Would update"
        case .updated: "Updated"
        case .confirmedAfterReconnecting: "Confirmed after reconnecting"
        case .failed(let error): error.message
        case .notCompleted(let error): "Not completed. \(error.message)"
        }
    }
}

extension UpdateStatus.Summary {
    var message: LocalizedStringResource {
        switch self {
        case .gettingStarted: "Add a token and DNS records to get started."
        case .previewComplete: "Preview complete — no DNS changes made."
        case .allMatch: "All enabled records match this connection."
        case .needAttention(let failed, let total): "\(failed) of \(total) records need attention."
        case .stopped(let error): error.message
        }
    }
}
