import Foundation
import LocalAuthentication
import Security
import UIKit
import BlackoutCore

// The optional wallet on the iPhone: private SOL payments through Helius's Solana Privacy Rings, held by Shinobu's
// wallet core (AndroidStudioProjects/Shinobu-wallet-core, a Rust library linked from ios/Vendor/ShinobuWallet.xcframework,
// reached through WalletCore.swift). A port of the service the desktop and Android share (app/.../Payments.kt): the same
// states, the same steps in the same order, the same words, with "phone" for "computer". Its screens are in
// WalletViews.swift: the Wallet tab, and a door to it in Settings > Payments. Off until the person switches it on;
// messaging never needs it.
//
// On this phone: the wallet's 12 words, sealed by the core under a device key (Application Support/wallet/wallet.dpw);
// the device key in the Keychain (`Vault`, "wallet.device": this phone only, never in a backup); the proving keys
// (Application Support/wallet/proving-keys), and small notes beside them (the words were checked; a move being sent; a
// move whose outcome the chain hasn't said yet). The folder is kept out of backups. The device key and the sealed words
// can be read only while the phone is unlocked: the wallet opens only on screen. "Erase everything" takes all of it
// (Wipe.swift).
//
// Mainnet only: a build that carries a Helius key (ios/Vendor/WalletService.key, put in by the build, never committed)
// pays with real SOL. A build without that key, or without the core's library, has no wallet and no Payments line in
// Settings (`available`). Always through the app's own Tor (InAppTor), whatever the app's switches say: there is no
// direct way for the wallet.
//
// Every call that blocks (the core, the network, the disk) runs on one queue of its own, one after the other. The
// screens read the state below on the main thread and never wait.

/// What the wallet's pages show right now: shared by the service and the screens. Main thread.
final class WalletUi: ObservableObject {
    static let shared = WalletUi()
    /// The person chose "I have 12 words": the restore page shows instead of the first page.
    @Published var restoring = false
    /// A page of the wallet: "pay", "in", "out" or "words"; nil for the wallet itself.
    @Published var page: String?
    /// "Erase this wallet" is open.
    @Published var erasing = false

    func reset() { restoring = false; page = nil; erasing = false }
}

/// The phone's own check that its owner is holding it, before the wallet shows its 12 words again or money leaves it
/// (Android's Unlock.kt, the desktop's Touch ID): Face ID, Touch ID or the passcode, through iOS's own prompt. Strict
/// where `AppLock` is lenient: a phone with no passcode answers `.unavailable`, and the wallet then shows no words and
/// sends nothing. Main thread.
enum Unlock {
    enum Answer { case yes, no, unavailable }

    /// The prompt open right now, so it can be closed when the person leaves the page or the wallet is erased.
    private static var open: LAContext?

    /// The phone's own check, in the words people know it by.
    static var checkName: String { "\(biometry) or passcode" }
    static var checkYour: String { "\(biometry) or your passcode" }
    private static let biometry: String = {
        let c = LAContext()
        _ = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) // biometryType is set only after this
        return c.biometryType == .touchID ? "Touch ID" : "Face ID"
    }()

    /// Asks, with `reason` said in the prompt ("pay 0.1 SOL privately to …"). `done` on the main thread.
    static func ask(_ reason: String, _ done: @escaping (Answer) -> Void) {
        cancel()
        guard UIApplication.shared.applicationState == .active else { return done(.no) } // not on screen: nobody to ask
        let c = LAContext()
        // No passcode on this phone: nothing proves its owner is holding it, so the wallet doesn't go on.
        guard c.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return done(.unavailable) }
        open = c
        c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason.prefix(1).uppercased() + reason.dropFirst()) { ok, error in
            DispatchQueue.main.async {
                if open === c { open = nil }
                if ok { return done(.yes) }
                done((error as? LAError)?.code == .passcodeNotSet ? .unavailable : .no)
            }
        }
    }

    /// Closes a prompt that is open: it counts as a "no".
    static func cancel() { open?.invalidate(); open = nil }
}

/// The Wallet tab was left (another tab, an alert that opened something else, high-risk mode): what was prepared is
/// cancelled, an open prompt closes, shown words go, and the wallet shows itself when it is opened again. Main thread.
func walletLeft() {
    Payments.shared.abandon(); Payments.shared.forgetWords()
    WalletUi.shared.page = nil; WalletUi.shared.restoring = false
}

/// What "Erase everything" adds: a wallet on this phone goes too. The same whether there is one or not: it gives nothing
/// away. Nil in a build that carries no wallet.
func walletEraseNote() -> String? {
    Payments.shared.available ? "A wallet on this phone goes too: only its 12 words bring its money back." : nil
}

#if canImport(CShinobuWallet)

final class Payments: ObservableObject {
    static let shared = Payments()

    /// Where this copy's payments go. The iPhone has no test chains: Solana's real network, or nothing.
    enum Chain {
        /// Solana's real network, with real SOL, through Helius's nodes and the app's own Tor: when the build put a
        /// Helius key in the app. The proving keys are fetched through Tor on first use, each checked against the kit's
        /// pinned hash.
        case mainnet
        /// No payment service is set in this copy: the wallet can be made and its words written down, not used.
        case notSet
    }

    enum State {
        /// Never switched on here, or erased.
        case off
        /// Working; the text says on what, in a few words.
        case busy(String)
        /// A new wallet's words: shown once, then the person finds the words at `asked` (0 is the first).
        case words([String], asked: [Int])
        /// Ready. `address` is public: it is on the chain with every payment.
        case open(address: String)
        case failed(String)

        var isOpen: Bool { if case .open = self { return true }; return false }
    }

    struct Balances { let publicLamports: UInt64; let privateLamports: UInt64 }

    /// A move a server may have, whose outcome the chain has not said yet. `address`: the wallet that sent it (nil in a
    /// note written before it was kept).
    struct Unsettled: Equatable { let kind: String; let signature: String; let lastValidBlockHeight: UInt64; var address: String? = nil }

    /// A move that was being sent when Shinobu last stopped: it may have reached the chain, and its signature was never
    /// handed back. Kept on disk from just before it is signed until the core says what came of it.
    struct InFlight: Equatable {
        let kind: String
        let to: String
        let lamports: UInt64
        /// When it was signed, in seconds since 1970.
        let time: Int64
        var address: String?
    }

    /// How long after an in-flight move nothing new is sent, in seconds: by then it has landed or can no longer land
    /// (its blockhash lasts about a minute and a half), and a read of the chain after that shows which.
    static let inFlightWait: Int64 = 180

    @Published private(set) var state: State = .off
    @Published private(set) var balances: Balances?
    @Published private(set) var registration: WalletRegistration?
    @Published private(set) var history: [WalletActivity] = []
    /// Reading the chain right now.
    @Published private(set) var reading = false
    /// Why the wallet can't read or pay right now, in plain words; nil when it can.
    @Published private(set) var problem: String?
    /// A move the core prepared, waiting for the person's yes or no.
    @Published private(set) var pending: WalletSummary?
    /// Preparing or sending a move right now: a second one waits.
    @Published private(set) var moving = false
    /// What the last move came to, in plain words, until the person closes it.
    @Published var outcome: String?
    /// A wallet is on this phone (made, or brought back from its words).
    @Published private(set) var onDisk = false
    /// A move a server may have, whose outcome the chain has not said yet: kept on disk, checked until it settles. No
    /// other move starts meanwhile, so nothing is paid twice.
    @Published private(set) var unsettled: Unsettled?
    /// A move that was being sent when Shinobu last stopped (`InFlight`): no other move starts until the chain was read
    /// again, `inFlightWait` after it.
    @Published private(set) var inFlight: InFlight?
    /// Waiting for Tor to have a way through its network, before the wallet can read or pay.
    @Published private(set) var connecting = false
    /// Waiting for the phone's own check before money leaves the wallet.
    @Published private(set) var checking = false
    /// What a move is doing right now, for its button: "Preparing…", "Waiting for your check…", "Sending…"; nil when nothing.
    @Published private(set) var step: String?
    /// The words shown again, while their page is open: nil otherwise. Kept nowhere else.
    @Published private(set) var shownWords: [String]?
    /// Why the words aren't shown, after the last request.
    @Published private(set) var wordsWhy: String?
    /// The phone's check for the words is open right now.
    @Published private(set) var unlocking = false

    var on: Bool { onDisk }

    /// A move may still be on its way to the chain (`unsettled`, `inFlight`): nothing new is sent meanwhile.
    var waitingForChain: Bool { unsettled != nil || inFlight != nil }

    /// This build carries the wallet: the core's library (else this class isn't even built) and a Helius key, and the
    /// core is an app build (no test route). Without all three there is no Payments line in Settings.
    let available: Bool
    let chain: Chain

    /// How long between two checks of an unconfirmed move, in seconds.
    var settleEvery: TimeInterval = 30

    private static let deviceKey = "wallet.device"
    /// Holds Tor while a payment is being sent: a rest or a repair waits for it, also off screen (`InAppTor.hold`).
    private static let torHolder = "wallet"
    /// Holds Tor while a move is being prepared (the proof, the indexer, a first download of the proving keys): also off
    /// screen, for as long as iOS gives the app time to finish it. When that time runs out it lets go, so Tor can rest
    /// before the app is suspended (the prepare then fails, nothing signed, and is asked for again).
    private static let torPreparer = "wallet-prepare"
    /// Holds Tor while the wallet reads, only while the app is on screen: leaving the screen lets go, so Tor can rest
    /// before iOS suspends the app (what was cut is read again).
    private static let torReader = "wallet-read"
    /// The Helius key this copy uses, the one its build put in the app (WalletService.key): letters, digits and dashes,
    /// 20 to 80 of them, else nil. It goes into the addresses the core is given and nowhere else: no message, log or
    /// screen ever holds it.
    private let serviceKey: String?

    private let work = DispatchQueue(label: "wallet")
    private let lock = NSLock()
    private var walletRef: Wallet?   // lock: the open wallet; used on `work` only
    private var life = 0             // lock: counts erases and halts; work asked for before one is dropped
    private var halted = false       // lock: "Erase everything" is under way: nothing of the wallet runs or is written
    private var onScreenNow = true   // lock: the app is on screen (not in the background)
    private var quiet = false        // lock: high-risk mode is on: the wallet is closed and reaches nothing
    private var timeOver = false     // lock: off screen, iOS's time to finish jobs ran out: the app is about to be suspended
    private var running = 0          // work: the `life` of the job running now
    private var futureInFlight: (note: InFlight, seen: ContinuousClock.Instant)? // work: a note from the future, when first seen (`inFlightWaitLeft`)
    private var openedRun = 0        // work: the run of the app's Tor the open wallet goes through (InAppTor)
    private var walletRun = 0        // work: counts the wallets opened, so a settle loop of an earlier one ends
    private var openAddress: String? // work: the address of the wallet opened last
    /// Counts the moves and requests left behind: a prepare that finishes after its page was left is cancelled, never shown. Main thread.
    private var generation = 0
    private var setUpDone = false    // main
    private var openWhenBack = false // main: a wallet on disk waits for the app to be on screen before it opens
    private var pendingRun = 0       // main: the wallet (`walletRun`) that prepared `pending`; another one can't send it

    private init() {
        let key = Bundle.main.url(forResource: "WalletService", withExtension: "key")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            .map { k -> String in var k = k; while k.hasSuffix("\n") || k.hasSuffix("\r") { k.removeLast() }; return k }
            .flatMap { k in k.count >= 20 && k.count <= 80 && k.unicodeScalars.allSatisfy { Self.keyCharacters.contains($0) } ? k : nil }
        serviceKey = key
        chain = key != nil ? .mainnet : .notSet
        available = key != nil && ((try? WalletCore.version())?.localTest == false)
    }

    private static let keyCharacters = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-")

    // MARK: - Files

    private var folder: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("wallet", isDirectory: true) }
    private var sealedFile: URL { folder.appendingPathComponent("wallet.dpw") }
    /// There once the person found the three words asked for.
    private var checkedFile: URL { folder.appendingPathComponent("checked") }
    /// "kind signature last-valid-block-height address" of a move whose outcome the chain hasn't said yet.
    private var unsettledFile: URL { folder.appendingPathComponent("unsettled") }
    /// "kind to lamports time address" of a move being sent right now (`InFlight`).
    private var inFlightFile: URL { folder.appendingPathComponent("in-flight") }
    private var sealedOnDisk: Bool { FileManager.default.fileExists(atPath: sealedFile.path) }
    private var checked: Bool { FileManager.default.fileExists(atPath: checkedFile.path) }

    /// The wallet's folder, made if needed, and kept out of backups (the device key never leaves the phone, so a backup
    /// of the sealed words would open nothing anyway).
    @discardableResult private func madeFolder() throws -> URL {
        var d = folder
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        var noBackup = URLResourceValues(); noBackup.isExcludedFromBackup = true
        try d.setResourceValues(noBackup)
        return d
    }

    private func provingKeys() throws -> URL {
        let d = try madeFolder().appendingPathComponent("proving-keys", isDirectory: true)
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    /// The notes can be written while the phone is locked (a payment that finishes off screen); the sealed words
    /// (`sealed`) can be read only while it is unlocked.
    private func write(_ data: Data, to url: URL, sealed: Bool = false) throws {
        try madeFolder()
        try data.write(to: url, options: [.atomic, sealed ? .completeFileProtection : .completeFileProtectionUntilFirstUserAuthentication])
    }

    // MARK: - Start

    /// At launch. Cheap: a wallet opens only if one is on this phone, and only once the app is on screen (iOS also
    /// starts the app in the background, for Bluetooth: no wallet, no Tor and no network then). In high-risk mode it
    /// doesn't open at all (`highRisk`).
    func setUp() {
        guard available, !setUpDone else { return }
        setUpDone = true
        let nc = NotificationCenter.default
        lock.withLock { onScreenNow = UIApplication.shared.applicationState != .background; quiet = HighRiskSetting.isOn() }
        nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.lock.withLock { self?.onScreenNow = false }
            InAppTor.shared.release(Self.torReader) // a read or a prepare doesn't keep Tor from resting
        }
        nc.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in self?.backOnScreen() }
        // Also when the app becomes active: an app iOS started off screen may show its first screen without the one above.
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.backOnScreen() }
        onDisk = sealedOnDisk
        if onDisk {
            state = .busy("Opening your wallet…")
            if lock.withLock({ quiet }) { return } // opens when high-risk mode goes off
            if onScreen { later { try self.open() } } else { openWhenBack = true }
        }
    }

    /// The app is on screen again: a wallet that waited for it opens. Main thread.
    private func backOnScreen() {
        lock.withLock { onScreenNow = true; timeOver = false }
        if openWhenBack { openWhenBack = false; later { try self.open() } }
    }

    private var onScreen: Bool { lock.withLock { onScreenNow } }
    private var isQuiet: Bool { lock.withLock { quiet } }

    /// High-risk mode came on or went off (HighRisk.swift). While it is on, the wallet doesn't only hide, it stops: it
    /// closes, checks nothing on the chain, and neither starts Tor nor reaches the payment service, also at launch. What
    /// waits for the chain stays on disk and is checked again once the mode is off and the wallet opens. Main thread.
    func highRisk(_ on: Bool) {
        lock.withLock { quiet = on }
        if on {
            abandon(); forgetWords(); openWhenBack = false
            balances = nil; registration = nil; history = []; problem = nil; outcome = nil; pending = nil
            if onDisk { state = .busy("Opening your wallet…") } // nothing of it stays in memory, new words included
            queue { self.closeWallet(); self.walletRun += 1 } // a settle loop of the open wallet ends with it
        } else if onDisk {
            // After the close above, on the same queue: whatever was under way when the mode came on.
            if onScreen { later("Opening your wallet…") { try self.open() } } else { openWhenBack = true }
        }
    }

    /// After a failure: what is on disk opens again, or the first page shows when there is nothing.
    func retry() {
        problem = nil; outcome = nil; balances = nil; registration = nil; history = []; pending = nil; unsettled = nil; inFlight = nil
        WalletUi.shared.page = nil
        onDisk = sealedOnDisk
        if onDisk { later("Opening your wallet…") { self.closeWallet(); try self.open() } }
        else { state = .off; later { self.closeWallet() } }
    }

    // MARK: - Making, checking, restoring

    /// "Switch on the wallet": a new wallet, with new words.
    func create() {
        later("Making your wallet…") {
            // Before the new words are on disk: their check is still to come, and nothing old waits for the chain.
            try? FileManager.default.removeItem(at: self.checkedFile)
            try? FileManager.default.removeItem(at: self.unsettledFile)
            try? FileManager.default.removeItem(at: self.inFlightFile)
            let fresh = try WalletCore.newPhrase()
            var entropy = fresh.entropy
            var key = try Self.newDeviceKey()
            defer { key.resetBytes(in: 0..<key.count); entropy.resetBytes(in: 0..<entropy.count) }
            try self.save(try WalletCore.seal(entropy: entropy, deviceKey: key), key)
            let words = fresh.phrase.split(separator: " ").map(String.init)
            self.show { self.onDisk = true; self.state = .words(words, asked: Self.asked(words)) }
        }
    }

    /// The three words the person is asked for, at random places (the system's generator, which is a secure one).
    private static func asked(_ words: [String]) -> [Int] { Array(words.indices.shuffled().prefix(3)).sorted() }

    /// The person found every word asked for: the wallet opens.
    func wordsChecked() {
        later("Opening your wallet…") {
            try self.write(Data(), to: self.checkedFile)
            try self.open()
        }
    }

    /// The wallet of words the person wrote down earlier. `done` gets nil when they open a wallet, or what is wrong with
    /// them (which word, or that one is wrong or two are swapped), on the main thread.
    func restore(_ phrase: String, _ done: @escaping (String?) -> Void) {
        queue {
            let say = { (why: String?) in DispatchQueue.main.async { done(why) } }
            var entropy: Data
            do { entropy = try WalletCore.entropy(ofPhrase: phrase) } catch let e as WalletCoreError { return say(self.phraseProblem(e)) } catch { return say(self.plain(error)) }
            defer { entropy.resetBytes(in: 0..<entropy.count) }
            let before = self.addressOnDisk() // the wallet these words replace, if it can still be opened
            var otherWallet = false
            do {
                var key = try Self.newDeviceKey()
                defer { key.resetBytes(in: 0..<key.count) }
                let sealed = try WalletCore.seal(entropy: entropy, deviceKey: key)
                try self.save(sealed, key)
                try self.write(Data(), to: self.checkedFile)
                // A move still waiting for the chain stays checked when these words open the same wallet; only a note of
                // another wallet goes. One whose wallet can't be told stays: it settles, or its wait ends, by itself.
                let now = try? WalletCore.address(vault: sealed, deviceKey: key)
                for (file, of) in [(self.unsettledFile, self.kept()?.address), (self.inFlightFile, self.keptInFlight()?.address)]
                    where FileManager.default.fileExists(atPath: file.path) {
                    if let was = of ?? before, let now, was != now { try? FileManager.default.removeItem(at: file); otherWallet = true }
                }
            } catch { return say(self.plain(error)) }
            DispatchQueue.main.async {
                done(nil); self.onDisk = true; self.state = .busy("Opening your wallet…")
                self.outcome = "Opened from your 12 words. If this isn't the address you know, a word may be wrong: check them."
                    + (otherWallet ? " The move the wallet before was waiting on isn't checked here any more." : "")
            }
            self.closeWallet() // the wallet these words replace, if one was open
            do { try self.open() } catch { self.show { self.state = .failed(self.plain(error)) } }
        }
    }

    /// The address of the wallet on disk, or nil when there is none or it can't be opened. On `work`.
    private func addressOnDisk() -> String? {
        guard let sealed = try? Data(contentsOf: sealedFile), var key = Vault.get(Self.deviceKey) else { return nil }
        defer { key.resetBytes(in: 0..<key.count) }
        return try? WalletCore.address(vault: sealed, deviceKey: key)
    }

    private func phraseProblem(_ e: WalletCoreError) -> String {
        switch e.code {
        case "phrase_length": return "A recovery phrase has 12 words (some wallets use 24)."
        case "phrase_word": return "Word \(e.position.map(String.init) ?? "?") is not one of the words a recovery phrase uses. Check its spelling."
        case "phrase_checksum": return "Every word is known, but they don't fit together: one word is wrong, or two are swapped."
        default: return plain(e)
        }
    }

    private static func newDeviceKey() throws -> Data {
        var key = Data(count: 32)
        let ok = key.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) } == errSecSuccess
        guard ok else { throw WalletProblem("The wallet couldn't start.") }
        return key
    }

    /// The device key first, then the sealed words: both on disk before anything is shown. On `work`.
    private func save(_ sealed: Data, _ key: Data) throws {
        guard alive(running) else { throw WalletProblem("The wallet couldn't start.") } // erased meanwhile: nothing is written
        guard Vault.put(Self.deviceKey, key, onlyWhenUnlocked: true) else { throw WalletProblem("the wallet's key could not be saved") }
        do { try write(sealed, to: sealedFile, sealed: true) } catch { throw WalletProblem("the wallet could not be saved") }
    }

    // MARK: - Opening

    /// Opens what is on disk: the words again while they were not checked, else the wallet itself. Only on screen,
    /// where the phone is unlocked: off screen it waits until the app is back. Nothing in high-risk mode. On `work`.
    private func open() throws {
        if isQuiet { return } // high-risk mode: opens once it is off
        if currentWallet != nil { return try read() } // asked twice (on screen again, a refresh) while it was opening: it reads
        guard onScreen else { return show { self.openWhenBack = true } } // its key and words can't be read while the phone is locked
        let sealed = try Data(contentsOf: sealedFile)
        var key: Data
        switch Vault.lookup(Self.deviceKey) {
        case .found(let d): key = d
        case .missing:
            show { self.state = .failed("This phone can't open the wallet's key. The 12 words bring the wallet back.") }
            return
        case .unreadable:
            show { self.state = .failed("This phone couldn't read the wallet's key just now. Try again; the 12 words also bring the wallet back.") }
            return
        }
        defer { key.resetBytes(in: 0..<key.count) }
        // A key and words saved by an earlier version could also be read while the phone was locked: no longer.
        Vault.keepOnlyWhenUnlocked(Self.deviceKey)
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: sealedFile.path)
        if !checked {
            let words = try WalletCore.phrase(vault: sealed, deviceKey: key).split(separator: " ").map(String.init)
            show { self.state = .words(words, asked: Self.asked(words)) }
            return
        }
        let address = try WalletCore.address(vault: sealed, deviceKey: key)
        openAddress = address
        show { self.state = .open(address: address) }
        guard chain == .mainnet else {
            show { self.problem = "This copy of Shinobu has no payment service set, so the wallet can't read the chain or pay yet." }
            return
        }
        guard let service = try service() else { return }
        let opened: Wallet
        do { opened = try Wallet(vault: sealed, deviceKey: key, settings: service.settings, route: service.route) } catch {
            show { self.problem = self.plain(error) }
            return
        }
        guard alive(running), !isQuiet else { return } // erased meanwhile, or high-risk mode came on: it closes as it goes
        // What waits for the chain, before anything can be prepared on this wallet.
        let u = kept(), f = keptInFlight()
        show { self.unsettled = u; self.inFlight = f }
        setWallet(opened)
        walletRun += 1
        if let u { settle(u) }
        if let f { watch(f) }
        try read()
    }

    /// Helius's nodes for mainnet, with this copy's key, through the app's own Tor, waited for. Nil, with the reason on
    /// the screen, when there is no key or no Tor. On `work`.
    private func service() throws -> (settings: WalletSettings, route: WalletRoute)? {
        guard let key = serviceKey else {
            show { self.problem = "This copy of Shinobu has no key for the payment service." }
            return nil
        }
        guard let port = appTor(), let socks = UInt16(exactly: port) else {
            if !isQuiet { show { self.problem = "Tor isn't running yet, so the wallet can't reach the network. Refresh tries again." } }
            return nil
        }
        let settings = WalletSettings(rpcURL: "https://mainnet.helius-rpc.com/?api-key=\(key)",
                                      indexerURL: "https://mainnet.helius-rpc.com/v1/spr?api-key=\(key)",
                                      provingKeyDirectory: try provingKeys().path)
        return (settings, .tor(socksPort: socks, isolation: "shinobu-wallet"))
    }

    /// The app's own Tor, started if it isn't running and repaired if it rests, once it has a port: at most three
    /// minutes. It is asked only while the app is on screen: off screen it is about to rest, so the wait ends there and
    /// the wallet opens once the app is back. Nothing holds Tor while it waits. Never in high-risk mode: Tor isn't
    /// started for the wallet then, and a wait under way ends when the mode comes on. On `work`.
    private func appTor() -> Int? {
        if isQuiet { return nil }
        if onScreen, let s = InAppTor.shared.socksPort { openedRun = s.run; return s.port }
        show { self.connecting = true }
        defer { show { self.connecting = false } }
        let mine = running, end = Date().addingTimeInterval(180)
        while Date() < end, alive(mine), !isQuiet {
            guard onScreen else { show { self.openWhenBack = true }; return nil }
            if let s = InAppTor.shared.socksPort { openedRun = s.run; return s.port }
            usleep(500_000)
        }
        return nil
    }

    /// The app's Tor rested or started again since the wallet opened (on iOS it does each time the app leaves the
    /// screen, and when the network changes), so it listens on another port: the wallet opens again on the new one. On `work`.
    private func routeMoved() -> Bool { currentWallet != nil && InAppTor.shared.usableRun != openedRun }

    /// Tor moved (`routeMoved`): the wallet opens again on the new port. What was prepared on the old one can't be sent
    /// by the new one: its sheet closes, and the person reviews the move once more. On `work`.
    private func reopen() throws {
        show { if self.pending != nil { self.pending = nil; self.outcome = "Tor started again. Review the move once more." } }
        closeWallet()
        try open()
    }

    /// Runs `body`, which goes through Tor, with Tor held as it is (`InAppTor.hold`): a rest or a repair asked for
    /// meanwhile waits until it is done. A read is held only while the app is on screen, and let go when it leaves: what
    /// was cut is read again. `preparing`: a move being prepared, held also off screen until iOS's time for the app runs
    /// out (`torPreparer`). A payment being sent holds Tor itself (`send`). Never around a wait for Tor. On `work`.
    private func throughTor<T>(preparing: Bool = false, _ body: () throws -> T) rethrows -> T {
        let who = preparing ? Self.torPreparer : Self.torReader
        let held = lock.withLock { () -> Bool in
            guard onScreenNow || (preparing && !timeOver) else { return false }
            InAppTor.shared.hold(who)
            return true
        }
        defer { if held { InAppTor.shared.release(who) } }
        return try body()
    }

    /// Off screen, iOS's time for the app ran out, and it is about to be suspended: a prepare lets go of Tor, so Tor
    /// rests first (else it would stay as it is through the suspension, and its links would be dead on return). Main thread.
    private func offScreenTimeOver() {
        lock.withLock { timeOver = true }
        InAppTor.shared.release(Self.torPreparer)
    }

    // MARK: - Reading

    /// Reads balances, whether others can pay privately, and the history. With no wallet open yet (no Tor, say), opens it.
    func refresh() {
        guard !reading, !isQuiet else { return }
        if walletIsOpen { later { try self.read() } }
        else if onDisk, state.isOpen, chain != .notSet { later { try self.open() } }
    }

    private func read() throws {
        if isQuiet { return } // high-risk mode came on meanwhile (after a payment, say): nothing is read
        if routeMoved() { return try reopen() }
        guard let w = currentWallet else { return }
        show { self.reading = true }
        let started = Date(), startedOn = ContinuousClock.now
        let got = Result { try throughTor { (try w.balances(), try w.registration(), try w.activity()) } }
        // A move that was in flight: once the chain was read long enough after it, what came of it is in the balance and
        // the history, and new moves may start.
        if case .success = got {
            let at = Int64(started.timeIntervalSince1970)
            if let f = keptInFlight() {
                if inFlightWaitLeft(f, at: started, startedOn) <= 0 {
                    try? FileManager.default.removeItem(at: inFlightFile)
                    show { if self.inFlight == f { self.inFlight = nil } }
                }
            } else { // its note couldn't be written: the wait still applies, from memory
                show { if let m = self.inFlight, at >= m.time + Self.inFlightWait { self.inFlight = nil } }
            }
        }
        show {
            self.reading = false
            switch got {
            case .success(let (b, r, h)):
                self.balances = Balances(publicLamports: b.publicLamports, privateLamports: b.privateLamports)
                self.registration = r; self.history = h; self.problem = nil
            case .failure(let e): self.problem = self.plain(e)
            }
        }
    }

    // MARK: - Moves

    /// "Let others pay me privately": the registration, prepared for the person's yes.
    func prepareRegister() { prepare { try $0.prepareRegister() } }

    /// "Move in": `lamports` of public SOL into the private balance, prepared for the person's yes.
    func prepareDeposit(_ lamports: UInt64) { prepare { try $0.prepareDeposit(lamports: lamports) } }

    /// "Pay": `lamports` privately to `to`, proved on this phone. The core refuses a receiver with no private wallet.
    func prepareSend(to: String, _ lamports: UInt64) { prepare { try $0.prepareSend(to: to, lamports: lamports) } }

    /// "Move out": `lamports` of private SOL to the public address `to`, in public.
    func prepareWithdraw(to: String, _ lamports: UInt64) { prepare { try $0.prepareWithdraw(to: to, lamports: lamports) } }

    private func prepare(_ how: @escaping (Wallet) throws -> WalletSummary?) {
        guard walletIsOpen, !moving, pending == nil else { return }
        if unsettled != nil { outcome = "The last move hasn't settled yet. Shinobu is still checking it."; return }
        if inFlight != nil { outcome = Self.inFlightSaid; return }
        moving = true; step = "Preparing…"
        let asked = generation
        later(offScreen: "wallet: preparing") {
            // High-risk mode came on before this began: nothing is prepared, nothing reaches the network.
            if self.isQuiet { return self.show { self.moving = false; self.step = nil } }
            if self.routeMoved() {
                // Said at once: opening again on Tor's new port can take a while, and nothing is prepared meanwhile.
                self.show { self.moving = false; self.step = nil; self.outcome = "Tor started again. Review the move once more." }
                try? self.reopen()
                return
            }
            guard let w = self.currentWallet else { return self.show { self.moving = false; self.step = nil } }
            // Read from disk too: what the screen shows may not have caught up with an open that just ran.
            if self.kept() != nil || self.keptInFlight() != nil {
                return self.show { self.moving = false; self.step = nil; self.outcome = Self.inFlightSaid }
            }
            let run = self.walletRun
            let got = Result { try self.throughTor(preparing: true) { try how(w) } }
            self.show {
                self.moving = false; self.step = nil
                if asked != self.generation { // left behind: what was prepared is cancelled, never shown
                    if case .success(let left?) = got { self.queue { if self.walletRun == run { try? self.currentWallet?.cancel(left) } } }
                    return
                }
                switch got {
                case .success(nil): self.refresh()
                case .success(let s?): self.pending = s; self.pendingRun = run
                case .failure(let e): self.outcome = self.plain(e)
                }
            }
        }
    }

    private static let inFlightSaid = "The last move may still be on its way to the chain. Shinobu reads the chain again before anything new is sent."

    /// The person left the move (Back, another page, high-risk mode): what is prepared is cancelled, and what is still
    /// being prepared will be when it is ready. Nothing of it is signed or shown.
    func abandon() {
        generation += 1
        if pending != nil { cancel() }
        if checking { Unlock.cancel() } // its prompt closes; the move is cancelled, never sent
    }

    /// The person said yes to `pending`: signed and sent. When money leaves the wallet (Pay, Move out), the phone's own
    /// check comes first (`Unlock`), with the amount and where it goes in its reason (iOS shows it with Touch ID and the
    /// passcode, not always with Face ID: the sheet the person said yes on showed both); no yes, nothing is signed.
    func confirm() {
        guard walletIsOpen, let p = pending, !moving else { return }
        let run = pendingRun
        pending = nil; moving = true
        if p.kind != "send" && p.kind != "withdraw" { return send(p, run: run) }
        checking = true; step = "Waiting for your check…"
        let asked = generation
        let to = p.to.map { $0.count > 12 ? String($0.prefix(4)) + "…" + String($0.suffix(4)) : $0 } ?? ""
        let amount = p.lamports.map(Self.sol) ?? "?"
        let reason = (p.kind == "send" ? "pay" : "move") + " \(amount) SOL " +
            (p.kind == "send" ? "privately to \(to)" : "out, in public, to \(to)") + " from your Shinobu wallet"
        Unlock.ask(reason) { answer in
            if answer == .yes && asked == self.generation { self.checking = false; return self.send(p, run: run) }
            self.queue { if self.walletRun == run { try? self.currentWallet?.cancel(p) } }
            self.checking = false; self.moving = false; self.step = nil
            if asked != self.generation { self.outcome = nil } // left behind: nothing to say
            else if answer == .no { self.outcome = "Not sent: the phone's check wasn't passed. Nothing moved." }
            else { self.outcome = "This phone's own check (\(Unlock.checkName)) can't be used by Shinobu here, so it doesn't send money from it. Nothing moved." }
        }
    }

    /// Signs and sends `p`, prepared by the wallet `run`, with time from iOS to finish if the app leaves the screen
    /// meanwhile. Main thread.
    private func send(_ p: WalletSummary, run: Int) {
        step = "Sending…"
        later(offScreen: "wallet: sending") {
            guard let w = self.currentWallet else {
                return self.show { self.moving = false; self.step = nil; self.outcome = "Not sent. Nothing moved, and it can be tried again." }
            }
            // High-risk mode came on after the person's yes: nothing is signed, nothing reaches the network.
            if self.isQuiet {
                try? w.cancel(p)
                return self.show { self.moving = false; self.step = nil; self.outcome = "Not sent. Nothing moved, and it can be tried again." }
            }
            // Tor is held before it is looked at, also off screen (iOS gives the app time to finish): a rest or a repair
            // asked for from here on waits until the core says what came of the move, and one that came first shows
            // below as a moved route (`InAppTor.hold`).
            InAppTor.shared.hold(Self.torHolder)
            // Tor rested or started again since the move was prepared (the app left the screen, the network changed), or
            // the wallet was opened again meanwhile: the old port leads nowhere, and the new wallet doesn't know the move.
            // Nothing is signed; it is said at once, then the wallet opens on the new port and the move is prepared again.
            let moved = self.routeMoved()
            if moved || run != self.walletRun {
                InAppTor.shared.release(Self.torHolder) // before the wait for Tor in `reopen`
                if run == self.walletRun { try? w.cancel(p) }
                self.show { self.moving = false; self.step = nil; self.outcome = "Tor started again. Review the move once more." }
                if moved { try? self.reopen() }
                return
            }
            // Just before it is signed, a note on disk: if Shinobu is stopped before the core says what came of it, the
            // next start sends nothing new until the chain was read again (`InFlight`).
            let note = InFlight(kind: p.kind, to: p.to ?? "", lamports: p.lamports ?? 0, time: Int64(Date().timeIntervalSince1970), address: self.openAddress)
            guard self.noteInFlight(note) else { // no note, no payment: a crash could otherwise let it be paid twice
                InAppTor.shared.release(Self.torHolder)
                try? w.cancel(p)
                self.show { self.moving = false; self.step = nil; self.outcome = "Nothing was sent: Shinobu couldn't save its note of this payment on the phone. Free some space and try again." }
                return
            }
            let got = Result { try w.confirm(p) }
            InAppTor.shared.release(Self.torHolder) // a rest or a repair that waited for the payment happens now
            if case .failure(let e) = got, let e = e as? WalletCoreError, e.code == "outcome_unknown" {
                if let signature = e.signature {
                    let u = Unsettled(kind: p.kind, signature: signature, lastValidBlockHeight: p.lastValidBlockHeight, address: self.openAddress)
                    // First: a move that may be out is never without its note. If this one can't be saved, the
                    // in-flight note stays, and its wait still keeps a second payment from going out.
                    if self.keep(u) { try? FileManager.default.removeItem(at: self.inFlightFile) }
                    // The wallet's page says it ("Waiting for the chain"): the form closes, as after a payment that went through.
                    self.show { self.moving = false; self.step = nil; self.unsettled = u; self.outcome = nil; WalletUi.shared.page = nil }
                    self.settle(u)
                } else { // no signature to check it by: the in-flight note stays, and its wait applies
                    self.show { self.moving = false; self.step = nil; self.inFlight = note; self.outcome = self.plain(e); WalletUi.shared.page = nil }
                    self.watch(note)
                }
            } else {
                try? FileManager.default.removeItem(at: self.inFlightFile) // the core said what came of it
                self.show {
                    self.moving = false; self.step = nil
                    switch got {
                    case .success: self.outcome = self.done(p.kind); WalletUi.shared.page = nil
                    case .failure(let e): self.outcome = self.plain(e) // the form stays, filled in, to try again
                    }
                }
            }
            try self.read()
        }
    }

    /// The person said no to `pending`: nothing is signed. Also when the wallet is closed meanwhile: the sheet closes.
    func cancel() {
        guard let p = pending else { return }
        pending = nil
        let run = pendingRun
        queue { if self.walletRun == run { try? self.currentWallet?.cancel(p) } }
    }

    private func done(_ kind: String) -> String {
        switch kind {
        case "register": return "Done. Others can now pay you privately."
        case "deposit": return "Moved into your private balance."
        case "send": return "Paid."
        case "withdraw": return "Moved out."
        default: return "Done."
        }
    }

    // MARK: - Unsettled moves

    /// An unconfirmed move, on disk at once, so a restart keeps checking it. On `work`.
    @discardableResult private func keep(_ u: Unsettled) -> Bool {
        guard alive(running) else { return false }
        return (try? write(Data(([u.kind, u.signature, String(u.lastValidBlockHeight)] + (u.address.map { [$0] } ?? [])).joined(separator: " ").utf8), to: unsettledFile)) != nil
    }

    private func kept() -> Unsettled? {
        guard let d = try? Data(contentsOf: unsettledFile), let s = String(data: d, encoding: .utf8) else { return nil }
        let parts = s.split(separator: " ").map(String.init)
        guard parts.count == 3 || parts.count == 4 else { return nil }
        return Unsettled(kind: parts[0], signature: parts[1], lastValidBlockHeight: UInt64(parts[2]) ?? 0, address: parts.count == 4 ? parts[3] : nil)
    }

    /// A move about to be signed, on disk before it is. On `work`.
    private func noteInFlight(_ f: InFlight) -> Bool {
        guard alive(running) else { return false }
        return (try? write(Data(([f.kind, f.to.isEmpty ? "-" : f.to, String(f.lamports), String(f.time)] + (f.address.map { [$0] } ?? [])).joined(separator: " ").utf8), to: inFlightFile)) != nil
    }

    /// The note of a move in flight, or nil. The same note gives the same answer every time (they are compared): a time
    /// that can't be read is the file's, and long ago when that can't be read either (the next read of the chain then
    /// ends the wait), never the time of asking. On `work`.
    private func keptInFlight() -> InFlight? {
        guard let d = try? Data(contentsOf: inFlightFile), let s = String(data: d, encoding: .utf8) else { return nil }
        let parts = s.split(separator: " ").map(String.init)
        let written = ((try? FileManager.default.attributesOfItem(atPath: inFlightFile.path))?[.modificationDate] as? Date)
            .map { Int64($0.timeIntervalSince1970) } ?? 0
        guard parts.count == 4 || parts.count == 5 else {
            // Unreadable: it still says a move may be out, sent when the note was written.
            return InFlight(kind: "?", to: "", lamports: 0, time: written, address: nil)
        }
        return InFlight(kind: parts[0], to: parts[1] == "-" ? "" : parts[1], lamports: UInt64(parts[2]) ?? 0,
                        time: Int64(parts[3]) ?? written, address: parts.count == 5 ? parts[4] : nil)
    }

    /// A move that was in flight: once `inFlightWait` has passed since it, the chain is read again (on screen), and that
    /// read lets new moves start (`read`). Tried again in half a minute while it can't be read. On `work`.
    private func watch(_ f: InFlight, after seconds: TimeInterval? = nil) {
        let mine = running, run = walletRun
        let wait = seconds ?? max(1, inFlightWaitLeft(f) + 1)
        work.asyncAfter(wallDeadline: .now() + wait) { // a clock that keeps counting while the phone sleeps
            guard self.alive(mine), run == self.walletRun, !self.isQuiet, self.currentWallet != nil, self.keptInFlight() == f else { return }
            self.running = mine
            guard self.onScreen else { return self.watch(f, after: self.settleEvery) }
            if self.inFlightWaitLeft(f) > 0 { return self.watch(f) } // not yet: the phone's clock was changed, say
            try? self.read()
            if self.keptInFlight() == f, run == self.walletRun { self.watch(f, after: self.settleEvery) }
        }
    }

    /// Seconds left of `inFlightWait` after `f` was signed, at `now`: 0 or less once it is over. A note from the future
    /// (the phone's clock was ahead when it was written, or was set back since) counts from when this run first saw it
    /// so, on a clock nobody can set: else nothing new could be sent until the phone's clock caught up. On `work`.
    private func inFlightWaitLeft(_ f: InFlight, at now: Date = Date(), _ clock: ContinuousClock.Instant = .now) -> Double {
        let t = Int64(now.timeIntervalSince1970)
        if f.time <= t + 60 { return Double(f.time + Self.inFlightWait - t) }
        if futureInFlight?.note != f { futureInFlight = (f, clock) }
        let gone = (clock - (futureInFlight?.seen ?? clock)).components
        return Double(Self.inFlightWait) - (Double(gone.seconds) + Double(gone.attoseconds) * 1e-18)
    }

    /// Asks the chain about `u` on the wallet's queue; again in half a minute while it is unknown or can't be asked.
    /// Off screen it waits: Tor is about to rest there. On `work`.
    private func settle(_ u: Unsettled, after seconds: TimeInterval = 0) {
        let mine = running, run = walletRun
        work.asyncAfter(wallDeadline: .now() + seconds) {
            guard self.alive(mine), run == self.walletRun, !self.isQuiet, let w = self.currentWallet, self.kept() == u else { return }
            self.running = mine
            guard self.onScreen else { return self.settle(u, after: self.settleEvery) }
            if self.routeMoved() { try? self.reopen(); return } // the new wallet checks it again
            let got = Result { try self.throughTor { try w.settled(signature: u.signature, lastValidBlockHeight: u.lastValidBlockHeight) } }
            let failure: Error? = { if case .failure(let e) = got { return e }; return nil }()
            // Landed, refused by the chain, or expired unseen (the core's not_sent: it can never land): the wait ends.
            if failure == nil || ["failed_on_chain", "not_sent"].contains((failure as? WalletCoreError)?.code ?? "") {
                try? FileManager.default.removeItem(at: self.unsettledFile)
                self.show { self.unsettled = nil; self.outcome = failure.map(self.plain) ?? self.done(u.kind) }
                try? self.read()
            } else {
                self.settle(u, after: self.settleEvery)
            }
        }
    }

    // MARK: - The words again

    /// "Show the 12 words": only after the phone's own check says it is its owner (`Unlock`). The answer lands in
    /// `shownWords` or `wordsWhy`; one request at a time, and its answer goes to whichever words page is open. The words
    /// are read from the sealed wallet each time.
    func showWords() {
        guard !unlocking, onDisk else { return }
        unlocking = true; shownWords = nil; wordsWhy = nil
        let asked = generation
        Unlock.ask("show the 12 words of your Shinobu wallet") { answer in
            guard answer == .yes else {
                self.unlocking = false
                if asked == self.generation {
                    self.wordsWhy = answer == .no ? "Not shown: the phone's check wasn't passed."
                        : "This phone's own check (\(Unlock.checkName)) can't be used by Shinobu here, so the words aren't shown. They're on your paper."
                }
                return
            }
            self.queue {
                let words = Result { () throws -> [String] in
                    guard var key = Vault.get(Self.deviceKey) else { throw WalletProblem("This phone can't open the wallet's key.") }
                    defer { key.resetBytes(in: 0..<key.count) }
                    return try WalletCore.phrase(vault: try Data(contentsOf: self.sealedFile), deviceKey: key).split(separator: " ").map(String.init)
                }
                self.show {
                    self.unlocking = false
                    // The page was left meanwhile (or high-risk mode came on): nothing is shown.
                    guard asked == self.generation else { return }
                    switch words {
                    case .success(let w): self.shownWords = w
                    case .failure(let e): self.wordsWhy = self.plain(e)
                    }
                }
            }
        }
    }

    /// The words page closed: the words leave the screen's state, and an open prompt closes.
    func forgetWords() {
        generation += 1
        shownWords = nil; wordsWhy = nil
        Unlock.cancel()
    }

    // MARK: - Erasing

    /// "Erase this wallet": its sealed words, its device key, its proving keys and its notes leave this phone; the money
    /// stays on the chain, and only the 12 words bring it back. Everything else in Shinobu stays.
    func eraseWallet() {
        guard !moving else { return } // a move being sent right now finishes first: the erase screen says so
        abandon(); forgetWords()
        pending = nil; outcome = nil; WalletUi.shared.page = nil
        lock.withLock { life += 1 } // what was asked for before (a read, a wait for Tor) is dropped
        later("Erasing the wallet…") {
            self.closeWallet()
            Vault.put(Self.deviceKey, nil)
            try? FileManager.default.removeItem(at: self.folder)
            var gone = true
            if case .missing = Vault.lookup(Self.deviceKey) {} else { gone = false }
            if FileManager.default.fileExists(atPath: self.folder.path) { gone = false }
            self.show {
                self.forgetMoves()
                self.onDisk = self.sealedOnDisk
                self.state = gone ? .off : .failed("The wallet was not fully erased: some of it is still on this phone. Try again, or use Erase everything.")
            }
        }
    }

    /// "Erase everything" is starting: the wallet closes, and nothing of it is written after this. `done` once its
    /// queue has let go of its files, at most `within` seconds later (a payment being sent can't be cut short). Main thread.
    func halt(within: TimeInterval, _ done: @escaping () -> Void) {
        lock.withLock { halted = true; life += 1 }
        Unlock.cancel()
        var called = false
        let finish = { DispatchQueue.main.async { if !called { called = true; done() } } }
        work.async {
            self.closeWallet()
            // The job that ran until now may have written into the wallet's folder after the erase deleted it (a proving
            // key it was fetching), when it outlasted `within`: it goes again, and so does the device key. A wallet
            // switched on after the erase is made after this, on the same queue.
            try? FileManager.default.removeItem(at: self.folder)
            Vault.put(Self.deviceKey, nil)
            finish()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + within) { finish() }
    }

    /// "Erase everything" is done: what was shown of the wallet is forgotten, and a new one can be switched on.
    func forget() {
        forgetMoves()
        state = .off; onDisk = sealedOnDisk; openWhenBack = false
        WalletUi.shared.reset()
        lock.withLock { halted = false; quiet = false }
    }

    private func forgetMoves() {
        balances = nil; registration = nil; history = []; reading = false; problem = nil; pending = nil; moving = false
        outcome = nil; unsettled = nil; inFlight = nil; connecting = false; checking = false; step = nil
        shownWords = nil; wordsWhy = nil; unlocking = false
    }

    // MARK: - The queue

    var walletIsOpen: Bool { lock.withLock { walletRef != nil } }
    private var currentWallet: Wallet? { lock.withLock { walletRef } }
    private func setWallet(_ w: Wallet?) { lock.withLock { walletRef = w } }

    /// The core closes the wallet when the object goes; this is the last reference outside a job. On `work`.
    private func closeWallet() { setWallet(nil); openedRun = 0; openAddress = nil }

    private func alive(_ l: Int) -> Bool { lock.withLock { !halted && life == l } }

    /// `job` on the wallet's queue, after what was asked for before it; dropped if the wallet was erased since. Only
    /// its steps through the network hold Tor (`throughTor`, `send`). `what`: the busy state shown meanwhile. `offScreen`: the
    /// job asks iOS for time to finish if the app leaves the screen. A failure is said on the screen. Main thread.
    private func later(_ what: String? = nil, offScreen: String? = nil, _ job: @escaping () throws -> Void) {
        if let what { state = .busy(what) }
        queue(offScreen: offScreen) {
            do { try job() } catch { self.show { self.state = .failed(self.plain(error)) } }
        }
    }

    /// As `later`, for a job that says its own failures. Any thread.
    private func queue(offScreen: String? = nil, _ job: @escaping () -> Void) {
        let mine = lock.withLock { life }
        let time = offScreen.map { OffScreenTime($0) { [weak self] in self?.offScreenTimeOver() } }
        work.async {
            defer { time?.end() }
            guard self.alive(mine) else { return }
            self.running = mine
            job()
        }
    }

    /// A change of what the screens show, from the job running now: dropped if the wallet was erased since that job
    /// was asked for. On `work`.
    private func show(_ change: @escaping () -> Void) {
        let mine = running
        DispatchQueue.main.async { if self.alive(mine) { change() } }
    }

    // MARK: - Words for people

    /// An error said for a person: what happened to the money first, never a key or an address of the service.
    func plain(_ e: Error) -> String {
        if let p = e as? WalletProblem { return p.text }
        guard let e = e as? WalletCoreError else { return "The wallet couldn't do that." }
        switch e.code {
        case "not_sent": return "Not sent. Nothing moved, and it can be tried again."
        case "failed_on_chain": return "The chain refused it. Nothing moved but the network fee."
        case "outcome_unknown": return "Sent, but not confirmed yet. Shinobu keeps checking it; nothing new can be sent until it settles."
        case "network": return "Can't reach the payment service right now."
        case "blocked": return "This copy can't reach the payment service."
        case "recipient_not_registered": return "That address can't receive private payments yet."
        case "insufficient_private_balance": return "Not enough in your private balance."
        case "invalid": return "That doesn't look right: check the address and the amount."
        case "kit":
            switch e.kit ?? "" {
            case "ProvingKeyDownloadFailed", "ProvingKeyCorrupt", "ProvingKeyStoreFailed", "ProvingKeyUnknown", "ProvingKeyMismatch":
                return "The wallet's proving keys aren't ready on this phone, so it can't make the proof. Nothing was sent."
            case "MergeRequired", "TooManyInputTrees": return "Your private balance is in too many small parts for one payment. Try a smaller amount. Nothing was sent."
            case "IndexerBehind": return "The payment service is still catching up. Try again in a moment. Nothing was sent."
            case "NotesReserved": return "Part of your balance is held by a move that hasn't settled. Try again shortly. Nothing was sent."
            case "NotesAlreadySpent": return "Part of that balance was already spent. Refresh and try again. Nothing was sent."
            case "ProofFailed", "ProofInvalid", "ProofMalformed", "ProverBusy", "ProverClosed", "ProverLoadFailed", "UnsupportedCircuit":
                return "The proof for this payment couldn't be made. Nothing was sent."
            case "RegistrationConflict": return "The chain lists other keys for this address. Shinobu doesn't change them."
            default: return "The wallet couldn't do that (\(e.kit ?? "")). Nothing was sent."
            }
        default: return "The wallet couldn't do that (\(e.code))."
        }
    }

    /// What the person typed as an amount of SOL, in lamports: digits with at most one ".", at most 9 after it, more than
    /// zero. Nil when it isn't one. The same on every phone and computer: a point only ("1,000" could mean one or a thousand).
    static func lamports(_ typed: String) -> UInt64? {
        let t = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.range(of: #"^([0-9]+(\.[0-9]{1,9})?|\.[0-9]{1,9})$"#, options: .regularExpression) != nil else { return nil }
        let parts = t.split(separator: ".", omittingEmptySubsequences: false)
        let whole = parts[0].isEmpty ? 0 : UInt64(parts[0])
        let fraction = parts.count > 1 ? UInt64(parts[1] + String(repeating: "0", count: 9 - parts[1].count)) : 0
        guard let whole, let fraction else { return nil }
        let (scaled, over) = whole.multipliedReportingOverflow(by: 1_000_000_000)
        let (total, over2) = scaled.addingReportingOverflow(fraction)
        guard !over, !over2, total > 0, total <= UInt64(Int64.max) else { return nil }
        return total
    }

    /// Whether `typed` could be a Solana address: 32 to 44 letters and digits of the base58 alphabet. The core checks it fully.
    static func looksLikeAddress(_ typed: String) -> Bool {
        typed.trimmingCharacters(in: .whitespacesAndNewlines).range(of: #"^[1-9A-HJ-NP-Za-km-z]{32,44}$"#, options: .regularExpression) != nil
    }

    /// Lamports as SOL, with no more digits than it has: 300000000 is "0.3". The same on every phone and computer.
    static func sol(_ lamports: UInt64) -> String {
        let whole = lamports / 1_000_000_000, rest = lamports % 1_000_000_000
        guard rest > 0 else { return "\(whole)" }
        var fraction = String(rest)
        fraction = String(repeating: "0", count: 9 - fraction.count) + fraction
        while fraction.hasSuffix("0") { fraction.removeLast() }
        return "\(whole).\(fraction)"
    }
}

/// A failure of the wallet's own, said as it is.
private struct WalletProblem: Error {
    let text: String
    init(_ text: String) { self.text = text }
}

/// Time iOS gives the app to finish `name` if it leaves the screen meanwhile (a payment being sent isn't cut off
/// halfway). `over` runs, on the main thread, if that time runs out first. Begun on the main thread; ended from any
/// thread, once.
private final class OffScreenTime {
    private var id = UIBackgroundTaskIdentifier.invalid
    init(_ name: String, over: @escaping () -> Void) {
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in over(); self?.endNow() }
    }
    func end() { DispatchQueue.main.async { self.endNow() } }
    private func endNow() { if id != .invalid { UIApplication.shared.endBackgroundTask(id); id = .invalid } }
}

/// The settings carry the Helius key in two addresses: printed, they show only the hosts (as the Kotlin layer's do).
extension WalletSettings: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String {
        "WalletSettings(\(URL(string: rpcURL)?.host ?? "?"), \(URL(string: indexerURL)?.host ?? "?"), keys in \(provingKeyDirectory))"
    }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["hosts": description]) }
}

#else

/// A build without the wallet core's library (ios/Vendor/build-wallet.sh makes it): no wallet, no Payments line.
final class Payments: ObservableObject {
    static let shared = Payments()
    let available = false
    var on: Bool { false }
    func setUp() {}
    func highRisk(_ on: Bool) {}
    func abandon() {}
    func forgetWords() {}
    func halt(within: TimeInterval, _ done: @escaping () -> Void) { done() }
    func forget() {}
}

#endif
