package it.blackout.desktop

import app.shinobu.mesh.Payments
import app.shinobu.mesh.Unlock
import it.shinobu.wallet.Wallet
import it.shinobu.wallet.WalletCore
import it.shinobu.wallet.WalletRegistration
import it.shinobu.wallet.WalletRoute
import it.shinobu.wallet.WalletSettings
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File

/**
 * The desktop wallet on Solana's test network (devnet), with the real wallet core, through Helius's nodes and real Tor,
 * used through the screens. Test money only. The wallet is test wallet A of the core's own test-network test, brought
 * back here by typing its 12 words; test wallet B is opened beside it with the core directly, to check from its side
 * what it got. Through the screens: A moves 0.002 SOL in, pays B 0.001 privately, moves 0.0005 out to B's public
 * address, and moves what is left in its private balance out to its own public one; then its words are shown again and
 * it is erased. After every move every balance must be exactly what the amounts and the shown costs say.
 *
 * Opt-in: it runs only with DARKPROOF_WALLET_LIB (a wallet core built as the app has it, with JNI),
 * DARKPROOF_WALLET_CHAIN=devnet, DARKPROOF_WALLET_HELIUS_KEY_FILE, DARKPROOF_WALLET_TOR_PORT (a Tor running outside this
 * test), DARKPROOF_WALLET_KEYS (the proving keys) and DARKPROOF_WALLET_DEVNET_WALLETS (the two test wallets).
 * Shinobu-wallet-core/tools/desktop-devnet-test.sh sets all of it up, Tor in a box of its own and this test in a closed
 * box. The key and the words are kept out of every picture and failure message.
 */
class WalletDevnetTest {
    @Test fun theWalletOnTheTestNetworkThroughTor() {
        val walletsFile = System.getenv("DARKPROOF_WALLET_DEVNET_WALLETS")
        val keyFile = System.getenv("DARKPROOF_WALLET_HELIUS_KEY_FILE")
        val port = System.getenv("DARKPROOF_WALLET_TOR_PORT")?.toIntOrNull()
        assumeTrue("needs DARKPROOF_WALLET_LIB, DARKPROOF_WALLET_CHAIN=devnet, the key file, the Tor port and the test wallets",
            !System.getenv("DARKPROOF_WALLET_LIB").isNullOrBlank() && System.getenv("DARKPROOF_WALLET_CHAIN") == "devnet" &&
                !walletsFile.isNullOrBlank() && !keyFile.isNullOrBlank() && port != null)
        val key = File(keyFile!!).readText().removeSuffix("\n").removeSuffix("\r")
        val (hexA, hexB) = File(walletsFile!!).readLines().map { it.trim() }.filter { it.isNotEmpty() }.let { it[0] to it[1] }
        WalletBox.holds(port!!)
        RealEngine.started(); val a = RealEngine.activity
        // However the test ends, even when the JVM is stopped: wallet A's files leave the test's data folder.
        val cleanUp = Thread { runCatching { WalletTests.forget(a) } }.also { Runtime.getRuntime().addShutdownHook(it) }
        val chainBefore = Payments.chain
        val standInBefore = WalletCore.standIn
        val unlockBefore = Unlock.ask
        val phraseA = WalletCore.call(mapOf("call" to "phrase_show", "entropy" to hexA))["phrase"] as String
        val addressA = WalletCore.call(mapOf("call" to "address_of", "entropy" to hexA))["address"] as String
        val b = walletB(hexB, key, port)
        Screen { App(a) }.use { s ->
            s.secrets += key; s.secrets += phraseA; s.secretWords += phraseA.split(" ")
            try {
                Payments.chain = Payments.Chain.TestNetwork
                WalletCore.standIn = null
                Unlock.ask = { Unlock.Answer.Yes } // the computer's check, answered by the test
                WalletTests.forget(a); Payments.retry()
                a.state.sheet = null; a.state.tab = Payments.TAB; s.settle()
                s.await("the first page") { s.has("I have 12 words") && s.has("Test money on Solana's test network") }
                s.tap("I have 12 words"); s.typeInto(0, phraseA); s.tap("Open my wallet")
                timed("A: brought back from its words, first reading through Tor") {
                    s.await("the wallet on the test network", 180_000) {
                        if (Payments.balances == null && !Payments.reading) Payments.refresh()
                        Payments.state is Payments.State.Open && Payments.balances != null && Payments.registration == WalletRegistration.YES
                    }
                }
                assertTrue("wallet A's address", (Payments.state as Payments.State.Open).address == addressA)
                // A second reading may be under way (the page reads when it opens): through Tor that takes a while.
                s.await("the wallet up to date", 90_000) { s.has("Up to date, Solana's test network") }
                s.png("build/wallet/devnet-1-wallet.png")
                val ex = Expected(Payments.balances!!.publicLamports, Payments.balances!!.privateLamports, b.balances().publicLamports, b.balances().privateLamports)
                // Enough test SOL for this run, before anything moves: Move in keeps 0.01 SOL for fees, and the moves cost
                // about 0.00004. Test wallet A gets test SOL from tools/devnet-test.sh.
                assertTrue("NEEDS TEST SOL: wallet A has ${Payments.sol(ex.aPublic)}, this run needs 0.0125 (run tools/devnet-test.sh first)", ex.aPublic >= 12_500_000uL)
                println("before: A public ${Payments.sol(ex.aPublic)} / private ${Payments.sol(ex.aPrivate)}, B public ${Payments.sol(ex.bPublic)} / private ${Payments.sol(ex.bPrivate)}")

                // Move in 0.002 SOL
                s.tap("Move in"); s.typeInto(0, "0.002")
                val inCost = prepared(s, "Move 0.002 SOL in?", "A: prepare moving in 0.002 SOL")
                ex.aPublic -= inCost; ex.aPrivate += 2_000_000uL
                confirmed(s, "Moved into your private balance.", "A: move in (sign, send, wait)")
                ex.reached(s, b, "the move in")

                // Pay B 0.001 SOL privately (a proof made in the desktop app)
                s.tap("Pay"); s.typeInto(0, b.address); s.typeInto(1, "0.001")
                val payCost = prepared(s, "Pay 0.001 SOL?", "A: prepare a private payment of 0.001 SOL to B (proof)")
                ex.aPublic -= payCost; ex.aPrivate -= 1_000_000uL; ex.bPrivate += 1_000_000uL
                confirmed(s, "Paid.", "A: pay (sign, send, wait)")
                ex.reached(s, b, "the payment")
                s.png("build/wallet/devnet-2-paid.png")

                // Move 0.0005 SOL out to B's public address
                s.tap("Move out"); s.typeInto(0, b.address); s.typeInto(1, "0.0005")
                val outCost = prepared(s, "Move 0.0005 SOL out?", "A: prepare moving 0.0005 SOL out to B (proof)")
                ex.aPublic -= outCost; ex.aPrivate -= 500_000uL; ex.bPublic += 500_000uL
                confirmed(s, "Moved out.", "A: move out (sign, send, wait)")
                ex.reached(s, b, "the move out to B")

                // What is left in the private balance, out to this wallet's own public balance
                val left = ex.aPrivate
                s.tap("Move out"); s.tap("To this wallet's public balance"); s.tap("All")
                val homeCost = prepared(s, "Move ${Payments.sol(left)} SOL out?", "A: prepare moving ${Payments.sol(left)} SOL out to itself (proof)")
                ex.aPublic = ex.aPublic - homeCost + left; ex.aPrivate = 0uL
                confirmed(s, "Moved out.", "A: move out to itself (sign, send, wait)")
                ex.reached(s, b, "the move out to itself")
                s.png("build/wallet/devnet-3-after-moves.png")
                println("after: A public ${Payments.sol(ex.aPublic)} / private ${Payments.sol(ex.aPrivate)}, B public ${Payments.sol(ex.bPublic)} / private ${Payments.sol(ex.bPrivate)}; every balance as it had to be after every move")

                // The words again, after the computer's check: the ones typed. Then the wallet erased from this computer.
                scrollTo(s, "Show the 12 words"); s.tap("Show the 12 words")
                s.await("the words again", 30_000) { s.has("They hide again in two minutes") }
                assertTrue("the same words, in the same order", Payments.shownWords == phraseA.split(" "))
                s.tap("Hide them")
                s.await("the wallet page") { s.has("Private balance") && !s.has("They hide again") }
                scrollTo(s, "Erase this wallet"); s.tap("Erase this wallet"); s.hold("Hold to erase", 1_600)
                s.await("the wallet erased", 60_000) { Payments.state is Payments.State.Off && s.has("I have 12 words") }
            } finally {
                b.close()
                Payments.chain = chainBefore; WalletCore.standIn = standInBefore; Unlock.ask = unlockBefore
                WalletTests.forget(a); Payments.retry()
                runCatching { Runtime.getRuntime().removeShutdownHook(cleanUp) }
                a.state.tab = 1; a.state.everyone = false; a.state.sheet = null
                app.shinobu.mesh.WalletUi.page = null; app.shinobu.mesh.WalletUi.erasing = false
            }
        }
    }

    /** The four balances followed, each as it must be after the moves so far. */
    private class Expected(var aPublic: ULong, var aPrivate: ULong, var bPublic: ULong, var bPrivate: ULong) {
        /** Waits (up to two minutes: the chain and the indexer can lag) until both wallets show exactly these balances. */
        fun reached(s: Screen, b: Wallet, step: String) {
            s.await("A's balances after $step", 120_000) {
                if (!Payments.reading) Payments.refresh()
                Payments.balances?.publicLamports == aPublic && Payments.balances?.privateLamports == aPrivate
            }
            val end = System.currentTimeMillis() + 120_000
            while (true) {
                val got = runCatching { b.balances() }.getOrNull()
                if (got?.publicLamports == bPublic && got.privateLamports == bPrivate) return
                assertTrue("B's balances after $step: must be ${Payments.sol(bPublic)} / ${Payments.sol(bPrivate)}, the chain shows " +
                    (got?.let { "${Payments.sol(it.publicLamports)} / ${Payments.sol(it.privateLamports)}" } ?: "nothing"), System.currentTimeMillis() < end)
                Thread.sleep(5_000)
            }
        }
    }

    /**
     * Scrolls the wallet page down until [target] is there, and a little further: on the test network the history is long,
     * so the rows below it are further down than on a fresh test chain.
     */
    private fun scrollTo(s: Screen, target: String) {
        repeat(40) {
            val anchor = listOf(target, "History", "Receive", "Moved out", "Moved in", "Paid", "Copy address").firstOrNull { s.has(it) }
                ?: throw AssertionError("nothing to scroll by on the wallet page while looking for \"$target\"")
            if (anchor == target) { s.wheel(target, 20); return }
            s.wheel(anchor, 40)
        }
        throw AssertionError("\"$target\" did not come into view")
    }

    /** Taps Review and waits for the sheet [title]; the whole public cost it shows, worked out before anything is signed. */
    private fun prepared(s: Screen, title: String, label: String): ULong {
        timed(label) { s.tap("Review"); s.await("the sheet \"$title\"", 120_000) { s.has(title) && Payments.pending != null } }
        val p = Payments.pending!!
        val cost = p.publicCostLamports
        assertTrue("$title: the whole cost was worked out before signing", cost != null)
        assertTrue("$title: the sheet shows that cost", s.texts().any { Payments.sol(cost!!) in it })
        println("  $title network fee ${Payments.sol(p.feeLamports)} SOL, whole public cost shown ${Payments.sol(cost!!)} SOL")
        return cost
    }

    /** Taps Confirm and waits for [outcome]. */
    private fun confirmed(s: Screen, outcome: String, label: String) =
        timed(label) { s.tap("Confirm"); s.await("\"$outcome\"", 180_000) { s.has(outcome) } }

    private fun <T> timed(label: String, work: () -> T): T {
        val started = System.nanoTime()
        return work().also { println("%-60s %7.1f s".format(label, (System.nanoTime() - started) / 1e9)) }
    }

    /** Test wallet B, opened with the core directly on its own Tor circuits: it only reads here, so it needs no proving keys. */
    private fun walletB(hex: String, key: String, port: Int): Wallet {
        val device = ByteArray(32).also { java.security.SecureRandom().nextBytes(it) }
        val entropy = ByteArray(hex.length / 2) { hex.substring(2 * it, 2 * it + 2).toInt(16).toByte() }
        val keys = java.nio.file.Files.createTempDirectory("wallet-b-keys").toFile()
        val settings = WalletSettings("https://beta-devnet.helius-rpc.com/?api-key=$key", "https://devnet.helius-rpc.com/v1/spr?api-key=$key", keys.path)
        return try { Wallet(WalletCore.seal(entropy, device), device, settings, WalletRoute.Tor(port, "shinobu-devnet-b")) } finally { entropy.fill(0) }
    }
}
