package it.blackout.desktop

import app.shinobu.mesh.Payments
import app.shinobu.mesh.Unlock
import app.shinobu.mesh.Vault
import it.shinobu.wallet.WalletCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * The wallet used the way a person uses it, by a script ([Screen]), against a stand-in for the wallet core
 * ([FakeWalletCore]): switched on from Settings, its words written down and checked, then the wallet itself, and listing
 * it so others can pay it privately. Then the other way in: a wallet brought back from its 12 words, with a typing
 * mistake first. Pictures along the way are left in build/wallet/ for a look; the words in them are a published test
 * phrase.
 */
class WalletScriptTest {
    @Test fun aPersonSwitchesTheWalletOnAndBringsItBack() {
        RealEngine.started(); val a = RealEngine.activity
        val fake = FakeWalletCore()
        val coreBefore = WalletCore.standIn; WalletCore.standIn = fake::call
        val chainBefore = Payments.chain; Payments.chain = Payments.Chain.TestOnThisComputer
        val unlockBefore = Unlock.ask
        Screen { App(a) }.use { s ->
            s.secrets += fake.words
            try {
                a.state.tab = 1; a.state.everyone = false; a.state.sheet = null; s.settle()
                assertFalse("no wallet in the sidebar before it is switched on", s.says("Wallet"))

                // Settings > Payments: what the wallet is, before anything is made
                s.tap("Settings"); s.tap("Payments")
                assertTrue(s.has("Pay the people you talk to") && s.has("Who pays whom, and when") && s.has("Test money on this computer only"))
                s.png("build/wallet/1-settings-payments.png")
                s.tap("Switch on the wallet")

                // The 12 words, then three of them asked for
                s.await("the new wallet's words") { s.has("Your 12 words") && s.has(fake.words[11]) }
                assertTrue("the wallet's section is in the sidebar now", s.says("Wallet"))
                s.png("build/wallet/2-words.png")
                s.tap("I wrote them down")
                s.await("the first word asked for") { s.has("Which is word") }
                s.png("build/wallet/3-which-word.png")
                // A wrong word first: said, and nothing moves on
                val first = WalletTests.asked(s)
                s.tap(fake.words[(first + 1) % 12]); assertTrue(s.has("That's not word ${first + 1}"))
                repeat(3) {
                    val n = WalletTests.asked(s)
                    s.tap(fake.words[n])
                    s.settle()
                }

                // The wallet: balances, its address, and the history
                s.await("the open wallet") { s.has("Private balance") && s.has("0.75") && s.has("Moved in") }
                assertTrue(s.has(fake.address) && s.has("Public: 1.5 SOL") && s.has("Up to date, test chain on this computer"))
                s.png("build/wallet/4-wallet.png")

                // The wallet's own row in the sidebar opens it again from another page
                a.state.tab = 1; s.settle(); s.tap("Wallet")
                s.await("the wallet from its sidebar row") { s.has("Private balance") }

                // Listing it, so others can pay privately: said in full first, with everything it costs, signed only after
                // Confirm. The chain is slow: the outcome stays unknown, and nothing new starts until it settles.
                fake.slowChain = true; Payments.settleEvery = 1
                s.tap("Let others pay me privately")
                s.await("what listing the wallet means") { s.has("List your wallet?") && s.has("Anyone can see") }
                assertTrue(s.has("0.00159188 SOL: the network fee, and storage for the listing on the chain."))
                assertFalse(fake.calls.contains("confirm"))
                s.png("build/wallet/5-confirm-listing.png")
                s.tap("Confirm")
                s.await("the move kept while the chain is slow") { s.has("Waiting for the chain") && s.has("Shinobu checks it every half minute") }
                s.png("build/wallet/6-waiting-for-the-chain.png")
                s.await("the listing settled", 20_000) { s.has("Done. Others can now pay you privately.") && s.has("Others can pay you privately") && !s.has("Waiting for the chain") }
                assertEquals("one listing sent, checked until it settled", 1, fake.calls.count { it == "confirm" })
                s.png("build/wallet/7-listed.png")

                // Move in: from the public balance, said in full with its cost
                s.tap("Move in"); s.await("the move-in page") { s.has("From your public balance into your private one") }
                s.typeInto(0, "0.2"); s.tap("Review")
                s.await("what moving in means") { s.has("Move 0.2 SOL in?") && s.has("0.200005 SOL: the amount and the network fee.") }
                s.png("build/wallet/8-confirm-move-in.png")
                s.tap("Confirm")
                s.await("moved in") { s.has("Moved into your private balance.") && s.has("0.95") }

                // Pay: mistakes first, said before anything is prepared or by the core, then a private payment
                s.tap("Pay"); s.await("the pay page") { s.has("Privately: how much stays hidden") }
                s.typeInto(0, "not an address"); assertTrue(s.has("That isn't a Solana address."))
                s.typeInto(0, fake.unregistered); s.typeInto(1, "0.1"); s.tap("Review")
                s.await("a receiver without a private wallet refused") { s.has("That address can't receive private payments yet.") }
                assertFalse("nothing was prepared for it", Payments.pending != null)
                s.typeInto(0, fake.friend)
                assertFalse("the refusal of the other address is gone once it changes", s.has("can't receive private payments"))
                s.typeInto(1, "1,5"); assertTrue(s.has("Use a point for decimals"))
                s.typeInto(1, "5"); assertTrue(s.has("More than is available."))
                s.typeInto(1, "0.3")
                assertTrue("the address to compare, whole, besides the field", s.has("Check every letter") && s.texts().count { it == fake.friend } >= 2)

                // A slow proof, and the person goes Back meanwhile: the payment is dropped, its sheet never opens
                fake.prepareDelayMs = 1_500
                s.tap("Review"); s.settle(); s.tap("Back")
                Thread.sleep(2_500); s.settle(500)
                assertFalse("no sheet for a payment left behind", s.has("Pay 0.3 SOL?"))
                s.await("the dropped payment cancelled") { fake.calls.contains("cancel") && !Payments.moving }
                fake.prepareDelayMs = 0
                s.tap("Pay"); s.typeInto(0, fake.friend); s.typeInto(1, "0.3")
                s.png("build/wallet/9-pay.png")
                s.tap("Review")
                s.await("what the payment means") { s.has("Pay 0.3 SOL?") && s.has("Privately: the amount stays hidden.") && s.has("0.00001 SOL, network fee included.") }
                s.png("build/wallet/10-confirm-pay.png")

                // Money leaves only after the computer's own check. Refused, not available here, or left behind with
                // Back while it is open: nothing moves, and the form stays filled in.
                val paidBefore = fake.confirmed.size
                fun cancels() = fake.calls.count { it == "cancel" }
                var cancelled = cancels()
                Unlock.ask = { Unlock.Answer.No }
                s.tap("Confirm")
                s.await("refused by the check") { s.has("Not sent: the computer's check wasn't passed. Nothing moved.") }
                s.await("the refused payment cancelled in the core") { cancels() == cancelled + 1 }; cancelled = cancels()
                Unlock.ask = { Unlock.Answer.Unavailable }
                s.tap("Review"); s.await("the sheet again") { s.has("Pay 0.3 SOL?") }; s.tap("Confirm")
                s.await("no check on this computer") { s.has("doesn't send money from it") }
                s.await("that payment cancelled in the core") { cancels() == cancelled + 1 }; cancelled = cancels()
                val open = java.util.concurrent.CountDownLatch(1); val prompt = java.util.concurrent.atomic.AtomicReference("")
                Unlock.ask = { reason -> prompt.set(reason); open.await(); Unlock.Answer.Yes }
                s.tap("Review"); s.await("the sheet again") { s.has("Pay 0.3 SOL?") }; s.tap("Confirm")
                s.await("waiting for the check") { s.has("Waiting for the computer's check") && s.has("Waiting for your check…") }
                assertTrue("the prompt names the amount and where it goes: ${prompt.get()}", prompt.get().contains("pay 0.3 SOL privately to 7xKX…gAsU"))
                s.tap("Back"); open.countDown()
                s.await("the payment left behind, cancelled") { !Payments.moving && !Payments.checking && cancels() == cancelled + 1 }
                assertEquals("nothing paid", paidBefore, fake.confirmed.size)
                assertEquals("still 0.95 private", 950_000_000uL, Payments.balances?.privateLamports)

                // With a yes, it is paid
                Unlock.ask = { Unlock.Answer.Yes }
                s.tap("Pay"); s.typeInto(0, fake.friend); s.typeInto(1, "0.3"); s.tap("Review")
                s.await("the sheet again") { s.has("Pay 0.3 SOL?") }
                s.tap("Confirm")
                s.await("paid") { s.has("Paid.") && s.has("0.65") }
                assertEquals("paid to the friend", "send" to fake.friend, fake.confirmed.last())

                // Move out, to this wallet's own public balance: in public, said so; refused without a yes, then with one
                s.tap("Move out"); s.tap("To this wallet's public balance"); s.typeInto(1, "0.15"); s.tap("Review")
                s.await("what moving out means") { s.has("Move 0.15 SOL out?") && s.has("In public: anyone can see the amount and the address.") }
                val movedBefore = fake.confirmed.size
                Unlock.ask = { Unlock.Answer.No }
                s.tap("Confirm")
                s.await("moving out refused by the check") { s.has("Not sent: the computer's check wasn't passed. Nothing moved.") }
                assertEquals("nothing moved out", movedBefore, fake.confirmed.size)
                Unlock.ask = { Unlock.Answer.Yes }
                s.tap("Review"); s.await("the sheet again") { s.has("Move 0.15 SOL out?") }
                s.tap("Confirm")
                s.await("moved out") { s.has("Moved out.") && Payments.balances?.privateLamports == 500_000_000uL }

                assertEquals("moved out to this wallet's own public balance", "withdraw" to fake.address, fake.confirmed.last())
                // A payment the chain is slow to confirm: back to the wallet's page, which says it is waiting; then paid, once
                val sendsBefore = fake.confirmed.count { it == ("send" to fake.friend) }
                fake.slowChain = true
                s.tap("Pay"); s.typeInto(0, fake.friend); s.typeInto(1, "0.1"); s.tap("Review")
                s.await("the sheet") { s.has("Pay 0.1 SOL?") }; s.tap("Confirm")
                s.await("the wallet's page, waiting for the chain") { s.has("Waiting for the chain") && s.has("Private balance") && !s.has("Check every letter") }
                s.await("paid, once the chain says so", 20_000) { s.has("Paid.") && !s.has("Waiting for the chain") && Payments.balances?.privateLamports == 400_000_000uL }
                assertEquals("paid once", sendsBefore + 1, fake.confirmed.count { it == ("send" to fake.friend) })
                s.png("build/wallet/11-after-moves.png")

                // The words again: not without the computer's own check, shown after it, hidden again
                Unlock.ask = { Unlock.Answer.No }
                s.wheel("Receive", 40); s.tap("Show the 12 words")
                s.await("words refused") { s.has("Not shown: the computer's check wasn't passed.") }
                assertFalse(s.has(fake.words[11])); s.tap("Back")
                Unlock.ask = { Unlock.Answer.Unavailable }
                s.wheel("Receive", 40); s.tap("Show the 12 words")
                s.await("no check on this computer") { s.has("can't be used by Shinobu here, so the words aren't shown") }
                assertFalse(s.has(fake.words[11])); s.tap("Back")
                // A check left open while the page is closed and opened again: the new page doesn't wait for ever
                val held = java.util.concurrent.CountDownLatch(1); var calls = 0
                Unlock.ask = { if (calls++ == 0) { held.await(); Unlock.Answer.Yes } else Unlock.Answer.Yes }
                s.wheel("Receive", 40); s.tap("Show the 12 words")
                s.await("the check open") { s.has("Waiting for the computer's check") }
                s.tap("Back"); s.wheel("Receive", 40); s.tap("Show the 12 words")
                held.countDown()
                s.await("the words, after the check that was left open ended") { s.has(fake.words[11]) && s.has("They hide again in two minutes") }
                s.tap("Hide them"); s.await("hidden") { !s.has(fake.words[11]) }
                Unlock.ask = { Unlock.Answer.Yes }
                s.wheel("Receive", 40); s.tap("Show the 12 words")
                s.await("the words again") { s.has(fake.words[11]) && s.has("They hide again in two minutes") }
                s.png("build/wallet/13-words-again.png")
                s.tap("Hide them")
                s.await("the words hidden again") { !s.has(fake.words[11]) && s.has("Private balance") }

                // High-risk mode hides the wallet: no row in the sidebar, no line in Settings, and its page closes
                a.state.highRisk = true; s.settle()
                assertFalse("no wallet in high-risk mode", s.says("Wallet") || s.has("Private balance"))
                a.state.highRisk = false; s.settle()

                // A wallet this computer can't open (its key is gone): the 12 words bring it back, with a mistake first
                Vault.put(a, "wallet.device", null); a.getSharedPreferences("vault", 0).edit().commit()
                a.state.tab = Payments.TAB; Payments.retry()
                s.await("the wallet that can't be opened") { s.has("can't open the wallet's key") }
                s.tap("I have 12 words")
                s.await("the words page, saying it replaces the wallet here") { s.has("These words replace it here") }
                s.typeInto(0, fake.words.take(11).joinToString(" ") + " xx")
                s.tap("Open my wallet")
                s.await("the mistake said") { s.has("Word 12 is not one of the words") }
                s.png("build/wallet/12-restore-mistake.png")
                s.typeInto(0, fake.words.joinToString(" "))
                s.tap("Open my wallet")
                s.await("the wallet back") { s.has("Private balance") && s.has(fake.address) && s.has("Opened from your 12 words") }
                assertTrue("a wallet brought back is not asked for its words again", !s.has("Which is word"))

                // Erase everything says that the wallet goes too
                s.tap("Settings"); s.wheel("Help and privacy", 40); s.tap("Erase everything")
                s.await("the erase screen") { s.has("A wallet on this computer goes too: only its 12 words bring its money back.") }
                s.tap("Cancel"); a.state.sheet = null; a.state.tab = Payments.TAB; s.settle()

                // Erase this wallet: held, as Erase everything is; the groups stay
                s.wheel("Receive", 40); s.tap("Erase this wallet")
                s.await("the erase-wallet screen") { s.has("Without them it is lost for good.") && s.has("Last read, it held") }
                s.png("build/wallet/14-erase-wallet.png")
                s.hold("Hold to erase", 1_600)
                s.await("the wallet erased, the first page again") { s.has("Pay the people you talk to") && s.texts().count { it == "Wallet" } == 1 }
                assertFalse("the sealed words are gone", java.io.File(a.filesDir, "wallet").exists())
                assertTrue("the device key is gone", Vault.get(a, "wallet.device") == null)
                assertTrue("the groups stay", app.shinobu.mesh.Groups.current(a) != null)
            } finally {
                WalletCore.standIn = coreBefore; Payments.chain = chainBefore; Payments.settleEvery = 30; a.state.highRisk = false
                app.shinobu.mesh.WalletUi.page = null; app.shinobu.mesh.WalletUi.erasing = false; Unlock.ask = unlockBefore
                WalletTests.forget(a); Payments.retry()
                a.state.tab = 1; a.state.everyone = false; a.state.sheet = null
            }
        }
    }
}

/** What both wallet tests need. */
internal object WalletTests {
    /** The position of the word asked for, from "Which is word N?" (0 is the first). */
    fun asked(s: Screen): Int =
        s.texts().firstNotNullOf { Regex("Which is word (\\d+)\\?").find(it)?.groupValues?.get(1)?.toInt() } - 1

    /** The wallet's files, key and settings go: this computer has no wallet again. */
    fun forget(a: app.shinobu.mesh.MainActivity) {
        File(a.filesDir, "wallet").deleteRecursively()
        Vault.put(a, "wallet.device", null)
        a.getSharedPreferences("wallet", 0).edit().clear().commit()
        assertEquals(false, File(a.filesDir, "wallet/wallet.dpw").exists())
    }
}
