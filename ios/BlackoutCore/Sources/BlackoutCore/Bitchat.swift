import Foundation
import CryptoKit

/// bitchat's public rooms ("location channels"), so Shinobu can read and write in them (spec/FORMAT.md, "bitchat
/// rooms"). A room is an area of the map named by its geohash; its messages are Nostr events of kind 20000 with the
/// geohash in a `g` tag, signed by a throwaway key, sent to the five relays of bitchat's relay list nearest to the
/// area. Nothing here is sealed: everyone can read a room, like Shinobu's own Public channel.
///
/// The format was read from bitchat's iPhone app (permissionlesstech/bitchat, public domain, commit 04995f68 of
/// 2026-10-25); nothing of it is copied. Only rules here: no network, no clock of its own.
public enum Bitchat {
    public static let chatKind = 20000
    public static let presenceKind = 20001
    /// What bitchat asks a relay for when it opens a room: the last hour, at most 200 events.
    public static let lookback: Int64 = 3600
    public static let limit = 200
    public static let relaysPerRoom = 5
    /// bitchat mines this much proof of work into its messages; a sender with it isn't rate-limited by bitchat phones.
    public static let powBits = 8
    /// bitchat drops longer messages; ours stop far below (`maxText`).
    public static let maxContent = 16_000
    public static let maxText = 2_000
    public static let maxName = 50

    // MARK: - Areas

    /// The sizes of area bitchat offers, by the length of the geohash.
    public enum Level: Int, CaseIterable, Sendable {
        case region = 2, province = 4, city = 5, neighborhood = 6, block = 7, building = 8
        public var title: String {
            switch self {
            case .region: return "Region"
            case .province: return "Province"
            case .city: return "City"
            case .neighborhood: return "Neighbourhood"
            case .block: return "Block"
            case .building: return "Building"
            }
        }
    }

    private static let alphabet = Array("0123456789bcdefghjkmnpqrstuvwxyz")

    /// The geohash of a position, `precision` characters long (1 to 12). Nil for a position that isn't on the map.
    public static func geohash(lat: Double, lon: Double, precision: Int) -> String? {
        guard (1...12).contains(precision), lat.isFinite, lon.isFinite, (-90...90).contains(lat), (-180...180).contains(lon) else { return nil }
        var la = (-90.0, 90.0), lo = (-180.0, 180.0), out = "", bits = 0, value = 0, even = true
        while out.count < precision {
            if even {
                let mid = (lo.0 + lo.1) / 2
                if lon >= mid { value = value << 1 | 1; lo.0 = mid } else { value <<= 1; lo.1 = mid }
            } else {
                let mid = (la.0 + la.1) / 2
                if lat >= mid { value = value << 1 | 1; la.0 = mid } else { value <<= 1; la.1 = mid }
            }
            even.toggle(); bits += 1
            if bits == 5 { out.append(alphabet[value]); bits = 0; value = 0 }
        }
        return out
    }

    /// True for a geohash as bitchat writes them: 1 to 12 lowercase characters of the geohash alphabet.
    public static func isGeohash(_ s: String) -> Bool {
        (1...12).contains(s.count) && s.allSatisfy(alphabet.contains)
    }

    /// The middle of a geohash's area.
    public static func centre(_ geohash: String) -> (lat: Double, lon: Double)? {
        guard isGeohash(geohash) else { return nil }
        var la = (-90.0, 90.0), lo = (-180.0, 180.0), even = true
        for c in geohash {
            let v = alphabet.firstIndex(of: c)!
            for shift in stride(from: 4, through: 0, by: -1) {
                let bit = (v >> shift) & 1
                if even { if bit == 1 { lo.0 = (lo.0 + lo.1) / 2 } else { lo.1 = (lo.0 + lo.1) / 2 } }
                else { if bit == 1 { la.0 = (la.0 + la.1) / 2 } else { la.1 = (la.0 + la.1) / 2 } }
                even.toggle()
            }
        }
        return ((la.0 + la.1) / 2, (lo.0 + lo.1) / 2)
    }

    // MARK: - Relays

    public struct RelaySpot: Equatable, Sendable {
        public let host: String // as in the list: a host name, with a port if it isn't 443
        public let lat: Double, lon: Double
    }

    /// bitchat's relay list (`relays/online_relays_gps.csv` in its repository): a header, then `host[:port],lat,lon`.
    /// The file comes from the internet, so a row is taken only if its host is a plain host name (letters, digits,
    /// dots, hyphens, an optional port) and its position is on the map; a host listed twice counts once. At most 2,000.
    public static func directory(csv: String) -> [RelaySpot] {
        var out: [RelaySpot] = [], seen = Set<String>()
        for line in csv.split(whereSeparator: \.isNewline) {
            let f = line.split(separator: ",", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard f.count == 3, let lat = Double(f[1]), let lon = Double(f[2]), (-90...90).contains(lat), (-180...180).contains(lon) else { continue }
            var host = f[0].lowercased()
            if host.hasSuffix(":443") { host.removeLast(4) }
            guard isHost(host), seen.insert(host).inserted else { continue }
            out.append(RelaySpot(host: host, lat: lat, lon: lon))
            if out.count == 2_000 { break }
        }
        return out
    }

    private static func isHost(_ h: String) -> Bool {
        let parts = h.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count <= 2, let name = parts.first, (1...253).contains(name.count), name.contains("."),
              name.utf8.allSatisfy({ ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x30 && $0 <= 0x39) || $0 == 0x2E || $0 == 0x2D }),
              !name.hasPrefix("."), !name.hasSuffix("."), !name.hasPrefix("-") else { return false }
        if parts.count == 2 { guard let port = Int(parts[1]), (1...65_535).contains(port), String(port) == parts[1] else { return false } }
        return true
    }

    /// The relays of a room: the five of the list nearest to the middle of its area, nearest first (two at the same
    /// distance: by name), as `wss://` addresses. bitchat phones in that room use the same five.
    public static func relays(for geohash: String, in directory: [RelaySpot]) -> [String] {
        guard let c = centre(geohash) else { return [] }
        let here = Spot(lat: c.lat, lon: c.lon)
        return directory.map { (Geo.distance(here, Spot(lat: $0.lat, lon: $0.lon)), $0.host) }
            .sorted { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1 < $1.1 }
            .prefix(relaysPerRoom).map { "wss://" + $0.1 }
    }

    // MARK: - Words

    /// A message as it goes out: no control characters but line breaks and tabs (bitchat phones work out an event's id
    /// with Apple's JSON writer, which spells the others differently from Nostr's rule, and drop an event whose id they
    /// can't reproduce), trimmed, at most `maxText` characters.
    public static func clean(_ text: String) -> String {
        let kept = String(String.UnicodeScalarView(text.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7F || $0 == "\n" || $0 == "\t" }))
        return String(kept.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxText))
    }

    /// A name as bitchat can show and mention it: letters, digits and `_` (spaces become `_`), at most 50. Empty for a
    /// name with none of these: bitchat then shows "anon".
    public static func cleanName(_ name: String) -> String {
        let spaced = name.precomposedStringWithCanonicalMapping.split(whereSeparator: \.isWhitespace).joined(separator: "_")
        return String(spaced.filter { $0.isLetter || $0.isNumber && $0.isASCII || $0 == "_" }.prefix(maxName))
    }

    /// What a sender is called on screen, as bitchat does it: the name they sent (or "anon"), `#`, and the last four
    /// characters of their key. Two people with one name differ by the four characters.
    public static func shown(name: String?, pubkey: String) -> String {
        let n = name.map { String($0.precomposedStringWithCanonicalMapping.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7F && $0 != "@" }.map(Character.init)) }?
            .trimmingCharacters(in: .whitespaces) ?? ""
        return (n.isEmpty ? "anon" : String(n.prefix(maxName))) + "#" + pubkey.suffix(4)
    }

    // MARK: - Writing

    /// A room message, signed. Tags in bitchat's order: the area, the name (left out when empty), `teleport` when the
    /// sender isn't in that area (always, when the room wasn't picked from this phone's own position), then the proof
    /// of work. Nil if there is nothing to say or the area isn't one.
    public static func chat(geohash: String, text: String, name: String, teleported: Bool, key: NostrKey,
                            now: Int64 = Int64(Date().timeIntervalSince1970)) -> [String: Any]? {
        let content = clean(text), nick = cleanName(name)
        guard isGeohash(geohash), !content.isEmpty else { return nil }
        var tags = [["g", geohash]]
        if !nick.isEmpty { tags.append(["n", nick]) }
        if teleported { tags.append(["t", "teleport"]) }
        let mined = mine(pubkey: key.pubkey, createdAt: now, kind: chatKind, tags: tags, content: content, bits: powBits)
        return ["id": mined.id, "pubkey": key.pubkey, "created_at": now, "kind": chatKind, "tags": mined.tags, "content": content,
                "sig": Hex.encode(key.sign(Hex.decode(mined.id)))]
    }

    /// Adds a NIP-13 `nonce` tag (16 hex characters, then the target) whose event id starts with `bits` zero bits.
    /// Eight bits take about 256 tries. After `tries` without one the event goes out without the tag: bitchat shows it
    /// all the same.
    static func mine(pubkey: String, createdAt: Int64, kind: Int, tags: [[String]], content: String, bits: Int,
                     tries: Int = 100_000) -> (id: String, tags: [[String]]) {
        var n = UInt64.random(in: .min ... .max)
        for _ in 0..<tries {
            let t = tags + [["nonce", String(format: "%016llx", n), String(bits)]]
            let id = Nostr.eventId(pubkey: pubkey, createdAt: createdAt, kind: kind, tags: t, content: content)
            if zeroBits(id) >= bits { return (id, t) }
            n &+= 1
        }
        return (Nostr.eventId(pubkey: pubkey, createdAt: createdAt, kind: kind, tags: tags, content: content), tags)
    }

    /// How many zero bits a hex id starts with.
    public static func zeroBits(_ hex: String) -> Int {
        var bits = 0
        for c in hex {
            guard let v = c.hexDigitValue else { return bits }
            if v == 0 { bits += 4; continue }
            return bits + (v >= 8 ? 0 : v >= 4 ? 1 : v >= 2 ? 2 : 3)
        }
        return bits
    }

    /// What a relay is asked for a room, as bitchat asks: messages and presence of the last hour, at most 200.
    public static func request(_ subId: String, geohash: String, now: Int64 = Int64(Date().timeIntervalSince1970)) -> String {
        let filter: [String: Any] = ["kinds": [chatKind, presenceKind], "#g": [geohash], "since": now - lookback, "limit": limit]
        return (try? JSONSerialization.data(withJSONObject: ["REQ", subId, filter], options: [.withoutEscapingSlashes]))
            .map { String(decoding: $0, as: UTF8.self) } ?? "[]"
    }

    // MARK: - Reading

    public struct Message: Equatable, Sendable {
        public let id: String        // the event's id: the same message from two relays counts once
        public let pubkey: String    // who wrote it, for blocking
        public let name: String      // `shown`
        public let text: String
        public let at: Int64         // seconds; a time in the future counts as now
        public let teleported: Bool  // the sender says they aren't in the area
        public let pow: Int          // proof of work the sender committed to and met (0 without)
    }

    /// What a relay sent for a room: a message to show, someone being there (`text` empty), or nil for anything else.
    /// Taken only if it is of this room (a relay may send what wasn't asked for), within bitchat's own limits, its id
    /// is the hash of its fields, and its author signed it.
    public static func read(_ relayText: String, geohash: String, now: Int64 = Int64(Date().timeIntervalSince1970)) -> (subId: String, message: Message)? {
        guard relayText.utf8.count <= 262_144, let a = Nostr.array(relayText), a.count >= 3, a[0] as? String == "EVENT",
              let sub = a[1] as? String, let e = a[2] as? [String: Any],
              let kind = e["kind"] as? Int, kind == chatKind || kind == presenceKind,
              let id = e["id"] as? String, let pubkey = e["pubkey"] as? String, let sig = e["sig"] as? String,
              let created = (e["created_at"] as? NSNumber).flatMap({ CFNumberIsFloatType($0) ? nil : $0.int64Value }), created > 0,
              let content = e["content"] as? String, content.count <= maxContent,
              let tags = e["tags"] as? [[String]], tags.count <= 64,
              tags.allSatisfy({ $0.count <= 16 && $0.allSatisfy { $0.utf8.count <= 1_024 } }),
              tags.contains(where: { $0.count >= 2 && $0[0] == "g" && $0[1] == geohash }),
              Nostr.eventId(pubkey: pubkey, createdAt: created, kind: kind, tags: tags, content: content) == id,
              Nostr.signed(Nostr.Subject(eventId: id, pubkey: pubkey, sig: sig)) else { return nil }
        let text = kind == chatKind ? clean(content) : ""
        if kind == chatKind && text.isEmpty { return nil }
        let nonce = tags.first { $0.count >= 3 && $0[0] == "nonce" }
        let target = nonce.flatMap { Int($0[2]) } ?? 0
        return (sub, Message(id: id, pubkey: pubkey, name: shown(name: tags.first { $0.count >= 2 && $0[0] == "n" }?[1], pubkey: pubkey),
                             text: text, at: min(created, now), teleported: tags.contains { $0.count >= 2 && $0[0] == "t" && $0[1] == "teleport" },
                             pow: target > 0 && zeroBits(id) >= target ? min(target, 256) : 0))
    }
}
