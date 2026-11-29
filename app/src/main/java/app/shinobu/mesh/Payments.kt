package app.shinobu.mesh

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import it.shinobu.wallet.Wallet
import it.shinobu.wallet.WalletActivity
import it.shinobu.wallet.WalletBalances
import it.shinobu.wallet.WalletCore
import it.shinobu.wallet.WalletCoreException
import it.shinobu.wallet.WalletRegistration
import it.shinobu.wallet.WalletRoute
import it.shinobu.wallet.WalletSettings
import it.shinobu.wallet.WalletSummary
import java.io.File
import java.io.FileOutputStream
import java.math.BigDecimal
import java.security.SecureRandom
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * The optional wallet, on the desktop and the phones (shared; its platform parts are in [WalletHost] and [Unlock], each
 * with a desktop and a phone version): private SOL payments through Helius's Solana Privacy Rings, held by Shinobu's wallet
 * core (it.shinobu.wallet, a Rust library beside the app). Off until the person switches it on; messaging never needs
 * it.
 *
 * On this computer, all inside the data folder (so "Erase everything" takes it): the wallet's 12 words, sealed by the
 * core under a device key ("wallet/wallet.dpw"); the device key in the [Vault], whose own key the computer's key store
 * keeps; the proving keys ("wallet/proving-keys").
 *
 * Every call that blocks (the core, the network, the disk) runs on one thread of its own, one after the other. The
 * screens read the state below and never wait.
 */
/** What the wallet's pages show right now: shared by the service and the screens. */
object WalletUi {
    /** The person chose "I have 12 words": the restore page shows instead of the first page. */
    var restoring by mutableStateOf(false)
    /** A page of the wallet: "pay", "in", "out" or "words"; null for the wallet itself. */
    var page by mutableStateOf<String?>(null)
    /** "Erase this wallet" is open. */
    var erasing by mutableStateOf(false)
}

object Payments {
    /** The wallet's place among the desktop's sections (the phones' tabs are 0 to 4). */
    const val TAB = 5

    /** Where this copy's payments go. */
    sealed class Chain {
        /** A test chain on this computer, with test money: for trying the wallet. Needs a core built for tests. */
        object TestOnThisComputer : Chain()
        /**
         * Solana's test network (devnet), with test money, through Helius's nodes and Tor: for trying the wallet on a real
         * network. For now outside a packaged app only, with a Helius key in a file and a Tor port both given from outside
         * (DARKPROOF_WALLET_HELIUS_KEY_FILE, DARKPROOF_WALLET_TOR_PORT). No proving key is fetched: they must be on this
         * computer already (copied from DARKPROOF_WALLET_KEYS).
         */
        object TestNetwork : Chain()
        /**
         * Solana's real network, with real SOL, through Helius's nodes and Tor. A packaged app uses it when its build put
         * a Helius key in its resources ("wallet/service.key"), and reaches it through the app's own Tor, held open for
         * the wallet even while the rest of the app is offline. Outside a packaged app (tests): DARKPROOF_WALLET_CHAIN=mainnet
         * with the key file and, if given, a Tor port from outside. The proving keys are fetched through Tor on first use,
         * each checked against the kit's pinned hash.
         */
        object Mainnet : Chain()
        /** No payment service is set in this copy: the wallet can be made and its words written down, not used. */
        object NotSet : Chain()
    }

    sealed class State {
        /** Never switched on here, or erased. */
        object Off : State()
        /** Working; [what] says on what, in a few words. */
        data class Busy(val what: String) : State()
        /** A new wallet's words: shown once, then the person finds the words at [asked] (0 is the first). */
        data class Words(val words: List<String>, val asked: List<Int>) : State()
        /** Ready. [address] is public: it is on the chain with every payment. */
        data class Open(val address: String) : State()
        data class Failed(val why: String) : State()
    }

    var state by mutableStateOf<State>(State.Off); private set
    var balances by mutableStateOf<WalletBalances?>(null); private set
    var registration by mutableStateOf<WalletRegistration?>(null); private set
    var history by mutableStateOf<List<WalletActivity>>(emptyList()); private set
    /** Reading the chain right now. */
    var reading by mutableStateOf(false); private set
    /** Why the wallet can't read or pay right now, in plain words; null when it can. */
    var problem by mutableStateOf<String?>(null); private set
    /** A move the core prepared, waiting for the person's yes or no. */
    var pending by mutableStateOf<WalletSummary?>(null); private set
    /** Preparing or sending a move right now: a second one waits. */
    var moving by mutableStateOf(false); private set
    /** What the last move came to, in plain words, until the person closes it. */
    var outcome by mutableStateOf<String?>(null)
    /** A wallet is on this computer (made, or brought back from its words). */
    var onDisk by mutableStateOf(false); private set
    /**
     * A move a server may have, whose outcome the chain has not said yet: kept on disk, checked until it settles. No
     * other move starts meanwhile, so nothing is paid twice.
     */
    var unsettled by mutableStateOf<Unsettled?>(null); private set
    data class Unsettled(val kind: String, val signature: String, val lastValidBlockHeight: ULong)
    /**
     * A move that was being sent when Shinobu stopped, or whose end it couldn't tell (with no signature to ask the
     * chain about): noted on disk just before it is signed. It may still land, so no other move starts until it can't
     * any more ([inFlightWait] after it was sent) and the chain was read again after that.
     */
    var inFlight by mutableStateOf<InFlight?>(null); private set
    /** [to] and [lamports] are null for a move that has none (a listing); [at] is when its sending began (ms since 1970). */
    data class InFlight(val kind: String, val to: String?, val lamports: ULong?, val at: Long)

    val on get() = onDisk

    /** How long between two checks of an unconfirmed move, in seconds; tests shorten it. */
    @Volatile var settleEvery = 30L

    /**
     * How long new moves wait after a move whose end isn't known was sent, in ms: three minutes, well past the 60 to 90
     * seconds in which the chain can still take a transaction. Tests shorten it.
     */
    @Volatile var inFlightWait = 180_000L

    /**
     * Set from DARKPROOF_WALLET_CHAIN ("local": the test chain on this computer; "devnet": the test network), outside a
     * packaged app only: a packaged app has no chain to pick yet. Tests set it themselves.
     */
    @Volatile var chain: Chain = if (packaged()) { if (serviceKey() != null) Chain.Mainnet else Chain.NotSet }
        else when (WalletHost.chainFromOutside()) {
            "local" -> Chain.TestOnThisComputer
            "devnet" -> Chain.TestNetwork
            "mainnet" -> Chain.Mainnet
            else -> Chain.NotSet
        }

    /** A packaged app, or any phone: no outside variable may change what it loads, where it pays, or how. */
    private fun packaged() = WalletHost.locked()

    /** Tor's SOCKS port the open wallet goes through, and whether it is the app's own Tor (it can change port). */
    @Volatile private var openedPort = 0
    @Volatile private var usesAppTor = false
    /** Waiting for Tor to have a way through its network, before the wallet can read or pay. */
    var connecting by mutableStateOf(false); private set

    /** On the test network: all the proving keys a payment needs are on this computer (none is ever fetched there). */
    @Volatile private var keysHere = false

    private var app: Context? = null
    private val main = Handler(Looper.getMainLooper())
    private val work = Executors.newSingleThreadExecutor { r -> Thread(r, "wallet").apply { isDaemon = true } }
    private val clock = Executors.newSingleThreadScheduledExecutor { r -> Thread(r, "wallet-clock").apply { isDaemon = true } }
    private var wallet: Wallet? = null
    @Volatile private var erased = false

    private const val DEVICE_KEY = "wallet.device"
    private fun folder(c: Context) = File(c.filesDir, "wallet")
    private fun sealedFile(c: Context) = File(folder(c), "wallet.dpw")
    private fun provingKeys(c: Context) = File(folder(c), "proving-keys").also { it.mkdirs() }
    private fun prefs(c: Context) = c.getSharedPreferences("wallet", 0)

    /** Call at launch. A data folder other than the last one (tests use many) starts the wallet's state anew. */
    fun setUp(c: Context) {
        if (app?.filesDir == c.filesDir) return
        work.submit { closeWallet(); gate = null }.get()
        if (app == null) {
            WalletHost.setUpLibrary()
            Runtime.getRuntime().addShutdownHook(Thread { runCatching { wallet?.close() } })
        }
        app = c.applicationContext; erased = false
        state = State.Off; balances = null; registration = null; history = emptyList(); problem = null; pending = null; moving = false; outcome = null
        unsettled = null; inFlight = null; onDisk = sealedFile(c).isFile; WalletUi.page = null
        if (sealedFile(c).isFile) {
            state = State.Busy("Opening your wallet…")
            later { open(it) }
        }
    }

    /** After a failure: what is on disk opens again, or the first page shows when there is nothing. */
    fun retry() {
        val c = app ?: return
        problem = null; outcome = null; balances = null; registration = null; history = emptyList(); pending = null; unsettled = null
        inFlight = null
        WalletUi.page = null
        onDisk = sealedFile(c).isFile
        if (onDisk) later("Opening your wallet…") { closeWallet(); open(it) } // the notes on disk come back with it
        else { state = State.Off; later { closeWallet(); gate = null } }
    }

    /** "Switch on the wallet": a new wallet, with new words. */
    fun create() = later("Making your wallet…") { c ->
        prefs(c).edit().putBoolean("checked", false).remove(UNSETTLED).remove(IN_FLIGHT).commit() // before the new words are on disk
        gate = null
        val fresh = WalletCore.newPhrase()
        val key = ByteArray(32).also { SecureRandom().nextBytes(it) }
        try {
            save(c, WalletCore.seal(fresh.entropy, key), key)
        } finally { key.fill(0); fresh.entropy.fill(0) }
        val words = fresh.phrase.split(" ")
        show { onDisk = true; state = State.Words(words, asked(words)) }
    }

    /** The three words the person is asked for, at random places. */
    private fun asked(words: List<String>) = words.indices.shuffled(SecureRandom()).take(3).sorted()

    /** The person found every word asked for: the wallet opens. */
    fun wordsChecked() = later("Opening your wallet…") { c ->
        prefs(c).edit().putBoolean("checked", true).commit()
        open(c)
    }

    /**
     * The wallet of words the person wrote down earlier. [done] gets null when they open a wallet, or what is wrong with
     * them (which word, or that one is wrong or two are swapped), on the window's thread.
     */
    fun restore(phrase: String, done: (String?) -> Unit) {
        val c = app ?: return
        work.submit {
            val entropy = try { WalletCore.entropyOfPhrase(phrase) } catch (e: WalletCoreException) {
                main.post { done(phraseProblem(e)) }; return@submit
            } catch (e: Throwable) { main.post { done(plain(e)) }; return@submit }
            val key = ByteArray(32).also { SecureRandom().nextBytes(it) }
            val address = try {
                val sealed = WalletCore.seal(entropy, key)
                save(c, sealed, key)
                runCatching { WalletCore.address(sealed, key) }.getOrNull()
            } catch (e: Throwable) { main.post { done(plain(e)) }; return@submit } finally { key.fill(0); entropy.fill(0) }
            // A move of this same wallet that may still land stays noted (and watched once it opens); only another
            // wallet's goes. When either address isn't known, it stays: it only makes new moves wait until it settles.
            val owner = notesOwner(c)
            val other = owner != null && address != null && owner != address
            val edit = prefs(c).edit().putBoolean("checked", true)
            if (other) edit.remove(UNSETTLED).remove(IN_FLIGHT)
            edit.commit()
            if (other) gate = null
            main.post {
                done(null); onDisk = true; state = State.Busy("Opening your wallet…")
                if (other) { unsettled = null; inFlight = null }
                outcome = (if (other) "Opened from your 12 words: another wallet than the one before, so its last move, not settled yet, isn't checked here any more."
                    else "Opened from your 12 words.") + " If this isn't the address you know, a word may be wrong: check them."
            }
            runCatching { open(c) }.onFailure { e -> show { state = State.Failed(plain(e)) } }
        }
    }

    private fun phraseProblem(e: WalletCoreException) = when (e.code) {
        "phrase_length" -> "A recovery phrase has 12 words (some wallets use 24)."
        "phrase_word" -> "Word ${e.position} is not one of the words a recovery phrase uses. Check its spelling."
        "phrase_checksum" -> "Every word is known, but they don't fit together: one word is wrong, or two are swapped."
        else -> plain(e)
    }

    /** The device key first, then the sealed words: both on disk before anything is shown. */
    private fun save(c: Context, sealed: ByteArray, key: ByteArray) {
        Vault.put(c, DEVICE_KEY, key)
        check(c.getSharedPreferences("vault", 0).edit().commit()) { "the wallet's key could not be saved" } // written now, not later
        val f = sealedFile(c); f.parentFile.mkdirs()
        val tmp = File(f.path + ".tmp")
        FileOutputStream(tmp).use { it.write(sealed); it.fd.sync() }
        check(tmp.renameTo(f) || (f.delete() && tmp.renameTo(f))) { "the wallet could not be saved" }
    }

    /** Opens what is on disk: the words again while they were not checked, else the wallet itself. Runs on the wallet's thread. */
    private fun open(c: Context) {
        val sealed = sealedFile(c).readBytes()
        val key = Vault.get(c, DEVICE_KEY) ?: run {
            show { state = State.Failed("This ${Here.device} can't open the wallet's key. The 12 words bring the wallet back.") }; return
        }
        try {
            if (!prefs(c).getBoolean("checked", false)) {
                val words = WalletCore.phrase(sealed, key).split(" ")
                show { state = State.Words(words, asked(words)) }; return
            }
            val address = WalletCore.address(sealed, key)
            show { state = State.Open(address) }
            val (settings, route) = when (chain) {
                Chain.TestOnThisComputer -> WalletSettings("http://127.0.0.1:8899", "http://127.0.0.1:8784", provingKeys(c).path) to WalletRoute.LocalTest
                Chain.TestNetwork, Chain.Mainnet -> service(c) ?: return
                Chain.NotSet -> {
                    show { problem = "This copy of Shinobu has no payment service set, so the wallet can't read the chain or pay yet." }; return
                }
            }
            runCatching { seedProvingKeys(c) }
            closeWallet() // never two open: one opened earlier (a second open asked for meanwhile) is closed first
            val opened = try { Wallet(sealed, key, settings, route) } catch (e: Throwable) {
                show { problem = if (e is WalletCoreException && e.code == "blocked" && route == WalletRoute.LocalTest) "This copy's wallet core can't reach a test chain." else plain(e) }; return
            }
            if (erased) { opened.close(); return }
            wallet = opened; openAddress = address
            // A move of this wallet that may still land, noted on disk: no other move starts until it can't.
            val u = kept(c)
            show { unsettled = u }
            u?.let { settle(it) }
            val f = inFlightNote(c)
            if (f != null) hold(f, opening = true) else { gate = null; show { inFlight = null } }
            read()
        } finally { key.fill(0) }
    }

    /** On the test chains the proving keys are copied from outside (tests, outside a packaged app); never on a phone. */
    private fun seedProvingKeys(c: Context) = WalletHost.seedProvingKeys(provingKeys(c))

    /**
     * The Helius key this copy uses: in a packaged app the one its build put in its resources ("wallet/service.key"),
     * outside one the file named by DARKPROOF_WALLET_HELIUS_KEY_FILE. One key of letters, digits and dashes, else null.
     * The key goes into the addresses the core is given and nowhere else: no message, log or screen ever holds it.
     */
    private fun serviceKey(): String? = WalletHost.serviceKey()?.removeSuffix("\n")?.removeSuffix("\r")
        ?.takeIf { k -> k.length in 20..80 && k.all { it in 'a'..'z' || it in 'A'..'Z' || it in '0'..'9' || it == '-' } }

    /**
     * Helius's nodes for the test network or mainnet, with this copy's key, through Tor: a port given from outside (tests,
     * outside a packaged app only), else the app's own Tor, held open for the wallet and waited for. On the test network
     * no proving key may be downloaded. Null, with the reason on the screen, when there is no key or no Tor.
     */
    private fun service(c: Context): Pair<WalletSettings, WalletRoute>? {
        val key = serviceKey() ?: run { show { problem = "This copy of Shinobu has no key for the payment service." }; return null }
        val given = if (packaged()) null else WalletHost.torPortFromOutside()
        val port = given ?: appTor(c) ?: return null // not yet: it opens once Tor is there (or says why not)
        openedPort = port; usesAppTor = given == null
        val test = chain == Chain.TestNetwork
        val settings = if (test) WalletSettings("https://beta-devnet.helius-rpc.com/?api-key=$key", "https://devnet.helius-rpc.com/v1/spr?api-key=$key", provingKeys(c).path, provingKeyFetch = false)
            else WalletSettings("https://mainnet.helius-rpc.com/?api-key=$key", "https://mainnet.helius-rpc.com/v1/spr?api-key=$key", provingKeys(c).path)
        return settings to WalletRoute.Tor(port, "shinobu-wallet")
    }

    /**
     * The app's own Tor, held for the wallet (it stays on while the wallet is open): its port when it has a way through,
     * else null, and a watch on a thread of its own (never the wallet's: the words, an erase or a cancel must not wait
     * for Tor) opens the wallet once Tor is there, or says after three minutes that it isn't.
     */
    private fun appTor(c: Context): Int? {
        Tor.hold(c, WALLET)
        Tor.socksPort()?.let { return it }
        if (watchingTor) return null
        watchingTor = true
        show { connecting = true }
        Thread({
            try {
                val end = System.currentTimeMillis() + 180_000
                while (System.currentTimeMillis() < end && !erased && onDisk) {
                    if (Tor.socksPort() != null) { later { open(it) }; return@Thread }
                    Tor.hold(c, WALLET) // starts it again if it ended
                    Thread.sleep(500)
                }
                if (!erased && onDisk) show { problem = "Tor isn't running yet, so the wallet can't reach the network. Refresh tries again." }
            } finally { watchingTor = false; show { connecting = false } }
        }, "wallet-tor").apply { isDaemon = true }.start()
        return null
    }

    /** A watch for Tor is running ([appTor]): no second one, and Refresh waits for it. */
    @Volatile private var watchingTor = false

    private const val WALLET = "wallet"

    /** The app's Tor started again on another port: the wallet opens again on it. Runs on the wallet's thread. */
    private fun routeMoved(): Boolean = usesAppTor && wallet != null && Tor.socksPort() != openedPort

    /** Reads balances, whether others can pay privately, and the history. With no wallet open yet (no Tor, say), opens it. */
    fun refresh() {
        if (reading || watchingTor) return
        // Decided on the wallet's thread, where the wallet is opened: an open still under way is not doubled.
        later { if (wallet != null) read() else if (onDisk && state is State.Open && chain != Chain.NotSet) open(it) }
    }

    private fun read() {
        val c = app ?: return
        if (routeMoved()) { closeWallet(); open(c); return }
        val w = wallet ?: return
        if (chain == Chain.TestNetwork) {
            runCatching { seedProvingKeys(c) }
            keysHere = runCatching { w.provingKeys().let { k -> k.isNotEmpty() && k.all { it.size > 0uL && it.downloaded == it.size } } }.getOrDefault(false)
        }
        show { reading = true }
        val began = System.nanoTime()
        val got = runCatching { Triple(w.balances(), w.registration(), w.activity()) }
        // A move that may have landed: its wait ends with the first reading begun after it can't land any more.
        if (got.isSuccess) gate?.let { g -> if (began - g.until >= 0) release(c) }
        show {
            reading = false
            got.onSuccess { (b, r, h) -> balances = b; registration = r; history = h; problem = null }
                .onFailure { problem = plain(it) }
        }
    }

    /** "Let others pay me privately": the registration, prepared for the person's yes. */
    fun prepareRegister() = prepare { it.prepareRegister() }

    /** "Move in": [lamports] of public SOL into the private balance, prepared for the person's yes. */
    fun prepareDeposit(lamports: ULong) = prepare { it.prepareDeposit(lamports) }

    /** "Pay": [lamports] privately to [to], proved on this computer. The core refuses a receiver with no private wallet. */
    fun prepareSend(to: String, lamports: ULong) { if (proofReady()) prepare { it.prepareSend(to, lamports) } }

    /** "Move out": [lamports] of private SOL to the public address [to], in public. */
    fun prepareWithdraw(to: String, lamports: ULong) { if (proofReady()) prepare { it.prepareWithdraw(to, lamports) } }

    /** On the test network a proof needs its keys on this computer: nothing is downloaded there (the core refuses it too). */
    private fun proofReady(): Boolean {
        if (chain != Chain.TestNetwork || keysHere) return true
        outcome = "The proving keys aren't on this ${Here.device}, so the wallet can't pay or move out here."
        return false
    }

    private fun prepare(how: (Wallet) -> WalletSummary?) {
        val w = wallet ?: return
        if (moving || pending != null) return
        if (unsettled != null) { outcome = UNSETTLED_WAIT; return }
        if (inFlight != null) { outcome = IN_FLIGHT_WAIT; return }
        moving = true; step = "Preparing…"
        val asked = generation
        work.submit {
            if (routeMoved()) {
                app?.let { closeWallet(); open(it) }
                show { moving = false; step = null; outcome = "Tor started again. Review the move once more." }
                return@submit
            }
            app?.let(::waitLine)?.let { why -> show { moving = false; step = null; outcome = why }; return@submit }
            val got = runCatching { how(w) }
            show {
                moving = false; step = null
                if (asked != generation) { got.getOrNull()?.let { left -> work.submit { runCatching { w.cancel(left) } } }; return@show }
                got.onSuccess { if (it == null) refresh() else pending = it }.onFailure { outcome = plain(it) }
            }
        }
    }

    /** Counts the moves left behind: a prepare that finishes after its page was left is cancelled, never shown. */
    @Volatile private var generation = 0

    /**
     * The person left the move (Back, another page, high-risk mode): what is prepared is cancelled, and what is still
     * being prepared will be when it is ready. Nothing of it is signed or shown.
     */
    fun abandon() {
        generation++
        if (pending != null) cancel()
        if (checking) Unlock.cancel() // its prompt closes; the move is cancelled, never sent
    }

    /** Waiting for the computer's own check before money leaves the wallet. */
    var checking by mutableStateOf(false); private set
    /** What a move is doing right now, for its button: "Preparing…", "Waiting for your check…", "Sending…"; null when nothing. */
    var step by mutableStateOf<String?>(null); private set

    /**
     * The person said yes to [pending]: signed and sent. When money leaves the wallet (Pay, Move out), the computer's own
     * check comes first ([Unlock]), and its prompt names the amount and where it goes; no yes, nothing is signed.
     */
    fun confirm() {
        val w = wallet ?: return
        val p = pending ?: return
        if (moving) return
        pending = null; moving = true
        if (p.kind != "send" && p.kind != "withdraw") { send(w, p); return }
        checking = true; step = "Waiting for your check…"
        val asked = generation
        val to = p.to?.let { if (it.length > 12) it.take(4) + "…" + it.takeLast(4) else it } ?: ""
        val reason = (if (p.kind == "send") "pay" else "move") + " ${p.lamports?.let(::sol) ?: "?"} SOL " +
            (if (p.kind == "send") "privately to $to" else "out, in public, to $to") + " from your Shinobu wallet"
        // On a thread of its own: the prompt waits for the person.
        Thread({
            val answer = runCatching { Unlock.ask(reason) }.getOrDefault(Unlock.Answer.Unavailable)
            if (answer == Unlock.Answer.Yes && asked == generation) { show { checking = false }; send(w, p); return@Thread }
            work.submit { runCatching { w.cancel(p) } }
            show {
                checking = false; moving = false; step = null
                outcome = when {
                    asked != generation -> null // left behind: nothing to say
                    answer == Unlock.Answer.No -> "Not sent: the ${Here.device}'s check wasn't passed. Nothing moved."
                    else -> "This ${Here.device}'s own check (${WalletHost.checkName}) can't be used by Shinobu here, so it doesn't send money from it. Nothing moved."
                }
            }
        }, "wallet-check").apply { isDaemon = true }.start()
    }

    private fun send(w: Wallet, p: WalletSummary) {
        show { step = "Sending…" }
        work.submit {
            val c = app
            // Decided here, on the wallet's thread, right before signing: nothing goes out while an earlier move may land.
            val wait = c?.let(::waitLine)
            if (c == null || wait != null) {
                runCatching { w.cancel(p) }
                show { moving = false; step = null; outcome = wait }
                return@submit
            }
            // On disk before anything is signed: if Shinobu stops while this is sent, its next start knows it may land.
            val note = InFlight(p.kind, p.to, p.lamports, System.currentTimeMillis())
            if (!markInFlight(c, note)) {
                runCatching { w.cancel(p) }
                show { moving = false; step = null; outcome = "Not sent: Shinobu couldn't note the move on this ${Here.device} first. Nothing moved." }
                return@submit
            }
            val got = runCatching { w.confirm(p) }
            val failure = got.exceptionOrNull()
            val unknown = (failure as? WalletCoreException)?.takeIf { it.code == "outcome_unknown" && it.signature != null }
            when {
                unknown != null -> {
                    val u = Unsettled(p.kind, unknown.signature!!, p.lastValidBlockHeight)
                    keep(c, u) // in place of the note of its sending, in one write
                    // The wallet's page says it ("Waiting for the chain"): the form closes, as after a payment that went through.
                    show { moving = false; step = null; unsettled = u; outcome = null; WalletUi.page = null }
                    settle(u)
                }
                // Sent, or not sent: the core says which, so the note goes (if it can't, it waits as one not known).
                failure == null || (failure is WalletCoreException && failure.code != "outcome_unknown") -> {
                    if (!prefs(c).edit().remove(IN_FLIGHT).commit()) hold(note, opening = false)
                    show {
                        moving = false; step = null; outcome = got.fold({ done(p.kind) }, ::plain)
                        if (got.isSuccess) WalletUi.page = null // after a failure the form stays, filled in, to try again
                    }
                }
                // Whether it went out isn't known, and there is no signature to ask the chain about: its note stays.
                else -> {
                    hold(note, opening = false)
                    show { moving = false; step = null; outcome = "Whether this move went out isn't known. New moves wait a few minutes, until it can't reach the chain any more: then check the history." }
                }
            }
            read()
        }
    }

    /** The person said no to [pending]: nothing is signed. */
    fun cancel() {
        val w = wallet ?: return
        val p = pending ?: return
        pending = null
        work.submit { runCatching { w.cancel(p) } }
    }

    private fun done(kind: String) = when (kind) {
        "register" -> "Done. Others can now pay you privately."
        "deposit" -> "Moved into your private balance."
        "send" -> "Paid."
        "withdraw" -> "Moved out."
        else -> "Done."
    }

    private const val UNSETTLED = "unsettled"
    private const val IN_FLIGHT = "in_flight"
    private const val UNSETTLED_WAIT = "The last move hasn't settled yet. Shinobu is still checking it."
    private const val IN_FLIGHT_WAIT = "The last move may still reach the chain. New moves wait a few minutes, until it can't any more: then check the history."
    private const val IN_FLIGHT_OPEN = "Shinobu stopped while a move was being sent, so it may still reach the chain. New moves wait a few minutes, until it can't any more: then check the history."

    /** The address of the open wallet, for the notes of its moves; null while none is open. */
    @Volatile private var openAddress: String? = null

    /** An unconfirmed move, on disk at once (with whose wallet it is), so a restart keeps checking it. */
    private fun keep(c: Context, u: Unsettled) {
        prefs(c).edit().putString(UNSETTLED, listOfNotNull(u.kind, u.signature, u.lastValidBlockHeight.toString(), openAddress).joinToString(" "))
            .remove(IN_FLIGHT).commit()
    }

    private fun kept(c: Context): Unsettled? = prefs(c).getString(UNSETTLED, null)?.split(" ")?.takeIf { it.size in 3..4 }?.let {
        Unsettled(it[0], it[1], it[2].toULongOrNull() ?: 0uL)
    }

    /**
     * Just before a move is signed: its kind, receiver, amount and time, and whose wallet. False when it couldn't be
     * written. A write that fails still leaves the note in memory (on Android as here), and nothing will be signed, so
     * then it is taken out again: else it would hold up every later move, and reach the disk with the next write.
     */
    private fun markInFlight(c: Context, f: InFlight): Boolean {
        if (prefs(c).edit().putString(IN_FLIGHT,
                listOf(f.kind, f.to ?: "-", f.lamports?.toString() ?: "-", f.at.toString(), openAddress ?: "-").joinToString(" ")).commit()) return true
        prefs(c).edit().remove(IN_FLIGHT).commit() // out of memory at once, whether or not this write gets to the disk
        return false
    }

    /** The note of a move being sent, when one is on disk. Any note there counts, even one that can't be read whole. */
    private fun inFlightNote(c: Context): InFlight? = prefs(c).getString(IN_FLIGHT, null)?.split(" ")?.let {
        InFlight(it.getOrNull(0) ?: "?", it.getOrNull(1)?.takeIf { t -> t != "-" }, it.getOrNull(2)?.toULongOrNull(),
            it.getOrNull(3)?.toLongOrNull() ?: System.currentTimeMillis()) // no time to read: the whole wait, from now
    }

    /** The address of the wallet whose move is noted on disk; null when no note says it. */
    private fun notesOwner(c: Context): String? = prefs(c).getString(UNSETTLED, null)?.split(" ")?.getOrNull(3)
        ?: prefs(c).getString(IN_FLIGHT, null)?.split(" ")?.getOrNull(4)?.takeIf { it != "-" }

    /** Why no new move may start now (an earlier one may still land), read from the disk on the wallet's thread; else null. */
    private fun waitLine(c: Context): String? = when {
        kept(c) != null -> UNSETTLED_WAIT
        prefs(c).getString(IN_FLIGHT, null) != null -> IN_FLIGHT_WAIT
        else -> null
    }

    /** The wait for a move that may still land ([inFlight]): new moves wait until [until] (System.nanoTime), then a reading. */
    private class Gate(val until: Long)
    @Volatile private var gate: Gate? = null

    /**
     * On the wallet's thread: no new move until [f] can't land any more ([inFlightWait] after it was sent) and the chain
     * was read after that. A computer clock set back since never makes the wait longer than [inFlightWait] from now.
     */
    private fun hold(f: InFlight, opening: Boolean) {
        val left = (f.at + inFlightWait - System.currentTimeMillis()).coerceIn(0L, inFlightWait)
        val g = Gate(System.nanoTime() + left * 1_000_000)
        gate = g
        show {
            if (opening && inFlight == null && outcome == null) outcome = IN_FLIGHT_OPEN
            inFlight = f
        }
        watch(g)
    }

    /** Reads the chain once [g]'s wait is over, which ends it; again every [settleEvery] seconds while it can't be read. */
    private fun watch(g: Gate) {
        if (erased) return
        val left = (g.until - System.nanoTime()) / 1_000_000
        val ms = if (left > 0) left + 100 else settleEvery * 1_000
        runCatching { clock.schedule({ work.submit { if (gate === g && !erased) { read(); if (gate === g) watch(g) } } }, ms, TimeUnit.MILLISECONDS) }
    }

    /** The wait is over: the note goes, and new moves can start. If the note can't be removed, the next reading tries again. */
    private fun release(c: Context) {
        if (!prefs(c).edit().remove(IN_FLIGHT).commit()) return
        gate = null
        show { inFlight = null; if (outcome == IN_FLIGHT_OPEN || outcome == IN_FLIGHT_WAIT) outcome = null }
    }

    /** Counts the checks of unsettled moves started: only the latest goes on, so a move is never checked twice over. */
    @Volatile private var settling = 0

    /** Asks the chain about [u] on the wallet's thread; again in half a minute while it is unknown or can't be asked. */
    private fun settle(u: Unsettled) = settle(u, ++settling)

    private fun settle(u: Unsettled, run: Int) {
        if (erased) return
        work.submit {
            if (run != settling) return@submit // a newer check of it (the wallet opened again) goes on instead
            val w = wallet ?: return@submit
            if (app?.let(::kept) != u) return@submit // erased, or another wallet: this move is no longer this wallet's
            val got = runCatching { w.settled(u.signature, u.lastValidBlockHeight) }
            val code = (got.exceptionOrNull() as? WalletCoreException)?.code
            if (got.isSuccess || code == "failed_on_chain") {
                app?.let { prefs(it).edit().remove(UNSETTLED).commit() }
                show {
                    unsettled = null
                    outcome = if (got.isSuccess) done(u.kind) else plain(got.exceptionOrNull()!!)
                }
                read()
            } else if (!erased) runCatching { clock.schedule({ settle(u, run) }, settleEvery, TimeUnit.SECONDS) }
        }
    }

    /** The words shown again, while their page is open: null otherwise. Kept nowhere else. */
    var shownWords by mutableStateOf<List<String>?>(null); private set
    /** Why the words aren't shown, after the last request. */
    var wordsWhy by mutableStateOf<String?>(null); private set
    /** The computer's check is open right now. */
    var unlocking by mutableStateOf(false); private set

    /**
     * "Show the 12 words": only after the computer's own check says it is its owner ([Unlock]). The answer lands in
     * [shownWords] or [wordsWhy]; one request at a time, and its answer goes to whichever words page is open. The words
     * are read from the sealed wallet each time.
     */
    fun showWords() {
        val c = app ?: return
        if (unlocking || !onDisk) return
        unlocking = true; shownWords = null; wordsWhy = null
        val asked = generation
        // On a thread of its own: the prompt waits for the person, and the wallet's own work goes on meanwhile.
        Thread({
            val answer = runCatching { Unlock.ask("show the 12 words of your Shinobu wallet") }.getOrDefault(Unlock.Answer.Unavailable)
            if (answer != Unlock.Answer.Yes) {
                show {
                    unlocking = false
                    if (asked == generation) wordsWhy = if (answer == Unlock.Answer.No) "Not shown: the ${Here.device}'s check wasn't passed."
                        else "This ${Here.device}'s own check (${WalletHost.checkName}) can't be used by Shinobu here, so the words aren't shown. They're on your paper."
                }
                return@Thread
            }
            work.submit {
                val words = runCatching {
                    val key = Vault.get(c, DEVICE_KEY) ?: error("This ${Here.device} can't open the wallet's key.")
                    try { WalletCore.phrase(sealedFile(c).readBytes(), key).split(" ") } finally { key.fill(0) }
                }
                show {
                    unlocking = false
                    // The page was left meanwhile (or high-risk mode came on): nothing is shown.
                    if (asked == generation) words.fold({ shownWords = it }, { wordsWhy = plain(it) })
                }
            }
        }, "wallet-unlock").apply { isDaemon = true }.start()
    }

    /** The words page closed: the words leave the screen's state, and an open prompt closes. */
    fun forgetWords() {
        generation++
        shownWords = null; wordsWhy = null
        Unlock.cancel()
    }

    /**
     * "Erase this wallet": its sealed words, its device key, its proving keys and its settings leave this computer; the
     * money stays on the chain, and only the 12 words bring it back. Everything else in Shinobu stays.
     */
    fun eraseWallet() {
        val c = app ?: return
        if (moving) return // a move being sent right now finishes first: the erase screen says so
        abandon(); forgetWords()
        pending = null; outcome = null; WalletUi.page = null
        later("Erasing the wallet…") {
            closeWallet(); letTorGo(); gate = null
            Vault.put(it, DEVICE_KEY, null)
            val keyGone = it.getSharedPreferences("vault", 0).edit().commit()
            val settingsGone = prefs(it).edit().clear().commit()
            folder(it).deleteRecursively()
            val left = folder(it).exists() || !keyGone || !settingsGone
            show {
                onDisk = sealedFile(c).isFile; balances = null; registration = null; history = emptyList(); problem = null; unsettled = null
                inFlight = null
                state = if (left) State.Failed("The wallet was not fully erased: some of it is still on this ${Here.device}. Try again, or use Erase everything.") else State.Off
            }
        }
    }

    /** "Erase everything" is starting: the wallet closes, and nothing is written after this. */
    fun halt() {
        erased = true
        Unlock.cancel()
        work.submit { closeWallet(); letTorGo() }
    }

    /** The erase, before it deletes the folder: waits for the wallet to close its files, at most [ms]. */
    fun awaitHalted(ms: Long) { runCatching { work.submit {}.get(ms, TimeUnit.MILLISECONDS) } }

    private fun closeWallet() { runCatching { wallet?.close() }; wallet = null; openAddress = null }

    /** The wallet no longer needs Tor: the app's Tor stops unless the relays still use it. */
    private fun letTorGo() { app?.let { Tor.release(it, WALLET) }; usesAppTor = false; openedPort = 0 }

    /** [what] on the wallet's thread, with the person's folder; a failure is said on the screen. */
    private fun later(what: String? = null, job: (Context) -> Unit) {
        val c = app ?: return
        if (what != null) state = State.Busy(what)
        work.submit {
            if (erased) return@submit
            runCatching { job(c) }.onFailure { e -> show { state = State.Failed(plain(e)) } }
        }
    }

    private fun show(change: () -> Unit) { if (!erased) main.post { if (!erased) change() } }

    /** An error said for a person: what happened to the money first, never a key or an address of the service. */
    fun plain(e: Throwable): String = when (e) {
        is WalletCoreException -> when (e.code) {
            "not_sent" -> "Not sent. Nothing moved, and it can be tried again."
            "failed_on_chain" -> "The chain refused it. Nothing moved but the network fee."
            "outcome_unknown" -> "Sent, but not confirmed yet. Shinobu keeps checking it; nothing new can be sent until it settles."
            "network" -> "Can't reach the payment service right now."
            "blocked" -> "This copy can't reach the payment service."
            "recipient_not_registered" -> "That address can't receive private payments yet."
            "insufficient_private_balance" -> "Not enough in your private balance."
            "invalid" -> "That doesn't look right: check the address and the amount."
            "kit" -> when (e.kit) {
                "ProvingKeyDownloadFailed", "ProvingKeyCorrupt", "ProvingKeyStoreFailed", "ProvingKeyUnknown", "ProvingKeyMismatch" ->
                    "The wallet's proving keys aren't ready on this ${Here.device}, so it can't make the proof. Nothing was sent."
                "MergeRequired", "TooManyInputTrees" -> "Your private balance is in too many small parts for one payment. Try a smaller amount. Nothing was sent."
                "IndexerBehind" -> "The payment service is still catching up. Try again in a moment. Nothing was sent."
                "NotesReserved" -> "Part of your balance is held by a move that hasn't settled. Try again shortly. Nothing was sent."
                "NotesAlreadySpent" -> "Part of that balance was already spent. Refresh and try again. Nothing was sent."
                "ProofFailed", "ProofInvalid", "ProofMalformed", "ProverBusy", "ProverClosed", "ProverLoadFailed", "UnsupportedCircuit" ->
                    "The proof for this payment couldn't be made. Nothing was sent."
                "RegistrationConflict" -> "The chain lists other keys for this address. Shinobu doesn't change them."
                else -> "The wallet couldn't do that (${e.kit}). Nothing was sent."
            }
            else -> "The wallet couldn't do that (${e.code})."
        }
        is UnsatisfiedLinkError -> "This copy's wallet library could not be loaded."
        is IllegalStateException -> e.message ?: "The wallet couldn't start."
        else -> "The wallet couldn't do that."
    }

    /**
     * What the person typed as an amount of SOL, in lamports: digits with at most one ".", at most 9 after it, more than
     * zero. Null when it isn't one. The same on every computer.
     */
    fun lamports(typed: String): ULong? {
        val t = typed.trim() // a point only: "1,000" could mean one or a thousand
        if (!Regex("\\d+(\\.\\d{1,9})?|\\.\\d{1,9}").matches(t)) return null
        return runCatching { BigDecimal(t).movePointRight(9).toBigIntegerExact() }.getOrNull()
            ?.takeIf { it.signum() > 0 && it.bitLength() <= 63 }?.toLong()?.toULong()
    }

    /** Whether [typed] could be a Solana address: 32 to 44 letters and digits of the base58 alphabet. The core checks it fully. */
    fun looksLikeAddress(typed: String) = Regex("[1-9A-HJ-NP-Za-km-z]{32,44}").matches(typed.trim())

    /** Lamports as SOL, with no more digits than it has: 300000000 is "0.3". The same on every computer. */
    fun sol(lamports: ULong): String = BigDecimal(lamports.toString()).movePointLeft(9).stripTrailingZeros().toPlainString()
}
