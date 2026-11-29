package app.shinobu.mesh

import it.shinobu.wallet.WalletCore
import java.io.File

/**
 * The phone's side of the wallet's platform parts (the desktop's is desktop/.../wallet/WalletHost.kt; the shared service
 * is Payments.kt). A phone takes nothing from outside: the wallet core's library comes with the app (it loads it by
 * name), the Helius key is the one the build put in (BuildConfig.HELIUS_KEY, from -PheliusKeyFile, never in the code),
 * Tor is the app's own.
 */
object WalletHost {
    fun locked(): Boolean = true
    fun chainFromOutside(): String? = null
    fun serviceKey(): String? = BuildConfig.HELIUS_KEY.takeIf { it.isNotEmpty() }
    fun torPortFromOutside(): Int? = null
    fun seedProvingKeys(into: File) {}
    fun setUpLibrary() {}

    /** This build carries the wallet: a Helius key and the core's library for this phone's processor. */
    fun built(): Boolean = serviceKey() != null && WalletCore.available

    /** The wallet is on screen: the window is kept out of screenshots, recordings and the recents view while it is. */
    @Volatile var onScreen = false; private set
    fun secure(on: Boolean) { onScreen = on; Unlock.activity?.let { a -> a.runOnUiThread { a.applySecure() } } }

    /**
     * How far the phone has turned since the card appeared, as a lean of a few degrees (x: around the screen's upright
     * axis, y: around its sideways one), from the game rotation sensor. The sensor runs only while [on], the card is on
     * the screen and the app is in front. The turn is taken against the phone's pose when it started, so it is as steady
     * held upright (showing the QR code) as flat; it is smoothed, small shakes are left out, and a turn of more than
     * 30° becomes the new start. Read it while drawing: it changes only when the lean changes visibly.
     */
    @androidx.compose.runtime.Composable
    fun tilt(on: Boolean): androidx.compose.runtime.State<androidx.compose.ui.geometry.Offset> {
        val c = androidx.compose.ui.platform.LocalContext.current
        val lean = androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf(androidx.compose.ui.geometry.Offset.Zero) }
        WhileOnScreen(on) {
            val sm = c.getSystemService(android.hardware.SensorManager::class.java)
            val sensor = sm?.getDefaultSensor(android.hardware.Sensor.TYPE_GAME_ROTATION_VECTOR)
            if (!on || sm == null || sensor == null) { lean.value = androidx.compose.ui.geometry.Offset.Zero; return@WhileOnScreen {} }
            val listener = Lean { lean.value = it }
            sm.registerListener(listener, sensor, android.hardware.SensorManager.SENSOR_DELAY_UI)
            return@WhileOnScreen { sm.unregisterListener(listener); lean.value = androidx.compose.ui.geometry.Offset.Zero }
        }
        return lean
    }

    /** The sensor's events turned into a lean ([tilt]), with no new arrays per event. */
    private class Lean(val show: (androidx.compose.ui.geometry.Offset) -> Unit) : android.hardware.SensorEventListener {
        private val r = FloatArray(9); private val base = FloatArray(9); private var started = false
        private var x = 0f; private var y = 0f // smoothed, in degrees of lean
        private var shownX = 0f; private var shownY = 0f
        override fun onSensorChanged(e: android.hardware.SensorEvent) {
            android.hardware.SensorManager.getRotationMatrixFromVector(r, e.values)
            if (!started) { r.copyInto(base); started = true; return }
            // The turn since the start, in the phone's own axes: baseᵀ · r. Only two of its numbers are needed.
            val ry = base[0] * r[2] + base[3] * r[5] + base[6] * r[8] // sin of the turn around the upright axis
            val rx = base[1] * r[2] + base[4] * r[5] + base[7] * r[8] // sin of the turn around the sideways one
            val deg = 180f / Math.PI.toFloat()
            val ay = kotlin.math.asin(ry.coerceIn(-1f, 1f)) * deg; val ax = kotlin.math.asin(rx.coerceIn(-1f, 1f)) * deg
            if (kotlin.math.abs(ay) > 30f || kotlin.math.abs(ax) > 30f) { r.copyInto(base); return } // a new pose: lean from here
            fun dead(a: Float) = kotlin.math.sign(a) * (kotlin.math.abs(a) - 1f).coerceAtLeast(0f) // a degree of shake is nothing
            x += ((dead(ay) * 0.25f).coerceIn(-4f, 4f) - x) * 0.2f
            y += ((dead(ax) * 0.25f).coerceIn(-4f, 4f) - y) * 0.2f
            if (kotlin.math.abs(x - shownX) >= 0.1f || kotlin.math.abs(y - shownY) >= 0.1f) {
                shownX = x; shownY = y; show(androidx.compose.ui.geometry.Offset(x, y))
            }
        }
        override fun onAccuracyChanged(s: android.hardware.Sensor?, a: Int) {}
    }

    /** The phone's own check, in the words people know it by. */
    const val checkName = "fingerprint, face or screen lock"
    const val checkYour = "your fingerprint, face or screen lock"
}
