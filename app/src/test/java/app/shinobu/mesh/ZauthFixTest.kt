package app.shinobu.mesh

import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.File
import java.io.InputStream

/**
 * The fixes made after zauth's review of 2026-11-23: group names in invites and look-alikes, the join prompt's words,
 * a link opened again, blocks and Wi-Fi board posts, and the board's reading rules (spec/FORMAT.md, "Invites",
 * "Blocking", "Wi-Fi board"). The iPhone's ZauthFixTests check the same cases where the iPhone has the code.
 */
class ZauthFixTest {
    private fun unhex(s: String) = s.chunked(2).map { it.toInt(16).toByte() }.toByteArray()
    private fun hex(s: String) = s.toByteArray(Charsets.UTF_8).joinToString("") { "%02x".format(it) }
    private val vectors: List<Map<String, String>> =
        File("../spec/test-vectors.txt").readText(Charsets.UTF_8).split(Regex("\n\\s*\n")).map { block ->
            block.lines().filter { it.isNotBlank() && !it.startsWith("#") }.associate { it.substringBefore(": ") to it.substringAfter(": ") }
        }.filter { it["kind"] == "group-name" }
    private val code = "K7QF-2M9X-PA4T-W8RJ"; private val other = "HHHH-HHHH-HHHH-HHHH"

    // MARK: - Names in a link

    @Test fun groupNamesAreCleanedAndComparedAsTheVectorsSay() {
        assertEquals(20, vectors.size)
        for (v in vectors) {
            val name = v["name_hex"]?.let { String(unhex(it), Charsets.UTF_8) } ?: ""
            assertEquals(v.toString(), v["shown_hex"], hex(Invite.cleanName(name)))
            assertEquals(v.toString(), v["look_hex"].orEmpty(), hex(Invite.lookKey(name)))
        }
    }

    @Test fun aNameInALinkCannotHideACharacterOrRunBackwards() {
        // What the review used: a zero-width space, and a right-to-left override, in the name of an invite link.
        assertEquals("Family" to code, Invite.parse("shinobu://join?name=Fam%E2%80%8Bily&code=$code"))
        assertEquals("Family" to code, Invite.parse("shinobu://join?name=%E2%80%AEFamily&code=$code"))
        assertEquals("Group" to code, Invite.parse("shinobu://join?name=%E2%80%8B&code=$code"))
        assertEquals("Group" to code, Invite.parse("shinobu://join?code=$code"))
        // Capitals and ordinary names stay as written.
        assertEquals("Casa di Nonna" to code, Invite.parse("shinobu://join?name=Casa%20di%20Nonna&code=$code"))
        // Never longer than the limit, and never half a character.
        val long = Invite.cleanName("😀".repeat(30))
        assertTrue(long.length <= Invite.MAX_GROUP_NAME); assertFalse(long.last().isHighSurrogate())
    }

    @Test fun aLookAlikeNameIsFoundWhateverItIsMadeOf() {
        // The review's case: "Family" with a Cyrillic i. The old comparison (equal, ignoring case) called these different.
        val twin = "Famіly"
        assertFalse("Family".equals(twin, ignoreCase = true))
        assertTrue(Invite.looksLike("Family", twin))
        for (t in listOf("FAMILY", "Fam​ily", "‮Family", "Famíly", "Farnily", "Fami1y", "FamiIy", "Fаmily", "Ｆａｍｉｌｙ", " family "))
            assertTrue(t, Invite.looksLike("Family", t))
        for (t in listOf("Familia", "Family 2", "Fam", "Home", "Familyy")) assertFalse(t, Invite.looksLike("Family", t))
        // A capital and a small letter of another alphabet can draw like different Latin letters.
        assertTrue(Invite.looksLike("HOPA", "НОРА")); assertFalse(Invite.looksLike("hopa", "нора"))
    }

    @Test fun theTableOfLookAlikesIsTheSameOnBothApps() {
        val pairs = Invite.LOOKS.split(' ')
        assertEquals(65, pairs.size)
        for (p in pairs) {
            assertEquals(p, 2, p.codePointCount(0, p.length))
            val to = p.codePointAt(p.offsetByCodePoints(0, 1)); assertTrue(p, to in 'A'.code..'Z'.code || to in 'a'.code..'z'.code)
            assertFalse(p, p.codePointAt(0) < 0x80)
        }
        val sha = java.security.MessageDigest.getInstance("SHA-256").digest(Invite.LOOKS.toByteArray(Charsets.UTF_8)).joinToString("") { "%02x".format(it) }
        assertEquals("2600552f9510b8dcc7857c380829a16bb5a91f4a1d3d5b300b9dfcec73300970", sha)
    }

    // MARK: - The join prompt

    @Test fun thePromptSaysHowManyAdminsTheLinkNames() {
        val one = Invite.pin(ByteArray(33) { 1 }); val three = one + Invite.pin(ByteArray(33) { 2 }) + Invite.pin(ByteArray(33) { 3 })
        assertEquals(0, Invite.adminCount("")); assertEquals(1, Invite.adminCount(one)); assertEquals(3, Invite.adminCount(three))
        assertEquals(3, Invite.adminCount(Invite.pins("shinobu://join?name=Family&code=$code&admins=$three")))
        assertEquals("Code: $code\nThis link names 3 admins. Only they can let you in.", InviteFacts.text(code, three))
        assertEquals("This link names 1 admin. Only they can let you in.", InviteFacts.admins(one))
        assertTrue(InviteFacts.admins("").startsWith("This link names no admins."))
        // The person inviting sees the same number.
        assertTrue(InviteFacts.sent(three).startsWith("This invite names 3 admins.")); assertTrue(InviteFacts.sent(one).startsWith("This invite names 1 admin."))
        assertEquals("This invite names no admins.", InviteFacts.sent(""))
        // An admins item that isn't in the right form names nobody, and the prompt says so.
        assertEquals(0, Invite.adminCount(Invite.pins("shinobu://join?name=Family&code=$code&admins=zz")))
    }

    @Test fun aLinkOpenedAgainChangesNothing() {
        assertTrue(Invite.asks(code, current = null, pending = null))       // first run, a first link
        assertTrue(Invite.asks(code, current = other, pending = null))      // in a group, a link for another one
        assertFalse(Invite.asks(code, current = code, pending = null))      // the group in use
        assertFalse(Invite.asks(code, current = other, pending = code))     // the question for this code is on screen already
        assertFalse(Invite.asks(code, current = null, pending = code))
        assertTrue(Invite.asks(code, current = other, pending = "MMMM-MMMM-MMMM-MMMM")) // a link for yet another group is a new question
    }

    // MARK: - Blocks and the Wi-Fi board

    private val host = "aaaaaaaaaaaaaaaa"; private val someone = "bbbbbbbbbbbbbbbb"; private val group = "g1"

    @Test fun aBlockCoversAPhoneAndItsBoard() {
        // Blocked from a board post: saved under the phone's id, and the phone's own posts are hidden too.
        val fromBoard = setOf(Blocks.key(Blocks.EVERYONE, "web-$host"))
        assertEquals(setOf("everyone|$host"), fromBoard)
        assertTrue(Blocks.hides(fromBoard, Blocks.EVERYONE, "web-$host")); assertTrue(Blocks.hides(fromBoard, Blocks.EVERYONE, host))
        // Blocked from the phone's own post: its board's posts are hidden too (before, they still showed).
        val direct = setOf(Blocks.key(Blocks.EVERYONE, host))
        assertEquals(fromBoard, direct)
        assertTrue(Blocks.hides(direct, Blocks.EVERYONE, "web-$host")); assertTrue(Blocks.hides(direct, Blocks.EVERYONE, host))
        // Nobody else is hidden, and the block stays in its channel.
        assertFalse(Blocks.hides(direct, Blocks.EVERYONE, someone)); assertFalse(Blocks.hides(direct, Blocks.EVERYONE, "web-$someone"))
        assertFalse(Blocks.hides(direct, group, host)); assertFalse(Blocks.hides(direct, null, host)); assertFalse(Blocks.hides(emptySet(), Blocks.EVERYONE, host))
    }

    @Test fun blocksSavedByOlderVersionsStillCountAndNowCoverBoth() {
        val oldBoard = setOf("everyone|web-$host")          // saved from a board post, before this fix
        assertTrue(Blocks.hides(oldBoard, Blocks.EVERYONE, "web-$host")); assertTrue(Blocks.hides(oldBoard, Blocks.EVERYONE, host))
        assertFalse(Blocks.hides(oldBoard, group, host))
        val noChannel = setOf(host)                         // saved before blocks had a channel: everywhere
        assertTrue(Blocks.hides(noChannel, Blocks.EVERYONE, "web-$host")); assertTrue(Blocks.hides(noChannel, group, host)); assertTrue(Blocks.hides(noChannel, null, host))
        val noChannelBoard = setOf("web-$host")
        assertTrue(Blocks.hides(noChannelBoard, Blocks.EVERYONE, host)); assertTrue(Blocks.hides(noChannelBoard, null, "web-$host"))
        assertTrue(Blocks.viaBoard("web-$host")); assertFalse(Blocks.viaBoard(host))
    }

    // MARK: - The board's reading rules

    /** Counts what is read from it, one byte at a time, as the board reads. */
    private class Counting(private val inner: InputStream) : InputStream() { var reads = 0; override fun read(): Int { reads++; return inner.read() } }

    @Test fun aRequestHeadIsReadOnceAndEndsAtTheEmptyLine() {
        val head = "GET /messages HTTP/1.1\r\nHost: 192.168.43.1:8080\r\n\r\n"
        val inp = Counting(ByteArrayInputStream((head + "name=A&text=b").toByteArray()))
        assertEquals(head, BoardHttp.readHead(inp)); assertEquals(head.length, inp.reads) // the body is left for its reader
        assertNull(BoardHttp.readHead(ByteArrayInputStream("GET / HTTP/1.1\r\nHost: x\r\n".toByteArray())))        // ended before the empty line
        assertNull(BoardHttp.readHead(ByteArrayInputStream(ByteArray(0))))
        assertNull(BoardHttp.readHead(ByteArrayInputStream("GET / HTTP/1.1\n\n".toByteArray())))                    // bare line feeds are not the end
        // A head of exactly the most the board reads is taken; one byte more is not, and reading stops there.
        val fill = "GET / HTTP/1.1\r\nX: "; val full = fill + "a".repeat(BoardHttp.MAX_HEAD - fill.length - 4) + "\r\n\r\n"
        assertEquals(BoardHttp.MAX_HEAD, full.length); assertEquals(full, BoardHttp.readHead(ByteArrayInputStream(full.toByteArray())))
        val over = Counting(ByteArrayInputStream((fill + "a".repeat(20_000) + "\r\n\r\n").toByteArray()))
        assertNull(BoardHttp.readHead(over)); assertEquals(BoardHttp.MAX_HEAD, over.reads)
    }

    @Test fun readingALongHeadCostsNoMoreThanItsLength() {
        // The review measured the old loop, which copied everything read so far after each byte: 16 times slower on an
        // 8 KiB head. This one looks at each byte once; the old one is kept here only to compare.
        fun old(inp: InputStream): String? {
            val b = java.io.ByteArrayOutputStream()
            while (b.size() < 8192) {
                val c = inp.read(); if (c < 0) return null
                b.write(c); val a = b.toByteArray(); val n = a.size
                if (n >= 4 && a[n - 4] == 13.toByte() && a[n - 3] == 10.toByte() && a[n - 2] == 13.toByte() && a[n - 1] == 10.toByte()) return String(a, Charsets.UTF_8)
            }
            return null
        }
        val fill = "GET / HTTP/1.1\r\nX: "; val bytes = (fill + "a".repeat(8146 - fill.length - 4) + "\r\n\r\n").toByteArray()
        assertEquals(old(ByteArrayInputStream(bytes)), BoardHttp.readHead(ByteArrayInputStream(bytes)))
        fun time(f: (InputStream) -> String?): Long { repeat(50) { f(ByteArrayInputStream(bytes)) }; val t = System.nanoTime(); repeat(200) { f(ByteArrayInputStream(bytes)) }; return System.nanoTime() - t }
        val before = time(::old); val after = time { BoardHttp.readHead(it) }
        println("board head, 8146 bytes, 200 reads: old ${before / 200_000} us each, new ${after / 200_000} us each")
        assertTrue("old $before ns, new $after ns", after * 3 < before)
    }

    @Test fun aBrokenPercentEscapeIsAnAnswerNotAnException() {
        assertEquals(mapOf("name" to "Ann", "text" to "hello there"), BoardHttp.form("name=Ann&text=hello+there"))
        assertEquals(mapOf("name" to "Ann", "text" to "caffè 100%"), BoardHttp.form("name=Ann&text=caff%C3%A8%20100%25"))
        assertNull(BoardHttp.form("name=Ann&text=%zz"))   // the review's case: before, this ended the connection without an answer
        assertNull(BoardHttp.form("name=Ann&text=100%")); assertNull(BoardHttp.form("name=%2&text=x"))
        assertEquals(mapOf("" to ""), BoardHttp.form(""))
    }

    @Test fun aPageThatHasTheListIsSentOnlyItsStamp() {
        val list = """[{"t":"20:40","n":"Ann","x":"hello"}]"""
        assertEquals(list, BoardHttp.answer(null, list, 7))                                  // no since: the list itself, as before
        assertEquals("""{"at":7,"list":$list}""", BoardHttp.answer("", list, 7))             // the page's first ask
        assertEquals("""{"at":7,"list":$list}""", BoardHttp.answer("6", list, 7))
        assertEquals("""{"at":7}""", BoardHttp.answer("7", list, 7))                         // nothing new
        assertEquals("""{"at":7,"list":$list}""", BoardHttp.answer("7x", list, 7)); assertEquals("""{"at":7,"list":$list}""", BoardHttp.answer("-1", list, 7))
        assertNull(BoardHttp.query("/messages", "since")); assertEquals("", BoardHttp.query("/messages?since=", "since"))
        assertEquals("12", BoardHttp.query("/messages?since=12", "since")); assertEquals("12", BoardHttp.query("/messages?x=1&since=12&y", "since"))
        assertNull(BoardHttp.query("/messages?since", "since")); assertNull(BoardHttp.query("/messages?sinces=3", "since"))
    }

    @Test fun theListIsMadeOnceForEveryoneWhoAsksInTime() {
        val board = BoardList(2_000); var store = "[1]"
        val first = board.get(clock = 10_000, wall = 500_000) { store }
        assertEquals("[1]" to 500_000L, first); assertEquals(1, board.made)
        // The review's case: 200 asks in a row. Before, each one read the store and filtered every word again.
        repeat(200) { assertEquals(first, board.get(clock = 10_000L + it, wall = 500_000L + it) { store }) }
        assertEquals(1, board.made)
        // Made again after the time, but the stamp stays while nothing changed: pages keep getting the short answer.
        assertEquals(first, board.get(12_000, 502_000) { store }); assertEquals(2, board.made)
        // A new message: a new stamp, later than the last, also if the clock was set back in between.
        store = "[1,2]"
        val second = board.get(14_000, 100) { store }
        assertEquals("[1,2]", second.first); assertEquals(500_001L, second.second); assertEquals(3, board.made)
        // A post made through the board shows at once, not after the time.
        store = "[1,2,3]"; assertEquals(second, board.get(14_001, 504_001) { store })
        board.stale(); assertEquals("[1,2,3]" to 504_002L, board.get(14_002, 504_002) { store })
        // The forward clock starting over (a restart) doesn't keep an old list.
        store = "[4]"; assertEquals("[4]", board.get(5, 600_000) { store }.first)
    }

    @Test fun manyBrowsersAskingAtOnceMakeTheListOnce() {
        val board = BoardList(2_000); val makes = java.util.concurrent.atomic.AtomicInteger()
        val pool = java.util.concurrent.Executors.newFixedThreadPool(8); val start = java.util.concurrent.CountDownLatch(1)
        val asks = (1..40).map { pool.submit<Pair<String, Long>> { start.await(); board.get(1_000, 9_000) { makes.incrementAndGet(); Thread.sleep(20); "[]" } } }
        start.countDown(); val answers = asks.map { it.get() }.toSet(); pool.shutdown()
        assertEquals(1, makes.get()); assertEquals(setOf("[]" to 9_000L), answers)
    }

    @Test fun theWordFilterStillMasksTheSameWords() {
        // Its three patterns are now made once, not for every word: the answers must not change.
        assertEquals("•••• you", WordFilter.clean("fuck you")); assertEquals("•••••••• this", WordFilter.clean("fuuuuuck this"))
        assertEquals("Scunthorpe and puttanesca", WordFilter.clean("Scunthorpe and puttanesca"))
        assertTrue(WordFilter.offensive("FÜCK")); assertTrue(WordFilter.offensive("sh1t")); assertFalse(WordFilter.offensive("shoot")); assertFalse(WordFilter.offensive("aaa"))
        val text = (1..100).joinToString(" ") { "word$it" }
        val t = System.nanoTime(); repeat(200) { WordFilter.clean(text) }
        println("word filter, 100 words, 200 times: ${(System.nanoTime() - t) / 200_000} us each")
    }
}
