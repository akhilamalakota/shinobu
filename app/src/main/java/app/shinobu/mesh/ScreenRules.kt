package app.shinobu.mesh

import java.net.Inet4Address
import java.net.InetAddress

// Small rules the screens and the Wi-Fi board follow, kept apart from them so unit tests run: plain Kotlin, no Android
// dependencies. What the assistant is given is in Protocol.kt (AiContext).

/** Cutting text other people wrote. */
object Cut {
    /**
     * The start of [s], at most [max] UTF-16 units and never half a character: a cut inside a surrogate pair (an emoji)
     * leaves a broken string, which code outside the JVM, like the map's and the AI's, may not survive.
     */
    fun units(s: String, max: Int): String =
        if (s.length <= max) s else s.take(max.coerceAtLeast(0)).let { if (it.isNotEmpty() && it.last().isHighSurrogate()) it.dropLast(1) else it }
}

/** What the chat's header and the "Ask" toasts say about what can carry a message right now (design review L5). */
object ChatReach {
    /**
     * The line under the chat's title, in the iPhone's words (`Engine.reachLine`, re-check screens 2): phones in reach
     * first (and "online" when relays are linked too), else the relays with their number, else a LoRa radio ([radio]),
     * else nothing yet.
     */
    fun line(phones: Int, relays: Int, radio: Boolean): String = when {
        phones > 0 -> (if (phones == 1) "1 phone in reach" else "$phones phones in reach") + if (relays > 0) " · online" else ""
        relays > 0 -> "Online · $relays ${if (relays == 1) "relay" else "relays"}"
        radio -> "LoRa radio linked"
        else -> "No one in reach right now"
    }

    /** What a toast says when nothing can carry a message now: it waits on this device. */
    const val SAVED = "Saved. It goes out when a phone or the internet is in reach."

    /**
     * After "Ask", in the iPhone's words (`queuedToast`, re-check screens 1): "Sent the question to Marco" only when
     * something can carry it now ([inReach]), else "The question to Marco waits for a phone in reach". [to]: the person
     * asked; null for the whole group ("Ask if everyone is safe?").
     */
    fun asked(to: String?, inReach: Boolean): String {
        val what = "the question" + (to?.let { " to $it" } ?: "")
        return if (inReach) "Sent $what" else what.replaceFirstChar { it.uppercase() } + " waits for a phone in reach"
    }
}

/** How long a message alert stays (spec "Alerts"). */
object AlertLife {
    const val WEEK_MS = 7 * 24 * 3_600_000L

    /**
     * The timeout of an alert for a message dated [ts], posted at [now]: it goes a week after the message's date, before
     * the phone can delete the message itself, so its text doesn't outlive the message. A minute at least, for a message
     * that arrives that late; a week at most, for one dated ahead. [timerMs]: the group's timer for disappearing messages
     * (spec "Disappearing messages"), counted from arrival, which is about now: the alert ends when its message is due, or
     * earlier, never later.
     */
    fun timeout(ts: Long, now: Long, timerMs: Long? = null): Long =
        minOf((ts + WEEK_MS - now).coerceIn(60_000L, WEEK_MS), timerMs?.takeIf { it > 0 }?.coerceAtLeast(60_000L) ?: Long.MAX_VALUE)
}

/**
 * Keys for the rows of a list. A lazy list ends the app when two of its rows have the same key, so a key that was given
 * out before comes back with "#2", "#3"…: the same rows in the same order always get the same keys. One per list;
 * not thread-safe.
 */
class RowKeys {
    private val used = HashSet<String>()
    fun unique(key: String): String {
        var k = key; var n = 1
        while (!used.add(k)) k = "$key#${++n}"
        return k
    }
}

/** What a join prompt says about the invite link behind it, besides the name (spec "Invites"). Same words on the iPhone. */
object InviteFacts {
    /** How many admins the link names: only they can let the joining phone in. A link that names nobody is trusted to nobody in particular. */
    fun admins(pins: String): String = when (val n = Invite.adminCount(pins)) {
        0 -> "This link names no admins. Anyone who has the code could pose as the group."
        1 -> "This link names 1 admin. Only they can let you in."
        else -> "This link names $n admins. Only they can let you in."
    }

    /** The code and the admins, to compare with what the person who sent the invite sees. */
    fun text(code: String, pins: String) = "Code: $code\n${admins(pins)}"

    /** On the invite sheet of the person inviting: what the other phone's prompt will say, so the two can be compared. */
    fun sent(pins: String): String = when (val n = Invite.adminCount(pins)) {
        0 -> "This invite names no admins."
        1 -> "This invite names 1 admin. Your friend's phone shows the same number before joining."
        else -> "This invite names $n admins. Your friend's phone shows the same number before joining."
    }
}

/** Who the Wi-Fi board (WifiBoard.kt) serves. */
object BoardRules {
    /** Network interfaces that are not the Wi-Fi around this phone: mobile data and VPNs. */
    private val FAR_IFACES = listOf("rmnet", "ccmni", "dummy", "tun", "ppp", "wwan", "ipsec")

    /**
     * The first look at a caller, before it takes a place: an IPv4 address of a local network. The board is only ever
     * opened by its IPv4 address, and IPv6 link-local addresses are ones a caller makes up as many of as it likes.
     */
    fun mayEnter(peer: InetAddress?): Boolean = peer is Inet4Address && (peer.isSiteLocalAddress || peer.isLinkLocalAddress)

    /**
     * True if a caller is on the Wi-Fi around this phone: the board is for people who joined its Wi-Fi network or share
     * one with it, not for the mobile network, a VPN, or other apps on this phone. The kind of address a caller has
     * doesn't say that: an app on this phone that calls the phone's own Wi-Fi address has such an address, and so has
     * a stranger on a mobile or VPN network that hands out private addresses. So: [peer], the caller, is none of this
     * phone's [own] addresses; [local], the address of this phone it reached, is on an interface ([iface]) that isn't
     * mobile data or a VPN; and the caller is in that address's own network (its first [prefix] bits).
     * Anything that can't be told (no interface, no prefix) is not nearby.
     */
    fun nearby(peer: InetAddress?, local: InetAddress?, prefix: Int, iface: String?, own: Collection<InetAddress>): Boolean {
        if (!mayEnter(peer) || peer == null || peer in own) return false
        if (local !is Inet4Address || iface == null || FAR_IFACES.any { iface.startsWith(it) }) return false
        if (prefix !in 1..30) return false // 31 and 32 are point-to-point links, like mobile data
        val a = peer.address; val b = local.address
        return (0 until prefix).all { i -> (a[i / 8].toInt() shr (7 - i % 8)) and 1 == (b[i / 8].toInt() shr (7 - i % 8)) and 1 }
    }
}

/** Reading what a browser sends the board, and what the board keeps ready for the next one to ask. No Android in here: the tests run it. */
object BoardHttp {
    /** The longest request head the board reads. */
    const val MAX_HEAD = 8192
    private const val CR: Byte = 13; private const val LF: Byte = 10

    /**
     * A request's head, up to and with the empty line that ends it; null if the connection ends first or the head is
     * longer than [max]. Each byte is looked at once: the end can only be at a line feed, and nothing is copied until
     * the head is whole.
     */
    fun readHead(inp: java.io.InputStream, max: Int = MAX_HEAD): String? {
        val a = ByteArray(max); var n = 0
        while (n < max) {
            val c = inp.read(); if (c < 0) return null
            a[n++] = c.toByte()
            if (c == '\n'.code && n >= 4 && a[n - 4] == CR && a[n - 3] == LF && a[n - 2] == CR) return String(a, 0, n, Charsets.UTF_8)
        }
        return null
    }

    /** The fields of a posted form (`name=…&text=…`); null if a percent escape in it is broken, like `%zz`. */
    fun form(body: String): Map<String, String>? = try {
        body.split("&").associate { kv -> java.net.URLDecoder.decode(kv.substringBefore("="), "UTF-8") to java.net.URLDecoder.decode(kv.substringAfter("=", ""), "UTF-8") }
    } catch (_: IllegalArgumentException) { null }

    /** The value of [name] in a path's query (`/messages?since=12`), as written; null if it isn't there. */
    fun query(path: String, name: String): String? =
        path.substringAfter('?', "").split("&").firstOrNull { it.substringBefore("=") == name && it.contains('=') }?.substringAfter("=")

    /**
     * The answer to `GET /messages`. Without `since`, the list itself, as before. With it, the list and its [stamp]; or
     * only the stamp when [since] is that stamp, so a page that already shows this list is sent a few bytes, not all of it.
     */
    fun answer(since: String?, list: String, stamp: Long): String = when (since) {
        null -> list
        stamp.toString() -> """{"at":$stamp}"""
        else -> """{"at":$stamp,"list":$list}"""
    }
}

/**
 * The board's list of messages, made once and handed to every browser that asks within [freshMs]: making it reads the
 * whole message store and filters every word, and without this each request did that again. One maker at a time; the
 * others wait and get what it made. The stamp changes only when the list does. Thread-safe.
 */
class BoardList(private val freshMs: Long) {
    private var list = "[]"; private var stamp = 0L; private var madeAt = Long.MIN_VALUE
    /** How many times the list was made (the tests count them). */
    var made = 0; private set

    /**
     * The list and its stamp. [clock]: a time that only goes forward (ms), for how old the list is. [wall]: the time of
     * day (ms), which the stamp starts from. [make]: makes the list anew.
     */
    @Synchronized fun get(clock: Long, wall: Long, make: () -> String): Pair<String, Long> {
        if (madeAt == Long.MIN_VALUE || clock - madeAt >= freshMs || clock < madeAt) {
            val fresh = make(); made++
            if (stamp == 0L || fresh != list) { list = fresh; stamp = maxOf(wall, stamp + 1) }
            madeAt = clock
        }
        return list to stamp
    }

    /** Something changed that a browser should see at once (a post made through the board): the next ask makes the list anew. */
    @Synchronized fun stale() { madeAt = Long.MIN_VALUE }
}

/**
 * How many of the board's places one visitor holds at a time, by address: connections, and app downloads, which may
 * hold a worker for minutes. Without it one visitor could hold them all and nobody else got an answer. Only visitors
 * holding a place are remembered. Thread-safe.
 */
class BoardDoor(private val perClient: Int, private val inAll: Int = Int.MAX_VALUE) {
    private val held = HashMap<String, Int>()
    private var total = 0

    /** Takes a place for [client]; false if it holds its share already, or all are taken. Each true needs one [leave]. */
    @Synchronized fun enter(client: String): Boolean {
        val n = held[client] ?: 0
        if (n >= perClient || total >= inAll) return false
        held[client] = n + 1; total++
        return true
    }

    @Synchronized fun leave(client: String) {
        val n = held[client] ?: return
        if (n > 1) held[client] = n - 1 else held.remove(client)
        total--
    }

    /** Visitors holding a place now. */
    val clients: Int @Synchronized get() = held.size
}

/**
 * Which posts the board takes. They go worldwide under this phone's key, so: at most [perMinute] in any minute from
 * everyone together; at most [perClient] of those from one address, so one visitor can't use up everyone's; and
 * [gapMs] between two posts from one address. Only posts that were taken are remembered, and only for a minute, so
 * what is kept never grows past [perMinute] entries, however many addresses ask. Thread-safe.
 */
class BoardPosts(private val gapMs: Long, private val perMinute: Int, private val perClient: Int) {
    enum class Answer { TAKEN, WAIT, SHARE_USED, FULL }

    private val taken = ArrayDeque<Pair<Long, String>>() // time and address of each post of the last minute, oldest first

    @Synchronized fun ask(client: String, now: Long): Answer {
        taken.removeAll { now - it.first !in 0 until 60_000 } // over a minute old, or dated ahead because the clock was set back
        val mine = taken.filter { it.second == client }
        return when {
            mine.any { now - it.first < gapMs } -> Answer.WAIT
            mine.size >= perClient -> Answer.SHARE_USED
            taken.size >= perMinute -> Answer.FULL
            else -> { taken.addLast(now to client); Answer.TAKEN }
        }
    }

    /** Posts remembered now. */
    val remembered: Int @Synchronized get() = taken.size
}
