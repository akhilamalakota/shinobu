package app.shinobu.mesh

import it.shinobu.wallet.WalletCore
import java.io.File

/**
 * The desktop's side of the wallet's platform parts (the phone's is app/src/main/java/it/blackout/mesh/WalletHost.kt;
 * the shared service is Payments.kt). A packaged app ([locked]) takes nothing from outside: its own wallet library, the
 * Helius key its build packed, the app's own Tor. Outside a packaged app (tests, trying it out) environment variables
 * can give each of them.
 */
object WalletHost {
    private val resources: File? get() = System.getProperty("compose.application.resources.dir")?.let(::File)

    /** A packaged app (it has a resources folder): no variable may change what it loads, where it pays, or how. */
    fun locked(): Boolean = resources != null

    /** The chain asked for from outside: DARKPROOF_WALLET_CHAIN ("local", "devnet", "mainnet"); never in a packaged app. */
    fun chainFromOutside(): String? = if (locked()) null else System.getenv("DARKPROOF_WALLET_CHAIN")

    /**
     * The Helius key, as its file holds it: in a packaged app the one its build packed ("wallet/service.key"), outside one
     * the file named by DARKPROOF_WALLET_HELIUS_KEY_FILE. Payments checks its shape; nothing ever prints it.
     */
    fun serviceKey(): String? {
        val file = if (locked()) resources?.let { File(it, "wallet/service.key") }
            else System.getenv("DARKPROOF_WALLET_HELIUS_KEY_FILE")?.takeIf { it.isNotBlank() }?.let(::File)
        return file?.takeIf { it.isFile }?.let { runCatching { it.readText() }.getOrNull() }
    }

    /** A Tor port given from outside (DARKPROOF_WALLET_TOR_PORT, a Tor not started by the app); never in a packaged app. */
    fun torPortFromOutside(): Int? = if (locked()) null else System.getenv("DARKPROOF_WALLET_TOR_PORT")?.toIntOrNull()?.takeIf { it in 1..65535 }

    /**
     * The proving keys copied from outside into [into] (DARKPROOF_WALLET_KEYS, a folder laid out as the kit keeps them),
     * for the test chains; never in a packaged app. Only files of the right length are left alone.
     */
    fun seedProvingKeys(into: File) {
        if (locked()) return
        val from = System.getenv("DARKPROOF_WALLET_KEYS")?.takeIf { it.isNotBlank() }?.let(::File)?.takeIf { it.isDirectory } ?: return
        from.walkTopDown().filter { it.isFile && it.name.endsWith(".zopro") }.forEach { key ->
            val to = File(into, key.relativeTo(from).path)
            if (to.length() != key.length()) { to.parentFile.mkdirs(); key.copyTo(to, overwrite = true) }
        }
    }

    /**
     * Where the core's library is: in the app's own resources ("wallet/"), where the build puts it; outside a packaged app
     * it can be given with -Dshinobu.wallet.lib or DARKPROOF_WALLET_LIB.
     */
    fun library(): File? =
        // A packaged app loads its own library only: no variable can swap it for another.
        (if (locked()) null
         else (System.getProperty("shinobu.wallet.lib") ?: System.getenv("DARKPROOF_WALLET_LIB"))?.takeIf { it.isNotBlank() }?.let(::File))
            ?: resources?.let { File(it, "wallet/" + if (System.getProperty("os.name").lowercase().contains("win")) "shinobu_wallet.dll" else "libshinobu_wallet.dylib") }

    /** The core's library is loaded from [library] at its first call (the phones load theirs by name). */
    fun setUpLibrary() {
        WalletCore.load = { System.load((library()?.takeIf { it.isFile } ?: error("this copy of Shinobu has no wallet library")).canonicalPath) }
    }

    /** The phone keeps its window out of screenshots while the wallet shows; the desktop's words hide while the window is in the background. */
    fun secure(on: Boolean) {}

    /** A computer doesn't tilt: its wallet card stays flat, and no sensor runs. */
    @androidx.compose.runtime.Composable
    fun tilt(on: Boolean): androidx.compose.runtime.State<androidx.compose.ui.geometry.Offset> = flat
    private val flat = androidx.compose.runtime.mutableStateOf(androidx.compose.ui.geometry.Offset.Zero)

    /** The computer's own check, in the words its prompt uses. */
    const val checkName = "Touch ID or a password"
    const val checkYour = "Touch ID or your password"
}
