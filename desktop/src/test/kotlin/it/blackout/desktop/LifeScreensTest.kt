package it.blackout.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asSkiaBitmap
import androidx.compose.ui.graphics.drawscope.CanvasDrawScope
import androidx.compose.ui.graphics.toComposeImageBitmap
import androidx.compose.ui.hapticfeedback.HapticFeedback
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.font.createFontFamilyResolver
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import app.shinobu.mesh.AsciiBackground
import app.shinobu.mesh.BgDensity
import app.shinobu.mesh.BgKey
import app.shinobu.mesh.BgPalette
import app.shinobu.mesh.BgPart
import app.shinobu.mesh.BgPlan
import app.shinobu.mesh.BgStyle
import app.shinobu.mesh.CheckIn
import app.shinobu.mesh.MeshEngine
import app.shinobu.mesh.Message
import app.shinobu.mesh.Motion
import app.shinobu.mesh.NetworkGlobe
import app.shinobu.mesh.Payments
import app.shinobu.mesh.SPIN_MS
import app.shinobu.mesh.Theme
import app.shinobu.mesh.Vouch
import app.shinobu.mesh.WalletUi
import app.shinobu.mesh.drawTexture
import app.shinobu.mesh.globeCaption
import app.shinobu.mesh.groupNeedsHelp
import app.shinobu.mesh.helpNow
import app.shinobu.mesh.NewMessages
import app.shinobu.mesh.newArrival
import app.shinobu.mesh.othersMessages
import app.shinobu.mesh.someoneNeedsHelp
import it.shinobu.wallet.WalletCore
import org.jetbrains.skia.EncodedImageFormat
import org.jetbrains.skia.Image
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.File
import kotlin.math.pow

/**
 * The app's lively parts, drawn and checked: the background's green ripple when a message from someone else in the group
 * arrives and its red tint while someone needs help (by the app's own rule), the wallet card that flips over to its QR
 * code, and the network globe. Pictures are left in build/life/ for a look (the wallet's words in them are a published
 * test phrase).
 */
class LifeScreensTest {
    private val out = "build/life"
    private var calmBefore = false

    @Before fun still() { calmBefore = Motion.calm; Motion.calm = false; AsciiBackground.quiet() }
    @After fun quiet() { Motion.calm = calmBefore; AsciiBackground.quiet() }

    // MARK: - Who needs help, by the app's own rule

    private val now = 1_800_000_000_000L
    private fun msg(id: String, sender: String, text: String, ago: Long, group: String? = "g", public: Boolean = false) =
        Message(id, now - ago, sender, sender.replaceFirstChar { it.uppercase() }, text, public = public, group = group)
    private val help = CheckIn.HELP.text(null)
    private val safe = CheckIn.SAFE.text(null)
    private val min = 60_000L

    @Test fun someoneNeedsHelpByTheAppsOwnRule() {
        val me = MeshEngine.deviceId
        fun needs(vararg m: Message) = someoneNeedsHelp(m.toList(), "g", now, me)
        assertFalse("no messages, no help", needs())
        assertFalse("no group, no help", someoneNeedsHelp(listOf(msg("1", "bob", help, min)), null, now, me))
        // Their latest check-in wins, in whatever order the messages come
        assertTrue("safe, then help", needs(msg("1", "bob", safe, 30 * min), msg("2", "bob", help, 10 * min)))
        assertFalse("help, then safe", needs(msg("1", "bob", help, 30 * min), msg("2", "bob", safe, 10 * min)))
        assertFalse("help, then safe, listed the other way round", needs(msg("2", "bob", safe, 10 * min), msg("1", "bob", help, 30 * min)))
        assertTrue("another person's help still counts", needs(msg("1", "bob", help, 30 * min), msg("2", "bob", safe, 10 * min), msg("3", "carol", help, 5 * min)))
        // This device's own check-in is left out: the person who asked doesn't get the red
        assertFalse("my own help", needs(msg("1", me, help, min)))
        assertFalse("and the People rule agrees", groupNeedsHelp(listOf(msg("1", me, help, min)), "g"))
        // Two hours
        assertTrue("help exactly two hours ago", needs(msg("1", "bob", help, AsciiBackground.HELP_MS)))
        assertFalse("help two hours and a moment ago", needs(msg("1", "bob", help, AsciiBackground.HELP_MS + 1)))
        assertTrue("which People still shows: the background only leaves it out", groupNeedsHelp(listOf(msg("1", "bob", help, AsciiBackground.HELP_MS + 1)), "g"))
        // Only the group on screen, never Public or the Wi-Fi board
        assertFalse("another group", needs(msg("1", "bob", help, min, group = "other")))
        assertFalse("Public", needs(msg("1", "bob", help, min, group = null, public = true)))
        assertFalse("the Wi-Fi board", needs(msg("1", "web-4f2a", help, min)))
        // A report counts, as People shows it ("Needs help, reported by Carol"), and its latest wins
        val grandmaHelp = Vouch("Grandma", CheckIn.HELP).text; val grandmaSafe = Vouch("Grandma", CheckIn.SAFE).text
        assertTrue("a report", needs(msg("1", "carol", grandmaHelp, 20 * min)))
        assertTrue("the People rule agrees", groupNeedsHelp(listOf(msg("1", "carol", grandmaHelp, 20 * min)), "g"))
        assertFalse("a later report says safe", needs(msg("1", "carol", grandmaHelp, 20 * min), msg("2", "dan", grandmaSafe, 5 * min)))
        // Each help by who and which check-in, with when it was sent: the background looks again when the oldest runs out
        assertEquals(mapOf("bob@${now - 30 * min}" to now - 30 * min), helpNow(listOf(msg("1", "bob", help, 30 * min)), "g", now, me))
    }

    @Test fun aHelpPulsesOnceThenStaysStill() {
        AsciiBackground.helpIs(listOf("bob@1"), now = 100)
        assertTrue(AsciiBackground.help); assertEquals("a new help pulses", 100L, AsciiBackground.helpAt)
        AsciiBackground.helpIs(listOf("bob@1"), now = 200); assertEquals("the same one does not again", 100L, AsciiBackground.helpAt)
        AsciiBackground.helpIs(emptyList(), now = 300); assertFalse("no one needs help: no red", AsciiBackground.help)
        AsciiBackground.helpIs(listOf("bob@1"), now = 400); assertEquals("a screen that comes back does not pulse again", 100L, AsciiBackground.helpAt)
        AsciiBackground.helpIs(listOf("bob@1", "carol@2"), now = 500); assertEquals("a second person asking does", 500L, AsciiBackground.helpAt)
    }

    // MARK: - The ripple: only someone else's new message in the group on screen

    @Test fun theRippleIsForSomeoneElsesNewMessageInTheGroup() {
        val me = "me-device"
        val start = listOf(msg("1", "bob", "Hi", 20 * min), msg("2", me, "Hello", 10 * min))
        fun after(vararg added: Message) = newArrival(othersMessages(start, "g", me), othersMessages(start + added, "g", me))
        assertFalse("not at the first look", newArrival(null, othersMessages(start, "g", me)))
        assertFalse("nothing new", after())
        assertTrue("Bob writes", after(msg("3", "bob", "On my way", 0)))
        assertTrue("Bob's message written earlier, carried late by another phone", after(msg("3", "bob", "Written before yours", 15 * min)))
        assertFalse("my own message", after(msg("3", me, "Me again", 0)))
        assertFalse("a stranger on Public", after(msg("3", "stranger", "Anyone here?", 0, group = null, public = true)))
        assertFalse("another group", after(msg("3", "bob", "Elsewhere", 0, group = "other")))
        assertFalse("the Wi-Fi board", after(msg("3", "web-4f2a", "Board post", 0)))
        // The window (or the phone) opens before the engine has read the store: the stored messages are no arrival
        val stored = othersMessages(start, "g", me)
        val look = NewMessages()
        assertFalse("before the store is read", look.look(emptySet(), loaded = false, moderated = 0))
        assertFalse("the stored messages come in", look.look(stored, loaded = true, moderated = 0))
        assertTrue("then Bob writes", look.look(stored + "3", loaded = true, moderated = 0))
        // Someone unblocked: their old messages come back, they don't arrive
        assertFalse("an unblock", look.look(stored + "3" + "dan-old", loaded = true, moderated = 1))
        assertTrue("a new one after it", look.look(stored + "3" + "dan-old" + "4", loaded = true, moderated = 1))
        // At most one every three seconds
        val t = 5_000_000_000L
        assertTrue(AsciiBackground.ripple(t)); assertFalse("a second right after", AsciiBackground.ripple(t + 1_000_000_000L))
        assertTrue("three seconds on", AsciiBackground.ripple(t + AsciiBackground.RIPPLE_GAP_MS * 1_000_000))
    }

    // MARK: - Writing stays readable over every lit layer

    private fun lin(c: Float) = if (c <= 0.04045f) c / 12.92f else ((c + 0.055f) / 1.055f).pow(2.4f)
    private fun lum(p: Int) = 0.2126 * lin((p shr 16 and 255) / 255f) + 0.7152 * lin((p shr 8 and 255) / 255f) + 0.0722 * lin((p and 255) / 255f)
    private fun differing(a: IntArray, b: IntArray) = a.indices.count { i ->
        val x = a[i]; val y = b[i]
        kotlin.math.abs((x shr 16 and 255) - (y shr 16 and 255)) > 6 || kotlin.math.abs((x shr 8 and 255) - (y shr 8 and 255)) > 6 || kotlin.math.abs((x and 255) - (y and 255)) > 6
    }
    private fun redness(a: IntArray) = a.sumOf { ((it shr 16 and 255) - (it shr 8 and 255)).coerceAtLeast(0).toLong() }
    private fun ImageBitmap.pixels() = IntArray(width * height).also { readPixels(it) }
    private fun ImageBitmap.save(file: String) = File(file).apply { parentFile.mkdirs(); writeBytes(Image.makeFromBitmap(asSkiaBitmap()).encodeToData(EncodedImageFormat.PNG)!!.bytes) }

    @Test fun theLitLayersKeepWritingReadable() {
        val measurer = TextMeasurer(createFontFamilyResolver(), Density(1f), LayoutDirection.Ltr, 0)
        val w = 1200; val h = 760
        val whole = listOf(BgPart(0f, w.toFloat(), 1f))
        for (p in BgPalette.entries) for (strength in listOf(100, AsciiBackground.MIN_STRENGTH, 60)) {
            val style = BgStyle(palette = p, strength = strength, density = BgDensity.Fine)
            val img = BgPlan(BgKey(w, h, 1f, style.glyphs, style.density, style.palette, style.source, true, 0.25f, 1f), measurer).draw(0f, null)
            fun frame(ripple: Float = -1f, pulse: Float = 0f, pointer: Offset? = null, parts: List<BgPart> = whole) = ImageBitmap(w, h).also { o ->
                CanvasDrawScope().draw(Density(1f), LayoutDirection.Ltr, Canvas(o), Size(w.toFloat(), h.toFloat())) {
                    drawRect(Color.Black); drawTexture(img, style, parts, ripple, pulse, pointer)
                }
            }
            val still = frame().pixels()
            val middle = Offset(w / 2f, h / 2f)
            // The pointer at the middle, the ripple early, the pulse at its peak; each, and all three at once
            for ((what, lit) in listOf("the mouse's glow" to frame(pointer = middle), "the ripple" to frame(ripple = 0.1f), "the help pulse" to frame(pulse = 0.8f),
                "all three" to frame(0.1f, 0.8f, middle))) {
                val px = lit.pixels()
                val worst = 1.05 / (px.maxOf(::lum) + 0.05)
                assertTrue("$p at $strength%, $what: white on the brightest dot is ${"%.2f".format(worst)}:1", worst >= AsciiBackground.MIN_CONTRAST)
                assertTrue("$p at $strength%, $what: it shows", differing(still, px) > 500)
                if (p == BgPalette.Grey && strength == 100 && what == "all three") {
                    lit.save("$out/0-lit-layers-grey-100.png")
                    println("life: grey at 100%, all three lit: white ${"%.2f".format(worst)}:1 on the brightest dot")
                }
            }
            // The desktop's bands: none of it behind the rail (share 0), a quarter behind the sidebar
            val banded = frame(0.1f, 0.8f, Offset(150f, h / 2f), listOf(BgPart(0f, 200f, 0f), BgPart(200f, 400f, 0.25f), BgPart(400f, w.toFloat(), 1f))).pixels()
            assertTrue("$p at $strength%: nothing behind the rail", (0 until h).all { y -> (0 until 200).all { x -> banded[y * w + x] and 0xFFFFFF == 0 } })
            val side = (0 until h).maxOf { y -> (200 until 400).maxOf { x -> lum(banded[y * w + x]) } }
            val chat = (0 until h).maxOf { y -> (400 until w).maxOf { x -> lum(banded[y * w + x]) } }
            assertTrue("$p at $strength%: the sidebar stays fainter than the chat", side < chat)
        }
    }

    // MARK: - On the screen

    /** A window of the app whose texture is drawn: not one left from an earlier window. */
    private fun texturedApp(a: app.shinobu.mesh.MainActivity): Screen {
        AsciiBackground.measured(0.0, IntSize.Zero, AsciiBackground.style)
        return Screen { App(a) }.apply { await("the texture") { AsciiBackground.lastSize == IntSize(2040, 1290) }; settle(200) }
    }
    private fun pixels(png: ByteArray) = Image.makeFromEncoded(png).toComposeImageBitmap().pixels()

    /**
     * Pixels that differ in the chat pane's background only, under the first messages and above the box to write in:
     * what the life effects draw on. The messages are left out, since their status lines ("Waiting for a phone or
     * internet", "Sent") change while the shared engine works for other tests.
     */
    private fun onBackdrop(a: IntArray, b: IntArray, w: Int = 2040): Int = a.indices.count { i ->
        val x = i % w; val y = i / w
        x in 520 until 1360 && y in 340 until 1150 && run {
            val p = a[i]; val q = b[i]
            kotlin.math.abs((p shr 16 and 255) - (q shr 16 and 255)) > 6 || kotlin.math.abs((p shr 8 and 255) - (q shr 8 and 255)) > 6 || kotlin.math.abs((p and 255) - (q and 255)) > 6
        }
    }

    @Test fun theBackgroundRipplesAndPulses() {
        RealEngine.started(); val a = RealEngine.activity
        AsciiBackground.set(a, BgStyle()); a.state.tab = 1; a.state.everyone = false; a.state.sheet = null
        val still: IntArray
        texturedApp(a).use { s ->
            still = pixels(s.png("$out/1-background-still.png"))
            assertTrue("nothing moves by itself", onBackdrop(still, pixels(s.png("$out/1-background-still.png"))) < 200)
            // A message from someone else: a green ring spreads from the middle, and is gone after 1.6 s
            assertTrue(AsciiBackground.ripple()); s.settle(100) // caught early, while the ring crosses the chat
            val ripple = pixels(s.png("$out/2-background-ripple.png"))
            assertTrue("the ripple shows", onBackdrop(still, ripple) > 3000)
            s.settle(1700)
            assertTrue("and is gone", onBackdrop(still, pixels(s.png("$out/1-background-still.png"))) < 200)
            // Someone needs help: red pulses three times, then stays still and faint
            AsciiBackground.helpIs(listOf("bob@1")); s.settle(1000)
            val pulse = pixels(s.png("$out/3-background-help-pulse.png"))
            assertTrue("the pulse is red (${redness(still)} before, ${redness(pulse)} now)", redness(pulse) > redness(still) + 1_000_000 && onBackdrop(still, pulse) > 3000)
            s.settle(AsciiBackground.PULSES * AsciiBackground.PULSE_MS.toInt())
            val held = pixels(s.png("$out/4-background-help-still.png"))
            s.settle(500)
            assertTrue("after three pulses the tint holds: no frames", onBackdrop(held, pixels(s.png("$out/4-background-help-still.png"))) < 200)
            assertTrue("still red (${redness(held)})", redness(held) > redness(still) + 300_000)
            assertTrue("fainter than the peak", redness(held) < redness(pulse))
            AsciiBackground.helpIs(emptyList()); s.settle(200)
            assertTrue("no one needs help: no red", onBackdrop(still, pixels(s.png("$out/1-background-still.png"))) < 200)
            // The mouse over the chat: the glyphs around it light up
            AsciiBackground.pointer = Offset(1300f, 640f); s.settle(100)
            val glow = pixels(s.png("$out/5-background-mouse-glow.png"))
            assertTrue("the glow shows", onBackdrop(still, glow) > 500)
            AsciiBackground.helpIs(listOf("bob@1")) // left on, to see that leaving the screen clears it
        }
        assertEquals("the mouse is forgotten when the window's panes go", null, AsciiBackground.pointer)
        assertFalse("and so is the help", AsciiBackground.help)
        // A ripple that started before a screen was there is not played again on it (an unlock, Settings, a new window)
        AsciiBackground.quiet(); assertTrue(AsciiBackground.ripple())
        texturedApp(a).use { s ->
            s.settle(100)
            assertTrue("no old ripple on a new screen", onBackdrop(still, pixels(s.png("$out/1-background-still.png"))) < 200)
        }
    }

    // MARK: - The wallet card

    private class Taps : HapticFeedback { var n = 0; override fun performHapticFeedback(hapticFeedbackType: HapticFeedbackType) { n++ } }

    @Test fun theWalletCardFlipsToItsQrCode() {
        RealEngine.started(); val a = RealEngine.activity
        val fake = FakeWalletCore()
        val coreBefore = WalletCore.standIn; WalletCore.standIn = fake::call
        val chainBefore = Payments.chain; Payments.chain = Payments.Chain.TestOnThisComputer
        val taps = Taps()
        Screen { CompositionLocalProvider(LocalHapticFeedback provides taps) { App(a) } }.use { s ->
            s.secrets += fake.words
            try {
                WalletTests.forget(a); Payments.retry()
                a.state.sheet = null; a.state.tab = Payments.TAB; s.settle()
                s.tap("Switch on the wallet")
                s.await("the new wallet's words") { Payments.state is Payments.State.Words && s.has("I wrote them down") }
                s.tap("I wrote them down")
                repeat(3) { s.await("a word asked for") { s.has("Which is word") }; s.tap(fake.words[WalletTests.asked(s)]); s.settle() }
                s.await("the open wallet", 30_000) { Payments.state is Payments.State.Open && s.has("Private balance") }
                taps.n = 0; s.settle(400)
                s.png("$out/6-wallet-card-front.png")
                assertEquals("no tick when the card appears", 0, taps.n)
                assertFalse("the back is not made until it is asked for", s.has("Scan to pay this wallet"))
                assertEquals("the card says which side shows", "Showing the balance", s.stateOf("Private balance"))
                s.tap("Private balance", wait = 80) // a tap anywhere on the card turns it; the picture is caught half way
                s.png("$out/7-wallet-card-turning.png")
                s.settle(1200)
                assertEquals("one tick for the flip", 1, taps.n)
                assertTrue("the back says what it is for", s.hears("Scan to pay this wallet"))
                assertEquals("Showing the QR code", s.stateOf("Scan to pay this wallet"))
                assertTrue("its QR code is drawn", s.has("QR code of this wallet's address"))
                s.png("$out/8-wallet-card-back-qr.png")
                assertFalse("and the front is silent while the back shows", s.hears("Private balance"))
                s.tap("Scan to pay this wallet"); s.settle(1200)
                assertTrue("turned back", s.hears("Private balance") && !s.hears("Scan to pay this wallet"))
                assertEquals(2, taps.n)
                // Calm mode: no tick, no turn; the other side simply shows
                Motion.calm = true
                s.tap("Private balance", wait = 80)
                assertTrue(s.hears("Scan to pay this wallet")); assertEquals(2, taps.n)
                s.tap("Scan to pay this wallet")
            } finally {
                WalletCore.standIn = coreBefore; Payments.chain = chainBefore
                WalletTests.forget(a); Payments.retry()
                a.state.tab = 1; a.state.everyone = false; a.state.sheet = null; WalletUi.page = null
            }
        }
    }

    // MARK: - The globe

    @Test fun theNetworkGlobeTellsTheTruthAndRests() {
        // What the caption says in each state
        assertTrue(globeCaption(5, true).let { "three Tor steps, then 5 relays. A picture, not a map." in it && "nobody knows" !in it })
        assertTrue("Tor on, a relay linked: through Tor, whatever the Public check says now", "three Tor steps" in globeCaption(2, false))
        assertTrue(globeCaption(1, null).let { "straight to 1 relay, not through Tor" in it && "Tor steps" !in it && "nobody knows" !in it })
        assertTrue(globeCaption(0, false).let { "Tor is starting" in it && "nobody knows" !in it })
        assertTrue("as the Internet row says, after two minutes", globeCaption(0, false, torStuck = true).let { "Tor can't connect" in it && "starting" !in it && "nobody knows" !in it })
        assertTrue(globeCaption(0, null).let { "No relay is linked" in it && "nobody knows" !in it })
        assertTrue(globeCaption(0, true).let { "No relay is linked" in it })
        fun globe(relays: Int, tor: Boolean?) = Screen(900, 700, 1.5f) { Column(Modifier.fillMaxSize().background(Theme.bg).padding(24.dp)) { NetworkGlobe(relays, tor) } }
        // On a page that scrolls: it turns, then rests; a sideways drag turns it and leaves the page where it was, and it
        // turns a while again after; an up or down swipe on it scrolls the page
        val scroll = androidx.compose.foundation.ScrollState(0)
        Screen(900, 700, 1.5f) {
            Column(Modifier.fillMaxSize().background(Theme.bg).verticalScroll(scroll).padding(24.dp)) {
                NetworkGlobe(5, true); Spacer(Modifier.fillMaxWidth().height(3000.dp))
            }
        }.use { s ->
            assertEquals("heard once", 1, s.count("A picture, not a map"))
            assertFalse("nothing says it turns", s.has("turning"))
            s.settle(400); val first = pixels(s.png("$out/9-globe-tor.png"))
            s.settle(1400); val later = pixels(s.png("$out/10-globe-later.png"))
            assertTrue("it turns", differing(first, later) > 300)
            s.settle(SPIN_MS.toInt())
            val rest = pixels(s.png("$out/10b-globe-at-rest.png")); s.settle(600)
            assertTrue("then it rests: no frames", differing(rest, pixels(s.png("$out/10b-globe-at-rest.png"))) == 0)
            val on = s.boundsOf("A picture, not a map").let { Offset(it.center.x, it.top - 120f) }
            s.swipe(on, on + Offset(240f, 0f))
            assertEquals("a sideways drag doesn't scroll", 0, scroll.value)
            val dragged = pixels(s.png("$out/14-globe-after-drag.png"))
            assertTrue("it turns the globe", differing(rest, dragged) > 300)
            s.settle(1000)
            assertTrue("and it turns a while again after the drag", differing(dragged, pixels(s.png("$out/15-globe-turning-again.png"))) > 300)
            s.swipe(on, on - Offset(0f, 300f))
            assertTrue("an upward swipe on the globe scrolls the page (${scroll.value})", scroll.value > 0)
        }
        globe(3, null).use { s -> s.settle(400); s.png("$out/11-globe-straight.png"); assertTrue(s.has("not through Tor")) }
        globe(0, false).use { s -> s.settle(400); s.png("$out/12-globe-tor-starting.png"); assertTrue(s.has("Tor is starting")) }
        // Calm mode: still from the start; a drag turns it as far as the hand goes, and no further
        Motion.calm = true
        globe(5, true).use { s ->
            val a = pixels(s.png("$out/13-globe-calm.png")); s.settle(1000)
            assertTrue("calm: still", differing(a, pixels(s.png("$out/13-globe-calm.png"))) == 0)
            val on = s.boundsOf("A picture, not a map").let { Offset(it.center.x, it.top - 120f) }
            s.swipe(on, on + Offset(240f, 0f))
            val dragged = pixels(s.png("$out/16-globe-calm-dragged.png"))
            assertTrue("calm: the drag turns it", differing(a, dragged) > 300)
            s.settle(1000)
            assertTrue("calm: and it doesn't turn on", differing(dragged, pixels(s.png("$out/16-globe-calm-dragged.png"))) == 0)
        }
    }
}
