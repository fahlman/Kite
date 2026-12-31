import CoreServices
import Foundation
import Testing
import KiteCore

/// What opening Kite again does while a new version of it waits.
@Suite struct ReopenRequestTests {
    /// Opening Settings asks macOS to bring Kite forward, and that alone never opens Sparkle's window.
    @Test func kitesOwnRequestDoesNotShowTheNewVersion() {
        #expect(!ReopenRequest.showsNewVersion(waiting: true, event: ReopenRequest.own()))
    }

    /// Codex-43-F1, fahlman/Kite#43: a click counts however soon it follows Kite's own request, and
    /// Kite's request is known however late it arrives.
    @Test func aClickCountsRightBeforeAndAfterKitesOwnRequest() {
        let events = [Self.click(), ReopenRequest.own(), Self.click(), Self.click(), ReopenRequest.own()]
        #expect(events.map { ReopenRequest.showsNewVersion(waiting: true, event: $0) } == [true, false, true, true, false])
    }

    /// Without an event, nothing says that Kite asked.
    @Test func aReopenWithoutAnEventCountsAsAClick() {
        #expect(ReopenRequest.showsNewVersion(waiting: true, event: nil))
    }

    /// macOS and SwiftUI handle these as they do for any app.
    @Test func withNoVersionWaitingNothingIsShown() {
        for event in [Self.click(), ReopenRequest.own(), nil] {
            #expect(!ReopenRequest.showsNewVersion(waiting: false, event: event))
        }
    }

    /// macOS has to take Kite's request for the usual one.
    @Test func kitesOwnRequestIsTheUsualEvent() {
        let own = ReopenRequest.own(), click = Self.click()
        #expect(own.eventClass == click.eventClass && own.eventID == click.eventID)
    }

    /// What macOS sends after a click on the Dock icon, or after opening Kite again in Finder.
    private static func click() -> NSAppleEventDescriptor {
        NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEReopenApplication),
            targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID))
    }
}
