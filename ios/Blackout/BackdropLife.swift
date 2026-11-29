import SwiftUI
import Combine
import BlackoutCore

/// What makes the background move now and then (drawn by `BackdropGlow`, Backdrop.swift): a green ring that spreads
/// through the characters when a message from someone else arrives in the group on screen (or, far less often, in
/// Everyone), and a red tint, pulsing at first, while someone in the group needs help. Nothing of it runs while it can't
/// show: the background off, the app not in front or locked; Low Power Mode and Battery saver bring no ring. Main thread.
final class BackdropLife: ObservableObject {
    static let shared = BackdropLife()

    /// One ring, from the screen's centre.
    struct Ripple: Equatable { let start: Date }

    /// The ring under way, or nil.
    @Published private(set) var ripple: Ripple?
    /// Someone in the group on screen needs help: their latest check-in is "I need help", under two hours old (a later
    /// "I'm safe" of theirs is their latest, and ends it). Reports about someone else don't count.
    @Published private(set) var help = false

    /// How long a ring takes to cross the screen.
    static let rippleSeconds = 1.5
    /// At most one ring this often: catching up after being out of range brings dozens of messages at once.
    static let rippleGap = 3.0
    /// At most one ring this often for Everyone: anyone can post there, and a busy channel shouldn't keep the screen moving.
    static let publicGap = 60.0
    /// How long a "needs help" check-in keeps the background pulsing.
    static let helpFor: Int64 = 2 * 3_600_000

    private var engineWatch: AnyCancellable?
    private var messageWatch: AnyCancellable?
    private var helpEnds: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []
    // On a clock nobody can set: the phone's date set back would hold every ring off until it caught up.
    private var lastRipple = -Double.infinity, lastPublicRipple = -Double.infinity

    private init() {
        engineWatch = Mesh.shared.$engine.receive(on: RunLoop.main).sink { [weak self] e in self?.watch(e) }
        // Back in front, or the phone's clock changed: who needs help is looked at again (a "needs help" that ran out
        // while the phone slept ends now, not when the app's own timer comes round).
        let nc = NotificationCenter.default
        for name in [UIApplication.didBecomeActiveNotification, UIApplication.significantTimeChangeNotification] {
            observers.append(nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.lookAgain() })
        }
    }

    /// The background is on (Settings) and so can show any of this.
    static var shown: Bool { UserDefaults.standard.object(forKey: BackdropSetting.on) as? Bool ?? true }

    /// Looks again at who needs help: the background came on screen, or the app came back.
    func lookAgain() { check(Mesh.shared.engine?.messages ?? []) }

    /// A message from someone else arrived in the group on screen (`isPublic` false) or in Everyone (Engine, as it is
    /// shown). No ring where the chat already shows it arriving, nor in Low Power Mode or with Battery saver.
    func messageArrived(isPublic: Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        guard UIApplication.shared.applicationState == .active, Self.shown, !AppLock.shared.isLocked,
              !Theme.lowPower, !Engine.saver,
              now - lastRipple >= Self.rippleGap, !isPublic || now - lastPublicRipple >= Self.publicGap else { return }
        let nav = Nav.shared
        if nav.tab == .chat && nav.sheet == nil && nav.chatEveryone == isPublic { return } // the new row comes in by itself there
        lastRipple = now
        if isPublic { lastPublicRipple = now }
        let r = Ripple(start: Date())
        ripple = r
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.rippleSeconds + 0.1) { [weak self] in
            if self?.ripple == r { self?.ripple = nil }
        }
    }

    private func watch(_ e: Engine?) {
        messageWatch = e?.$messages
            .debounce(for: .milliseconds(400), scheduler: RunLoop.main) // the published value is the new one
            .sink { [weak self] all in self?.check(all) }
        if let e { check(e.messages) } else { setHelp(false, until: nil) }
    }

    /// Looks again at who needs help; again when the first of them stops counting. Only while it could show: with the
    /// background off or the app in the background nothing is worked out (looked at again on coming back, `lookAgain`).
    /// A moment of not being active (Control Center, a Face ID prompt) changes nothing: the app is still on screen.
    private func check(_ all: [Message]) {
        guard let e = Mesh.shared.engine, UIApplication.shared.applicationState != .background, Self.shown else { return setHelp(false, until: nil) }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let since = Self.helpSince(in: all, me: e.deviceId, now: now)
        setHelp(since != nil, until: since.map { $0 + Self.helpFor })
    }

    private func setHelp(_ on: Bool, until: Int64?) {
        if help != on { help = on }
        helpEnds?.cancel(); helpEnds = nil
        guard let until else { return }
        let wait = max(1, Double(until - Int64(Date().timeIntervalSince1970 * 1000)) / 1000 + 1)
        let w = DispatchWorkItem { [weak self] in if let e = Mesh.shared.engine { self?.check(e.messages) } }
        helpEnds = w
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + wait, execute: w) // a clock that keeps counting while the phone sleeps
    }

    /// The oldest time among the "needs help" check-ins that still count, or nil if nobody needs help: someone else in
    /// the group (not this phone, not the Public channel, not a report about them) whose latest check-in is "I need
    /// help", sent less than two hours before `now`.
    static func helpSince(in messages: [Message], me: String, now: Int64) -> Int64? {
        Person.all(in: messages, me: me)
            .filter { !$0.isReport && $0.checkIn == .help && now - $0.checkInTs < helpFor }
            .map(\.checkInTs).min()
    }
}
