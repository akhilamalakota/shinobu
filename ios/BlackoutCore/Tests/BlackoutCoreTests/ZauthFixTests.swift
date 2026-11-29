import XCTest
import CryptoKit
@testable import BlackoutCore

/// The fixes made after zauth's review of 2026-11-23: group names in invites and look-alikes, the join prompt's words,
/// a link opened again, blocks and Wi-Fi board posts, and places on the Apple peer-to-peer link (spec/FORMAT.md,
/// "Invites", "Blocking", "Apple peer-to-peer"). Android's ZauthFixTest checks the same cases where Android has the code.
final class ZauthFixTests: XCTestCase {
    private let code = "K7QF-2M9X-PA4T-W8RJ", other = "HHHH-HHHH-HHHH-HHHH"
    private func hex(_ s: String) -> String { Hex.encode(Data(s.utf8)) }

    // MARK: - Names in a link

    func testGroupNamesAreCleanedAndComparedAsTheVectorsSay() {
        let vectors = VectorsTests.vectors.filter { $0["kind"] == "group-name" }
        XCTAssertEqual(vectors.count, 20)
        for v in vectors {
            let name = v["name_hex"].map { String(decoding: Hex.decode($0), as: UTF8.self) } ?? ""
            XCTAssertEqual(hex(Invite.cleanName(name)), v["shown_hex"], "\(v)")
            XCTAssertEqual(hex(Invite.lookKey(name)), v["look_hex"] ?? "", "\(v)")
        }
    }

    func testANameInALinkCannotHideACharacterOrRunBackwards() {
        // What the review used: a zero-width space, and a right-to-left override, in the name of an invite link.
        func parsed(_ link: String) -> String? { Invite.parse(link).map { "\($0.name)|\($0.code)" } }
        XCTAssertEqual(parsed("shinobu://join?name=Fam%E2%80%8Bily&code=\(code)"), "Family|\(code)")
        XCTAssertEqual(parsed("shinobu://join?name=%E2%80%AEFamily&code=\(code)"), "Family|\(code)")
        XCTAssertEqual(parsed("shinobu://join?name=%E2%80%8B&code=\(code)"), "Group|\(code)")
        XCTAssertEqual(parsed("shinobu://join?code=\(code)"), "Group|\(code)")
        // Capitals and ordinary names stay as written.
        XCTAssertEqual(parsed("shinobu://join?name=Casa%20di%20Nonna&code=\(code)"), "Casa di Nonna|\(code)")
        XCTAssertLessThanOrEqual(Invite.cleanName(String(repeating: "😀", count: 30)).count, Invite.maxGroupName)
    }

    func testALookAlikeNameIsFoundWhateverItIsMadeOf() {
        // The review's case: "Family" with a Cyrillic i. The old comparison (equal, ignoring case) called these different.
        let twin = "Fam\u{0456}ly"
        XCTAssertNotEqual("Family".caseInsensitiveCompare(twin), .orderedSame)
        XCTAssertTrue(Invite.looksLike("Family", twin))
        for t in ["FAMILY", "Fam\u{200b}ily", "\u{202e}Family", "Fam\u{00ed}ly", "Farnily", "Fami1y", "FamiIy", "F\u{0430}mily", "\u{ff26}\u{ff41}\u{ff4d}\u{ff49}\u{ff4c}\u{ff59}", " family "] {
            XCTAssertTrue(Invite.looksLike("Family", t), t)
        }
        for t in ["Familia", "Family 2", "Fam", "Home", "Familyy"] { XCTAssertFalse(Invite.looksLike("Family", t), t) }
        // A capital and a small letter of another alphabet can draw like different Latin letters.
        XCTAssertTrue(Invite.looksLike("HOPA", "\u{041d}\u{041e}\u{0420}\u{0410}")); XCTAssertFalse(Invite.looksLike("hopa", "\u{043d}\u{043e}\u{0440}\u{0430}"))
    }

    func testTheTableOfLookAlikesIsTheSameOnBothApps() {
        let pairs = Invite.looks.split(separator: " ")
        XCTAssertEqual(pairs.count, 65)
        for p in pairs {
            let u = Array(p.unicodeScalars)
            XCTAssertEqual(u.count, 2, String(p)); XCTAssertTrue(u[1].isASCII && u[1].properties.isAlphabetic, String(p)); XCTAssertFalse(u[0].isASCII, String(p))
        }
        XCTAssertEqual(Hex.encode(Data(SHA256.hash(data: Data(Invite.looks.utf8)))), "2600552f9510b8dcc7857c380829a16bb5a91f4a1d3d5b300b9dfcec73300970")
    }

    // MARK: - The join prompt

    func testThePromptSaysHowManyAdminsTheLinkNames() {
        let one = Invite.pin(Data(repeating: 1, count: 33)), three = one + Invite.pin(Data(repeating: 2, count: 33)) + Invite.pin(Data(repeating: 3, count: 33))
        XCTAssertEqual(Invite.adminCount(""), 0); XCTAssertEqual(Invite.adminCount(one), 1); XCTAssertEqual(Invite.adminCount(three), 3)
        XCTAssertEqual(Invite.adminCount(Invite.pins("shinobu://join?name=Family&code=\(code)&admins=\(three)")), 3)
        XCTAssertEqual(InviteFacts.text(code: code, pins: three), "Code: \(code)\nThis link names 3 admins. Only they can let you in.")
        XCTAssertEqual(InviteFacts.admins(one), "This link names 1 admin. Only they can let you in.")
        XCTAssertTrue(InviteFacts.admins("").hasPrefix("This link names no admins."))
        // The person inviting sees the same number.
        XCTAssertTrue(InviteFacts.sent(three).hasPrefix("This invite names 3 admins.")); XCTAssertTrue(InviteFacts.sent(one).hasPrefix("This invite names 1 admin."))
        XCTAssertEqual(InviteFacts.sent(""), "This invite names no admins.")
        // An admins item that isn't in the right form names nobody, and the prompt says so.
        XCTAssertEqual(Invite.adminCount(Invite.pins("shinobu://join?name=Family&code=\(code)&admins=zz")), 0)
    }

    func testALinkOpenedAgainChangesNothing() {
        XCTAssertTrue(Invite.asks(code, current: nil, pending: nil))        // first run, a first link
        XCTAssertTrue(Invite.asks(code, current: other, pending: nil))      // in a group, a link for another one
        XCTAssertFalse(Invite.asks(code, current: code, pending: nil))      // the group in use
        XCTAssertFalse(Invite.asks(code, current: other, pending: code))    // the question for this code is on screen already
        XCTAssertFalse(Invite.asks(code, current: nil, pending: code))
        XCTAssertTrue(Invite.asks(code, current: other, pending: "MMMM-MMMM-MMMM-MMMM")) // a link for yet another group is a new question
    }

    // MARK: - Blocks and the Wi-Fi board

    private let host = "aaaaaaaaaaaaaaaa", someone = "bbbbbbbbbbbbbbbb", group = "g1"

    func testABlockCoversAPhoneAndItsBoard() {
        // Blocked from a board post: saved under the phone's id, and the phone's own posts are hidden too.
        let fromBoard: Set<String> = [Blocks.key(channel: Blocks.everyone, sender: "web-\(host)")]
        XCTAssertEqual(fromBoard, ["everyone|\(host)"])
        XCTAssertTrue(Blocks.hides(fromBoard, channel: Blocks.everyone, sender: "web-\(host)")); XCTAssertTrue(Blocks.hides(fromBoard, channel: Blocks.everyone, sender: host))
        // Blocked from the phone's own post: its board's posts are hidden too (before, they still showed).
        let direct: Set<String> = [Blocks.key(channel: Blocks.everyone, sender: host)]
        XCTAssertEqual(direct, fromBoard)
        XCTAssertTrue(Blocks.hides(direct, channel: Blocks.everyone, sender: "web-\(host)")); XCTAssertTrue(Blocks.hides(direct, channel: Blocks.everyone, sender: host))
        // Nobody else is hidden, and the block stays in its channel.
        XCTAssertFalse(Blocks.hides(direct, channel: Blocks.everyone, sender: someone)); XCTAssertFalse(Blocks.hides(direct, channel: Blocks.everyone, sender: "web-\(someone)"))
        XCTAssertFalse(Blocks.hides(direct, channel: group, sender: host)); XCTAssertFalse(Blocks.hides(direct, channel: nil, sender: host)); XCTAssertFalse(Blocks.hides([], channel: Blocks.everyone, sender: host))
    }

    func testBlocksSavedByOlderVersionsStillCountAndNowCoverBoth() {
        let oldBoard: Set<String> = ["everyone|web-\(host)"]   // saved from a board post, before this fix
        XCTAssertTrue(Blocks.hides(oldBoard, channel: Blocks.everyone, sender: "web-\(host)")); XCTAssertTrue(Blocks.hides(oldBoard, channel: Blocks.everyone, sender: host))
        XCTAssertFalse(Blocks.hides(oldBoard, channel: group, sender: host))
        let noChannel: Set<String> = [host]                    // saved before blocks had a channel: everywhere
        XCTAssertTrue(Blocks.hides(noChannel, channel: Blocks.everyone, sender: "web-\(host)")); XCTAssertTrue(Blocks.hides(noChannel, channel: group, sender: host)); XCTAssertTrue(Blocks.hides(noChannel, channel: nil, sender: host))
        let noChannelBoard: Set<String> = ["web-\(host)"]
        XCTAssertTrue(Blocks.hides(noChannelBoard, channel: Blocks.everyone, sender: host)); XCTAssertTrue(Blocks.hides(noChannelBoard, channel: nil, sender: "web-\(host)"))
        XCTAssertTrue(Blocks.viaBoard("web-\(host)")); XCTAssertFalse(Blocks.viaBoard(host))
    }

    // MARK: - Places on the Apple peer-to-peer link

    private func held(_ name: String, _ since: Int64, spoke: Bool = true) -> LinkLimits.Held { LinkLimits.Held(name: name, since: since, spoke: spoke) }

    func testEightPeersThatOnlyStayDoNotHoldEveryPlace() {
        // The review's case: many peer ids from one hostile iPhone, each with a new name, each only connecting.
        var links: [LinkLimits.Held] = []; var now: Int64 = 1_000_000
        for i in 0..<LinkLimits.peers {
            XCTAssertEqual(LinkLimits.peerPlace(links, name: "squat\(i)", now: now), .room)
            links.append(held("squat\(i)", now, spoke: false)); now += 100
        }
        // A real iPhone comes: within the first seconds nothing can be told yet.
        XCTAssertEqual(LinkLimits.peerPlace(links, name: "real", now: now), .full)
        // Once a link has stayed silent long enough, the oldest silent one gives way.
        now = 1_000_000 + LinkLimits.silentMs
        XCTAssertEqual(LinkLimits.peerPlace(links, name: "real", now: now), .giveWay(0))
        links.remove(at: 0); links.append(held("real", now, spoke: true))
        // The silent ones go one after another; a link that sent packets is not among them.
        for _ in 0..<(LinkLimits.peers - 1) {
            now += 1_000
            guard case .giveWay(let i) = LinkLimits.peerPlace(links, name: "next", now: now) else { return XCTFail("no place") }
            XCTAssertFalse(links[i].spoke); XCTAssertNotEqual(links[i].name, "real")
            links.remove(at: i); links.append(held("ok\(now)", now, spoke: true))
        }
        XCTAssertTrue(links.allSatisfy(\.spoke)); XCTAssertTrue(links.contains { $0.name == "real" })
        // Every place held by a phone that sent something, each under its own id: the caller lets one at random give way, now and then.
        XCTAssertEqual(LinkLimits.peerPlace(links, name: "late", now: now + 60_000), .full)
    }

    func testOneNodeIdHoldsAtMostTwoPlaces() {
        // The review's second case: someone shows a victim's node id. It can't push the victim's link out of the count
        // by name: a third link under the id makes that id's own oldest give way, and with every place taken the id
        // that holds the most gives one up first.
        let now: Int64 = 50_000
        var links = [held("victim", 1_000), held("x", 2_000)]
        XCTAssertEqual(LinkLimits.peerPlace(links, name: "victim", now: now), .room)
        links.append(held("victim", 3_000))
        XCTAssertEqual(LinkLimits.peerPlace(links, name: "victim", now: now), .giveWay(0))
        XCTAssertEqual(LinkLimits.peerPlace(links, name: "other", now: now), .room)
        var full = (0..<6).map { held("p\($0)", Int64($0)) } + [held("twice", 10), held("twice", 11)]
        XCTAssertEqual(full.count, LinkLimits.peers)
        XCTAssertEqual(LinkLimits.peerPlace(full, name: "new", now: now), .giveWay(6))
        full[2] = held("p2", 2, spoke: false) // a silent link still goes before that
        XCTAssertEqual(LinkLimits.peerPlace(full, name: "new", now: now), .giveWay(2))
        XCTAssertEqual(LinkLimits.peerPlace([], name: "a", now: now), .room)
    }
}
