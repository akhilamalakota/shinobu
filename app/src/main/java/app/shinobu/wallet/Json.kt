// Copied unchanged from Shinobu-wallet-core, kotlin/src/it/shinobu/wallet/Json.kt (see desktop/src/main/kotlin/it/blackout/desktop/wallet/README.md).
// Change it there and copy it again; the JNI name Java_it_shinobu_wallet_WalletCore_call depends on this package.
// A small JSON reader and writer, so the wallet layer needs no library. Objects become Map<String, Any?>, arrays
// List<Any?>, whole numbers Long (or ULong above Long's range), other numbers Double.
package it.shinobu.wallet

internal object Json {
    fun write(value: Any?): String = StringBuilder().also { write(value, it) }.toString()

    private fun write(value: Any?, out: StringBuilder) {
        when (value) {
            null -> out.append("null")
            is String -> {
                out.append('"')
                for (c in value) when {
                    c == '"' -> out.append("\\\"")
                    c == '\\' -> out.append("\\\\")
                    c == '\n' -> out.append("\\n")
                    c == '\r' -> out.append("\\r")
                    c == '\t' -> out.append("\\t")
                    c < ' ' -> out.append("\\u%04x".format(c.code))
                    else -> out.append(c)
                }
                out.append('"')
            }
            is Boolean, is Long, is Int, is ULong, is UShort, is Double -> out.append(value.toString())
            is Map<*, *> -> {
                out.append('{')
                var first = true
                for ((key, item) in value) {
                    if (!first) out.append(',')
                    first = false
                    write(key.toString(), out)
                    out.append(':')
                    write(item, out)
                }
                out.append('}')
            }
            is List<*> -> {
                out.append('[')
                value.forEachIndexed { index, item ->
                    if (index > 0) out.append(',')
                    write(item, out)
                }
                out.append(']')
            }
            else -> throw IllegalArgumentException("not JSON: ${value::class}")
        }
    }

    fun read(text: String): Any? {
        val reader = Reader(text)
        val value = reader.value()
        reader.space()
        require(reader.at == text.length) { "text after the JSON value" }
        return value
    }

    private class Reader(val text: String) {
        var at = 0

        fun space() {
            while (at < text.length && text[at].isWhitespace()) at++
        }

        fun value(): Any? {
            space()
            require(at < text.length) { "JSON ends early" }
            return when (text[at]) {
                '{' -> {
                    at++
                    val map = LinkedHashMap<String, Any?>()
                    space()
                    if (text[at] == '}') { at++; return map }
                    while (true) {
                        space()
                        val key = string()
                        space()
                        require(text[at++] == ':') { "':' expected" }
                        map[key] = value()
                        space()
                        when (text[at++]) { ',' -> continue; '}' -> return map; else -> throw IllegalArgumentException("',' or '}' expected") }
                    }
                    @Suppress("UNREACHABLE_CODE") map
                }
                '[' -> {
                    at++
                    val list = ArrayList<Any?>()
                    space()
                    if (text[at] == ']') { at++; return list }
                    while (true) {
                        list.add(value())
                        space()
                        when (text[at++]) { ',' -> continue; ']' -> return list; else -> throw IllegalArgumentException("',' or ']' expected") }
                    }
                    @Suppress("UNREACHABLE_CODE") list
                }
                '"' -> string()
                't' -> word("true", true)
                'f' -> word("false", false)
                'n' -> word("null", null)
                else -> number()
            }
        }

        private fun word(word: String, value: Any?): Any? {
            require(text.startsWith(word, at)) { "unknown word" }
            at += word.length
            return value
        }

        private fun number(): Any {
            val start = at
            while (at < text.length && (text[at].isDigit() || text[at] in "+-.eE")) at++
            val digits = text.substring(start, at)
            return digits.toLongOrNull() ?: digits.toULongOrNull() ?: digits.toDouble()
        }

        private fun string(): String {
            require(text[at++] == '"') { "string expected" }
            val out = StringBuilder()
            while (true) {
                when (val c = text[at++]) {
                    '"' -> return out.toString()
                    '\\' -> when (val escaped = text[at++]) {
                        'n' -> out.append('\n'); 'r' -> out.append('\r'); 't' -> out.append('\t')
                        'b' -> out.append('\b'); 'f' -> out.append('\u000c')
                        'u' -> { out.append(text.substring(at, at + 4).toInt(16).toChar()); at += 4 }
                        else -> out.append(escaped)
                    }
                    else -> out.append(c)
                }
            }
        }
    }
}
