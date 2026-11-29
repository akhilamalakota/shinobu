package app.shinobu.mesh

import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.graphics.ImageBitmap
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.foundation.layout.aspectRatio
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import it.shinobu.wallet.WalletRegistration
import java.security.SecureRandom
import it.shinobu.wallet.WalletActivity
import it.shinobu.wallet.WalletSummary

// The wallet's screens, shared by the desktop and the phones (the service is Payments.kt). The desktop shows them in a
// section of its own, under a title (desktop/.../wallet/WalletPane.kt); the phone in Settings > Payments
// (PaymentsPhone.kt).

/** What Settings' Payments line says. */
fun paymentsValue(): String = if (Payments.on) "On" else "Off"

/**
 * Settings > Payments: what the wallet is, then into the wallet's own place: the desktop's Wallet section, the phone's
 * Wallet tab (both [Payments.TAB]).
 */
@Composable
internal fun PaymentsPage(s: AppState, a: MainActivity, close: () -> Unit) {
    if (!Payments.on) WalletIntro(
        create = { Payments.create(); s.tab = Payments.TAB; close() },
        restore = { WalletUi.restoring = true; s.tab = Payments.TAB; close() },
    ) else {
        Txt("The wallet is on. Messaging never needs it.", 15, color = Theme.dim)
        PrimaryButton("Open the wallet", icon = R.drawable.ic_wallet) { s.tab = Payments.TAB; close() }
    }
}

/** The phone's Wallet tab: its title, then the wallet, with its "send this?" sheet over it. */
@Composable
internal fun WalletTab(s: AppState, a: MainActivity, open: (Sheet) -> Unit) {
    // Balances, addresses and the 12 words: no screenshot, screen recording or recents thumbnail while the tab is open.
    DisposableEffect(Unit) { WalletHost.secure(true); onDispose { WalletHost.secure(false) } }
    BackHandler(enabled = WalletUi.page != null || WalletUi.restoring) {
        if (WalletUi.page != null) { Payments.abandon(); Payments.forgetWords(); WalletUi.page = null } else WalletUi.restoring = false
    }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(top = 8.dp, bottom = if (Here.tabBar) 120.dp else 24.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(Modifier.weight(1f)) { ScreenTitle("Wallet", "Private payments, through Tor") }
            if (Payments.state is Payments.State.Open && WalletUi.page == null)
                GhostButton(if (Payments.reading) "Reading…" else "Refresh", enabled = !Payments.reading) { Payments.refresh() }
            if (!Here.wide) RoundIcon(R.drawable.ic_settings, desc = "Settings") { open(Sheet.Settings) }
        }
        WalletBody(a)
    }
    WalletOverlays()
}

/** The wallet itself, under its title: its first page, its words, or the wallet (Payments.kt). The desktop shows it in its
 * own section (WalletPane), the phone in Settings > Payments (PaymentsPhone.kt). */
@Composable
internal fun WalletBody(a: MainActivity) {
    val st = Payments.state
    if (WalletUi.restoring && (st is Payments.State.Off || st is Payments.State.Failed)) RestorePage() else when (st) {
        is Payments.State.Off -> WalletIntro(create = { Payments.create() }, restore = { WalletUi.restoring = true })
        is Payments.State.Busy -> Card { Txt(st.what, 16, color = Theme.dim) }
        is Payments.State.Words -> WordsPages(st)
        is Payments.State.Open -> OpenWallet(st, a)
        is Payments.State.Failed -> Card {
            Txt(st.why, 16)
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                GhostButton("Try again") { Payments.retry() }
                GhostButton("I have 12 words") { WalletUi.restoring = true }
            }
        }
    }
}

/**
 * A new wallet's words: shown, then three of them asked for. While the window is in the background the words are
 * hidden, so a screen shared or glanced at shows nothing of them.
 */
@Composable
private fun WordsPages(st: Payments.State.Words) {
    var step by remember(st) { mutableIntStateOf(0) } // 0: the words; 1 to 3: the word asked for
    var wrong by remember(st) { mutableStateOf<String?>(null) }
    val shuffled = remember(st) { st.words.shuffled(SecureRandom()) }
    val seen = LocalWindowInfo.current.isWindowFocused
    if (step == 0) {
        Card {
            Txt("Your 12 words", 20, FontWeight.Bold)
            Txt("Write them on paper, in this order. They are the only way back to this money if this ${Here.device} is lost, broken or erased. Never type them anywhere else, and never show them to anyone: no one from Shinobu will ever ask for them.",
                15, color = Theme.dim)
        }
        if (seen) WordGrid(st.words) else Hidden()
        PrimaryButton("I wrote them down") { step = 1; wrong = null }
    } else {
        val at = st.asked[step - 1]
        Card {
            Txt("Which is word ${at + 1}?", 20, FontWeight.Bold)
            Txt("Look at your paper. ${listOf("First", "Second", "Last")[step - 1]} of three words.", 15, color = Theme.dim)
        }
        if (seen) Grid(shuffled) { word ->
            Box(Modifier.fillMaxWidth().tap(ChoicePress, label = word) {
                if (word != st.words[at]) wrong = "That's not word ${at + 1}. Check your paper, or show the words again."
                else if (step == st.asked.size) Payments.wordsChecked()
                else { step++; wrong = null }
            }.background(Theme.tile, RoundedCornerShape(16.dp)).padding(vertical = 14.dp), contentAlignment = Alignment.Center) {
                Txt(word, 17, FontWeight.SemiBold, maxLines = 1)
            }
        } else Hidden()
        wrong?.let { Txt(it, 15, FontWeight.SemiBold) }
        TextAction("Show the words again") { step = 0; wrong = null }
    }
}

/**
 * The wallet's card, in 3D: a tap flips it over to its back, the address as a QR code to be paid with, and back again;
 * a light tick at the half-turn of a flip the person asked for. On a phone the front leans a few degrees as the phone
 * tilts (the back stays square, to be scanned). Calm mode: no turn, the back simply shows; no lean. The back is made
 * the first time it is asked for, its QR code off the screen's thread. Screen readers hear only the side that shows,
 * and the card says which.
 */
@Composable
private fun FlipCard(address: String, face: @Composable (androidx.compose.ui.graphics.Shape) -> Unit) {
    val shape = remember { vaultShape() }
    var flipped by remember { mutableStateOf(false) }
    var backWanted by remember { mutableStateOf(false) }
    val calm = Motion.calm
    // Read only while drawing, as the lean is: a turn draws the card again, nothing is composed again for it.
    val angle = animateFloatAsState(if (flipped) 180f else 0f, if (calm) snap() else spring(dampingRatio = 0.72f, stiffness = 180f), label = "card")
    val haptic = LocalHapticFeedback.current
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val lean = WalletHost.tilt(on = !calm && !flipped)
    val density = LocalDensity.current.density
    val qr = rememberQr(address, backWanted)
    Box(Modifier.fillMaxWidth()
        .graphicsLayer { val l = lean.value; rotationY = angle.value + l.x; rotationX = -l.y; cameraDistance = 16f * density }
        .tap(FlipPress, label = if (flipped) "Show the balance" else "Show this wallet's address as a QR code") {
            flipped = !flipped; backWanted = true
            if (!calm) scope.launch { kotlinx.coroutines.delay(140); haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove) }
        }
        .semantics { stateDescription = if (flipped) "Showing the QR code" else "Showing the balance" }) {
        // The side turned away is invisible, and silent to screen readers too. Which side the eye sees follows the
        // turn and the lean; which one a screen reader hears follows the tap at once.
        Box(Modifier.graphicsLayer { alpha = if (angle.value + lean.value.x <= 90f) 1f else 0f }
            .then(if (flipped) Modifier.clearAndSetSemantics {} else Modifier)) { face(shape) }
        if (backWanted) Box(Modifier.matchParentSize().graphicsLayer { alpha = if (angle.value + lean.value.x <= 90f) 0f else 1f; rotationY = 180f }
            .then(if (flipped) Modifier else Modifier.clearAndSetSemantics {})) { AddressFace(address, shape, qr) }
    }
}

/** The last address's QR code, kept while the app runs: it is drawn once, not each time the card appears. */
private object QrCache { var address: String? = null; var image: ImageBitmap? = null }

/** [address]'s QR code once [wanted], made off the screen's thread the first time; null until it is ready. */
@Composable
private fun rememberQr(address: String, wanted: Boolean): ImageBitmap? {
    var qr by remember(address) { mutableStateOf(QrCache.image.takeIf { QrCache.address == address }) }
    LaunchedEffect(address, wanted) {
        if (!wanted || qr != null) return@LaunchedEffect
        val made = withContext(Dispatchers.Default) { qrBitmap(address).asImageBitmap() }
        QrCache.address = address; QrCache.image = made; qr = made
    }
    return qr
}

/** The card's back: the address as a QR code, black on white, to be scanned by whoever pays this wallet ([qr] null: a white square while it is made). */
@Composable
private fun AddressFace(address: String, shape: androidx.compose.ui.graphics.Shape, qr: ImageBitmap?) {
    Column(Modifier.fillMaxSize().background(Theme.card, shape).padding(18.dp), horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterVertically)) {
        val square = Modifier.weight(1f, fill = false).aspectRatio(1f).clip(RoundedCornerShape(18.dp)).background(Color(0xFFF3ECDC)).padding(10.dp)
        if (qr != null) androidx.compose.foundation.Image(qr, "QR code of this wallet's address", square, filterQuality = androidx.compose.ui.graphics.FilterQuality.None)
        else Box(square)
        Txt("Scan to pay this wallet", 15, FontWeight.SemiBold)
        Text(address, color = Theme.dim, fontSize = 11.sp, fontFamily = FontFamily.Monospace, maxLines = 2, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
    }
}

private val FlipPress = Press(down = 0.985f, shape = RoundedCornerShape(28.dp), dim = 0f, lift = 0.02f, light = 0.03f, buzz = Buzz.None)

private val ChoicePress = Press(down = 0.96f, shape = RoundedCornerShape(16.dp), dim = 0f, lift = 0.05f, light = 0.05f, buzz = Buzz.None)

/** The 12 words in order, three to a line, numbered. */
@Composable
private fun WordGrid(words: List<String>) {
    Card(padding = 12.dp) {
        Grid(words.withIndex().toList()) { (i, word) ->
            Row(Modifier.fillMaxWidth().background(Theme.tile, RoundedCornerShape(16.dp)).padding(horizontal = 14.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Txt("${i + 1}", 13, color = Theme.dim, maxLines = 1)
                Txt(word, 17, FontWeight.SemiBold, maxLines = 1)
            }
        }
    }
}

/** Items three to a line, the lines 10 dp apart. */
@Composable
private fun <T> Grid(items: List<T>, cell: @Composable (T) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        for (line in items.chunked(3)) Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            for (item in line) Box(Modifier.weight(1f)) { cell(item) }
            repeat(3 - line.size) { Box(Modifier.weight(1f)) {} }
        }
    }
}

@Composable
private fun Hidden() = Card { Txt("Hidden while Shinobu is in the background.", 15, color = Theme.dim) }

/** "I have 12 words": the wallet comes back from them. */
@Composable
private fun RestorePage() {
    var words by remember { mutableStateOf("") }
    var why by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    val count = words.trim().split(Regex("\\s+")).count { it.isNotEmpty() }
    fun go() {
        if (busy || count < 12) return
        busy = true; why = null
        Payments.restore(words) { problem -> busy = false; why = problem; if (problem == null) { words = ""; WalletUi.restoring = false } }
    }
    Card {
        Txt("Your 12 words", 20, FontWeight.Bold)
        Txt("Type them in order, with a space between them. In other Solana wallets the same words open this wallet's public balance; its private balance needs a wallet made for Privacy Rings, such as this one.",
            15, color = Theme.dim)
        if (Payments.onDisk) Txt("The wallet on this ${Here.device} can't be opened. These words replace it here; its own 12 words still bring it back.", 15, FontWeight.SemiBold)
    }
    if (LocalWindowInfo.current.isWindowFocused) TextBox(words, { words = it; why = null }, "word word word …", singleLine = false,
        keyboard = KeyboardOptions(autoCorrectEnabled = false, keyboardType = KeyboardType.Password), modifier = Modifier.fillMaxWidth(), onEnter = ::go) // a password field to the keyboard: no suggestions, nothing learned
    else Hidden()
    PrimaryButton(if (busy) "Opening…" else "Open my wallet", enabled = !busy && count >= 12) { go() }
    Txt(why ?: if (count in 1..11) "$count of 12 words" else "", 15, if (why != null) FontWeight.SemiBold else FontWeight.Normal, if (why != null) Theme.text else Theme.dim)
    TextAction("Back") { WalletUi.restoring = false }
}

/** The open wallet: what it holds, how others pay it, what happened. */
@Composable
private fun OpenWallet(st: Payments.State.Open, a: MainActivity) {
    LaunchedEffect(st.address) { Payments.refresh() }
    WalletUi.page?.let { if (it == "words") WordsAgainPage() else MovePage(it, st.address); return }
    val b = Payments.balances
    val chain = Payments.chain
    FlipCard(st.address) {
    Column(Modifier.fillMaxWidth().background(Theme.card, it).padding(24.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        val fresh = b != null && Payments.problem == null
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.size(9.dp).background(if (fresh) Theme.safe else Theme.faint, CircleShape))
            Txt(when {
                Payments.connecting -> "Connecting through Tor…"
                Payments.reading -> "Reading the chain…"
                fresh && chain == Payments.Chain.TestOnThisComputer -> "Up to date, test chain on this computer"
                fresh && chain == Payments.Chain.TestNetwork -> "Up to date, Solana's test network"
                fresh -> "Up to date"
                else -> "Not connected"
            }, 15, FontWeight.SemiBold, if (fresh) Theme.safe else Theme.dim)
        }
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Txt(b?.let { Payments.sol(it.privateLamports) } ?: "–", 64, FontWeight.Black, lineHeight = 70, maxLines = 1)
            Txt("SOL", 22, FontWeight.Bold, Theme.dim, Modifier.padding(bottom = 10.dp))
        }
        Txt("Private balance", 15, FontWeight.SemiBold, Theme.dim)
        Txt("Public: ${b?.let { Payments.sol(it.publicLamports) } ?: "–"} SOL, for network fees and to move in. Anyone can see the public balance, and what is moved in or out.", 14, color = Theme.dim)
    }
    }
    MoveActions()
    Payments.problem?.let { p ->
        Card {
            Txt(p, 15)
            GhostButton("Try again") { Payments.refresh() }
        }
    }
    if (Payments.checking) Card { Txt("Waiting for the ${Here.device}'s check (${WalletHost.checkYour}) before the money leaves…", 16, color = Theme.dim) }
    Payments.unsettled?.let {
        Card {
            Txt("Waiting for the chain", 16, FontWeight.SemiBold)
            Txt("The last move was sent and isn't confirmed yet. Shinobu checks it every half minute; nothing new can be sent until it settles.", 14, color = Theme.dim)
        }
    }
    Payments.outcome?.let { o ->
        Card {
            Txt(o, 16, FontWeight.SemiBold)
            GhostButton("OK") { Payments.outcome = null }
        }
    }
    Card {
        Txt("Receive", 18, FontWeight.Bold)
        Txt("This wallet's address. It is public: the same address is on the chain with every payment.", 14, color = Theme.dim)
        Text(st.address, color = Theme.text, fontSize = 15.sp, fontFamily = FontFamily.Monospace, lineHeight = 21.sp)
        GhostButton("Copy address") { copyText(a, "Wallet address", st.address) }
        when (Payments.registration) {
            WalletRegistration.YES -> WalletFact(R.drawable.ic_check_circle, "Others can pay you privately", "They send to this address; how much stays hidden.")
            WalletRegistration.NO -> {
                Txt("Before others can pay you privately, your wallet is listed on the chain. Anyone can then see that this address has a private wallet.", 14, color = Theme.dim)
                GhostButton(if (Payments.moving) "Preparing…" else "Let others pay me privately", enabled = !Payments.moving && Payments.unsettled == null, primary = true) { Payments.prepareRegister() }
            }
            WalletRegistration.CONFLICT -> Txt("The chain lists other keys for this address. Shinobu doesn't change them.", 14, color = Theme.dim)
            null -> {}
        }
    }
    Card(padding = 16.dp) {
        Txt("History", 18, FontWeight.Bold)
        val h = Payments.history
        if (h.isEmpty()) Txt("Nothing yet.", 15, color = Theme.dim) else for (e in h) HistoryRow(e)
    }
    // This wallet: its words again (after the computer's own check), and erasing it alone
    app.shinobu.mesh.RowCard {
        LinkRow(R.drawable.ic_key, "Show the 12 words", detail = "After the ${Here.device}'s own check: ${WalletHost.checkYour}") { Payments.outcome = null; WalletUi.page = "words" }
        LinkRow(R.drawable.ic_delete, "Erase this wallet", danger = true) { WalletUi.erasing = true }
    }
}

@Composable
private fun HistoryRow(e: WalletActivity) {
    val (what, sign) = when (e.kind) {
        "deposit" -> "Moved in" to "+"
        "received" -> "Received" to "+"
        "sent" -> "Paid" to "−"
        "withdrawal" -> "Moved out" to "−"
        else -> "To yourself" to ""
    }
    Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Column(Modifier.weight(1f)) {
            Txt(what, 16, FontWeight.SemiBold, maxLines = 1)
            e.blockTime?.let { Txt(ago(it * 1000), 13, color = Theme.dim, maxLines = 1) }
        }
        Txt("$sign${Payments.sol(e.lamports)} SOL", 16, FontWeight.SemiBold, maxLines = 1)
    }
}

/** Over the window: the move the wallet prepared, said in full, for the person's yes or no. Nothing is signed before. */
@Composable
internal fun WalletOverlays() {
    if (WalletUi.erasing && Payments.on) EraseWalletScreen()
    val p = Payments.pending ?: return
    // The chain's test run couldn't price it, and the public balance can't even pay the fee: it would only fail.
    val noSol = p.publicCostLamports == null && (Payments.balances?.publicLamports ?: 0uL) < p.feeLamports
    if (noSol) {
        ChoiceSheet(title(p), "Your public balance has no SOL for this yet. Send some SOL to this wallet's address first, then try again.", "OK", null,
            icon = R.drawable.ic_wallet, onMain = { Payments.cancel() }, onClose = { Payments.cancel() })
        return
    }
    ChoiceSheet(title(p), text(p), "Confirm", "Cancel", icon = R.drawable.ic_wallet,
        onMain = { Payments.confirm() }, onOther = { Payments.cancel() }, onClose = { Payments.cancel() }) {
        Card(padding = 16.dp) {
            if (p.publicFacts.isNotEmpty()) WalletFact(R.drawable.ic_public, "Anyone can see", sentence(p.publicFacts))
            if (p.hiddenFacts.isNotEmpty()) WalletFact(R.drawable.ic_visibility_off, "Hidden", sentence(p.hiddenFacts))
            val cost = p.publicCostLamports
            if (cost != null) WalletFact(R.drawable.ic_bolt, "From your public balance", "${Payments.sol(cost)} SOL" + when (p.kind) {
                "register" -> ": the network fee, and storage for the listing on the chain."
                "deposit" -> ": the amount and the network fee."
                else -> ", network fee included."
            })
            else WalletFact(R.drawable.ic_bolt, "From your public balance", "At least ${Payments.sol(p.feeLamports)} SOL network fee. The full cost could not be worked out.")
        }
    }
}

/** The core's facts ("this wallet's address", "the time") as one sentence. */
private fun sentence(facts: List<String>) = facts.joinToString(", ").replaceFirstChar { it.uppercase() } + "."

private fun title(p: WalletSummary) = when (p.kind) {
    "register" -> "List your wallet?"
    "deposit" -> "Move ${p.lamports?.let(Payments::sol)} SOL in?"
    "send" -> "Pay ${p.lamports?.let(Payments::sol)} SOL?"
    "withdraw" -> "Move ${p.lamports?.let(Payments::sol)} SOL out?"
    else -> "Confirm?"
}

private fun text(p: WalletSummary) = when (p.kind) {
    "register" -> "Then others can pay you privately."
    "send" -> "To ${p.to}. Privately: the amount stays hidden."
    "withdraw" -> "To ${p.to}. In public: anyone can see the amount and the address."
    else -> "From your public balance into your private one."
}
/** What "All" keeps back when moving in: the public balance pays every network fee. */
private const val FEE_RESERVE = 10_000_000uL // 0.01 SOL

/** The wallet's three moves, under its balance. Until the wallet is listed, it has no private balance to move. */
@Composable
internal fun MoveActions() {
    val listed = Payments.registration == WalletRegistration.YES
    val free = !Payments.moving && Payments.unsettled == null
    // On a narrow screen (a phone) the words need the room: the three buttons go without their icons.
    androidx.compose.foundation.layout.BoxWithConstraints(Modifier.fillMaxWidth()) {
        val icons = maxWidth >= 480.dp
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            SecondaryButton("Pay", Modifier.weight(1f), enabled = listed && free, icon = R.drawable.ic_arrow_upward.takeIf { icons }) { open("pay") }
            SecondaryButton("Move in", Modifier.weight(1f), enabled = listed && free, icon = R.drawable.ic_download.takeIf { icons }) { open("in") }
            SecondaryButton("Move out", Modifier.weight(1f), enabled = listed && free, icon = R.drawable.ic_swap_horiz.takeIf { icons }) { open("out") }
        }
    }
    when (Payments.registration) {
        WalletRegistration.NO -> Txt("Pay and move need the wallet listed first (below, under Receive).", 14, color = Theme.dim)
        WalletRegistration.CONFLICT -> Txt("This address is listed with other keys, so this wallet can't pay or move privately.", 14, color = Theme.dim)
        else -> {}
    }
}

private fun open(page: String) { Payments.outcome = null; WalletUi.page = page }

/**
 * Pay, Move in or Move out ([kind]: "pay", "in", "out"): the address and the amount, checked as they are typed, then
 * "Review", which has the core prepare the move (for a payment, with its proof) and shows it in full before anything is
 * signed (WalletOverlays).
 */
@Composable
internal fun MovePage(kind: String, own: String) {
    var to by remember(kind) { mutableStateOf("") }
    var amount by remember(kind) { mutableStateOf("") }
    val b = Payments.balances
    val available = when (kind) {
        "in" -> b?.publicLamports?.let { if (it > FEE_RESERVE) it - FEE_RESERVE else 0uL }
        else -> b?.privateLamports
    }
    Card {
        Txt(when (kind) { "pay" -> "Pay"; "in" -> "Move in"; else -> "Move out" }, 20, FontWeight.Bold)
        Txt(when (kind) {
            "pay" -> "Privately: how much stays hidden. Your address and theirs are public, and so is the time."
            "in" -> "From your public balance into your private one. Moving in is public: anyone can see the amount."
            else -> "From your private balance to a public address. Moving out is public: anyone can see the amount and the address."
        }, 15, color = Theme.dim)
    }
    if (kind != "in") {
        Kicker("To")
        // While the move is prepared, what was typed can't change: the sheet that follows is about exactly this.
        if (Payments.moving) Txt(to, 17, modifier = Modifier.fillMaxWidth())
        else TextBox(to, { to = it.trim(); Payments.outcome = null }, "Solana address",
            keyboard = KeyboardOptions(autoCorrectEnabled = false, keyboardType = KeyboardType.Ascii), modifier = Modifier.fillMaxWidth())
        if (kind == "out" && !Payments.moving) GhostButton("To this wallet's public balance") { to = own; Payments.outcome = null }
        if (Payments.looksLikeAddress(to)) {
            Txt("Check every letter against the address you were given:", 14, color = Theme.dim)
            Text(to, color = Theme.text, fontSize = 15.sp, fontFamily = FontFamily.Monospace, lineHeight = 21.sp)
        }
    }
    Kicker("Amount in SOL")
    if (Payments.moving) Txt(amount, 17, modifier = Modifier.fillMaxWidth())
    else TextBox(amount, { amount = it; Payments.outcome = null }, "0.1", keyboard = KeyboardOptions(keyboardType = KeyboardType.Decimal), modifier = Modifier.fillMaxWidth())
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Txt("Available: ${available?.let(Payments::sol) ?: "–"} SOL" + if (kind == "in") ", keeping 0.01 SOL for network fees" else "", 14,
            color = Theme.dim, modifier = Modifier.weight(1f))
        if (available != null && available > 0uL && !Payments.moving) GhostButton("All") { amount = Payments.sol(available); Payments.outcome = null }
    }
    val lamports = Payments.lamports(amount)
    val why = when {
        kind != "in" && to.isEmpty() -> "Paste the address."
        kind != "in" && !Payments.looksLikeAddress(to) -> "That isn't a Solana address."
        kind == "pay" && to == own -> "That is this wallet's own address."
        amount.isBlank() -> "Type an amount."
        ',' in amount -> "Use a point for decimals, like 0.25."
        lamports == null -> "Type an amount like 0.25, with at most 9 digits after the point."
        available != null && lamports > available -> "More than is available."
        else -> null
    }
    PrimaryButton(Payments.step ?: "Review", enabled = why == null && !Payments.moving && Payments.unsettled == null) {
        val l = lamports ?: return@PrimaryButton
        Payments.outcome = null
        when (kind) {
            "pay" -> Payments.prepareSend(to, l)
            "in" -> Payments.prepareDeposit(l)
            else -> Payments.prepareWithdraw(to, l)
        }
    }
    if (why != null && (to.isNotEmpty() || amount.isNotEmpty())) Txt(why, 14, color = Theme.dim)
    if (Payments.checking) Txt("Waiting for the ${Here.device}'s check (${WalletHost.checkYour}) before the money leaves…", 15, FontWeight.SemiBold)
    Payments.outcome?.let { Txt(it, 15, FontWeight.SemiBold) }
    TextAction("Back") { Payments.abandon(); WalletUi.page = null; Payments.outcome = null }
}

/**
 * "Show the 12 words", after the computer's own unlock. They show for two minutes at most, and hide while the window is
 * in the background; nothing of them is kept once the page closes.
 */
@Composable
internal fun WordsAgainPage() {
    // Asks once the page is open and no earlier request is still ending (one left behind by a page closed meanwhile).
    androidx.compose.runtime.LaunchedEffect(Payments.unlocking) {
        if (!Payments.unlocking && Payments.shownWords == null && Payments.wordsWhy == null) Payments.showWords()
    }
    androidx.compose.runtime.DisposableEffect(Unit) { onDispose { Payments.forgetWords() } }
    val shown = Payments.shownWords
    androidx.compose.runtime.LaunchedEffect(shown) { if (shown != null) { kotlinx.coroutines.delay(120_000); WalletUi.page = null } }
    val why = Payments.wordsWhy
    when {
        shown != null -> {
            Card {
                Txt("Your 12 words", 20, FontWeight.Bold)
                Txt("Check them against your paper. Never type them anywhere else, and never show them to anyone. They hide again in two minutes.",
                    15, color = Theme.dim)
            }
            if (androidx.compose.ui.platform.LocalWindowInfo.current.isWindowFocused) WordList(shown)
            else Card { Txt("Hidden while Shinobu is in the background.", 15, color = Theme.dim) }
            PrimaryButton("Hide them") { WalletUi.page = null }
        }
        why != null -> {
            Card { Txt(why, 16) }
            TextAction("Back") { WalletUi.page = null }
        }
        else -> {
            Card { Txt("Waiting for the ${Here.device}'s check (${WalletHost.checkYour})…", 16, color = Theme.dim) }
            TextAction("Back") { WalletUi.page = null }
        }
    }
}

/** The words in order, three to a line, numbered: the same look as when they were first shown. */
@Composable
private fun WordList(words: List<String>) {
    Card(padding = 12.dp) {
        androidx.compose.foundation.layout.Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            for (line in words.withIndex().chunked(3)) Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                for ((i, word) in line) Row(Modifier.weight(1f).background(Theme.tile, androidx.compose.foundation.shape.RoundedCornerShape(16.dp))
                    .padding(horizontal = 14.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Txt("${i + 1}", 13, color = Theme.dim, maxLines = 1)
                    Txt(word, 17, FontWeight.SemiBold, maxLines = 1)
                }
                repeat(3 - line.size) { androidx.compose.foundation.layout.Box(Modifier.weight(1f)) {} }
            }
        }
    }
}

/**
 * "Erase this wallet": a whole window, as "Erase everything" is, and held the same way (with a keyboard or a screen
 * reader, asked once more). It says what is in the wallet now, and that only the 12 words bring it back.
 */
@Composable
internal fun EraseWalletScreen() {
    var sure by remember { mutableStateOf(false) }
    val b = Payments.balances
    val what = "Its sealed words, its key and its proving keys leave this ${Here.device}. The money stays on the chain: only your 12 words bring it back. Without them it is lost for good." +
        (b?.let { " Last read, it held ${Payments.sol(it.privateLamports)} SOL private and ${Payments.sol(it.publicLamports)} SOL public." } ?: " Its balance couldn't be read just now.") +
        (if (Payments.unsettled != null) " A move is still waiting for the chain; Shinobu stops checking it." else "")
    fun erase() { WalletUi.erasing = false; Payments.eraseWallet() }
    androidx.compose.ui.window.Dialog({ WalletUi.erasing = false }, androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)) {
        androidx.compose.foundation.layout.Column(Modifier.fillMaxSize().background(Theme.bg).padding(horizontal = 24.dp, vertical = 20.dp)) {
            androidx.compose.foundation.layout.Column(Modifier.weight(1f).fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically)) {
                androidx.compose.foundation.layout.Box(Modifier.size(104.dp).background(Theme.help.copy(alpha = 0.18f), androidx.compose.foundation.shape.CircleShape),
                    contentAlignment = Alignment.Center) { app.shinobu.mesh.Ic(R.drawable.ic_delete, Theme.help, 46.dp) }
                Txt("Erase this wallet", 28, FontWeight.Black, align = androidx.compose.ui.text.style.TextAlign.Center, lineHeight = 34)
                Txt(what, 16, color = Theme.dim, align = androidx.compose.ui.text.style.TextAlign.Center, modifier = Modifier.widthIn(max = 420.dp))
                Txt("Messages, groups and everything else in Shinobu stay.", 15, FontWeight.SemiBold, align = androidx.compose.ui.text.style.TextAlign.Center)
                if (Payments.moving) Txt("A move is being sent right now. Wait until it's done, then erase.", 15, FontWeight.SemiBold, align = androidx.compose.ui.text.style.TextAlign.Center)
            }
            Row(Modifier.widthIn(max = 520.dp).align(Alignment.CenterHorizontally), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                SecondaryButton("Cancel", Modifier.weight(1f)) { WalletUi.erasing = false }
                if (!Payments.moving) app.shinobu.mesh.HoldButton("Hold to erase", Modifier.weight(1f), action = "Erase this wallet", ask = { sure = true }, onDone = { erase() })
            }
        }
    }
    if (sure) app.shinobu.mesh.Confirm("Erase this wallet?", what, "Erase the wallet", danger = true, onYes = { sure = false; erase() }, onNo = { sure = false })
}
/** What "Erase everything" adds: a wallet on this device goes too. The same whether there is one or not: it gives nothing away. */
fun walletEraseNote(): String? = if (Here.payments) "A wallet on this ${Here.device} goes too: only its 12 words bring its money back." else null

/** The wallet's first page, before it is switched on: what it does, in plain words, and the two ways in. */
@Composable
fun WalletIntro(create: () -> Unit, restore: () -> Unit) {
    Card {
        Txt("Pay the people you talk to", 20, FontWeight.Bold)
        Txt("An optional wallet for SOL, with private payments through Solana Privacy Rings, made by Helius. Messaging never needs it.", 15, color = Theme.dim)
    }
    Card {
        WalletFact(R.drawable.ic_visibility_off, "Hidden", "How much you pay or get privately, and which coin.")
        WalletFact(R.drawable.ic_public, "Public", "Who pays whom, and when. Moving money in or out of the private balance is public, amount included.")
        WalletFact(R.drawable.ic_shield, "Through Tor", "The wallet always goes through Tor, on its own circuits. It needs the internet: it doesn't work in an outage.")
        WalletFact(R.drawable.ic_key, "Your 12 words", "They are the only way back to this money. Shinobu can't recover them for you.")
    }
    when (Payments.chain) {
        Payments.Chain.TestOnThisComputer -> Chip("Test money on this computer only", Theme.safe)
        Payments.Chain.TestNetwork -> Chip("Test money on Solana's test network", Theme.safe)
        Payments.Chain.Mainnet -> Chip("Real SOL: payments move real money", Theme.dim)
        Payments.Chain.NotSet -> {}
    }
    PrimaryButton("Switch on the wallet", icon = R.drawable.ic_wallet, onClick = create)
    SecondaryButton("I have 12 words", onClick = restore)
}

/** One line of what is true about the wallet: an icon, a short name, and what it means. */
@Composable
fun WalletFact(icon: Int, name: String, text: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.Top) {
        Box(Modifier.size(36.dp).background(Theme.tile, CircleShape), contentAlignment = Alignment.Center) { Ic(icon, Theme.text, 18.dp) }
        Column(Modifier.padding(top = 2.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Txt(name, 16, FontWeight.SemiBold)
            Txt(text, 14, color = Theme.dim)
        }
    }
}