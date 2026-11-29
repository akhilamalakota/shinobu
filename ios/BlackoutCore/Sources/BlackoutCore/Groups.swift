import Foundation
import Security
import CryptoKit

/// Group invites, so nobody has to type a code: a link carrying the group's name and code, shown as a QR code or
/// sent by AirDrop (spec/FORMAT.md, "Invites"). Two forms with the same items: shinobu://join?name=<name>&code=<code>,
/// and https://shinobu.app/join#name=<name>&code=<code>, which also works for people who don't have the app yet.
/// Anyone who has the link can read the group, like anyone who knows the code.
public enum Invite {
    public static let maxGroupName = 24
    public static let minCodeLength = 8
    /// Generated codes: 16 of these, in four groups of four joined by "-".
    public static let symbols = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
    public static let webPrefix = "https://shinobu.app/join#"
    /// An invite names at most this many admins: the ones listed first.
    public static let maxPins = 5
    private static let pinChars = 32

    /// The app link: opens Shinobu where it is installed (all versions), does nothing elsewhere.
    public static func url(name: String, code: String, pins: String = "") -> URL { URL(string: "shinobu://join?" + items(name, code, pins))! }

    /// The web link, for QR codes and sharing: opens Shinobu where it is installed (once shinobu.app serves the
    /// app-link files), else shinobu.app/join, which offers the app link and the downloads. The code stays in the
    /// #fragment, which browsers never send to a server.
    public static func webUrl(name: String, code: String, pins: String = "") -> URL { URL(string: webPrefix + items(name, code, pins))! }

    /// The group name and code in an invite link (either form), or nil if it is not one.
    public static func parse(_ url: URL) -> (name: String, code: String)? { parse(url.absoluteString) }

    /// The group name and code in an invite link (either form), or nil if it is not one. The name is cleaned (`cleanName`).
    public static func parse(_ link: String) -> (name: String, code: String)? {
        guard let q = query(link) else { return nil }
        guard let code = q["code"]?.trimmingCharacters(in: .whitespacesAndNewlines), code.count >= minCodeLength, code.count <= 200 else { return nil }
        return (cleanName(q["name"] ?? ""), code)
    }

    /// A group name from an invite, as it is kept and shown (spec "Invites", "Names in a link"): compatibility forms
    /// become the letters they stand for, characters that draw nothing are left out (zero-width, direction marks), white
    /// space becomes single spaces (`Vouch.shown`); at most `maxGroupName` characters; "Group" if nothing is left.
    /// Capitals stay. Same as Android's Invite.cleanName.
    public static func cleanName(_ raw: String) -> String {
        let cut = String(Vouch.shown(raw).prefix(maxGroupName)).trimmingCharacters(in: .whitespaces)
        return cut.isEmpty ? "Group" : cut
    }

    /// Letters that draw like a Latin letter, each followed by that letter (spec "Look-alike names"): Cyrillic and Greek
    /// ones, and a few others. Capitals and small letters apart, because they look like different ones (a Cyrillic
    /// capital En draws like "H", the small one like nothing Latin). Not every look-alike there is. Same text on both apps.
    public static let looks = "АA ВB ЕE ЅS ІI ЈJ КK МM НH ОO РP СC ТT УY ХX ԀD ԚQ ԜW Ӏl аa еe ѕs іi јj оo рp сc уy хx һh ԁd ԛq ԝw ѵv ӏl ΑA ΒB ΕE ΖZ ΗH ΙI ΚK ΜM ΝN ΟO ΡP ΤT ΥY ΧX οo αa νv ιi κk ρp υu χx ϳj ıi ɑa ɡg ǀl օo սu հh"
    private static let looksMap: [UInt32: Unicode.Scalar] = {
        var m: [UInt32: Unicode.Scalar] = [:]
        for pair in looks.split(separator: " ") { let u = Array(pair.unicodeScalars); if u.count == 2 { m[u[0].value] = u[1] } }
        return m
    }()

    /// What two group names are compared by before a join (spec "Look-alike names"): the name as it is shown
    /// (`Vouch.shown`), accents left out, every letter of `looks` counted as the Latin letter it draws like, small
    /// letters, then the pairs people swap: "1", "l" and "|" count as "i", "0" as "o", "rn" as "m", "vv" as "w". Two
    /// names with the same look key can pass for one another on screen. Never shown and never saved: only compared.
    public static func lookKey(_ name: String) -> String {
        var out = String.UnicodeScalarView()
        for u in Vouch.shown(name).decomposedStringWithCanonicalMapping.unicodeScalars where u.properties.generalCategory != .nonspacingMark {
            out.append(looksMap[u.value] ?? u)
        }
        var low = String.UnicodeScalarView()
        for u in String(out).lowercased().unicodeScalars {
            switch u { case "1", "l", "|": low.append("i"); case "0": low.append("o"); default: low.append(u) }
        }
        return String(low).replacingOccurrences(of: "rn", with: "m").replacingOccurrences(of: "vv", with: "w")
    }

    /// True if `a` and `b` can pass for one another on screen (`lookKey`).
    public static func looksLike(_ a: String, _ b: String) -> Bool { lookKey(a) == lookKey(b) }

    /// How many admins `pins` name (0: a link that names nobody).
    public static func adminCount(_ pins: String) -> Int { pins.utf8.count / pinChars }

    /// Whether a link for `code` that comes in from outside becomes the invite the user is asked about (spec "Invites"):
    /// not when it is for the group in use (`current`), and not when the user is already being asked about that code
    /// (`pending`). A link opened again changes nothing: not the question on screen, and not the admins it names.
    public static func asks(_ code: String, current: String?, pending: String?) -> Bool { code != current && code != pending }

    /// The items of an invite link, the first of each name counting; nil if it isn't a link of either form.
    private static func query(_ link: String) -> [String: String]? {
        // A shared message has words around the link.
        let whole = link.trimmingCharacters(in: .whitespacesAndNewlines)
        let s = whole.split(whereSeparator: \.isWhitespace).map(String.init).first { $0.lowercased().hasPrefix("shinobu://") || $0.lowercased().contains("shinobu.app/join") } ?? whole
        guard let items = match(appLink, s) ?? match(webLink, s) else { return nil }
        var q: [String: String] = [:]
        for kv in items.split(separator: "&", omittingEmptySubsequences: false) {
            guard let i = kv.firstIndex(of: "=") else { continue }
            let k = dec(kv[..<i])
            if q[k] == nil { q[k] = dec(kv[kv.index(after: i)...]) }
        }
        return q
    }

    /// The admins an invite link names: their pins run together, or "" if it names nobody or not in this form.
    public static func pins(_ link: String) -> String {
        guard let p = query(link)?["admins"], !p.isEmpty, p.utf8.count % pinChars == 0, p.utf8.count <= maxPins * pinChars,
              p.utf8.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) }) else { return "" }
        return p
    }

    /// An admin's pin: the first 16 bytes of SHA-256 of their 33-byte public key, in hex.
    public static func pin(_ pub: Data) -> String { Hex.encode(Data(SHA256.hash(data: pub).prefix(16))) }

    /// Whether a phone joining with `pins` may take a new key made by `maker`. With no pins (a typed code) there is nothing to check against.
    public static func allows(_ pins: String, maker: Data) -> Bool { pins.isEmpty || names(pins, maker: maker) }

    /// Whether `pins` name `maker`. No pins name nobody: a removal that shuts a joining phone out has to come from someone named.
    public static func names(_ pins: String, maker: Data) -> Bool {
        let mine = pin(maker), p = Array(pins)
        return stride(from: 0, to: p.count, by: pinChars).contains { String(p[$0..<Swift.min($0 + pinChars, p.count)]) == mine }
    }

    /// The admins kept for each code once the user has chosen to join `code` with an invite that names `pins` ("" for a
    /// typed code or a link that names nobody). They are fixed at that moment: for a code among `groups`, the ones this
    /// phone has saved, nothing changes, so a link read later can neither replace nor push out the admins a pending join
    /// trusts. What was kept for a code that is no longer saved goes.
    public static func joinPins(_ saved: [String: String], groups: [String], code: String, pins: String) -> [String: String] {
        if groups.contains(code) { return saved }
        var kept = saved.filter { groups.contains($0.key) }
        if !pins.isEmpty { kept[code] = pins }
        return kept
    }

    /// The group code someone typed or pasted, cleaned up: the code of an invite link; a generated code typed in lower
    /// case, without dashes or with spaces becomes "K7QF-2M9X-PA4T-W8RJ"; anything else is a custom code, only trimmed.
    /// Use it on new input only, never on saved groups (a custom code that happens to look generated would change).
    public static func normalizeCode(_ input: String) -> String {
        if let i = parse(input) { return i.code }
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let bare = s.unicodeScalars.filter { !separators.contains($0) }.map { $0.value >= 97 && $0.value <= 122 ? Character(Unicode.Scalar($0.value - 32)!) : Character($0) }
        guard bare.count == 16, bare.allSatisfy({ symbols.contains($0) }) else { return s }
        return stride(from: 0, to: 16, by: 4).map { String(bare[$0..<$0 + 4]) }.joined(separator: "-")
    }

    /// Whether a code has the generated form (80 bits). Custom codes, especially short ones, can be guessed.
    public static func isGeneratedCode(_ code: String) -> Bool {
        code.range(of: "^[A-HJ-NP-Z2-9]{4}(-[A-HJ-NP-Z2-9]{4}){3}$", options: .regularExpression) != nil
    }

    /// A random group code with 80 bits of entropy, like "K7QF-2M9X-PA4T-W8RJ". No 0/O or 1/I, to read it aloud safely.
    public static func newCode() -> String {
        let symbols = Array(Self.symbols) // 32 symbols: 5 bits each, and 256 % 32 == 0, so no bias
        var bytes = [UInt8](repeating: 0, count: 16)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            fatalError("no secure random numbers") // never on a working device; a weak code would be worse
        }
        let chars = bytes.map { symbols[Int($0) % 32] }
        return stride(from: 0, to: 16, by: 4).map { String(chars[$0..<$0 + 4]) }.joined(separator: "-")
    }

    // Same patterns as Android (Protocol.kt).
    private static let appLink = try! NSRegularExpression(pattern: "^(?i:shinobu)://(?i:join)\\?(.*)$")
    private static let webLink = try! NSRegularExpression(
        pattern: "^(?i:https?)://(?i:(?:www\\.)?shinobu\\.app)/(?i:join)(?:/|\\.html)?(?:\\?[^#]*)?#(.*)$")
    /// Ignored when reading a typed code: spaces, tabs, line breaks, "-", "_" and other dashes.
    private static let separators = Set(" \u{A0}\t\n\r-_\u{2010}\u{2011}\u{2012}\u{2013}\u{2014}\u{2015}\u{2212}".unicodeScalars)

    private static func match(_ re: NSRegularExpression, _ s: String) -> String? {
        guard let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let r = Range(m.range(at: 1), in: s) else { return nil }
        return String(s[r])
    }

    /// Percent-encodes everything but RFC 3986 unreserved characters (the same bytes as Android).
    private static func items(_ name: String, _ code: String, _ pins: String) -> String { "name=\(enc(name))&code=\(enc(code))" + (pins.isEmpty ? "" : "&admins=\(pins)") }
    private static func enc(_ s: String) -> String {
        var out = ""
        for b in s.utf8 {
            if (b >= 0x30 && b <= 0x39) || (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A) || "-._~".utf8.contains(b) {
                out.append(Character(Unicode.Scalar(b)))
            } else {
                out += String(format: "%%%02X", b)
            }
        }
        return out
    }
    private static func dec(_ s: Substring) -> String { s.removingPercentEncoding ?? String(s) }
}

/// What someone who needs help needs: a small fixed set, written as English words after "🆘 I need help: ".
public enum Need: String, CaseIterable, Sendable {
    case injured, trapped, water, food, medicine, shelter

    /// The word on the wire: "injured", "water", …
    public var word: String { rawValue }
    /// For buttons: "Injured", "Trapped", "Need water", …
    public var label: String {
        switch self {
        case .injured: "Injured"
        case .trapped: "Trapped"
        case .water: "Need water"
        case .food: "Need food"
        case .medicine: "Need medicine"
        case .shelter: "Need shelter"
        }
    }

    /// "injured, water", always in this order.
    public static func text(_ needs: Set<Need>) -> String { allCases.filter(needs.contains).map(\.word).joined(separator: ", ") }

    /// The needs in "injured, water"; unknown words are skipped, so newer apps can add needs.
    public static func parse<S: StringProtocol>(_ list: S) -> Set<Need> {
        Set(list.split(separator: ",", omittingEmptySubsequences: false).compactMap { w in
            let t = w.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return allCases.first { $0.word == t }
        })
    }
}

/// A check-in is an ordinary group message that starts with ✅ or 🆘 (spec/FORMAT.md, "Check-ins"), so apps that do
/// not know check-ins still show it as text. It may say what the sender needs, how many people they speak for, their
/// battery and position: "🆘 I need help: injured, water · 👥 3 · 🔋 23% · 📍 45.46420,9.19000 ±12m".
public enum CheckIn: String, Sendable {
    case safe = "✅ I'm safe"
    case help = "🆘 I need help"

    public static func of(_ text: String) -> CheckIn? { text.hasPrefix("✅") ? .safe : text.hasPrefix("🆘") ? .help : nil }

    /// The message to send, with the phone's battery level and position when known. `needs` are written for `.help`
    /// only; `people` (1–99) for both.
    public func text(battery: Int?, spot: Spot? = nil, needs: Set<Need> = [], people: Int? = nil) -> String {
        var t = rawValue
        if self == .help, !needs.isEmpty { t += ": " + Need.text(needs) }
        if let n = people, (1...99).contains(n) { t += " · 👥 \(n)" }
        if let b = battery, (0...100).contains(b) { t += " · 🔋 \(b)%" }
        if let spot, spot.isValid { t += " · 📍 " + spot.text }
        return t
    }

    /// The position a check-in carries, if any.
    public static func spot(in text: String) -> Spot? { of(text) != nil ? Spot.last(in: text) : nil }

    /// The battery level (0–100) a check-in carries, if any.
    public static func battery(in text: String) -> Int? {
        guard of(text) != nil, let r = text.range(of: "🔋 ", options: .backwards) else { return nil }
        let rest = text[r.upperBound...]
        let digits = rest.prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, digits.count <= 3, rest.dropFirst(digits.count).hasPrefix("%"),
              let n = Int(digits), n <= 100 else { return nil }
        return n
    }

    /// The needs a "🆘 I need help: injured, water" check-in lists (empty for anything else).
    public static func needs(in text: String) -> Set<Need> {
        let p = CheckIn.help.rawValue + ": "
        guard text.hasPrefix(p) else { return [] }
        let rest = text.dropFirst(p.count)
        return Need.parse(rest.range(of: " · ").map { rest[..<$0.lowerBound] } ?? rest)
    }

    /// How many people a check-in speaks for (1–99), from its last "👥 N".
    public static func people(in text: String) -> Int? { of(text) != nil ? peopleIn(text) : nil }

    static func peopleIn(_ text: String) -> Int? {
        guard let r = text.range(of: "👥 ", options: .backwards) else { return nil }
        let rest = text[r.upperBound...]
        let digits = rest.prefix { $0.isASCII && $0.isNumber }
        let after = rest.dropFirst(digits.count)
        guard !digits.isEmpty, digits.count <= 2, after.isEmpty || after.hasPrefix(" "), let n = Int(digits), (1...99).contains(n) else { return nil }
        return n
    }
}

/// A check-in for someone else, sent by whoever has news of them: "👤 Grandma is safe" or
/// "👤 Grandma needs help: injured · 👥 2 · 📍 45.46420,9.19000". It does not start with ✅ or 🆘, so no app (old or new)
/// takes it for the sender's own check-in. The reporter is the message's sender; there is no battery level.
public struct Vouch: Equatable, Sendable {
    public static let maxName = 24
    public static let prefix = "👤 "
    private static let safe = " is safe", help = " needs help"

    public let subject: String
    public let status: CheckIn
    public let needs: Set<Need>
    public let people: Int?
    public let spot: Spot?

    public init(subject: String, status: CheckIn, needs: Set<Need> = [], people: Int? = nil, spot: Spot? = nil) {
        self.subject = subject; self.status = status; self.needs = needs; self.people = people; self.spot = spot
    }

    /// The message to send.
    public var text: String {
        let n = Self.cleanName(subject)
        var t = Self.prefix + (n.isEmpty ? "Someone" : n) + (status == .safe ? Self.safe : Self.help)
        if status == .help, !needs.isEmpty { t += ": " + Need.text(needs) }
        if let p = people, (1...99).contains(p) { t += " · 👥 \(p)" }
        if let spot, spot.isValid { t += " · 📍 " + spot.text }
        return t
    }

    /// The report a message makes, if it is one.
    public static func of(_ text: String) -> Vouch? {
        guard text.hasPrefix(prefix) else { return nil }
        let body = text.dropFirst(prefix.count)
        let head = body.range(of: " · ").map { body[..<$0.lowerBound] } ?? body
        let subject: Substring, status: CheckIn
        var needs: Set<Need> = []
        if head.hasSuffix(safe) {
            subject = head.dropLast(safe.count); status = .safe
        } else {
            guard let r = head.range(of: help, options: .backwards) else { return nil }
            let rest = head[r.upperBound...]
            guard rest.isEmpty || rest.hasPrefix(": ") else { return nil }
            subject = head[..<r.lowerBound]; status = .help; needs = Need.parse(rest.dropFirst(rest.isEmpty ? 0 : 2))
        }
        let name = cleanName(String(subject))
        guard !name.isEmpty else { return nil }
        return Vouch(subject: name, status: status, needs: needs, people: CheckIn.peopleIn(text), spot: Spot.last(in: text))
    }

    /// How names are matched (the People list, "Are you safe?", checked people; spec "Reports about others"): case and
    /// spacing don't matter ("grandma " is "Grandma"), and neither does anything that draws the same: characters that
    /// draw nothing are left out, and compatibility forms count as the letters they stand for (NFKC). Otherwise a name
    /// with a zero-width space in it would look like a checked person's and not match it. Same as Android's Vouch.key.
    public static func key(_ name: String) -> String { plain(nfkc(name).lowercased()) }

    /// `name` as `key` reads it, with its capitals kept: what a name that came from outside is kept and shown as (a
    /// group's name in an invite link, spec "Invites"). Nothing in it draws nothing, so it can't hide a character or
    /// run backwards. Same as Android's Vouch.shown.
    public static func shown(_ name: String) -> String { plain(nfkc(name)) }

    private static func plain(_ low: String) -> String {
        var seen = String.UnicodeScalarView()
        for u in low.unicodeScalars where !drawsNothing(u.value) { seen.append(u) }
        var out = String.UnicodeScalarView(), space = false
        for u in nfkc(String(seen)).unicodeScalars {
            if isSpace(u.value) { space = !out.isEmpty } else { if space { out.append(" ") }; space = false; out.append(u) }
        }
        return String(out)
    }

    private static func nfkc(_ s: String) -> String { s.utf8.allSatisfy { $0 < 0x80 } ? s : s.precomposedStringWithCompatibilityMapping }

    /// White space in a name key: Unicode's White_Space, and the blank Braille pattern.
    private static func isSpace(_ c: UInt32) -> Bool {
        (0x09...0x0D).contains(c) || c == 0x20 || c == 0x85 || c == 0xA0 || c == 0x1680 || (0x2000...0x200A).contains(c)
            || c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x2800 || c == 0x3000
    }

    /// Left out of a name key: control characters and Unicode's Default_Ignorable_Code_Point (zero-width, direction
    /// marks, variation selectors, fillers, tags).
    private static func drawsNothing(_ c: UInt32) -> Bool {
        if isSpace(c) { return false }
        if c < 0x20 || (0x7F...0x9F).contains(c) || c == 0xAD || c == 0x34F || c == 0x61C || (0x115F...0x1160).contains(c) { return true }
        if (0x17B4...0x17B5).contains(c) || (0x180B...0x180F).contains(c) || (0x200B...0x200F).contains(c) || (0x202A...0x202E).contains(c) { return true }
        if (0x2060...0x206F).contains(c) || c == 0x3164 || (0xFE00...0xFE0F).contains(c) || c == 0xFEFF || c == 0xFFA0 || (0xFFF0...0xFFFB).contains(c) { return true }
        return (0x1BCA0...0x1BCA3).contains(c) || (0x1D173...0x1D17A).contains(c) || (0xE0000...0xE0FFF).contains(c)
    }

    /// One line, no "·" (it separates the parts), at most maxName characters.
    static func cleanName(_ s: String) -> String {
        let t = s.replacingOccurrences(of: "·", with: " ").split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return String(t.prefix(maxName)).trimmingCharacters(in: .whitespaces)
    }
}

/// People whose emoji the user compared (spec "Person emoji"), saved as "<group id>|<member id>|<name key>". Same as
/// Android's Checked.
public enum Checked {
    public static func entry(group: String, id: String, name: String) -> String { "\(group)|\(id)|\(Vouch.key(name))" }

    /// The name key of a saved entry of `group`, made again: entries saved by older versions have the older key.
    private static func nameOf(_ entry: String, _ group: String) -> String {
        let rest = entry.dropFirst(group.count + 1)
        guard let bar = rest.firstIndex(of: "|") else { return Vouch.key(String(rest)) }
        return Vouch.key(String(rest[rest.index(after: bar)...]))
    }

    /// True if `name` belongs to a checked person of `group` but `id` is another key: a reinstall, or someone using their name.
    public static func newKey(_ checked: [String], group: String, id: String, name: String) -> Bool {
        let key = Vouch.key(name)
        return checked.contains { $0.hasPrefix("\(group)|") && !$0.hasPrefix("\(group)|\(id)|") && nameOf($0, group) == key }
    }

    /// `checked` once the user has compared `id`'s emoji in `group`: this key is `name`'s from now on (an older one for the name goes).
    public static func marked(_ checked: [String], group: String, id: String, name: String) -> [String] {
        let key = Vouch.key(name)
        return checked.filter { !($0.hasPrefix("\(group)|") && ($0.hasPrefix("\(group)|\(id)|") || nameOf($0, group) == key)) } + [entry(group: group, id: id, name: name)]
    }
}

/// What a join prompt says about the invite link behind it, besides the name (spec "Invites"). Same words as Android's InviteFacts.
public enum InviteFacts {
    /// How many admins the link names: only they can let the joining phone in. A link that names nobody is trusted to nobody in particular.
    public static func admins(_ pins: String) -> String {
        switch Invite.adminCount(pins) {
        case 0: return "This link names no admins. Anyone who has the code could pose as the group."
        case 1: return "This link names 1 admin. Only they can let you in."
        case let n: return "This link names \(n) admins. Only they can let you in."
        }
    }

    /// The code and the admins, to compare with what the person who sent the invite sees.
    public static func text(code: String, pins: String) -> String { "Code: \(code)\n\(admins(pins))" }

    /// On the invite sheet of the person inviting: what the other phone's prompt will say, so the two can be compared.
    public static func sent(_ pins: String) -> String {
        switch Invite.adminCount(pins) {
        case 0: return "This invite names no admins."
        case 1: return "This invite names 1 admin. Your friend's phone shows the same number before joining."
        case let n: return "This invite names \(n) admins. Your friend's phone shows the same number before joining."
        }
    }
}

/// Blocked people (spec "Blocking"). A block is saved as "<channel>|<sender id>": the channel is `everyone` for the
/// Public channel and the group's id for a group, because a member id means a person only inside its channel. On the
/// Public channel anyone can write under any id until that id's key is known, so the sender of an unchecked message
/// can't be blocked at all (that message can be hidden): else a stranger could get a group member hidden by posting
/// under their id. Same as Android's Blocks.
public enum Blocks {
    public static let everyone = "everyone"
    private static let board = "web-"
    private static func plain(_ sender: String) -> String { sender.hasPrefix(board) ? String(sender.dropFirst(board.count)) : sender }
    /// A block is kept under the phone's member id, whether the message came from the phone itself or through its Wi-Fi
    /// board (`web-` in front, spec "Member ids"): both carry that phone's signature, so one block covers both.
    public static func key(channel: String, sender: String) -> String { "\(channel)|\(plain(sender))" }

    /// Whether the sender of `m` can be blocked: someone else's message whose signature checked. `me`: this phone's mark for its own.
    public static func canBlock(_ m: Message, me: String) -> Bool { m.verified && m.sender != me }

    /// True if `sender` is a phone's Wi-Fi board: what it posted was typed by someone else, in a browser.
    public static func viaBoard(_ sender: String) -> Bool { sender.hasPrefix(board) }

    /// True if `blocked` hides what `sender` writes in `channel` (nil: a group whose id isn't known). A `web-` in front
    /// of the sender doesn't count, on either side: a block made on a phone's own message hides its board's posts too,
    /// and the other way round. Entries saved by older versions still count: one with `web-` in it (saved from a board
    /// post), and one without a channel, which hides that id everywhere, as it did when the user made it.
    public static func hides(_ blocked: Set<String>, channel: String?, sender: String) -> Bool {
        let id = plain(sender), web = board + id
        if blocked.contains(id) || blocked.contains(web) { return true }
        guard let channel else { return false }
        return blocked.contains("\(channel)|\(id)") || blocked.contains("\(channel)|\(web)")
    }
}

/// What a chat row shows a message as. Check-ins, reports about others and "Are you safe?" are group messages, and
/// places are Public channel messages (spec/FORMAT.md): on the Public channel, where anyone can post, a text that looks
/// like a check-in or a question is shown as plain text, with no answer buttons. Same as Android's MessageRow.
public enum ChatCard: Equatable, Sendable {
    case place(Place), checkIn(CheckIn), vouch(Vouch), ask(AreYouSafe), text

    public static func of(_ m: Message) -> ChatCard {
        if m.isPublic { return Place.of(m.text).map { .place($0) } ?? .text }
        if let c = CheckIn.of(m.text) { return .checkIn(c) }
        if let v = Vouch.of(m.text) { return .vouch(v) }
        if let a = AreYouSafe.of(m.text) { return .ask(a) }
        return .text
    }
}

/// "Are you safe?" asked to the whole group ("❓ Is everyone safe?") or one person ("❓ Marco, are you safe?").
/// Apps offer the one-tap answers "I'm safe" and "I need help" (ordinary check-ins) to whoever it is for.
public struct AreYouSafe: Equatable, Sendable {
    public static let everyone = "❓ Is everyone safe?"
    private static let suffix = ", are you safe?"

    /// The person asked, or nil for everyone.
    public let to: String?
    public init(to: String? = nil) { self.to = to }

    public var text: String {
        guard let to else { return Self.everyone }
        let n = Vouch.cleanName(to)
        return n.isEmpty ? Self.everyone : "❓ \(n)\(Self.suffix)"
    }

    /// Whether someone called `myName` should be offered the answers.
    public func isFor(_ myName: String) -> Bool { to == nil || Vouch.key(to!) == Vouch.key(myName) }

    /// The request a message makes, if it is one.
    public static func of(_ text: String) -> AreYouSafe? {
        if text == everyone { return AreYouSafe() }
        guard text.hasPrefix("❓ "), text.hasSuffix(suffix), text.count >= 2 + suffix.count else { return nil }
        let name = Vouch.cleanName(String(text.dropFirst(2).dropLast(suffix.count)))
        return name.isEmpty ? nil : AreYouSafe(to: name)
    }
}

/// Someone in your group, known from the messages they sent, or from someone else's report about them (a Vouch). A
/// report has `reportedBy` set and an id starting with `Person.reportId`, and must be shown as "reported by …", never as
/// the person's own check-in.
public struct Person: Identifiable, Equatable, Sendable {
    /// Ids of report entries: this prefix, then Vouch.key(name). Device ids never look like this.
    public static let reportId = "report:"

    public let id: String // node id, or reportId + name key
    public var name: String
    public var lastTs: Int64
    public var checkIn: CheckIn?
    public var checkInTs: Int64 = 0
    /// Battery level from their latest check-in, if it carried one.
    public var battery: Int? = nil
    /// Where they were at their most recent check-in that carried a position, and when.
    public var spot: Spot? = nil
    public var spotTs: Int64 = 0
    /// From the latest check-in: what they need (help only) and how many people it speaks for.
    public var needs: Set<Need> = []
    public var people: Int? = nil
    /// For a report: who sent it (name and device id). Nil for the person's own check-ins.
    public var reportedBy: String? = nil
    public var reporterId: String? = nil
    /// The link id from the finder note of their latest check-in (spec "Finder", rule F5): set only while that check-in
    /// is "needs help" with a note, from a checked group message. A later check-in without one clears it.
    public var finder: String? = nil

    public var isReport: Bool { reportedBy != nil }

    public init(id: String, name: String, lastTs: Int64) { self.id = id; self.name = name; self.lastTs = lastTs }

    /// Everyone who wrote in the group (not on the Public channel, not from a Wi-Fi board), plus the people someone
    /// reported on (by name, latest report wins, including reports this phone sent); people asking for help first, then
    /// the most recently heard. A person's own check-in hides reports about them that are not newer (matched by name).
    public static func all(in messages: [Message], me: String) -> [Person] {
        var byId: [String: Person] = [:]
        var reports: [String: Person] = [:]
        for m in messages where !m.isPublic && !m.sender.hasPrefix("web-") {
            if let v = Vouch.of(m.text) {
                let id = reportId + Vouch.key(v.subject)
                var p = reports[id] ?? Person(id: id, name: v.subject, lastTs: m.ts)
                if m.ts >= p.checkInTs {
                    p.name = v.subject; p.lastTs = max(p.lastTs, m.ts); p.checkIn = v.status; p.checkInTs = m.ts
                    p.needs = v.needs; p.people = v.people; p.reportedBy = m.name; p.reporterId = m.sender
                }
                if let s = v.spot, m.ts >= p.spotTs { p.spot = s; p.spotTs = m.ts }
                reports[id] = p
            }
            guard m.sender != me else { continue }
            var p = byId[m.sender] ?? Person(id: m.sender, name: m.name, lastTs: m.ts)
            if m.ts >= p.lastTs { p.lastTs = m.ts; p.name = m.name }
            if let c = CheckIn.of(m.text), m.ts >= p.checkInTs {
                p.checkIn = c; p.checkInTs = m.ts; p.battery = CheckIn.battery(in: m.text)
                p.needs = CheckIn.needs(in: m.text); p.people = CheckIn.people(in: m.text)
                p.finder = c == .help && m.verified ? m.finder : nil // only from a checked message; "I'm safe" ends it
            }
            if let s = CheckIn.spot(in: m.text), m.ts >= p.spotTs { p.spot = s; p.spotTs = m.ts }
            byId[m.sender] = p
        }
        var own: [String: Int64] = [:]
        for p in byId.values where p.checkIn != nil {
            let k = reportId + Vouch.key(p.name)
            own[k] = max(own[k] ?? .min, p.checkInTs)
        }
        let shown = reports.values.filter { (own[$0.id] ?? .min) < $0.checkInTs }
        return (Array(byId.values) + shown).sorted { ($0.checkIn == .help ? 1 : 0, $0.lastTs) > ($1.checkIn == .help ? 1 : 0, $1.lastTs) }
    }
}
