package it.blackout.desktop

import app.shinobu.mesh.Payments
import app.shinobu.mesh.Unlock
import it.shinobu.wallet.Wallet
import it.shinobu.wallet.WalletCore
import it.shinobu.wallet.WalletRoute
import it.shinobu.wallet.WalletSettings
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.net.HttpURLConnection
import java.net.URL

/**
 * The wallet with the real wallet core, against the test chain on this computer, used through the screens: switched on,
 * its words checked, test SOL from the chain's own faucet, listed so others can pay it privately (a real transaction on
 * the test chain), and opened again from what is on disk. Test money only; nothing leaves this computer.
 *
 * Opt-in: it runs only with DARKPROOF_WALLET_LIB (a wallet core built for tests, with JNI) and DARKPROOF_WALLET_CHAIN=local,
 * while the test chain runs (Shinobu-wallet-core/tools/desktop-wallet-test.sh sets all of it up, inside a closed box).
 */
class WalletRealChainTest {
    @Test fun theRealCoreOnTheTestChain() {
        assumeTrue("needs DARKPROOF_WALLET_LIB and DARKPROOF_WALLET_CHAIN=local, and the test chain",
            !System.getenv("DARKPROOF_WALLET_LIB").isNullOrBlank() && System.getenv("DARKPROOF_WALLET_CHAIN") == "local")
        RealEngine.started(); val a = RealEngine.activity
        val chainBefore = Payments.chain; Payments.chain = Payments.Chain.TestOnThisComputer
        val standInBefore = WalletCore.standIn; WalletCore.standIn = null
        val unlockAtStart = Unlock.ask; Unlock.ask = { Unlock.Answer.Yes } // the computer's check, answered by the test
        Screen { App(a) }.use { s ->
            try {
                WalletTests.forget(a); Payments.retry()
                a.state.sheet = null; a.state.tab = Payments.TAB; s.settle()
                s.await("the first page") { s.has("Switch on the wallet") }
                s.tap("Switch on the wallet")
                s.await("the new wallet's words", 30_000) { Payments.state is Payments.State.Words && s.has("I wrote them down") }
                val words = (Payments.state as Payments.State.Words).words
                s.secrets += words // test words, worth nothing; still never in a picture or a failure message
                assertTrue("12 words from the real core", words.size == 12)
                s.tap("I wrote them down")
                repeat(3) { s.await("a word asked for") { s.has("Which is word") }; s.tap(words[WalletTests.asked(s)]); s.settle() }

                s.await("the open wallet", 30_000) { Payments.state is Payments.State.Open && s.has("Private balance") }
                val address = (Payments.state as Payments.State.Open).address
                s.await("the first reading of the chain", 30_000) { s.has("Public: 0 SOL") && s.has("Let others pay me privately") }
                airdrop(address, 2_000_000_000)
                s.await("the test SOL", 30_000) { if (!Payments.reading) Payments.refresh(); s.has("Public: 2 SOL") }
                s.png("build/wallet/real-1-wallet.png")

                // Listing the wallet: a real transaction on the test chain, signed only after Confirm
                s.tap("Let others pay me privately")
                s.await("what listing means", 30_000) { s.has("List your wallet?") }
                val cost = Payments.pending!!.publicCostLamports
                assertTrue("the full cost was worked out before signing: $cost", cost != null && cost > 5_000uL)
                s.tap("Confirm")
                s.await("the wallet listed on the chain", 60_000) { s.has("Others can pay you privately") }
                s.await("the balance after listing", 30_000) { if (!Payments.reading) Payments.refresh(); Payments.balances?.publicLamports == 2_000_000_000uL - cost!! }
                s.png("build/wallet/real-2-listed.png")

                // Move in 1 SOL, then pay a second real wallet privately (a real proof, made in the desktop app), then move
                // out to that wallet's public address: each checked on the chain from the second wallet's side.
                s.tap("Move in"); s.typeInto(0, "1"); s.tap("Review")
                s.await("what moving in means", 30_000) { s.has("Move 1 SOL in?") }
                s.tap("Confirm")
                s.await("moved in", 60_000) { s.has("Moved into your private balance.") && Payments.balances?.privateLamports == 1_000_000_000uL }

                val friend = friendWallet()
                try {
                    s.tap("Pay"); s.typeInto(0, friend.address); s.typeInto(1, "0.3"); s.tap("Review")
                    s.await("the payment prepared, with its proof", 60_000) { s.has("Pay 0.3 SOL?") }
                    s.settle(); s.png("build/wallet/real-3-confirm-pay.png")
                    s.tap("Confirm")
                    s.await("paid", 60_000) { s.has("Paid.") && Payments.balances?.privateLamports == 700_000_000uL }
                    assertTrue("the friend got it, privately", friend.balances().privateLamports == 300_000_000uL)

                    val friendPublic = friend.balances().publicLamports
                    s.tap("Move out"); s.typeInto(0, friend.address); s.typeInto(1, "0.1"); s.tap("Review")
                    s.await("the move out prepared", 60_000) { s.has("Move 0.1 SOL out?") }
                    s.tap("Confirm")
                    s.await("moved out", 60_000) { s.has("Moved out.") && Payments.balances?.privateLamports == 600_000_000uL }
                    assertTrue("the friend's public balance got it, in public", friend.balances().publicLamports == friendPublic + 100_000_000uL)
                    s.png("build/wallet/real-4-after-moves.png")
                } finally { friend.close() }

                // The words again, after the computer's check (answered here by the test): the same as when they were made.
                // Then the wallet erased, and brought back from them: the same address, and its private balance with it.
                val unlockBefore = Unlock.ask; Unlock.ask = { Unlock.Answer.Yes }
                try {
                    s.wheel("Receive", 40); s.tap("Show the 12 words")
                    s.await("the words again", 30_000) { s.has("They hide again in two minutes") && s.has(words[11]) }
                    assertEquals("the same words, in the same order", words, Payments.shownWords)
                    s.tap("Hide them")
                } finally { Unlock.ask = unlockBefore }
                s.await("the wallet page") { s.has("Private balance") && !s.has("They hide again") }
                s.wheel("Receive", 40); s.tap("Erase this wallet"); s.hold("Hold to erase", 1_600)
                s.await("the wallet erased", 30_000) { Payments.state is Payments.State.Off && s.has("I have 12 words") }
                s.tap("I have 12 words"); s.typeInto(0, words.joinToString(" ")); s.tap("Open my wallet")
                s.await("the wallet back from its words", 60_000) {
                    Payments.state is Payments.State.Open && s.has(address) && Payments.balances?.privateLamports == 600_000_000uL
                }

                // The same wallet again from what is on disk, as after a restart
                Payments.retry()
                s.await("the wallet opened again from disk", 30_000) { Payments.state is Payments.State.Open && s.has("Others can pay you privately") && s.has(address) }
            } finally {
                Payments.chain = chainBefore; WalletCore.standIn = standInBefore; Unlock.ask = unlockAtStart
                WalletTests.forget(a); Payments.retry()
                a.state.tab = 1; a.state.everyone = false; a.state.sheet = null
                app.shinobu.mesh.WalletUi.page = null; app.shinobu.mesh.WalletUi.erasing = false
            }
        }
    }

    /** A second wallet on the test chain, made here with the real core, funded and listed so it can be paid privately. */
    private fun friendWallet(): Wallet {
        val fresh = WalletCore.newPhrase()
        val key = ByteArray(32).also { java.security.SecureRandom().nextBytes(it) }
        val keys = java.nio.file.Files.createTempDirectory("friend-keys").toFile()
        val w = Wallet(WalletCore.seal(fresh.entropy, key), key, WalletSettings("http://127.0.0.1:8899", "http://127.0.0.1:8784", keys.path), WalletRoute.LocalTest)
        airdrop(w.address, 1_000_000_000)
        for (i in 0 until 100) { if (w.balances().publicLamports >= 1_000_000_000uL) break; Thread.sleep(200) }
        w.confirm(w.prepareRegister()!!)
        return w
    }

    /** Test SOL from the test chain's own faucet, straight to this computer's chain. */
    private fun airdrop(address: String, lamports: Long) {
        val c = URL("http://127.0.0.1:8899").openConnection() as HttpURLConnection
        c.requestMethod = "POST"; c.doOutput = true; c.setRequestProperty("content-type", "application/json")
        c.outputStream.use { it.write("""{"jsonrpc":"2.0","id":1,"method":"requestAirdrop","params":["$address",$lamports]}""".toByteArray()) }
        val answer = c.inputStream.readBytes().decodeToString()
        assertTrue(answer, answer.contains("\"result\""))
    }
}
