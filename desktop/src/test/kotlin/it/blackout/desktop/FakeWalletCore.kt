package it.blackout.desktop

import it.shinobu.wallet.Json

/**
 * A stand-in for the wallet core's one door (it.shinobu.wallet.WalletCore.standIn), for the screens' tests: the same
 * JSON in and out, canned answers, no keys and no network. Its words are a published BIP39 test phrase, never a real
 * one, so pictures of them show nothing secret.
 */
class FakeWalletCore {
    val words = "scheme spot photo card baby mountain device kick cradle pact join borrow".split(" ")
    private val entropy = "9e885d952ad362caeb4efe34a8e91bd2"
    val address = "HAgk14JpMQLgt6rVgv7cBQFJWFto5Dqxi472uT3DKpqk"
    @Volatile var registered = false
    /** A receiver with a private wallet, and one without (public-format test addresses, no one's). */
    val friend = "7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU"
    val unregistered = "9WzDXwBbmkg8ZTbNMqUxvQRAyrZzDsGYdLVL9zYtAWWM"
    @Volatile var publicLamports = 1_500_000_000L
    @Volatile var privateLamports = 750_000_000L
    /** How long preparing a payment takes, as a proof does on a slow computer. */
    @Volatile var prepareDelayMs = 0L
    /** Every move confirmed: kind and receiver. */
    val confirmed = java.util.Collections.synchronizedList(mutableListOf<Pair<String, String?>>())
    /** The move prepared last: kind, lamports, receiver. */
    private var prepared: Triple<String, Long, String?>? = null
    /** The next confirm's outcome is unknown, and the first check of it too: as when a server took it and the chain is slow. */
    @Volatile var slowChain = false
    private var checks = 0
    /** A move sent while the chain was slow: it lands when its check settles. */
    private var held: Triple<String, Long, String?>? = null
    /** Every call's name, in order. */
    val calls = java.util.Collections.synchronizedList(mutableListOf<String>())

    fun call(request: ByteArray): ByteArray {
        @Suppress("UNCHECKED_CAST")
        val r = Json.read(String(request, Charsets.UTF_8)) as Map<String, Any?>
        val name = r["call"] as String
        calls += name
        val answer: Any? = when (name) {
            "version" -> ok("core" to "fake", "kit" to "fake", "local_test" to true)
            "phrase_new" -> ok("phrase" to words.joinToString(" "), "entropy" to entropy)
            "phrase_check" -> {
                val typed = (r["phrase"] as String).trim().lowercase().split(Regex("\\s+"))
                when {
                    typed.size != 12 -> error("phrase_length", "words" to typed.size.toLong())
                    typed.any { it.length < 3 } -> error("phrase_word", "position" to (typed.indexOfFirst { it.length < 3 } + 1).toLong())
                    typed != words -> error("phrase_checksum")
                    else -> ok("entropy" to entropy)
                }
            }
            "vault_seal" -> ok("vault" to "f1" + entropy)
            "phrase_show" -> ok("phrase" to words.joinToString(" "))
            "address_of" -> ok("address" to address)
            "wallet_open" -> ok("wallet" to 1L, "address" to address, "private_address" to "fake-private-address")
            "registration" -> ok("state" to if (registered) "yes" else "no")
            "balances" -> ok("public_lamports" to publicLamports, "private_lamports" to privateLamports)
            "activity" -> ok("entries" to listOf(
                mapOf("kind" to "received", "lamports" to 250_000_000L, "signature" to "s2", "slot" to 9L, "block_time" to System.currentTimeMillis() / 1000 - 3600, "recipients" to emptyList<String>()),
                mapOf("kind" to "deposit", "lamports" to 500_000_000L, "signature" to "s1", "slot" to 5L, "block_time" to System.currentTimeMillis() / 1000 - 86_400, "recipients" to emptyList<String>()),
            ))
            "prepare_register" -> ok("summary" to if (registered) null else mapOf(
                "id" to 1L, "kind" to "register", "to" to null, "lamports" to null, "fee_lamports" to 5_000L, "public_cost_lamports" to 1_591_880L,
                "public" to listOf("this wallet's address", "that it can now receive private payments"), "hidden" to emptyList<String>(),
                "last_valid_block_height" to 100L,
            ))
            "prepare_deposit" -> move("deposit", r["lamports"] as Long, null, cost = (r["lamports"] as Long) + 5_000L)
            "prepare_send" -> when {
                r["to"] == unregistered -> error("recipient_not_registered", "recipient" to unregistered)
                (r["lamports"] as Long) > privateLamports -> error("insufficient_private_balance", "requested" to r["lamports"], "available" to privateLamports)
                else -> { Thread.sleep(prepareDelayMs); move("send", r["lamports"] as Long, r["to"] as String, cost = 10_000L) }
            }
            "prepare_withdraw" -> move("withdraw", r["lamports"] as Long, r["to"] as String, cost = 10_000L)
            "confirm" -> if (slowChain) { held = prepared; prepared = null; checks = 0; error("outcome_unknown", "signature" to "fake-signature") } else {
                land(prepared); prepared = null
                ok("signature" to "fake-signature")
            }
            "settled" -> if (++checks < 2) error("outcome_unknown", "signature" to "fake-signature") else { land(held); held = null; slowChain = false; ok() }
            "cancel" -> { prepared = null; ok() }
            "wallet_close" -> ok()
            else -> error("invalid")
        }
        return Json.write(answer).toByteArray(Charsets.UTF_8)
    }

    /** What a confirmed move does: a listing when nothing else was prepared. */
    private fun land(m: Triple<String, Long, String?>?) {
        if (m == null) { registered = true; return }
        val (kind, lamports, to) = m
        confirmed += kind to to
        when (kind) {
            "deposit" -> { publicLamports -= lamports + 5_000L; privateLamports += lamports }
            "send" -> { publicLamports -= 10_000L; privateLamports -= lamports }
            else -> { publicLamports -= 10_000L; privateLamports -= lamports; if (to == address) publicLamports += lamports }
        }
    }

    private fun move(kind: String, lamports: Long, to: String?, cost: Long): Any {
        prepared = Triple(kind, lamports, to)
        val (public, hidden) = when (kind) {
            "deposit" -> listOf("this wallet's address", "the amount", "the time") to listOf("the private balance afterwards")
            "send" -> listOf("this wallet's address", "the receiver's address", "that a payment happened", "the time") to listOf("the amount", "the balance left")
            else -> listOf("this wallet's address", "the receiver's address", "the amount", "the time") to listOf("the private balance left")
        }
        return ok("summary" to mapOf("id" to 2L, "kind" to kind, "to" to to, "lamports" to lamports, "fee_lamports" to 5_000L,
            "public_cost_lamports" to cost, "public" to public, "hidden" to hidden, "last_valid_block_height" to 100L))
    }

    private fun ok(vararg fields: Pair<String, Any?>) = mapOf("ok" to mapOf(*fields))
    private fun error(code: String, vararg fields: Pair<String, Any?>) = mapOf("error" to mapOf("code" to code, "message" to code, *fields))
}
