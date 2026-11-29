package app.shinobu.mesh

import java.io.File
import java.util.concurrent.TimeUnit

/**
 * The computer's own check that its owner is at it, before the wallet shows its 12 words again. On a Mac:
 * `shinobu-unlock` (desktop/unlock/main.swift), Apple's Touch ID or login-password prompt. Elsewhere there is no such
 * check in Shinobu yet, so the answer is [Answer.Unavailable] and the words are not shown.
 */
object Unlock {
    enum class Answer { Yes, No, Unavailable }

    /** What asks: the computer by default; tests answer themselves. It blocks while the person answers. */
    @Volatile var ask: (String) -> Answer = ::system

    /**
     * The helper, in the app's own resources ("wallet/") and nowhere else: no setting or variable can point it at another
     * program that would always say yes. Tests answer through [ask] instead.
     */
    fun program(): File? = System.getProperty("compose.application.resources.dir")?.let { File(it, "wallet/shinobu-unlock") }

    /** The prompt open right now, so it can be closed when the person leaves, the wallet is erased or the app ends. */
    @Volatile private var open: Process? = null

    /** Closes a prompt that is open: it counts as a "no". */
    fun cancel() { open?.destroyForcibly() }

    init { Runtime.getRuntime().addShutdownHook(Thread { cancel() }) }

    private fun system(reason: String): Answer {
        if (!System.getProperty("os.name").lowercase().contains("mac")) return Answer.Unavailable
        val p = program()?.takeIf { it.canExecute() } ?: return Answer.Unavailable
        val run = runCatching { ProcessBuilder(p.path, reason).redirectErrorStream(true).start() }.getOrNull() ?: return Answer.Unavailable
        open = run
        try {
            // The prompt waits for the person; one that is left open ends as a "no".
            if (!run.waitFor(3, TimeUnit.MINUTES)) { run.destroyForcibly(); return Answer.No }
            // 0: proved; 2: this Mac can't ask. Anything else (cancelled, closed, the helper failed) is a "no".
            return when (run.exitValue()) { 0 -> Answer.Yes; 2 -> Answer.Unavailable; else -> Answer.No }
        } finally { open = null }
    }
}
