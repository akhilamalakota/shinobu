package it.blackout.desktop

import app.shinobu.mesh.Payments
import app.shinobu.mesh.Unlock
import it.shinobu.wallet.Json
import it.shinobu.wallet.WalletCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A move that may still land keeps the next one waiting, against the stand-in core ([FakeWalletCore]). Its note is on
 * disk while the core signs and sends it, and gone once the core says what happened. A note left by a Shinobu that
 * stopped while sending makes new moves wait until the move can't land any more and the chain was read after that.
 * Bringing the wallet back from its 12 words keeps such a note for the same wallet, and drops it for another.
 */
class WalletInFlightTest {
    @Test fun aMoveThatMayStillLandKeepsTheNextOneWaiting() {
        RealEngine.started(); val a = RealEngine.activity
        val fake = FakeWalletCore().apply { registered = true }
        val prefs = a.getSharedPreferences("wallet", 0)
        var noteWhileSending: String? = "confirm never called"
        val coreBefore = WalletCore.standIn
        WalletCore.standIn = { request ->
            @Suppress("UNCHECKED_CAST")
            val call = (Json.read(String(request, Charsets.UTF_8)) as Map<String, Any?>)["call"]
            if (call == "confirm") noteWhileSending = prefs.getString("in_flight", null)
            fake.call(request)
        }
        val chainBefore = Payments.chain; Payments.chain = Payments.Chain.TestOnThisComputer
        val unlockBefore = Unlock.ask; Unlock.ask = { Unlock.Answer.Yes }
        Screen { App(a) }.use { s ->
            s.secrets += fake.words
            fun payPage() { s.tap("Pay"); s.await("the pay page") { s.has("Privately: how much stays hidden") }; s.typeInto(0, fake.friend); s.typeInto(1, "0.1") }
            try {
                WalletTests.forget(a); Payments.retry()
                a.state.sheet = null; a.state.tab = Payments.TAB; s.settle()
                s.await("the first page") { s.has("Switch on the wallet") }
                s.tap("Switch on the wallet")
                s.await("the new wallet's words") { Payments.state is Payments.State.Words && s.has("I wrote them down") }
                s.tap("I wrote them down")
                repeat(3) { s.await("a word asked for") { s.has("Which is word") }; s.tap(fake.words[WalletTests.asked(s)]); s.settle() }
                s.await("the open wallet") { s.has("Private balance") && Payments.balances != null }

                // A payment: noted on disk before the core signs it, the note gone once it is paid
                payPage(); s.tap("Review")
                s.await("the sheet") { s.has("Pay 0.1 SOL?") }; s.tap("Confirm")
                s.await("paid") { s.has("Paid.") && !Payments.moving }
                val note = noteWhileSending!!.split(" ")
                assertEquals("kind, receiver and amount noted while it was sent", listOf("send", fake.friend, "100000000"), note.take(3))
                assertTrue("and when", System.currentTimeMillis() - note[3].toLong() in 0..60_000)
                assertEquals("and whose wallet", fake.address, note[4])
                assertNull("the note gone once the core said it was paid", prefs.getString("in_flight", null))

                // The note can't be written (a folder where the file's new copy goes): nothing is signed, and nothing
                // of the note is left behind to hold up the next move
                val blocker = java.io.File(a.filesDir, "wallet.json.tmp")
                assertTrue("the write blocked", blocker.mkdir())
                try {
                    val confirmed = fake.calls.count { it == "confirm" }
                    payPage(); s.tap("Review")
                    s.await("the sheet") { s.has("Pay 0.1 SOL?") }; s.tap("Confirm")
                    s.await("not sent") { s.has("couldn't note the move") && !Payments.moving }
                    assertEquals("nothing signed", confirmed, fake.calls.count { it == "confirm" })
                    assertNull("no note left in memory", prefs.getString("in_flight", null))
                    assertNull(Payments.inFlight)
                } finally { blocker.delete() }
                s.tap("Review")
                s.await("the sheet again, not a wait") { s.has("Pay 0.1 SOL?") }; s.tap("Confirm")
                s.await("paid") { s.has("Paid.") && !Payments.moving }
                assertNull(prefs.getString("in_flight", null))

                // Shinobu stopped while a payment was being sent: at the next start, new moves wait until it can't land
                Payments.inFlightWait = 10_000
                val sentAt = System.currentTimeMillis()
                prefs.edit().putString("in_flight", "send ${fake.friend} 100000000 $sentAt ${fake.address}").commit()
                val prepared = fake.calls.count { it == "prepare_send" }
                Payments.retry() // what is on disk opens again, as at a start
                s.await("the wait said, once the wallet is open and read") {
                    s.has("Shinobu stopped while a move was being sent") && Payments.balances != null && Payments.inFlight != null
                }
                assertNotNull("a reading before the wait is over leaves the note", prefs.getString("in_flight", null))
                payPage(); s.tap("Review")
                s.await("the new payment refused") { s.has("The last move may still reach the chain.") }
                assertTrue("refused while the wait was on", System.currentTimeMillis() - sentAt < 10_000)
                assertEquals("nothing prepared for it", prepared, fake.calls.count { it == "prepare_send" })
                assertNotNull(Payments.inFlight)
                s.await("the wait over, after a reading", 30_000) { Payments.inFlight == null && !s.has("may still reach the chain") }
                assertTrue("not before it was over", System.currentTimeMillis() - sentAt >= 10_000)
                assertNull("the note gone", prefs.getString("in_flight", null))
                s.tap("Review")
                s.await("the sheet, now") { s.has("Pay 0.1 SOL?") }; s.tap("Confirm")
                s.await("paid") { s.has("Paid.") && !Payments.moving }
                Payments.inFlightWait = 180_000

                // Brought back from the same 12 words: a move of this wallet still waiting for the chain stays, and is checked
                prefs.edit().putString("unsettled", "send same-wallet-signature 100 ${fake.address}").commit()
                var said: String? = "not yet"
                Payments.restore(fake.words.joinToString(" ")) { said = it }
                s.await("the wallet back, its move still waiting for the chain") {
                    said == null && Payments.state is Payments.State.Open && Payments.unsettled != null && s.has("Waiting for the chain")
                }
                assertEquals("send same-wallet-signature 100 ${fake.address}", prefs.getString("unsettled", null))
                s.await("it is checked again") { fake.calls.contains("settled") }
                assertTrue(s.has("Opened from your 12 words. If this isn't"))

                // The same for a move that was being sent
                prefs.edit().remove("unsettled").putString("in_flight", "send ${fake.friend} 100000000 ${System.currentTimeMillis()} ${fake.address}").commit()
                said = "not yet"
                Payments.restore(fake.words.joinToString(" ")) { said = it }
                s.await("the wallet back, still waiting") { said == null && Payments.inFlight != null && Payments.unsettled == null }
                assertNotNull(prefs.getString("in_flight", null))

                // Notes of another wallet go, and the wallet says so
                prefs.edit().putString("unsettled", "send other-wallet-signature 100 ${fake.unregistered}")
                    .putString("in_flight", "send ${fake.friend} 100000000 ${System.currentTimeMillis()} ${fake.unregistered}").commit()
                said = "not yet"
                Payments.restore(fake.words.joinToString(" ")) { said = it }
                s.await("the wallet back, nothing waiting") {
                    said == null && Payments.state is Payments.State.Open && Payments.balances != null && Payments.inFlight == null && Payments.unsettled == null &&
                        s.has("another wallet than the one before")
                }
                assertNull(prefs.getString("unsettled", null)); assertNull(prefs.getString("in_flight", null))
                payPage(); s.tap("Review")
                s.await("the sheet: nothing waits") { s.has("Pay 0.1 SOL?") }; s.tap("Confirm")
                s.await("paid") { s.has("Paid.") && !Payments.moving }
            } finally {
                WalletCore.standIn = coreBefore; Payments.chain = chainBefore; Unlock.ask = unlockBefore
                Payments.inFlightWait = 180_000; Payments.settleEvery = 30
                app.shinobu.mesh.WalletUi.page = null
                WalletTests.forget(a); Payments.retry()
                a.state.tab = 1; a.state.everyone = false; a.state.sheet = null
            }
        }
    }
}
