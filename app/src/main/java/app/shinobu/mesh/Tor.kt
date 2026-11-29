package app.shinobu.mesh

import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.ServiceConnection
import android.os.IBinder
import androidx.localbroadcastmanager.content.LocalBroadcastManager
import org.json.JSONObject
import org.torproject.jni.TorService

/**
 * "Connect through Tor" (Connections screen, on by default; spec/FORMAT.md, "Tor"). Tor runs inside Shinobu
 * (tor-android, the same Tor that Orbot uses), so relays don't see this phone's internet address and no other app is
 * needed. Relay links go only through its SOCKS port, and only after a check through it says traffic leaves through
 * Tor; while Tor starts, nothing goes to the relays.
 */
object Tor {
    const val CHECK_URL = "https://check.torproject.org/api/ip"

    private fun prefs(c: Context) = c.getSharedPreferences("mesh", 0)
    fun enabled(c: Context) = prefs(c).getBoolean("tor", true)
    fun setEnabled(c: Context, on: Boolean) = prefs(c).edit().putBoolean("tor", on).apply()

    @Volatile private var service: TorService? = null
    @Volatile private var on = false     // Tor said it has a circuit
    @Volatile private var ended = false  // Tor stopped while still bound: it has to be bound again to run again
    @Volatile private var endedAt = 0L   // when [ended] was first seen
    @Volatile private var connected = false // this binding's service is connected: only then do its broadcasts count
    @Volatile private var rebinding = false // waiting for the old service to be gone before binding again
    private var bound: ServiceConnection? = null
    private var receiver: BroadcastReceiver? = null
    private var startedAt = 0L

    /**
     * Who else needs Tor running besides the relays: the wallet holds it while it is open, also while the app is offline
     * (the owner's choice, 2026-11-26). While anyone holds it, the relays' [stop] leaves it running.
     */
    private val holders = mutableSetOf<String>()
    /** The relays asked for Tor ([start]) and have not stopped it since. */
    private var relays = false

    /** [who] needs Tor: it starts if it isn't running (again, if it ended), and keeps running until [who] lets it go. */
    @Synchronized fun hold(c: Context, who: String) { holders += who; launch(c) }

    /** [who] no longer needs Tor: it stops when nobody holds it and the relays don't use it. */
    @Synchronized fun release(c: Context, who: String) { if (holders.remove(who) && holders.isEmpty() && !relays) end(c) }

    /** Erase everything: Tor stops now, whoever holds it. */
    @Synchronized fun halt(c: Context) { holders.clear(); relays = false; end(c) }

    /** Starts Tor inside the app for the relays, if it isn't running. */
    @Synchronized fun start(c: Context) { relays = true; launch(c) }

    @Synchronized private fun launch(c: Context) {
        if (rebinding || (bound != null && !ended)) return
        val now = android.os.SystemClock.elapsedRealtime()
        if (bound != null) {
            // It ended while bound. Bound again only a minute after that (a slow start is not an end), and only once the
            // old service is gone: binding again at once could keep the same, ended service alive.
            if (now - endedAt < 60_000) return
            end(c); rebinding = true
            val app = c.applicationContext
            android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
                synchronized(this) { rebinding = false; if (bound == null && (holders.isNotEmpty() || relays)) launch(app) }
            }, 3_000)
            return
        }
        startedAt = now; ended = false; connected = false
        val app = c.applicationContext
        receiver = object : BroadcastReceiver() {
            override fun onReceive(ctx: Context, i: Intent) {
                if (!connected) return // a broadcast from the service before this binding (its old instance ending)
                val status = i.getStringExtra(TorService.EXTRA_STATUS)
                on = status == TorService.STATUS_ON
                if (status == TorService.STATUS_STARTING || status == TorService.STATUS_ON) ended = false
                if (status == TorService.STATUS_STOPPING || status == TorService.STATUS_OFF) {
                    if (!ended) endedAt = android.os.SystemClock.elapsedRealtime()
                    ended = true
                }
            }
        }.also { LocalBroadcastManager.getInstance(app).registerReceiver(it, IntentFilter(TorService.ACTION_STATUS)) }
        bound = object : ServiceConnection {
            override fun onServiceConnected(n: ComponentName, b: IBinder) { service = (b as TorService.LocalBinder).service; connected = true }
            override fun onServiceDisconnected(n: ComponentName) { service = null; on = false }
        }.also { app.bindService(Intent(app, TorService::class.java), it, Context.BIND_AUTO_CREATE) }
    }

    /** The relays no longer need Tor: it stops (once nothing is bound to it), unless someone else holds it ([hold]). */
    @Synchronized fun stop(c: Context) { relays = false; if (holders.isEmpty()) end(c) }

    @Synchronized private fun end(c: Context) {
        val app = c.applicationContext
        bound?.let { runCatching { app.unbindService(it) } }
        receiver?.let { LocalBroadcastManager.getInstance(app).unregisterReceiver(it) }
        bound = null; receiver = null; service = null; on = false; ended = false; connected = false
    }

    /** Tor's SOCKS port once it has a circuit, else null. */
    fun socksPort(): Int? = service?.socksPort?.takeIf { on && it > 0 }

    /** The Tor Project's answer: {"IsTor": true, "IP": …}. */
    fun isTor(json: String): Boolean = runCatching { JSONObject(json).getBoolean("IsTor") }.getOrDefault(false)

    /** Asks the Tor Project, through [client] (which goes through Tor), whether traffic leaves through Tor. Blocking. */
    fun check(client: okhttp3.OkHttpClient, label: String = ""): Boolean = runCatching {
        client.newCall(okhttp3.Request.Builder().url(CHECK_URL).build()).execute().use { r ->
            val body = r.peekBody(4096).string()
            DebugTools.log("tor check $label: ${runCatching { JSONObject(body).optString("IP") }.getOrDefault("?")}")
            r.isSuccessful && isTor(body)
        }
    }.onFailure { DebugTools.log("tor check $label failed: $it") }.getOrDefault(false)
}
