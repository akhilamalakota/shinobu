package it.blackout.desktop

import app.shinobu.mesh.Payments
import app.shinobu.mesh.Unlock
import it.shinobu.wallet.WalletCore
import it.shinobu.wallet.WalletRegistration
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/**
 * The desktop wallet on Solana's real network (mainnet), with the real wallet core, through Helius's nodes and real Tor,
 * used through the screens, reading only: nothing is signed or sent, so no money can move. A fresh wallet is switched
 * on (its words checked as a person would), it reads the chain (0 SOL, not listed), the listing sheet opens with what it
 * would cost and is cancelled, and the wallet is erased again. It is never funded; its words are kept nowhere.
 *
 * Opt-in: it runs only with DARKPROOF_WALLET_LIB, DARKPROOF_WALLET_CHAIN=mainnet, DARKPROOF_WALLET_HELIUS_KEY_FILE and
 * DARKPROOF_WALLET_TOR_PORT (a Tor running outside this test). Shinobu-wallet-core/tools/desktop-devnet-test.sh mainnet
 * sets it up: Tor in a box of its own, this test in the box that reaches only Tor's port.
 */
class WalletMainnetTest {
    @Test fun theWalletReadsMainnetThroughTor() {
        val port = System.getenv("DARKPROOF_WALLET_TOR_PORT")?.toIntOrNull()
        assumeTrue("needs DARKPROOF_WALLET_LIB, DARKPROOF_WALLET_CHAIN=mainnet, the key file and the Tor port",
            !System.getenv("DARKPROOF_WALLET_LIB").isNullOrBlank() && System.getenv("DARKPROOF_WALLET_CHAIN") == "mainnet" &&
                !System.getenv("DARKPROOF_WALLET_HELIUS_KEY_FILE").isNullOrBlank() && port != null)
        val key = java.io.File(System.getenv("DARKPROOF_WALLET_HELIUS_KEY_FILE")).readText().removeSuffix("\n").removeSuffix("\r")
        WalletBox.holds(port!!)
        RealEngine.started(); val a = RealEngine.activity
        val cleanUp = Thread { runCatching { WalletTests.forget(a) } }.also { Runtime.getRuntime().addShutdownHook(it) }
        val chainBefore = Payments.chain
        val standInBefore = WalletCore.standIn
        val unlockBefore = Unlock.ask
        Screen { App(a) }.use { s ->
            s.secrets += key
            try {
                Payments.chain = Payments.Chain.Mainnet
                WalletCore.standIn = null
                Unlock.ask = { Unlock.Answer.No } // nothing here may get past the computer's check
                WalletTests.forget(a); Payments.retry()
                a.state.sheet = null; a.state.tab = Payments.TAB; s.settle()
                s.await("the first page") { s.has("Switch on the wallet") && s.has("Real SOL: payments move real money") }
                s.tap("Switch on the wallet")
                s.await("the new wallet's words", 30_000) { Payments.state is Payments.State.Words && s.has("I wrote them down") }
                val words = (Payments.state as Payments.State.Words).words
                s.secretWords += words
                s.tap("I wrote them down")
                repeat(3) { s.await("a word asked for") { s.has("Which is word") }; s.tap(words[WalletTests.asked(s)]); s.settle() }
                val started = System.nanoTime()
                s.await("the wallet reading mainnet through Tor", 180_000) {
                    if (Payments.balances == null && !Payments.reading) Payments.refresh()
                    Payments.state is Payments.State.Open && Payments.balances != null && Payments.registration != null
                }
                println("a fresh wallet read mainnet through Tor in %.1f s".format((System.nanoTime() - started) / 1e9))
                assertTrue("a fresh wallet holds nothing", Payments.balances!!.publicLamports == 0uL && Payments.balances!!.privateLamports == 0uL)
                assertTrue("a fresh wallet is not listed", Payments.registration == WalletRegistration.NO)
                s.await("the wallet up to date", 90_000) { s.has("Up to date") && s.has("Public: 0 SOL") }
                s.png("build/wallet/mainnet-1-fresh.png")

                // The listing sheet: what it would cost, said before anything is signed; cancelled.
                s.tap("Let others pay me privately")
                s.await("the listing sheet", 120_000) { s.has("List your wallet?") && Payments.pending != null }
                val p = Payments.pending!!
                println("listing on mainnet: network fee ${Payments.sol(p.feeLamports)} SOL, whole cost ${p.publicCostLamports?.let(Payments::sol) ?: "not known (no SOL to run it with)"}")
                // A wallet with no SOL can't pay for it: the sheet says so and offers no Confirm.
                s.await("the sheet saying SOL is needed first") { s.has("Your public balance has no SOL for this yet. Send some SOL to this wallet's address first, then try again.") }
                assertTrue("no Confirm without SOL", !s.has("Confirm"))
                s.png("build/wallet/mainnet-2-listing-sheet.png")
                s.tap("OK")
                s.await("the sheet closed, nothing sent") { Payments.pending == null && !s.has("List your wallet?") }
                assertTrue("still not listed", Payments.registration == WalletRegistration.NO)
                println("cancelled: nothing was signed or sent")

                s.wheel("Receive", 40); s.tap("Erase this wallet"); s.hold("Hold to erase", 1_600)
                s.await("the wallet erased", 60_000) { Payments.state is Payments.State.Off && s.has("I have 12 words") }
            } finally {
                Payments.chain = chainBefore; WalletCore.standIn = standInBefore; Unlock.ask = unlockBefore
                WalletTests.forget(a); Payments.retry()
                runCatching { Runtime.getRuntime().removeShutdownHook(cleanUp) }
                a.state.tab = 1; a.state.everyone = false; a.state.sheet = null
                app.shinobu.mesh.WalletUi.page = null; app.shinobu.mesh.WalletUi.erasing = false
            }
        }
    }
}

/** What the wallet's network tests check first: the box they run in (box-devnet-desktop) lets them reach Tor's port and nothing else. */
internal object WalletBox {
    fun holds(tor: Int) {
        assertTrue("a name lookup worked: the box does not hold", runCatching { java.net.InetAddress.getByName("example.com") }.isFailure)
        fun reaches(host: String, port: Int) = runCatching { java.net.Socket().use { it.connect(java.net.InetSocketAddress(host, port), 5_000) } }.isSuccess
        assertTrue("an address outside this computer was reached", !reaches("1.1.1.1", 443))
        java.net.ServerSocket(0, 1, java.net.InetAddress.getLoopbackAddress()).use { listening ->
            assertTrue("another port on this computer was reached", !reaches("127.0.0.1", listening.localPort))
        }
        // `open` with an option it doesn't know does nothing; here it must not even start.
        assertTrue("the system's `open` could be started", runCatching { ProcessBuilder("/usr/bin/open", "--shinobu-box-check").start().destroy() }.isFailure)
        assertTrue("Tor's port can't be reached", reaches("127.0.0.1", tor))
        println("the box: no name lookup, nothing outside this computer, no other port here, no opening through the system; Tor's port: yes")
    }
}
