// The wallet core's Swift layer, copied unchanged from AndroidStudioProjects/Shinobu-wallet-core/swift/Sources/WalletCore.swift:
// change it there, then copy it in here again, between the two marker lines (ios/Vendor/build-wallet.sh stops when the
// two differ). Compiled only when the core's library is there (ios/Vendor/build-wallet.sh): without it the app simply
// has no wallet (Payments.swift).
#if canImport(CShinobuWallet)
// ---- copied unchanged from swift/Sources/WalletCore.swift
// Shinobu wallet core, Swift layer. A thin, typed wrapper over the core's one door (dpw_call): no logic of its own,
// no keys of its own. Every call blocks while the core works or talks to the network: call from a background queue.

import CShinobuWallet
import Foundation

/// What the core reports when a call fails. `code` is stable; switch on it. No field ever holds a secret.
public struct WalletCoreError: Error, CustomStringConvertible {
    public let code: String
    public let message: String
    /// For `phrase_word`: which word (1 is the first) is not in the list.
    public let position: Int?
    /// For `recipient_not_registered`.
    public let recipient: String?
    /// For `insufficient_private_balance`.
    public let requested: UInt64?
    public let available: UInt64?
    /// For `outcome_unknown`: the transaction a server may have. It may have landed: check with `settled` before paying
    /// again. For `failed_on_chain`: the transaction the chain refused.
    public let signature: String?
    /// For `kit`: the name Helius's kit gives the failure.
    public let kit: String?

    public var description: String { "\(code): \(message)" }
}

/// How the wallet reaches the network. There is no "direct".
public enum WalletRoute {
    /// Through Tor's SOCKS port on this device. `isolation` keeps the wallet on circuits of its own.
    case tor(socksPort: UInt16, isolation: String)
    /// Only in a core built for tests: this Mac's own test chain, nothing else.
    case localTest

    var json: Any {
        switch self {
        case let .tor(port, isolation): return ["tor": ["socks": "127.0.0.1:\(port)", "isolation": isolation]]
        case .localTest: return "local-test"
        }
    }
}

public struct WalletSettings {
    public var rpcURL: String
    public var indexerURL: String
    /// A folder that survives restarts and stays out of backups: the proving keys live here.
    public var provingKeyDirectory: String
    public var provingKeyURL: String?

    public init(rpcURL: String, indexerURL: String, provingKeyDirectory: String, provingKeyURL: String? = nil) {
        self.rpcURL = rpcURL
        self.indexerURL = indexerURL
        self.provingKeyDirectory = provingKeyDirectory
        self.provingKeyURL = provingKeyURL
    }

    var json: [String: Any] {
        var out: [String: Any] = ["rpc_url": rpcURL, "indexer_url": indexerURL, "proving_key_dir": provingKeyDirectory]
        if let provingKeyURL { out["proving_key_url"] = provingKeyURL }
        return out
    }
}

public enum WalletRegistration: String {
    case no, yes
    /// The chain holds other keys for this address. The wallet never replaces them.
    case conflict
}

/// A prepared move, for the screen that asks "send this?".
public struct WalletSummary {
    public let id: UInt64
    /// `register`, `deposit`, `send` or `withdraw`.
    public let kind: String
    public let to: String?
    public let lamports: UInt64?
    public let feeLamports: UInt64
    /// Everything the move takes from the public balance (fee, rent for an account it creates, a deposit's amount), as
    /// a test run on the chain says before anything is signed; nil when the run could not tell: then at least the fee.
    public let publicCostLamports: UInt64?
    /// What anyone can read on the chain about this move.
    public let publicFacts: [String]
    /// What stays hidden.
    public let hiddenFacts: [String]
    public let lastValidBlockHeight: UInt64

    init(_ json: [String: Any]) {
        id = WalletCore.number(json["id"])
        kind = json["kind"] as? String ?? ""
        to = json["to"] as? String
        lamports = (json["lamports"] as? NSNumber)?.uint64Value
        feeLamports = WalletCore.number(json["fee_lamports"])
        publicCostLamports = (json["public_cost_lamports"] as? NSNumber)?.uint64Value
        publicFacts = json["public"] as? [String] ?? []
        hiddenFacts = json["hidden"] as? [String] ?? []
        lastValidBlockHeight = WalletCore.number(json["last_valid_block_height"])
    }
}

public struct WalletActivity {
    /// `deposit`, `received`, `sent`, `withdrawal` or `self`.
    public let kind: String
    public let lamports: UInt64
    public let signature: String
    public let slot: UInt64
    public let blockTime: Int64?
    public let recipients: [String]
}

public struct WalletProvingKey {
    public let name: String
    public let size: UInt64
    public let downloaded: UInt64
}

/// The calls that need no open wallet: the phrase and the sealed form.
public enum WalletCore {
    /// The door itself. Everything else in this file goes through it.
    public static func call(_ request: [String: Any]) throws -> [String: Any] {
        var data = try JSONSerialization.data(withJSONObject: request)
        defer { data.resetBytes(in: 0..<data.count) }
        let answer: Data = data.withUnsafeBytes { raw in
            let buffer = dpw_call(raw.bindMemory(to: UInt8.self).baseAddress, raw.count)
            defer { dpw_free(buffer) }
            return Data(bytes: buffer.data, count: buffer.len)
        }
        let parsed = try JSONSerialization.jsonObject(with: answer) as? [String: Any] ?? [:]
        if let ok = parsed["ok"] as? [String: Any] { return ok }
        let error = parsed["error"] as? [String: Any] ?? [:]
        throw WalletCoreError(
            code: error["code"] as? String ?? "internal",
            message: error["message"] as? String ?? "no answer from the wallet core",
            position: (error["position"] as? NSNumber)?.intValue,
            recipient: error["recipient"] as? String,
            requested: (error["requested"] as? NSNumber)?.uint64Value,
            available: (error["available"] as? NSNumber)?.uint64Value,
            signature: error["signature"] as? String,
            kit: error["kit"] as? String)
    }

    static func number(_ value: Any?) -> UInt64 { (value as? NSNumber)?.uint64Value ?? 0 }

    static func hex(_ data: Data) -> String { data.map { String(format: "%02x", $0) }.joined() }

    static func data(hex: String?) -> Data {
        guard let hex, hex.count % 2 == 0 else { return Data() }
        var out = Data(capacity: hex.count / 2)
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else { return Data() }
            out.append(byte)
            index = next
        }
        return out
    }

    public static func version() throws -> (core: String, kit: String, localTest: Bool) {
        let answer = try call(["call": "version"])
        return (answer["core"] as? String ?? "", answer["kit"] as? String ?? "", answer["local_test"] as? Bool ?? false)
    }

    /// A new 12-word recovery phrase and the entropy behind it. Seal the entropy at once; show the phrase once.
    public static func newPhrase() throws -> (phrase: String, entropy: Data) {
        let answer = try call(["call": "phrase_new"])
        return (answer["phrase"] as? String ?? "", data(hex: answer["entropy"] as? String))
    }

    /// The entropy of a phrase the person typed. Throws `phrase_length`, `phrase_word` (with the position) or
    /// `phrase_checksum`.
    public static func entropy(ofPhrase phrase: String) throws -> Data {
        data(hex: try call(["call": "phrase_check", "phrase": phrase])["entropy"] as? String)
    }

    /// Seal entropy under the device key (32 bytes, kept by the Keychain behind the secure chip).
    public static func seal(entropy: Data, deviceKey: Data) throws -> Data {
        data(hex: try call(["call": "vault_seal", "entropy": hex(entropy), "device_key": hex(deviceKey)])["vault"] as? String)
    }

    /// The phrase of a sealed wallet, to show it again.
    public static func phrase(vault: Data, deviceKey: Data) throws -> String {
        try call(["call": "phrase_show", "vault": hex(vault), "device_key": hex(deviceKey)])["phrase"] as? String ?? ""
    }

    /// The Solana address of a sealed wallet, without opening it or touching the network.
    public static func address(vault: Data, deviceKey: Data) throws -> String {
        try call(["call": "address_of", "vault": hex(vault), "device_key": hex(deviceKey)])["address"] as? String ?? ""
    }
}

/// An open wallet. SOL only. Closing happens when the object goes away.
public final class Wallet {
    private let handle: UInt64
    /// The Solana address. Public: it is on the chain with every payment.
    public let address: String
    public let privateAddress: String

    public init(vault: Data, deviceKey: Data, settings: WalletSettings, route: WalletRoute) throws {
        let answer = try WalletCore.call([
            "call": "wallet_open", "vault": WalletCore.hex(vault), "device_key": WalletCore.hex(deviceKey),
            "settings": settings.json, "route": route.json,
        ])
        handle = WalletCore.number(answer["wallet"])
        address = answer["address"] as? String ?? ""
        privateAddress = answer["private_address"] as? String ?? ""
    }

    deinit { _ = try? WalletCore.call(["call": "wallet_close", "wallet": handle]) }

    private func ask(_ call: String, _ more: [String: Any] = [:]) throws -> [String: Any] {
        var request = more
        request["call"] = call
        request["wallet"] = handle
        return try WalletCore.call(request)
    }

    public func registration() throws -> WalletRegistration {
        WalletRegistration(rawValue: try ask("registration")["state"] as? String ?? "") ?? .conflict
    }

    /// Whether `address` has a private wallet, so a private payment to it can work.
    public func canReceive(_ address: String) throws -> Bool {
        try ask("can_receive", ["address": address])["yes"] as? Bool ?? false
    }

    public func balances() throws -> (publicLamports: UInt64, privateLamports: UInt64) {
        let answer = try ask("balances")
        return (WalletCore.number(answer["public_lamports"]), WalletCore.number(answer["private_lamports"]))
    }

    public func activity() throws -> [WalletActivity] {
        (try ask("activity")["entries"] as? [[String: Any]] ?? []).map {
            WalletActivity(
                kind: $0["kind"] as? String ?? "", lamports: WalletCore.number($0["lamports"]),
                signature: $0["signature"] as? String ?? "", slot: WalletCore.number($0["slot"]),
                blockTime: ($0["block_time"] as? NSNumber)?.int64Value, recipients: $0["recipients"] as? [String] ?? [])
        }
    }

    public func provingKeys() throws -> [WalletProvingKey] {
        (try ask("proving_keys")["keys"] as? [[String: Any]] ?? []).map {
            WalletProvingKey(name: $0["name"] as? String ?? "", size: WalletCore.number($0["size"]), downloaded: WalletCore.number($0["downloaded"]))
        }
    }

    /// Fetch the missing proving keys through Tor. `true` when all are on the device.
    public func fetchProvingKeys() throws -> Bool { try ask("fetch_proving_keys")["complete"] as? Bool ?? false }

    /// `nil` when the wallet is registered already.
    public func prepareRegister() throws -> WalletSummary? {
        (try ask("prepare_register")["summary"] as? [String: Any]).map(WalletSummary.init)
    }

    public func prepareDeposit(lamports: UInt64) throws -> WalletSummary {
        WalletSummary(try ask("prepare_deposit", ["lamports": lamports])["summary"] as? [String: Any] ?? [:])
    }

    /// A private payment. Throws `recipient_not_registered`, sending nothing, when `to` has no private wallet.
    public func prepareSend(to: String, lamports: UInt64) throws -> WalletSummary {
        WalletSummary(try ask("prepare_send", ["to": to, "lamports": lamports])["summary"] as? [String: Any] ?? [:])
    }

    /// Move private SOL out to a public address. Receiver and amount are public: say so on the screen.
    public func prepareWithdraw(to: String, lamports: UInt64) throws -> WalletSummary {
        WalletSummary(try ask("prepare_withdraw", ["to": to, "lamports": lamports])["summary"] as? [String: Any] ?? [:])
    }

    /// Sign and send a prepared move; returns the transaction's signature once the chain has it. A failure says what
    /// happened to the money: `not_sent` (nothing moved, it can be prepared again), `failed_on_chain` (nothing moved
    /// but the fee), `outcome_unknown` (it may have happened: ask `settled` before paying again); any other code means
    /// nothing was sent.
    public func confirm(_ summary: WalletSummary) throws -> String {
        try ask("confirm", ["id": summary.id])["signature"] as? String ?? ""
    }

    public func cancel(_ summary: WalletSummary) throws { _ = try ask("cancel", ["id": summary.id]) }

    /// Wait for a transaction whose outcome was unknown: returns when it landed, throws `failed_on_chain` when the
    /// chain refused it and `outcome_unknown` while that is not known yet.
    public func settled(signature: String, lastValidBlockHeight: UInt64? = nil) throws {
        var more: [String: Any] = ["signature": signature]
        if let lastValidBlockHeight { more["last_valid_block_height"] = lastValidBlockHeight }
        _ = try ask("settled", more)
    }
}
// ---- end of the copy
#endif
