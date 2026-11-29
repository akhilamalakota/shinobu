// Copied unchanged from Shinobu-wallet-core, kotlin/src/it/shinobu/wallet/WalletCore.kt (see desktop/src/main/kotlin/it/blackout/desktop/wallet/README.md).
// Change it there and copy it again; the JNI name Java_it_shinobu_wallet_WalletCore_call depends on this package.
// Shinobu wallet core, Kotlin layer (Android and the desktop app). A thin, typed wrapper over the core's one door:
// no logic of its own, no keys of its own. Every call blocks while the core works or talks to the network: call
// from a background thread.
package it.shinobu.wallet

/** What the core reports when a call fails. [code] is stable; branch on it. No field ever holds a secret. */
class WalletCoreException(
    val code: String,
    message: String,
    /** For `phrase_word`: which word (1 is the first) is not in the list. */
    val position: Int? = null,
    /** For `recipient_not_registered`. */
    val recipient: String? = null,
    /** For `insufficient_private_balance`. */
    val requested: ULong? = null,
    val available: ULong? = null,
    /** For `outcome_unknown`: the transaction a server may have; it may have landed, so check with `settled` before paying again. For `failed_on_chain`: the transaction the chain refused. */
    val signature: String? = null,
    /** For `kit`: the name Helius's kit gives the failure. */
    val kit: String? = null,
) : Exception("$code: $message")

/** How the wallet reaches the network. There is no "direct". */
sealed class WalletRoute {
    /** Through Tor's SOCKS port on this device. [isolation] keeps the wallet on circuits of its own. */
    data class Tor(val socksPort: Int, val isolation: String) : WalletRoute()

    /** Only in a core built for tests: this Mac's own test chain, nothing else. */
    object LocalTest : WalletRoute()

    internal fun json(): Any = when (this) {
        is Tor -> mapOf("tor" to mapOf("socks" to "127.0.0.1:$socksPort", "isolation" to isolation))
        LocalTest -> "local-test"
    }
}

data class WalletSettings(
    val rpcUrl: String,
    val indexerUrl: String,
    /** A folder that survives restarts and stays out of backups: the proving keys live here. */
    val provingKeyDirectory: String,
    val provingKeyUrl: String? = null,
    /** False: the proving keys must already be in [provingKeyDirectory]; the core refuses to download one. */
    val provingKeyFetch: Boolean = true,
) {
    internal fun json(): Map<String, Any?> = buildMap {
        put("rpc_url", rpcUrl); put("indexer_url", indexerUrl); put("proving_key_dir", provingKeyDirectory)
        if (provingKeyUrl != null) put("proving_key_url", provingKeyUrl)
        if (!provingKeyFetch) put("proving_key_fetch", false)
    }

    /** The addresses cut down to their hosts: a service's key is often in the path or the query, and must not be printed. */
    override fun toString(): String =
        "WalletSettings(rpcUrl=${host(rpcUrl)}, indexerUrl=${host(indexerUrl)}, provingKeyDirectory=$provingKeyDirectory, provingKeyUrl=${provingKeyUrl?.let(::host)}, provingKeyFetch=$provingKeyFetch)"

    private fun host(url: String): String = Regex("^([a-z]+://[^/?#]*)").find(url)?.groupValues?.get(1)?.let { "$it/…" } ?: "…"
}

enum class WalletRegistration { NO, YES, /** The chain holds other keys for this address. */ CONFLICT }

/** A prepared move, for the screen that asks "send this?". */
data class WalletSummary(
    val id: ULong,
    /** `register`, `deposit`, `send` or `withdraw`. */
    val kind: String,
    val to: String?,
    val lamports: ULong?,
    val feeLamports: ULong,
    /** What anyone can read on the chain about this move. */
    val publicFacts: List<String>,
    /** What stays hidden. */
    val hiddenFacts: List<String>,
    val lastValidBlockHeight: ULong,
    /**
     * Everything the move takes from the public balance (fee, rent for an account it creates, a deposit's amount), as a
     * test run on the chain says before anything is signed; null when the run could not tell: then at least [feeLamports].
     */
    val publicCostLamports: ULong? = null,
)

data class WalletActivity(
    /** `deposit`, `received`, `sent`, `withdrawal` or `self`. */
    val kind: String,
    val lamports: ULong,
    val signature: String,
    val slot: ULong,
    val blockTime: Long?,
    val recipients: List<String>,
)

data class WalletProvingKey(val name: String, val size: ULong, val downloaded: ULong)

data class WalletBalances(val publicLamports: ULong, val privateLamports: ULong)

/** The calls that need no open wallet: the phrase and the sealed form. */
object WalletCore {
    /**
     * How the native library is loaded, once, before the first call. By default by name from `java.library.path`, as
     * Android does; the desktop app loads it from an absolute path. Set it before the first call.
     */
    @Volatile
    var load: () -> Unit = { System.loadLibrary("shinobu_wallet") }

    /** For tests of the screens above this layer: answers in place of the native library. */
    @Volatile
    var standIn: ((ByteArray) -> ByteArray)? = null

    private val loaded: Result<Unit> by lazy { runCatching { load() } }

    /** Whether calls can be made: the library loaded, or a stand-in answers. */
    val available: Boolean get() = standIn != null || loaded.isSuccess

    @JvmStatic
    private external fun call(request: ByteArray): ByteArray

    private fun door(request: ByteArray): ByteArray =
        standIn?.invoke(request) ?: run { loaded.getOrThrow(); call(request) }

    /** The door itself. Everything else in this file goes through it. */
    @Suppress("UNCHECKED_CAST")
    fun call(request: Map<String, Any?>): Map<String, Any?> {
        val bytes = Json.write(request).toByteArray(Charsets.UTF_8)
        val answer = try { door(bytes) } finally { bytes.fill(0) }
        val parsed = try { Json.read(String(answer, Charsets.UTF_8)) as Map<String, Any?> } finally { answer.fill(0) }
        (parsed["ok"] as? Map<String, Any?>)?.let { return it }
        val error = parsed["error"] as? Map<String, Any?> ?: emptyMap()
        throw WalletCoreException(
            code = error["code"] as? String ?: "internal",
            message = error["message"] as? String ?: "no answer from the wallet core",
            position = (error["position"] as? Long)?.toInt(),
            recipient = error["recipient"] as? String,
            requested = error["requested"]?.let(::number),
            available = error["available"]?.let(::number),
            signature = error["signature"] as? String,
            kit = error["kit"] as? String,
        )
    }

    internal fun number(value: Any?): ULong = when (value) {
        is Long -> value.toULong()
        is ULong -> value
        else -> 0uL
    }

    internal fun hex(bytes: ByteArray): String = bytes.joinToString("") { "%02x".format(it) }

    internal fun bytes(hex: String?): ByteArray =
        if (hex == null || hex.length % 2 != 0) ByteArray(0) else ByteArray(hex.length / 2) { hex.substring(2 * it, 2 * it + 2).toInt(16).toByte() }

    internal fun strings(value: Any?): List<String> = (value as? List<*>)?.filterIsInstance<String>() ?: emptyList()

    data class Version(val core: String, val kit: String, val localTest: Boolean)

    fun version(): Version = call(mapOf("call" to "version")).let {
        Version(it["core"] as? String ?: "", it["kit"] as? String ?: "", it["local_test"] as? Boolean ?: false)
    }

    data class NewPhrase(val phrase: String, val entropy: ByteArray)

    /** A new 12-word recovery phrase and the entropy behind it. Seal the entropy at once; show the phrase once. */
    fun newPhrase(): NewPhrase = call(mapOf("call" to "phrase_new")).let { NewPhrase(it["phrase"] as String, bytes(it["entropy"] as? String)) }

    /** The entropy of a phrase the person typed. Throws `phrase_length`, `phrase_word` (with the position) or `phrase_checksum`. */
    fun entropyOfPhrase(phrase: String): ByteArray = bytes(call(mapOf("call" to "phrase_check", "phrase" to phrase))["entropy"] as? String)

    /** Seal entropy under the device key (32 bytes, kept behind the Android Keystore or the system's credential store). */
    fun seal(entropy: ByteArray, deviceKey: ByteArray): ByteArray =
        bytes(call(mapOf("call" to "vault_seal", "entropy" to hex(entropy), "device_key" to hex(deviceKey)))["vault"] as? String)

    /** The phrase of a sealed wallet, to show it again. */
    fun phrase(vault: ByteArray, deviceKey: ByteArray): String =
        call(mapOf("call" to "phrase_show", "vault" to hex(vault), "device_key" to hex(deviceKey)))["phrase"] as? String ?: ""

    /** The Solana address of a sealed wallet, without opening it or touching the network. */
    fun address(vault: ByteArray, deviceKey: ByteArray): String =
        call(mapOf("call" to "address_of", "vault" to hex(vault), "device_key" to hex(deviceKey)))["address"] as? String ?: ""
}

/** An open wallet. SOL only. Call [close] when done. */
class Wallet(vault: ByteArray, deviceKey: ByteArray, settings: WalletSettings, route: WalletRoute) : AutoCloseable {
    private val handle: ULong
    /** The Solana address. Public: it is on the chain with every payment. */
    val address: String
    val privateAddress: String

    init {
        val answer = WalletCore.call(mapOf(
            "call" to "wallet_open", "vault" to WalletCore.hex(vault), "device_key" to WalletCore.hex(deviceKey),
            "settings" to settings.json(), "route" to route.json(),
        ))
        handle = WalletCore.number(answer["wallet"])
        address = answer["address"] as? String ?: ""
        privateAddress = answer["private_address"] as? String ?: ""
    }

    override fun close() {
        runCatching { ask("wallet_close") }
    }

    private fun ask(call: String, vararg more: Pair<String, Any?>): Map<String, Any?> =
        WalletCore.call(mapOf("call" to call, "wallet" to handle, *more))

    @Suppress("UNCHECKED_CAST")
    private fun summary(value: Any?): WalletSummary? = (value as? Map<String, Any?>)?.let {
        WalletSummary(
            id = WalletCore.number(it["id"]), kind = it["kind"] as? String ?: "", to = it["to"] as? String,
            lamports = it["lamports"]?.let(WalletCore::number), feeLamports = WalletCore.number(it["fee_lamports"]),
            publicFacts = WalletCore.strings(it["public"]), hiddenFacts = WalletCore.strings(it["hidden"]),
            lastValidBlockHeight = WalletCore.number(it["last_valid_block_height"]),
            publicCostLamports = it["public_cost_lamports"]?.let(WalletCore::number),
        )
    }

    fun registration(): WalletRegistration = when (ask("registration")["state"]) {
        "no" -> WalletRegistration.NO
        "yes" -> WalletRegistration.YES
        else -> WalletRegistration.CONFLICT
    }

    /** Whether [address] has a private wallet, so a private payment to it can work. */
    fun canReceive(address: String): Boolean = ask("can_receive", "address" to address)["yes"] as? Boolean ?: false

    fun balances(): WalletBalances = ask("balances").let {
        WalletBalances(WalletCore.number(it["public_lamports"]), WalletCore.number(it["private_lamports"]))
    }

    @Suppress("UNCHECKED_CAST")
    fun activity(): List<WalletActivity> = (ask("activity")["entries"] as? List<Map<String, Any?>> ?: emptyList()).map {
        WalletActivity(
            kind = it["kind"] as? String ?: "", lamports = WalletCore.number(it["lamports"]), signature = it["signature"] as? String ?: "",
            slot = WalletCore.number(it["slot"]), blockTime = it["block_time"] as? Long, recipients = WalletCore.strings(it["recipients"]),
        )
    }

    @Suppress("UNCHECKED_CAST")
    fun provingKeys(): List<WalletProvingKey> = (ask("proving_keys")["keys"] as? List<Map<String, Any?>> ?: emptyList()).map {
        WalletProvingKey(it["name"] as? String ?: "", WalletCore.number(it["size"]), WalletCore.number(it["downloaded"]))
    }

    /** Fetch the missing proving keys through Tor. `true` when all are on the device. */
    fun fetchProvingKeys(): Boolean = ask("fetch_proving_keys")["complete"] as? Boolean ?: false

    /** `null` when the wallet is registered already. */
    fun prepareRegister(): WalletSummary? = summary(ask("prepare_register")["summary"])

    fun prepareDeposit(lamports: ULong): WalletSummary = summary(ask("prepare_deposit", "lamports" to lamports)["summary"])!!

    /** A private payment. Throws `recipient_not_registered`, sending nothing, when [to] has no private wallet. */
    fun prepareSend(to: String, lamports: ULong): WalletSummary = summary(ask("prepare_send", "to" to to, "lamports" to lamports)["summary"])!!

    /** Move private SOL out to a public address. Receiver and amount are public: say so on the screen. */
    fun prepareWithdraw(to: String, lamports: ULong): WalletSummary = summary(ask("prepare_withdraw", "to" to to, "lamports" to lamports)["summary"])!!

    /**
     * Sign and send a prepared move; returns the transaction's signature once the chain has it. A failure says what happened to the
     * money: `not_sent` (nothing moved, it can be prepared again), `failed_on_chain` (nothing moved but the fee), `outcome_unknown`
     * (it may have happened: ask [settled] before paying again); any other code means nothing was sent.
     */
    fun confirm(summary: WalletSummary): String = ask("confirm", "id" to summary.id)["signature"] as? String ?: ""

    fun cancel(summary: WalletSummary) {
        ask("cancel", "id" to summary.id)
    }

    /** Wait for a transaction whose outcome was unknown: returns when it landed, throws `failed_on_chain` when the chain refused it and `outcome_unknown` while that is not known yet. */
    fun settled(signature: String, lastValidBlockHeight: ULong? = null) {
        if (lastValidBlockHeight == null) ask("settled", "signature" to signature)
        else ask("settled", "signature" to signature, "last_valid_block_height" to lastValidBlockHeight)
    }
}
