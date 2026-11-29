import Foundation
import CTor
import TorCore
import BlackoutCore

/// Tor inside Shinobu (iCepa's Tor.framework) for "Connect through Tor" (spec/FORMAT.md, "Tor"), so no other app is
/// needed. With the switch off, no relay link uses it. The optional wallet (Payments.swift) always goes through it,
/// whatever the switches say: there is no direct way for the wallet. Whether traffic really leaves through Tor is found
/// out by NostrLink's Tor check through it.
///
/// Tor is started once and never ended: ending it inside the app can abort the whole app (seen 2026-11-25, in Tor's
/// own shutdown, `threadpool_free_`), so it keeps running until the app quits.
///
/// iOS suspends an app that is off screen and may take its sockets away meanwhile, Tor's included: the port the app
/// connects to, Tor's connections to its network. Tor isn't told, so a Tor left as it was can look alive and carry
/// nothing, for as long as the app runs. So before the app is suspended Tor is told to close everything (`rest`), and at
/// its next use to open again, on a new port (`repair`). Tor is told through its settings file and a reload signal
/// (SIGHUP), not through a control port: a control connection is a socket too, and would be gone when it is needed.
///
/// Tor's own state is touched only on `q`, which may wait a second or two for Tor; nothing waits on `q`. What the links
/// read (`usable`) is under `lock`.
final class InAppTor {
    static let shared = InAppTor()
    private static let portWait = 10.0  // seconds Tor gets to open its port before the port is handed out anyway
    private static let step = 0.1       // how often the port is tried, until then

    private let q = DispatchQueue(label: "tor")
    private let lock = NSLock()
    private var usable = (port: 0, run: 0) // lock: the SOCKS port while Tor can be used, and the start or repair it is from
    private var asked = false              // lock: an `ensure` waits on `q`
    private var holders: Set<String> = []  // lock: who needs Tor as it is right now (`hold`): a rest or a repair waits for them
    private var restAsked = false          // lock: a rest was asked for while Tor was held; it happens at the last `release`
    private var repairAsked = false        // lock: a repair was asked for while Tor was held; it happens at the last `release`

    private var thread: TorThread?
    private var socks = 0               // the port in Tor's settings file
    private var run = 0                 // counts starts and repairs: a session made for an older one is replaced
    private var since = Date()          // when this run began
    private var worked = false          // a Tor check passed in this run
    private var resting = false         // told to close everything (`rest`); the next use repairs it
    private var restedAt = Date.distantPast
    private var fails = 0               // Tor checks that failed in a row
    private var notBefore = Date.distantPast // a Tor that didn't start isn't tried again before this
    private let dir: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("tor", isDirectory: true)
    private var settings: URL { dir.appendingPathComponent("torrc") }

    /// A session configuration that goes only through Tor's SOCKS port, and the run it belongs to: when the run has
    /// changed, the port has too, and a session made earlier leads nowhere. Nil while Tor is starting or being
    /// repaired (ask again in a moment); the first call starts Tor. Tor keeps streams with different SOCKS user names
    /// on different circuits: `user` gives each group its own. Any thread; never waits.
    func session(user: String) -> (conf: URLSessionConfiguration, run: Int)? {
        let u = lock.withLock { usable }
        guard u.port > 0 else { ensureSoon(); return nil }
        let c = URLSessionConfiguration.ephemeral
        // "localhost", not 127.0.0.1: with the address, real devices resolve host names outside Tor (Tor.framework's note).
        c.connectionProxyDictionary = [kCFProxyTypeKey: kCFProxyTypeSOCKS,
                                       kCFStreamPropertySOCKSProxyHost: "localhost",
                                       kCFStreamPropertySOCKSProxyPort: u.port,
                                       kCFStreamPropertySOCKSUser: user,
                                       kCFStreamPropertySOCKSPassword: "x"]
        return (c, u.run)
    }

    /// The start or repair of Tor whose port can be used right now, or nil. A session made for another run leads nowhere. Any thread.
    var usableRun: Int? { lock.withLock { usable.port > 0 ? usable.run : nil } }

    /// Tor's SOCKS port on 127.0.0.1 and the run it belongs to, for a caller that speaks SOCKS itself (the wallet core:
    /// Payments.swift). Like `session`: the first call starts Tor, a call after a rest repairs it (on a new port, in a
    /// new run), and it is nil while Tor is starting or being repaired: ask again in a moment. Any thread; never waits.
    var socksPort: (port: Int, run: Int)? {
        let u = lock.withLock { usable }
        guard u.port > 0 else { ensureSoon(); return nil }
        return u
    }

    /// `who` needs Tor as it is, now: a rest or a repair asked for meanwhile (NostrLink: the app left the screen, the
    /// network changed, a link's Tor checks kept failing) waits until `who` lets go, so what goes through Tor (a payment
    /// being sent) isn't cut off halfway. Taken before looking at whether Tor moved (`usableRun`), so a rest or a repair
    /// either waits for `who` or has already taken the port back. Any thread.
    func hold(_ who: String) { lock.withLock { _ = holders.insert(who) } }

    /// `who` no longer needs Tor as it is: a rest or a repair that waited for it happens now, unless someone else still
    /// holds Tor. A rest goes first: the next use repairs Tor anyway. Any thread.
    func release(_ who: String) {
        let waited = lock.withLock { () -> (rest: Bool, repair: Bool) in
            guard holders.remove(who) != nil, holders.isEmpty else { return (false, false) }
            let w = (restAsked, repairAsked && !restAsked)
            restAsked = false; repairAsked = false
            return w
        }
        if waited.rest { rest() } else if waited.repair { q.async { self.repairIfStillBroken() } }
    }

    /// The app is about to be suspended, or the network changed under Tor: it closes its port and its connections, and
    /// uses no network until its next use. While Tor is held (`hold`), it does so when the last holder lets go.
    func rest() {
        let waits = lock.withLock { () -> Bool in
            if !holders.isEmpty { restAsked = true; return true }
            usable.port = 0
            return false
        }
        if waits { return q.async { self.log("rest waits: held") } }
        q.async {
            guard self.thread?.isFinished == false, !self.resting else { return }
            self.resting = true; self.restedAt = Date()
            self.run += 1 // ends the wait for the port
            let told = self.tell(port: self.socks, network: false)
            self.log(told ? "rests" : "couldn't be told to rest")
        }
    }

    /// A link's Tor check passed or failed. Checks that keep failing get Tor repaired: without this, a Tor that broke
    /// while the app stayed on screen would be waited on for as long as the app runs. While Tor is held (`hold`), the
    /// repair waits until the last holder lets go: a repair closes every connection, the held one too.
    func noteCheck(_ ok: Bool) {
        q.async {
            if ok { self.fails = 0; self.worked = true; return }
            self.fails += 1
            guard self.thread != nil, !self.resting else { return }
            // A first start on a slow network is given its time.
            guard self.fails >= 3 && Date().timeIntervalSince(self.since) > (self.worked ? 45 : 180) else { return }
            self.repairUnlessHeld()
        }
    }

    /// The repair that waited for a holder: unless Tor rested or was repaired meanwhile, or a check passed since. On `q`.
    private func repairIfStillBroken() {
        guard thread?.isFinished == false, !resting, fails >= 3 else { return }
        repairUnlessHeld()
    }

    /// Repairs Tor now, or at the last `release` while it is held. Its port is taken back in the same step as holders are
    /// looked at (as `rest` does): whoever holds Tor after that finds the route moved (`usableRun`) and sends nothing on
    /// the old port, and whoever held it first is waited for. On `q`.
    private func repairUnlessHeld() {
        let now = lock.withLock { () -> Bool in
            if !holders.isEmpty { repairAsked = true; return false }
            usable.port = 0
            return true
        }
        if now { repair() } else { log("repair waits: held") }
    }

    private func ensureSoon() {
        let go = lock.withLock { () -> Bool in if asked { return false }; asked = true; return true }
        guard go else { return }
        q.async {
            self.lock.withLock { self.asked = false }
            guard let ended = self.thread?.isFinished else { return self.start() }
            if ended { // Tor never got going (it is never told to end): once its thread object is gone, it is started again
                self.thread = nil
                self.log("ended")
            } else if self.resting { self.repair() }
            // else starting or being repaired: `watch` hands the port out
        }
    }

    // MARK: - On `q`

    private func start() {
        guard Date() >= notBefore, TorThread.active == nil, let p = Self.freePort(), write(port: p, network: true) else { return }
        notBefore = Date().addingTimeInterval(30)
        let c = TorConfiguration()
        c.ignoreMissingTorrc = true
        c.clientOnly = true
        c.dataDirectory = dir // keeps what Tor learned about the network, so later starts are faster
        c.arguments.addObjects(from: ["-f", settings.path]) // the port and the network switch are in the file: Tor reads it again when told to
        let t = TorThread(configuration: c)
        t.start()
        thread = t; socks = p; resting = false; fails = 0
        log("starts")
        began()
    }

    /// Tor closes everything it has open and opens its port again, a new one, with new connections: whatever iOS did to
    /// the old sockets, none of them is used again.
    private func repair() {
        lock.withLock { usable.port = 0 }
        fails = 0
        guard thread?.isFinished == false else { return }
        if !resting { _ = tell(port: socks, network: false); restedAt = Date() }
        resting = false
        // Tor acts on one reload before it is sent the next: two at the same moment would both read the newer file.
        let old = socks
        while Date().timeIntervalSince(restedAt) < 2, Date().timeIntervalSince(restedAt) < 0.3 || Self.listens(old) { usleep(50_000) }
        let p = Self.freePort() ?? socks
        if tell(port: p, network: true) { socks = p; log("repaired") } else { log("couldn't be told to open") }
        began()
    }

    private func began() {
        run += 1; since = Date(); worked = false
        watch(run, tries: Int(Self.portWait / Self.step))
    }

    /// Hands the port out once Tor listens on it. A check sent through it then waits inside Tor until there is a
    /// circuit. After `portWait` it is handed out in any case, and the links' own checks find out.
    private func watch(_ r: Int, tries: Int) {
        guard r == run, !resting else { return }
        let up = Self.listens(socks)
        if up || tries <= 0 {
            lock.withLock { usable = (socks, r) }
            return log(up ? "listens" : "handed out without an open port")
        }
        if tries == Int(3 / Self.step) { _ = tell(port: socks, network: true) } // still closed after a while: told once more
        q.asyncAfter(deadline: .now() + Self.step) { self.watch(r, tries: tries - 1) }
    }

    /// Writes Tor's settings and has Tor read them. False if Tor can't be told right now: it isn't running, the file
    /// can't be written, Tor hasn't set up its signal handler yet (without one the signal would end the app), or a
    /// debugger is attached (it would stop the app at the signal; iOS doesn't suspend an app that is being debugged).
    private func tell(port: Int, network: Bool) -> Bool {
        guard thread?.isFinished == false, write(port: port, network: network), Self.reloadHandled, !Self.debugged else { return false }
        kill(getpid(), SIGHUP)
        return true
    }

    /// Two lines Tor always accepts: a settings file it can't read would make it end. Replaced in one move, so Tor
    /// never reads half of it.
    private func write(port: Int, network: Bool) -> Bool {
        let fm = FileManager.default
        var d = dir
        try? fm.createDirectory(at: d, withIntermediateDirectories: true)
        var noBackup = URLResourceValues(); noBackup.isExcludedFromBackup = true
        try? d.setResourceValues(noBackup)
        return (try? Data("SocksPort 127.0.0.1:\(port)\nDisableNetwork \(network ? 0 : 1)\n".utf8).write(to: settings, options: .atomic)) != nil
    }

    private static var reloadHandled: Bool {
        var now = sigaction()
        guard sigaction(SIGHUP, nil, &now) == 0 else { return false }
        return unsafeBitCast(now.__sigaction_u.__sa_handler, to: Int.self) > 1 // neither the default (0: the app ends) nor ignored (1)
    }

    private static var debugged: Bool {
        var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride
        var name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        return sysctl(&name, 4, &info, &size, nil, 0) == 0 && info.kp_proc.p_flag & P_TRACED != 0
    }

    private func log(_ s: String) {
        #if DEBUG
        DebugLog.write("tor \(s) (run \(run), \(String(format: "%.1f", Date().timeIntervalSince(since))) s)")
        #endif
    }

    /// Whether something accepts connections on this port of 127.0.0.1.
    private static func listens(_ port: Int) -> Bool {
        guard port > 0 else { return false }
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        var a = sockaddr_in()
        a.sin_family = sa_family_t(AF_INET); a.sin_port = in_port_t(port).bigEndian; a.sin_addr.s_addr = inet_addr("127.0.0.1")
        return withUnsafePointer(to: &a) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0 }
        }
    }

    /// A TCP port on 127.0.0.1 that nothing listens on right now.
    private static func freePort() -> Int? {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var a = sockaddr_in()
        a.sin_family = sa_family_t(AF_INET); a.sin_port = 0; a.sin_addr.s_addr = inet_addr("127.0.0.1")
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        let ok = withUnsafeMutablePointer(to: &a) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, len) == 0 && getsockname(fd, $0, &len) == 0 }
        }
        return ok ? Int(UInt16(bigEndian: a.sin_port)) : nil
    }

    #if DEBUG
    /// For tests (launch argument `torTest`): starts Tor and asks the Tor Project through it whether traffic leaves
    /// through Tor; then the same after rests of different lengths and after repairs of a running Tor, many times over.
    /// Each step goes to the debug log. Reaches the Tor network and check.torproject.org, no relay.
    func selfTest() {
        DispatchQueue.global().async {
            func check(_ name: String, tries: Int = 6) {
                let start = Date()
                var tor: (conf: URLSessionConfiguration, run: Int)?
                while tor == nil, Date().timeIntervalSince(start) < 120 { tor = self.session(user: "test"); if tor == nil { usleep(100_000) } }
                guard let tor else { return DebugLog.write("torTest \(name): no session in 120 s") }
                let ready = Date().timeIntervalSince(start)
                let s = URLSession(configuration: tor.conf), done = DispatchSemaphore(value: 0)
                var ok = false
                s.dataTask(with: URLRequest(url: TorCheck.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)) { d, _, _ in
                    ok = d.map(TorCheck.isTor) ?? false
                    done.signal()
                }.resume()
                done.wait()
                s.invalidateAndCancel()
                self.noteCheck(ok) // as a link does
                DebugLog.write(String(format: "torTest %@: session after %.1f s (run %d), through Tor: %@, in all %.1f s",
                                      name, ready, tor.run, ok ? "yes" : "NO", Date().timeIntervalSince(start)))
                if !ok, tries > 0 { sleep(5); check(name + ", again", tries: tries - 1) } // a link tries again after 5 s
            }
            check("first start")
            self.rest(); sleep(3)
            check("after a rest")
            self.rest()
            check("after a rest with no pause")
            self.rest(); sleep(30)
            check("after a rest of 30 s")
            self.q.async { self.repair() }; usleep(50_000)
            check("after a repair of a running Tor")
            for i in 1...8 { self.rest(); usleep(UInt32(i) * 400_000); check("rest and repair, round \(i)") }
            DebugLog.write("torTest done")
        }
    }
    #endif
}
