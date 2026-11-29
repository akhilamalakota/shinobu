import XCTest
import CryptoKit
@testable import BlackoutCore

/// bitchat's public rooms (Bitchat.swift): areas, relays, the message as bitchat phones expect it.
final class BitchatTests: XCTestCase {
    func testGeohashOfKnownPlaces() {
        XCTAssertEqual(Bitchat.geohash(lat: 57.64911, lon: 10.40744, precision: 11), "u4pruydqqvj") // the textbook example
        XCTAssertEqual(Bitchat.geohash(lat: 48.8566, lon: 2.3522, precision: 5), "u09tv")           // Paris
        XCTAssertEqual(Bitchat.geohash(lat: -33.8688, lon: 151.2093, precision: 4), "r3gx")         // Sydney
        XCTAssertEqual(Bitchat.geohash(lat: 0, lon: 0, precision: 2), "s0")
        XCTAssertNil(Bitchat.geohash(lat: 91, lon: 0, precision: 5))
        XCTAssertNil(Bitchat.geohash(lat: .nan, lon: 0, precision: 5))
        XCTAssertNil(Bitchat.geohash(lat: 0, lon: 0, precision: 13))
    }

    func testAnAreasMiddleIsInsideIt() {
        for (lat, lon) in [(57.64911, 10.40744), (-33.8688, 151.2093), (40.7128, -74.0060), (-89.9, -179.9), (89.9, 179.9)] {
            for level in Bitchat.Level.allCases {
                let g = Bitchat.geohash(lat: lat, lon: lon, precision: level.rawValue)!
                let c = Bitchat.centre(g)!
                XCTAssertEqual(Bitchat.geohash(lat: c.lat, lon: c.lon, precision: level.rawValue), g)
            }
        }
        XCTAssertNil(Bitchat.centre("u4a"))   // "a" isn't a geohash letter
        XCTAssertNil(Bitchat.centre("U4PR"))  // bitchat writes them in lowercase
        XCTAssertNil(Bitchat.centre(""))
    }

    func testTheFiveNearestRelays() {
        let csv = """
            Relay URL,Latitude,Longitude
            far.example.org,-33.87,151.21
            b.example.org,48.86,2.35
            a.example.org,48.86,2.35
            near.example.org:443,48.85,2.34
            port.example.org:8443,49.0,2.5
            lyon.example.org,45.76,4.84
            berlin.example.org,52.52,13.40
            near.example.org,48.85,2.34
            evil.example.org/path,48.85,2.34
            wss://x.example.org,48.85,2.34
            nodots,48.85,2.34
            offmap.example.org,148.85,2.34
            """
        let d = Bitchat.directory(csv: csv)
        XCTAssertEqual(d.map(\.host), ["far.example.org", "b.example.org", "a.example.org", "near.example.org", "port.example.org:8443",
                                       "lyon.example.org", "berlin.example.org"])
        XCTAssertEqual(Bitchat.relays(for: "u09tv", in: d), // Paris: nearest first, the two at one place by name
                       ["wss://near.example.org", "wss://a.example.org", "wss://b.example.org", "wss://port.example.org:8443", "wss://lyon.example.org"])
        XCTAssertEqual(Bitchat.relays(for: "not a geohash", in: d), [])
    }

    func testTheBuiltInRelayList() {
        let d = Bitchat.directory(csv: BitchatRelays.csv)
        XCTAssertEqual(d.count, 326)
        // The same five that bitchat's own list (commit 04995f68) gives for these areas, worked out apart from this code.
        XCTAssertEqual(Bitchat.relays(for: "u33d", in: d), ["wss://nostr.mikoshi.de", "wss://relay.agora.social", "wss://cs-relay.nostrdev.com", "wss://nos.lol", "wss://nostr.data.haus"])
        XCTAssertEqual(Bitchat.relays(for: "dr5r", in: d), ["wss://bitchat.nostr1.com", "wss://fanfares.nostr1.com", "wss://relay.keykeeper.world", "wss://relay-us.zombi.cloudrodion.com", "wss://testr.nymble.world"])
        XCTAssertEqual(Bitchat.relays(for: "u09tv", in: d).count, 5)
    }

    func testAMessageIsBuiltAsBitchatExpects() throws {
        let key = NostrKey()
        let e = try XCTUnwrap(Bitchat.chat(geohash: "u09tv", text: "  hello \u{01}from\u{00} Shinobu / “ok” 🙂\n", name: "Anna B.", teleported: true, key: key, now: 1_800_000_000))
        XCTAssertEqual(e["kind"] as? Int, 20000)
        XCTAssertEqual(e["content"] as? String, "hello from Shinobu / “ok” 🙂")
        let tags = try XCTUnwrap(e["tags"] as? [[String]])
        XCTAssertEqual(Array(tags.prefix(3)), [["g", "u09tv"], ["n", "Anna_B"], ["t", "teleport"]])
        XCTAssertEqual(tags.count, 4)
        XCTAssertEqual(tags[3][0], "nonce"); XCTAssertEqual(tags[3][1].count, 16); XCTAssertEqual(tags[3][2], "8")
        let id = try XCTUnwrap(e["id"] as? String)
        XCTAssertGreaterThanOrEqual(Bitchat.zeroBits(id), 8)
        // bitchat phones work out the id with Apple's JSON writer and drop the event if theirs differs.
        let theirs = try JSONSerialization.data(withJSONObject: [0, key.pubkey, 1_800_000_000, 20000, tags, e["content"]!], options: [.withoutEscapingSlashes])
        XCTAssertEqual(Hex.encode(Data(SHA256.hash(data: theirs))), id)
        XCTAssertTrue(Schnorr.verify(pubkey: Hex.decode(key.pubkey), message: Hex.decode(id), signature: Hex.decode(e["sig"] as! String)))
    }

    func testNothingToSayIsNoMessage() {
        let key = NostrKey()
        XCTAssertNil(Bitchat.chat(geohash: "u09tv", text: " \u{02}\n ", name: "Anna", teleported: false, key: key))
        XCTAssertNil(Bitchat.chat(geohash: "paris", text: "hello", name: "Anna", teleported: false, key: key)) // "a" and "i" aren't geohash letters
        let e = Bitchat.chat(geohash: "u09tv", text: "hello", name: "@@@", teleported: false, key: key)!
        XCTAssertEqual((e["tags"] as! [[String]]).map { $0[0] }, ["g", "nonce"]) // a name with nothing bitchat can show is left out
    }

    func testZeroBits() {
        XCTAssertEqual(Bitchat.zeroBits("00ff"), 8)
        XCTAssertEqual(Bitchat.zeroBits("0100"), 7)
        XCTAssertEqual(Bitchat.zeroBits("8000"), 0)
        XCTAssertEqual(Bitchat.zeroBits("002f"), 10)
        XCTAssertEqual(Bitchat.zeroBits("0000"), 16)
    }

    func testReadingWhatARelaySends() throws {
        let key = NostrKey(), now: Int64 = 1_800_000_000
        let e = Bitchat.chat(geohash: "u09tv", text: "anyone near the bridge?", name: "Ben", teleported: false, key: key, now: now)!
        func wire(_ event: [String: Any]) -> String { String(decoding: try! JSONSerialization.data(withJSONObject: ["EVENT", "geo-u09tv", event], options: [.withoutEscapingSlashes]), as: UTF8.self) }
        let m = try XCTUnwrap(Bitchat.read(wire(e), geohash: "u09tv", now: now + 5)?.message)
        XCTAssertEqual(m.text, "anyone near the bridge?")
        XCTAssertEqual(m.name, "Ben#" + key.pubkey.suffix(4))
        XCTAssertEqual(m.at, now); XCTAssertFalse(m.teleported); XCTAssertEqual(m.pow, 8)
        XCTAssertEqual(Bitchat.read(wire(e), geohash: "u09tv", now: now - 600)?.message.at, now - 600) // dated ahead: counts as now
        XCTAssertNil(Bitchat.read(wire(e), geohash: "u09tw", now: now)) // another room's message, sent unasked
        var forged = e; forged["content"] = "send coins to …"
        XCTAssertNil(Bitchat.read(wire(forged), geohash: "u09tv", now: now)) // the id no longer fits
        var unsigned = e; unsigned["sig"] = String(repeating: "0", count: 128)
        XCTAssertNil(Bitchat.read(wire(unsigned), geohash: "u09tv", now: now))
        var other = e; other["kind"] = 1
        XCTAssertNil(Bitchat.read(wire(other), geohash: "u09tv", now: now))
        XCTAssertNil(Bitchat.read("[\"EOSE\",\"geo-u09tv\"]", geohash: "u09tv", now: now))
        XCTAssertNil(Bitchat.read("not json", geohash: "u09tv", now: now))
    }

    func testNamesOnScreen() {
        let k = String(repeating: "ab", count: 30) + "12cd"
        XCTAssertEqual(Bitchat.shown(name: nil, pubkey: k), "anon#12cd")
        XCTAssertEqual(Bitchat.shown(name: "  ", pubkey: k), "anon#12cd")
        XCTAssertEqual(Bitchat.shown(name: "@jack\u{07}", pubkey: k), "jack#12cd")
        XCTAssertEqual(Bitchat.shown(name: String(repeating: "x", count: 80), pubkey: k), String(repeating: "x", count: 50) + "#12cd")
        XCTAssertEqual(Bitchat.cleanName("José  María"), "José_María")
        XCTAssertEqual(Bitchat.cleanName("a/b#c"), "abc")
    }

    func testWhatARelayIsAsked() throws {
        let a = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(Bitchat.request("geo-u09tv", geohash: "u09tv", now: 1_800_000_000).utf8)) as? [Any])
        XCTAssertEqual(a[0] as? String, "REQ"); XCTAssertEqual(a[1] as? String, "geo-u09tv")
        let f = try XCTUnwrap(a[2] as? [String: Any])
        XCTAssertEqual(f["kinds"] as? [Int], [20000, 20001]); XCTAssertEqual(f["#g"] as? [String], ["u09tv"])
        XCTAssertEqual(f["since"] as? Int, 1_800_000_000 - 3600); XCTAssertEqual(f["limit"] as? Int, 200)
    }
}
