package app.shinobu.mesh

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin

/**
 * The internet part of Connections, as a picture: a dotted globe, a white point for each relay linked now and, when
 * the relays are reached through Tor, three green points joined by an arc that light up one after the other (a
 * message's three Tor steps). It is not a map: the points are fixed places on the picture. Drawn by the app itself (no
 * 3D engine). It turns for about [SPIN_MS] after it comes on screen, about 30 frames a second, then rests; a sideways
 * drag turns it (an up or down swipe scrolls the page), and it turns a while again after. Calm mode: still. Screen
 * readers hear the caption once, which says what is true now ([globeCaption]).
 *
 * [relays]: relays linked now. [throughTor]: as [NostrLink.throughTor], null when Tor is off. With Tor on, a relay is
 * only ever reached after a Tor check passed, so any relay linked then is reached through Tor. [torStuck]: as
 * [NostrLink.torStuck], Tor has tried for over two minutes (the Internet row says it can't connect).
 */
@Composable
fun NetworkGlobe(relays: Int, throughTor: Boolean?, torStuck: Boolean = false, modifier: Modifier = Modifier) {
    val calm = Motion.calm
    val tor = relays > 0 && throughTor != null
    val shown = relays.coerceIn(0, Relays.size)
    // Read only while drawing: a turn draws the picture again, nothing is composed again for it.
    var spin by remember { mutableFloatStateOf(0.6f) }
    var step by remember { mutableFloatStateOf(STILL) }
    val left = remember { longArrayOf(SPIN_MS) } // how long it still turns by itself
    var again by remember { mutableIntStateOf(0) } // a drag: it turns a while again
    var seen by remember { mutableStateOf(false) } // some of it is on screen
    LaunchedEffect(calm, seen, again) {
        if (calm || !seen || left[0] <= 0) { step = STILL; return@LaunchedEffect }
        var last = withFrameMillis { it }
        while (left[0] > 0) {
            val now = withFrameMillis { it }
            if (now - last < FRAME_MS) continue
            val dt = now - last; last = now; left[0] -= dt
            spin = (spin + dt / 1000f * 0.22f) % TAU
            step = (step.coerceAtLeast(0f) + dt / 900f) % 4f // a step lights every 0.9 s
        }
        step = STILL
    }
    val caption = globeCaption(relays, throughTor, torStuck)
    Column(modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Canvas(Modifier.fillMaxWidth().aspectRatio(1.7f)
            .onGloballyPositioned { c -> seen = c.boundsInWindow().let { it.width > 1f && it.height > 1f } }
            .pointerInput(Unit) {
                detectHorizontalDragGestures(onDragEnd = { left[0] = SPIN_MS; again++ }) { change, dx ->
                    change.consume(); spin = (spin + dx / (160f * density)) % TAU
                }
            }) {
            val r = min(size.width, size.height) * 0.44f
            val c = center
            val tilt = 0.38f
            val turn = spin; val at = step
            val p = FloatArray(3)
            /** A point on the sphere (latitude, longitude in radians) on screen, into [p]: x, y, and its nearness (0 far, 1 near). */
            fun place(lat: Float, lon: Float) {
                val x = cos(lat) * cos(lon + turn); val y = sin(lat); val z = cos(lat) * sin(lon + turn)
                val y2 = y * cos(tilt) - z * sin(tilt); val z2 = y * sin(tilt) + z * cos(tilt)
                p[0] = c.x + x * r; p[1] = c.y - y2 * r; p[2] = (z2 + 1f) / 2f
            }
            // The globe: rings of dots, the far side faint and small.
            for (la in -5..5) {
                val lat = la * (PI.toFloat() / 12f)
                val n = (36 * cos(lat)).toInt().coerceAtLeast(6)
                for (k in 0 until n) {
                    place(lat, k * 2f * PI.toFloat() / n); val near = p[2]
                    drawCircle(Color(0xFFF3ECDC).copy(alpha = 0.06f + 0.34f * near * near), radius = (0.7f + 1.4f * near).dp.toPx(), center = Offset(p[0], p[1]))
                }
            }
            // The relays linked now: white points.
            for (i in 0 until shown) {
                val (lat, lon) = Relays[i]
                place(lat, lon); val near = p[2]
                drawCircle(Color(0xFFF3ECDC).copy(alpha = 0.25f + 0.75f * near), radius = (2f + 2.5f * near).dp.toPx(), center = Offset(p[0], p[1]))
            }
            // The three Tor steps and the arc through them: each lights up in turn; at rest all three show alike.
            if (tor) {
                val path = Path(); var first = true
                for (s in 0 until TorSteps.size - 1) {
                    val (la1, lo1) = TorSteps[s]; val (la2, lo2) = TorSteps[s + 1]
                    for (j in 0..16) {
                        val f = j / 16f
                        place(la1 + (la2 - la1) * f, lo1 + (lo2 - lo1) * f)
                        val lift = sin(f * PI.toFloat()) * 0.08f * r // the arc stands off the surface a little
                        if (first) { path.moveTo(p[0], p[1] - lift); first = false } else path.lineTo(p[0], p[1] - lift)
                    }
                }
                drawPath(path, Theme.safe.copy(alpha = 0.35f), style = Stroke(width = 1.5.dp.toPx()))
                TorSteps.forEachIndexed { i, (lat, lon) ->
                    place(lat, lon); val near = p[2]
                    val lit = if (at < 0f) 0.5f else (1f - abs(at - i - 0.5f)).coerceIn(0f, 1f)
                    drawCircle(Theme.safe.copy(alpha = 0.18f * lit), radius = (14f * lit + 4f).dp.toPx(), center = Offset(p[0], p[1]))
                    drawCircle(Theme.safe.copy(alpha = 0.45f + 0.55f * maxOf(lit, near * 0.4f)), radius = (3f + 2f * lit).dp.toPx(), center = Offset(p[0], p[1]))
                }
            }
        }
        Txt(caption, 13, color = Theme.dim)
    }
}

/**
 * What the globe's caption says, true in each state: through Tor with [relays] relays; straight to the relays, not
 * through Tor; Tor still starting; Tor unable to connect ([torStuck], as the Internet row says); or no relay linked.
 * "Nobody knows where the steps are" only with the Tor steps shown.
 */
fun globeCaption(relays: Int, throughTor: Boolean?, torStuck: Boolean = false): String {
    val n = "$relays relay${if (relays == 1) "" else "s"}"
    return when {
        relays > 0 && throughTor != null -> "Over the internet, your messages pass three Tor steps, then $n. A picture, not a map."
        relays > 0 -> "Over the internet, your messages go straight to $n, not through Tor. A picture, not a map."
        throughTor == false && torStuck -> "Tor can't connect right now, so no relay is linked. A picture, not a map."
        throughTor == false -> "Tor is starting, so no relay is linked yet. A picture, not a map."
        else -> "No relay is linked right now. A picture, not a map."
    }
}

/** How long the globe turns by itself once it is on screen, and again after a drag. */
const val SPIN_MS = 12_000L
private const val TAU = 2f * PI.toFloat()
private const val STILL = -1f // the Tor steps at rest: all three alike
private val TorSteps = listOf(0.35f to 0.2f, 0.75f to 1.3f, 0.1f to 2.4f)
private val Relays = listOf(-0.3f to 2.9f, 0.55f to 3.6f, -0.6f to 4.2f, 0.2f to 4.9f, -0.15f to 5.6f, 0.65f to 0.9f, -0.45f to 1.7f, 0.05f to 3.25f)
