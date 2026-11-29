import Foundation
import BlackoutCore

/// One of bitchat's public rooms, while it is open on screen (spec/FORMAT.md, "bitchat rooms"; rules in
/// `BlackoutCore.Bitchat`). It links to the room's five relays, asks them for the room, shows what arrives and posts
/// what is written here. Nothing is kept on the phone: closing the room forgets its messages. Everything in a room is
/// public, and the area of the map is part of every message.
///
/// A throwaway key for every opening of a room, never one of Shinobu's own: a room can't be tied to a group, and two
/// openings can't be tied to each other by the key. With "Connect through Tor" on, the relays are reached only through
/// the app's own Tor, and only after the same check as the group relays; a room's links use their own Tor circuits.
/// The published values change on the main thread; everything else is touched on `q`.
final class BitchatRoom: NSObject, ObservableObject, URLSessionWebSocketDelegate {
    struct Line: Identifiable, Equatable {
        let id: String        // the event's id
        let name: String      // as bitchat shows it: name#abcd
        let text: String
        let at: Date
        let mine: Bool
        let teleported: Bool  // the sender says they aren't in the area
        let pubkey: String
        var taken = false     // one of this phone's own: a relay answered that it took it
        var refused = false   // one of this phone's own: a relay answered that it won't take it (and none has taken it)
    }

    static let maxLines = 300
    private static let presentFor: Int64 = 300 // bitchat counts someone as there for five minutes after their last event

    @Published private(set) var lines: [Line] = []
    @Published private(set) var status = "Connecting"
    @Published private(set) var people = 0

    let geohash: String
    private let name: String
    private let teleported: Bool
    private let viaTor: Bool
    private let relays: [String]
    private let key = NostrKey()
    private let subId: String
    private let torUser = (0..<8).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max)) }.joined()
    private let q = DispatchQueue(label: "bitchat")
    private var session: URLSession?
    private var torRun = 0
    private var torOK = false, torChecking = false
    private var tasks: [String: URLSessionWebSocketTask] = [:]
    private var open = Set<String>()
    private var backoff: [String: Double] = [:]
    private var running = false
    private var seen = Set<String>()               // event ids: the same message comes from several relays
    private var lastSeen: [String: Int64] = [:]    // pubkey -> when they last wrote or showed presence
    private var blocked = Set<String>()            // pubkeys, until the room closes
    private var budget: [String: (left: Double, at: Int64)] = [:] // pubkey -> messages it may still send (5 at once, one more for each second of the messages' own time)
    private var kept: [Line] = []
    private static let resendFor = 120.0 // seconds a message written here still goes to a relay that links late
    private var recent: [(wire: String, at: Date, sentTo: Set<String>)] = [] // what was written here in the last two minutes

    #if DEBUG
    /// Launch arguments `roomRelays ws://127.0.0.1:7447`: the mock relay (tools/mock-relay, `--rooms`) instead of
    /// bitchat's. On this computer, so not through Tor.
    static var debugRelays: [String]?
    #endif

    /// `teleported`: the area wasn't picked from this phone's own position. `name` goes out with every message.
    init(geohash: String, name: String, teleported: Bool, viaTor: Bool) {
        self.geohash = geohash; self.name = name; self.teleported = teleported
        var relays = Bitchat.relays(for: geohash, in: Bitchat.directory(csv: BitchatRelays.csv)), tor = viaTor
        #if DEBUG
        if let d = Self.debugRelays { relays = d; tor = false }
        #endif
        self.relays = relays; self.viaTor = tor
        subId = "geo-" + geohash // as bitchat names it
        super.init()
    }

    func start() {
        q.async {
            guard !self.running, OfflineMap.internetOn else { return } // Internet off: nothing goes out
            self.running = true
            self.report()
            if self.viaTor { self.checkTor() } else {
                let c = URLSessionConfiguration.ephemeral
                c.waitsForConnectivity = false
                self.session = URLSession(configuration: c, delegate: self, delegateQueue: nil)
                self.relays.forEach(self.connect)
            }
        }
    }

    /// Closes the room's links. The object can be started again; a room that isn't needed any more is let go after this.
    func stop() {
        q.async {
            self.running = false
            self.tasks.values.forEach { $0.cancel(with: .goingAway, reason: nil) }
            self.tasks = [:]; self.open = []; self.backoff = [:]; self.torOK = false
            self.session?.invalidateAndCancel(); self.session = nil // a session holds on to its delegate until then
            self.report()
        }
    }

    /// Posts to the room. False if there is nothing to say. The message shows at once; relays that are linked get it.
    @discardableResult func send(_ text: String) -> Bool {
        guard let e = Bitchat.chat(geohash: geohash, text: text, name: name, teleported: teleported, key: key) else { return false }
        let wire = Nostr.publish(e)
        q.async {
            for url in self.open { self.tasks[url]?.send(.string(wire)) { _ in } }
            // Relays link one by one, through Tor slowly, and some refuse: a relay that links in the next two minutes gets it too.
            self.recent.removeAll { Date().timeIntervalSince($0.at) > Self.resendFor }
            self.recent.append((wire, Date(), self.open))
            guard let id = e["id"] as? String, let content = e["content"] as? String, self.seen.insert(id).inserted else { return }
            self.add(Line(id: id, name: Bitchat.shown(name: Bitchat.cleanName(self.name), pubkey: self.key.pubkey), text: content,
                          at: Date(), mine: true, teleported: self.teleported, pubkey: self.key.pubkey))
        }
        return true
    }

    /// Hides this sender until the room closes: their lines go, and nothing more of theirs is shown.
    func block(_ pubkey: String) {
        q.async {
            guard pubkey != self.key.pubkey else { return }
            self.blocked.insert(pubkey); self.lastSeen[pubkey] = nil
            self.kept.removeAll { $0.pubkey == pubkey }
            self.publish()
        }
    }

    // MARK: - Tor

    private func checkTor() {
        guard running, !torChecking else { return }
        guard let tor = InAppTor.shared.session(user: torUser) else { // Tor is starting, or being repaired
            q.asyncAfter(deadline: .now() + 1) { [weak self] in self?.checkTor() }
            return
        }
        if session == nil || torRun != tor.run {
            session?.invalidateAndCancel()
            tor.conf.waitsForConnectivity = false
            session = URLSession(configuration: tor.conf, delegate: self, delegateQueue: nil)
            torRun = tor.run
        }
        guard let s = session else { return }
        torChecking = true
        var r = URLRequest(url: TorCheck.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        r.httpShouldHandleCookies = false
        s.dataTask(with: r) { [weak self] data, _, _ in
            guard let self else { return }
            self.q.async {
                self.torChecking = false
                guard self.running else { return }
                let ok = data.map(TorCheck.isTor) ?? false
                self.torOK = ok
                InAppTor.shared.noteCheck(ok)
                if ok { self.relays.forEach(self.connect) }
                else { self.q.asyncAfter(deadline: .now() + 5) { [weak self] in self?.checkTor() } }
                self.report()
            }
        }.resume()
    }

    // MARK: - Sockets

    private func connect(_ url: String) {
        guard running, let u = URL(string: url), tasks[url] == nil else { return }
        if viaTor && !torOK { checkTor(); return } // with Tor: only after the check, and only through it
        guard let s = session else { return }
        let t = s.webSocketTask(with: u)
        t.maximumMessageSize = 1 << 18 // bitchat's own limit for a frame
        tasks[url] = t
        t.resume()
        receive(url, t)
    }

    func urlSession(_ s: URLSession, webSocketTask t: URLSessionWebSocketTask, didOpenWithProtocol p: String?) {
        q.async {
            guard let url = self.tasks.first(where: { $0.value === t })?.key else { return }
            self.open.insert(url); self.backoff[url] = nil
            t.send(.string(Bitchat.request(self.subId, geohash: self.geohash))) { _ in }
            for i in self.recent.indices where Date().timeIntervalSince(self.recent[i].at) <= Self.resendFor && !self.recent[i].sentTo.contains(url) {
                t.send(.string(self.recent[i].wire)) { _ in }
                self.recent[i].sentTo.insert(url)
            }
            self.report()
        }
    }

    private func receive(_ url: String, _ t: URLSessionWebSocketTask) {
        t.receive { [weak self] result in
            guard let self else { return }
            self.q.async {
                guard self.tasks[url] === t else { return }
                switch result {
                case .failure: self.lost(url, t)
                case .success(let m):
                    if case .string(let text) = m { self.handle(text) }
                    self.receive(url, t)
                }
            }
        }
    }

    private func lost(_ url: String, _ t: URLSessionWebSocketTask) {
        guard tasks[url] === t else { return }
        t.cancel(with: .goingAway, reason: nil)
        tasks[url] = nil; open.remove(url)
        if open.isEmpty && viaTor { torOK = false } // Tor may have lost its circuits: check again before linking
        report()
        guard running else { return }
        let wait = min((backoff[url] ?? 2.5) * 2, 60)
        backoff[url] = wait
        q.asyncAfter(deadline: .now() + wait) { [weak self] in self?.connect(url) }
    }

    /// What a relay sent. Taken only if `Bitchat.read` takes it (this room, its id and signature right); once per
    /// event; not from a blocked sender; and not more than a sender's share, so one key can't fill the screen.
    private func handle(_ text: String) {
        if let ok = Nostr.ok(text) { // a relay's answer to something written here
            #if DEBUG
            DebugLog.write("room \(geohash): a relay \(ok.accepted ? "took" : "refused") a message\(ok.accepted ? "" : ": " + ok.reason.prefix(80))")
            #endif
            if let i = kept.firstIndex(where: { $0.id == ok.eventId && $0.mine && !$0.taken }) {
                if ok.accepted { kept[i].taken = true; kept[i].refused = false } else { kept[i].refused = true }
                publish()
            }
            return
        }
        let now = Int64(Date().timeIntervalSince1970)
        guard let r = Bitchat.read(text, geohash: geohash, now: now), r.subId == subId else { return }
        let m = r.message
        guard !blocked.contains(m.pubkey), m.pubkey != key.pubkey, seen.insert(m.id).inserted else { return }
        if seen.count > 5_000 { seen.removeAll() } // a relay that repeats itself after this many is shown twice, not kept forever
        if lastSeen.count < 2_000 || lastSeen[m.pubkey] != nil { lastSeen[m.pubkey] = max(lastSeen[m.pubkey] ?? 0, m.at) }
        guard !m.text.isEmpty else { return publish() } // presence only
        // Counted in the messages' own time, not in when they arrive: a relay hands over the last hour in one burst, and
        // what a person wrote over that hour is not a flood. Many messages dated the same second still are.
        // A sender who did the proof of work is not limited: bitchat's own rule, and its phones all do it.
        var b = budget[m.pubkey] ?? (5, m.at)
        b.left = min(5, b.left + Double(max(0, m.at - b.at))); b.at = max(b.at, m.at)
        guard b.left >= 1 || m.pow >= Bitchat.powBits else {
            budget[m.pubkey] = b
            #if DEBUG
            DebugLog.write("room \(geohash): over its share [\(m.id.prefix(8))] \(m.name)")
            #endif
            return
        }
        b.left -= 1
        if budget.count > 2_000 { budget.removeAll() }
        budget[m.pubkey] = b
        add(Line(id: m.id, name: m.name, text: m.text, at: Date(timeIntervalSince1970: TimeInterval(m.at)), mine: false,
                 teleported: m.teleported, pubkey: m.pubkey))
    }

    private func add(_ l: Line) {
        // By time: what a relay sends of the last hour comes in no order.
        let i = kept.lastIndex { $0.at <= l.at }.map { $0 + 1 } ?? 0
        kept.insert(l, at: i)
        if kept.count > Self.maxLines { kept.removeFirst(kept.count - Self.maxLines) }
        #if DEBUG
        DebugLog.write("ROOM \(geohash) \(l.mine ? "mine" : "theirs") [\(l.id.prefix(8))] \(l.name): \(l.text.prefix(60))")
        #endif
        publish()
    }

    private func publish() {
        let now = Int64(Date().timeIntervalSince1970)
        let lines = kept, here = lastSeen.values.filter { now - $0 <= Self.presentFor }.count
        DispatchQueue.main.async { self.lines = lines; self.people = here }
    }

    private func report() {
        let s = !running ? "Closed" : viaTor && !torOK ? "Waiting for Tor"
            : open.isEmpty ? "Connecting" : "\(open.count) of \(relays.count) relays" + (viaTor ? " through Tor" : "")
        #if DEBUG
        DebugLog.write("room \(geohash): \(s)")
        #endif
        DispatchQueue.main.async { self.status = s }
    }

    #if DEBUG
    /// For tests (launch arguments `room u09tv`, with `roomSay "text"`): opens a room with no screen and writes what
    /// it shows to the debug log. On the mock relay (`roomRelays`), or, only with `roomLive` said too, on bitchat's
    /// real relays as the app would use them (through Tor when the switch is on): a room is public, so a live test is
    /// asked for in so many words and uses an area where nobody is.
    private static var testRoom: BitchatRoom?
    static func openForTests(_ geohash: String, say: String?, live: Bool) {
        guard debugRelays != nil || live else { return DebugLog.write("room: not opened, a test room needs roomRelays or roomLive") }
        let r = BitchatRoom(geohash: geohash, name: UserDefaults.standard.string(forKey: "name") ?? "", teleported: true, viaTor: TorSetting.isOn())
        testRoom = r
        r.start()
        guard let say else { return }
        func whenLinked(_ tries: Int) { // the message goes out once a relay is linked (through Tor that takes a while)
            if r.status.contains("relays") || tries <= 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { r.send(say) }; return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { whenLinked(tries - 1) }
        }
        whenLinked(60)
    }
    #endif
}
