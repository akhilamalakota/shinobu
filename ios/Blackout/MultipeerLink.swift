import Foundation
import MultipeerConnectivity
import BlackoutCore

/// iPhone-to-iPhone link over Apple peer-to-peer (Bluetooth and Wi-Fi), spec/FORMAT.md "Apple peer-to-peer".
///
/// Every linked iPhone has a session of its own. One session for all of them can't let a single peer go, and it takes
/// about eight peers, so eight peers that only stayed held every place for good. With a session each, the number of
/// links is this link's to decide (`LinkLimits.peers`), and one that has to give way is closed on its own: a link that
/// stays silent first, then the node id that holds the most, then one at random now and then, as on Bluetooth and Wi-Fi.
final class MultipeerLink: NSObject, MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    static let prefix = "mc:"
    static let serviceType = "blackout-mesh"
    /// A link that isn't up this long after it was made is given up (an invitation nobody answered).
    private static let setupWait: TimeInterval = 30
    private let q = DispatchQueue(label: "mc")
    private let me: MCPeerID
    private let advertiser: MCNearbyServiceAdvertiser
    private let browser: MCNearbyServiceBrowser
    private static let context = Data("blackout-mesh-v1".utf8)
    private let router: MeshRouter
    private let onStatus: (String) -> Void

    /// One iPhone: its peer, the session only the two of us are in, and what is known of the link so far.
    private final class Link {
        let peer: MCPeerID, session: MCSession, since = Date()
        var up = false     // connected, and told to the router
        var spoke = false  // a packet has come over it
        init(peer: MCPeerID, session: MCSession) { self.peer = peer; self.session = session }
    }
    private var links: [Link] = []       // oldest first (q only)
    private var found: Set<MCPeerID> = [] // peers in range right now, by the peer itself: a display name is anyone's to use (q only)
    private var rotatedAt = Date.distantPast // when a link at random last gave way (q only)
    private var stopped = false          // `stopAndWait` was called: nobody is invited again (q only)
    private let shared = NSLock()
    private var linked: [String] = []    // node ids of the iPhones linked right now, for `nodes` (under `shared`)

    /// Connects to every Blackout iPhone, whatever its group: all relay for each other (spec/FORMAT.md).
    init(nodeId: String, router: MeshRouter, onStatus: @escaping (String) -> Void) {
        me = MCPeerID(displayName: nodeId)
        advertiser = MCNearbyServiceAdvertiser(peer: me, discoveryInfo: ["v": "1"], serviceType: Self.serviceType)
        browser = MCNearbyServiceBrowser(peer: me, serviceType: Self.serviceType)
        self.router = router; self.onStatus = onStatus
        super.init()
        advertiser.delegate = self; browser.delegate = self
    }

    func start() {
        guard !q.sync(execute: { stopped }) else { return }
        advertiser.startAdvertisingPeer()
        browser.startBrowsingForPeers()
        q.async { self.report() }
    }

    /// Ends this link for good (its engine was shut down: a group was left, or everything erased): no advertising, no
    /// browsing, every iPhone disconnected. Returns once nothing of it is queued any more. From any thread but `q`.
    func stopAndWait() {
        advertiser.stopAdvertisingPeer(); browser.stopBrowsingForPeers()
        advertiser.delegate = nil; browser.delegate = nil
        q.sync {
            stopped = true; found = []
            for l in links {
                l.session.delegate = nil // no call after this one reaches the router
                l.session.disconnect()
                if l.up { router.peerDown(Self.key(l.peer)) }
            }
            links = []
            publish()
        }
    }

    /// Called by the router, possibly while it holds its lock, so only queue the work.
    func send(_ peer: String, _ p: Packet) {
        let data = p.encode()
        q.async {
            guard let l = self.links.first(where: { $0.up && Self.key($0.peer) == peer }) else { return }
            try? l.session.send(data, toPeers: [l.peer], with: .reliable)
        }
    }

    // MARK: - Places (q only)

    private static func ms(_ d: Date) -> Int64 { Int64(d.timeIntervalSince1970 * 1000) }

    /// A new link for `peer`, with a session of its own, if there is a place for it (`LinkLimits.peerPlace`): a link
    /// that has to give way is closed first. nil if every place is taken and none gives way now.
    private func place(for peer: MCPeerID) -> Link? {
        let now = Date()
        let held = links.map { LinkLimits.Held(name: $0.peer.displayName, since: Self.ms($0.since), spoke: $0.spoke) }
        switch LinkLimits.peerPlace(held, name: peer.displayName, now: Self.ms(now)) {
        case .room: break
        case .giveWay(let i): drop(links[i])
        case .full:
            // Every place taken by a phone that sent something, no two under one id: one at random gives way now and
            // then, whatever its age, so nobody can hold them all by just staying.
            guard now.timeIntervalSince(rotatedAt) * 1000 >= Double(LinkLimits.rotateMs), let l = links.randomElement() else { return nil }
            rotatedAt = now
            drop(l)
        }
        let s = MCSession(peer: me, securityIdentity: nil, encryptionPreference: .required)
        s.delegate = self
        let l = Link(peer: peer, session: s)
        links.append(l)
        q.asyncAfter(deadline: .now() + Self.setupWait) { [weak self, weak l] in
            guard let self, let l, !l.up, self.links.contains(where: { $0 === l }) else { return }
            self.drop(l) // nobody answered: the place is free again
        }
        return l
    }

    /// Closes one link, and only that one: its session ends, and the router is told if it knew of it.
    private func drop(_ l: Link) {
        guard let i = links.firstIndex(where: { $0 === l }) else { return }
        links.remove(at: i)
        l.session.delegate = nil
        l.session.disconnect()
        if l.up { router.peerDown(Self.key(l.peer)) }
        report()
    }

    /// Only the phone with the smaller node id invites, so two phones never invite each other at once.
    private func invite(_ peer: MCPeerID) {
        guard !stopped, me.displayName < peer.displayName, !links.contains(where: { $0.peer == peer }) else { return }
        guard let l = place(for: peer) else { return }
        browser.invitePeer(peer, to: l.session, withContext: Self.context, timeout: 20)
    }

    // MARK: - Finding and being found

    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        q.async {
            guard info?["v"] == "1" else { return } // not a Blackout v0.4 iPhone
            // A device can announce any number of peers: only so many are remembered.
            if self.found.count < LinkLimits.found { self.found.insert(peerID) }
            self.invite(peerID)
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        q.async { self.found.remove(peerID) }
    }

    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        onStatus("Nearby iPhones: not available (\(error.localizedDescription))")
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        q.async {
            // Not Shinobu, or a peer this phone has a link with already: that link stays, so nobody can end someone
            // else's by asking in their place. If it really is gone, it is noticed here soon and the peer asks again.
            // Else it gets a place if there is one (`place`), with a session of its own.
            let l = !self.stopped && context == Self.context && !self.links.contains(where: { $0.peer == peerID }) ? self.place(for: peerID) : nil
            DispatchQueue.main.async { invitationHandler(l != nil, l?.session) }
        }
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        onStatus("Nearby iPhones: not available (\(error.localizedDescription))")
    }

    // MARK: - Sessions

    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        q.async {
            // A session that was closed here has no link any more: what it still reports is not counted.
            guard let l = self.links.first(where: { $0.session === session }), l.peer == peerID else { return }
            switch state {
            case .connected:
                self.up(l)
            case .notConnected:
                self.drop(l)
                self.q.asyncAfter(deadline: .now() + 5) { // still in range: try again
                    if self.found.contains(peerID) { self.invite(peerID) }
                }
            default:
                break
            }
            self.report()
        }
    }

    private func up(_ l: Link) {
        guard !l.up else { return }
        l.up = true
        router.peerUp(Self.key(l.peer))
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let p = Packet.decode(data) else { return }
        q.async {
            guard let l = self.links.first(where: { $0.session === session }), l.peer == peerID else { return }
            self.up(l)
            l.spoke = true
            self.router.receive(from: Self.key(peerID), p)
        }
    }

    // Shinobu sends only packets: a stream or a file from someone is refused, or it could fill the disk.
    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) { stream.close() }
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID,
                 with progress: Progress) { progress.cancel() }
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID,
                 at localURL: URL?, withError error: Error?) {}

    /// A link's name in the router: by the peer itself, because anyone can use someone else's display name.
    private static func key(_ p: MCPeerID) -> String { prefix + p.displayName + "#" + String(p.hash) }

    /// Keeps `nodes` in step with the links (q only).
    private func publish() {
        let now = links.filter(\.up).map(\.peer.displayName)
        shared.lock(); linked = now; shared.unlock()
    }

    private func report() {
        publish()
        onStatus("Nearby iPhones: \(links.filter(\.up).count) connected")
    }

    /// Node ids of the iPhones linked right now. From any thread.
    var nodes: [String] { shared.lock(); defer { shared.unlock() }; return linked }
}
