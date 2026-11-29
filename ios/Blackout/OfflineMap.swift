import Foundation
import MapLibre
import BlackoutCore

/// Street maps from OpenFreeMap (OpenStreetMap data, dark style), saved on the phone for offline use while there is
/// internet. OpenFreeMap's terms (openfreemap.org/tos, "Offline Downloads") allow an app to download areas if each
/// download is at most 3,000 tiles or 50 MB, uses at most 4 parallel requests, and sends a User-Agent naming the app.
///
/// With "Connect through Tor" on, the map reaches its server only through the app's own Tor (its own circuits, and
/// only after the same check as the relays): the server sees a Tor exit, not this phone's address. Until Tor is ready
/// the map shows what is saved and nothing goes out. Before 2026-11-25 the map stayed off the internet whenever Tor
/// was on, so a phone with nothing saved showed an empty map and could not save one.
final class OfflineMap: NSObject, ObservableObject, MLNNetworkConfigurationDelegate {
    static let shared = OfflineMap()
    static let styleURL = URL(string: "https://tiles.openfreemap.org/styles/dark")!
    static let radiusKm = 10.0  // the saved area is about 20 km across
    static let maxZoom = 14.0   // OpenFreeMap's tiles stop at 14; the map zooms further by enlarging them
    static let maxTiles = 3_000
    static let maxBytes: UInt64 = 50_000_000

    enum State: Equatable {
        case none
        case downloading(Double)
        case ready(bytes: UInt64, center: Spot, ts: Int64)
        case failed(String)
    }

    @Published private(set) var state = State.none
    /// The map can reach its server now: through Tor once its check has passed, never directly. Main thread.
    @Published private(set) var online = false
    private var pack: MLNOfflinePack?

    // The map's ways out. MapLibre asks for a session for each request (`session(for:)`), from its own threads.
    private let blocked: URLSession = { let c = OfflineMap.base(); c.protocolClasses = [NoInternet.self]; return URLSession(configuration: c) }()
    private let net = NSLock()
    private var tor: URLSession?      // net: through the app's Tor, once checked
    private var torRun = -1           // net: the run of Tor `tor` was made for (InAppTor)
    private var asked = Date.distantPast // net: when a map request last wanted to get out
    private let torUser = (0..<8).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max)) }.joined() // the map's own Tor circuits
    private let q = DispatchQueue(label: "map.tor")
    private var checking = false      // q
    private var forcedOffline = false // debug builds: launch argument `noInternet`

    private static func base() -> URLSessionConfiguration {
        let c = URLSessionConfiguration.default
        c.httpMaximumConnectionsPerHost = 4
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        c.httpAdditionalHeaders = ["User-Agent": "Shinobu/\(v) (iOS; +https://github.com/DEV-ENT/Shinobu)"]
        return c
    }
    private struct Context: Codable { let lat: Double; let lon: Double; let ts: Int64 }

    /// Call once at launch, before any map is shown, and again when "Connect through Tor" changes.
    func applyNetwork() {
        #if DEBUG
        forcedOffline = CommandLine.arguments.contains("noInternet") // test the saved map
        #endif
        // What MapLibre would make a session of by itself. It asks `session(for:)` instead; should it ever not, nothing
        // gets out this way.
        let c = Self.base()
        c.protocolClasses = [NoInternet.self]
        MLNNetworkConfiguration.sharedManager.sessionConfiguration = c
        MLNNetworkConfiguration.sharedManager.delegate = self
        prepare()
    }

    /// MapLibre asks this for every request. Internet or Tor off: nothing gets out. Both on: the session through Tor if it is
    /// checked and Tor hasn't been repaired since (its port changes then); else a session that lets nothing out, and
    /// the way through Tor is got ready meanwhile.
    func session(for configuration: MLNNetworkConfiguration) -> URLSession {
        guard allowed else { return blocked } // Internet off, or Tor off: the map loads only through Tor
        let run = InAppTor.shared.usableRun
        let s: URLSession? = net.withLock { asked = Date(); return tor != nil && torRun == run ? tor : nil }
        if let s { return s }
        prepare()
        return blocked
    }

    /// With Tor on: gets the map's way through Tor ready, and says so (`online`). Any thread.
    func prepare() {
        guard allowed else { return setOnline(false) }
        net.withLock { asked = Date() }
        q.async { self.checkTor() }
    }

    private func checkTor() {
        guard !checking, allowed else { return }
        guard let t = InAppTor.shared.session(user: torUser) else { // Tor is starting, or being repaired
            setOnline(false)
            return again(after: 1)
        }
        if net.withLock({ tor != nil && torRun == t.run }) { return setOnline(true) }
        setOnline(false)
        let c = t.conf
        c.httpMaximumConnectionsPerHost = 4
        c.httpAdditionalHeaders = Self.base().httpAdditionalHeaders
        c.waitsForConnectivity = false
        let s = URLSession(configuration: c)
        checking = true
        var r = URLRequest(url: TorCheck.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        r.httpShouldHandleCookies = false
        s.dataTask(with: r) { [weak self] data, _, _ in
            guard let self else { return }
            self.q.async {
                self.checking = false
                let ok = data.map(TorCheck.isTor) ?? false
                InAppTor.shared.noteCheck(ok)
                guard self.allowed else { return s.invalidateAndCancel() }
                if ok {
                    self.net.withLock { self.tor?.finishTasksAndInvalidate(); self.tor = s; self.torRun = t.run }
                    self.setOnline(true)
                } else {
                    s.invalidateAndCancel()
                    self.again(after: 5)
                }
            }
        }.resume()
    }

    /// Tries again while the map still wants out: a request, or the map screen, asked in the last half minute.
    private func again(after s: Double) {
        guard net.withLock({ Date().timeIntervalSince(asked) < 30 }) else { return }
        q.asyncAfter(deadline: .now() + s) { [weak self] in self?.checkTor() }
    }

    /// The app's Internet switch (Connections; a switch nobody touched counts as on).
    static var internetOn: Bool { UserDefaults.standard.object(forKey: "internet") as? Bool ?? true }
    /// The map may reach the internet only with Internet on and through Tor (privacy policy: "only through Tor").
    private var allowed: Bool { !forcedOffline && Self.internetOn && TorSetting.isOn() }

    private func setOnline(_ on: Bool) {
        DispatchQueue.main.async { if self.online != on { self.online = on } }
    }

    func setUp() {
        applyNetwork()
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(progressChanged), name: .MLNOfflinePackProgressChanged, object: nil)
        nc.addObserver(self, selector: #selector(packFailed), name: .MLNOfflinePackError, object: nil)
        MLNOfflineStorage.shared.addObserver(self, forKeyPath: "packs", options: [.initial, .new], context: nil)
    }

    /// The saved area as a box around `c`.
    static func bounds(around c: Spot) -> MLNCoordinateBounds {
        let dLat = radiusKm / 111.32, dLon = radiusKm / (111.32 * max(0.1, cos(c.lat * .pi / 180)))
        return MLNCoordinateBounds(sw: CLLocationCoordinate2D(latitude: c.lat - dLat, longitude: c.lon - dLon),
                                   ne: CLLocationCoordinate2D(latitude: c.lat + dLat, longitude: c.lon + dLon))
    }

    /// Tiles a download of `b` from zoom 0 to `maxZoom` needs (standard web map tiling).
    static func tileCount(_ b: MLNCoordinateBounds) -> Int {
        (0...Int(maxZoom)).reduce(0) { sum, z in
            let n = Double(1 << z)
            func x(_ lon: Double) -> Int { Int(floor((lon + 180) / 360 * n)) }
            func y(_ lat: Double) -> Int {
                let r = lat * .pi / 180
                return Int(floor((1 - log(tan(r) + 1 / cos(r)) / .pi) / 2 * n))
            }
            return sum + (x(b.ne.longitude) - x(b.sw.longitude) + 1) * (y(b.sw.latitude) - y(b.ne.latitude) + 1)
        }
    }

    /// Saves the map around `c`, replacing any saved area.
    func download(around c: Spot) {
        if case .downloading = state { return }
        if !Self.internetOn { state = .failed("Internet is off. Turn it on in Connections to save the map."); return }
        if !TorSetting.isOn() { state = .failed("The map is saved only through Tor. Turn on Connect through Tor to save it."); return }
        if !online { prepare(); state = .failed("The map is saved through Tor, and Tor isn't ready yet. Wait a moment and try again."); return }
        let b = Self.bounds(around: c)
        guard Self.tileCount(b) <= Self.maxTiles else { state = .failed("This area needs too many map tiles."); return }
        let region = MLNTilePyramidOfflineRegion(styleURL: Self.styleURL, bounds: b, fromZoomLevel: 0, toZoomLevel: Self.maxZoom)
        let ctx = (try? JSONEncoder().encode(Context(lat: c.lat, lon: c.lon, ts: Int64(Date().timeIntervalSince1970 * 1000)))) ?? Data()
        state = .downloading(0)
        removeAll {
            MLNOfflineStorage.shared.addPack(for: region, withContext: ctx) { [weak self] pack, error in
                guard let self else { return }
                guard let pack, error == nil else { self.state = .failed(error?.localizedDescription ?? "Couldn't start the download."); return }
                self.pack = pack
                pack.resume()
            }
        }
    }

    func cancel() { removeAll { [weak self] in self?.state = .none } }
    func delete() { cancel() }

    private func removeAll(then done: @escaping () -> Void) {
        let packs = MLNOfflineStorage.shared.packs ?? []
        pack = nil
        guard !packs.isEmpty else { return done() }
        let group = DispatchGroup()
        for p in packs { p.suspend(); group.enter(); MLNOfflineStorage.shared.removePack(p) { _ in group.leave() } }
        group.notify(queue: .main, execute: done)
    }

    private func update(_ p: MLNOfflinePack) {
        let pr = p.progress
        if pr.countOfBytesCompleted > Self.maxBytes { // over OpenFreeMap's limit: stop and remove it
            removeAll { [weak self] in self?.state = .failed("This area is bigger than 50 MB.") }
            return
        }
        switch p.state {
        case .complete:
            let c = (try? JSONDecoder().decode(Context.self, from: p.context)).map { (Spot(lat: $0.lat, lon: $0.lon), $0.ts) }
            state = .ready(bytes: pr.countOfBytesCompleted, center: c?.0 ?? Spot(lat: 0, lon: 0), ts: c?.1 ?? 0)
        case .active:
            let f = pr.countOfResourcesExpected > 0 ? Double(pr.countOfResourcesCompleted) / Double(pr.countOfResourcesExpected) : 0
            state = .downloading(min(0.99, f))
        case .inactive where pr.countOfResourcesCompleted < pr.countOfResourcesExpected || pr.countOfResourcesExpected == 0:
            state = .downloading(0) // cut off, e.g. the app was closed: carry on
            p.resume()
        default: break
        }
    }

    @objc private func progressChanged(_ n: Notification) {
        guard let p = n.object as? MLNOfflinePack else { return }
        DispatchQueue.main.async {
            guard MLNOfflineStorage.shared.packs?.contains(p) == true else { return } // removed or cancelled
            self.pack = p; self.update(p)
        }
    }

    @objc private func packFailed(_ n: Notification) {
        let e = n.userInfo?[MLNOfflinePackUserInfoKey.error] as? NSError
        DispatchQueue.main.async { self.state = .failed(e?.localizedDescription ?? "The download failed. Try again.") }
    }

    override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?,
                               context: UnsafeMutableRawPointer?) {
        guard keyPath == "packs" else { return }
        DispatchQueue.main.async {
            guard self.pack == nil, let p = MLNOfflineStorage.shared.packs?.first else { return }
            self.pack = p
            p.requestProgress() // answers with a progress notification, which sets the state
        }
    }
}

/// Every map request fails as if there were no internet: with "Connect through Tor" on until the map's way through Tor
/// is ready, and in debug builds with the launch argument `noInternet`, to check that the saved map works on its own.
final class NoInternet: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
    override func stopLoading() {}
}
