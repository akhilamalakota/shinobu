package app.shinobu.mesh

import android.app.KeyguardManager
import android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG
import android.hardware.biometrics.BiometricManager.Authenticators.DEVICE_CREDENTIAL
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * The phone's own check that its owner is holding it, before the wallet shows its 12 words again or money leaves it
 * (the desktop's twin is desktop/.../wallet/Unlock.kt, the Mac's Touch ID). The phone's fingerprint, face or screen lock,
 * through Android's own prompt. Strict where [AppLock] is lenient: a phone with no screen lock answers [Answer.Unavailable],
 * and the wallet then shows no words and sends nothing.
 */
object Unlock {
    enum class Answer { Yes, No, Unavailable }

    /** What asks: the phone by default; tests answer themselves. It blocks while the person answers: never on the main thread. */
    @Volatile var ask: (String) -> Answer = ::system

    /** The screen the prompt shows over, while Shinobu is on screen (MainActivity sets it); null in the background. */
    @Volatile var activity: MainActivity? = null

    /** The prompt open right now, so it can be closed when the person leaves the page or the wallet is erased. */
    @Volatile private var open: CancellationSignal? = null

    /** Closes a prompt that is open: it counts as a "no". */
    fun cancel() { open?.cancel() }

    private fun system(reason: String): Answer {
        val a = activity ?: return Answer.No // not on screen: nobody to ask
        if (a.getSystemService(KeyguardManager::class.java)?.isDeviceSecure != true) return Answer.Unavailable
        val answered = CountDownLatch(1)
        val answer = java.util.concurrent.atomic.AtomicReference(Answer.No)
        val title = "Shinobu wallet"
        val what = reason.replaceFirstChar { it.uppercase() }
        if (Build.VERSION.SDK_INT < 30) {
            a.runOnUiThread { a.confirmCredential("$title: $what", no = { answer.set(Answer.No); answered.countDown() }, ok = { answer.set(Answer.Yes); answered.countDown() }) }
        } else {
            val signal = CancellationSignal().also { open = it }
            a.runOnUiThread {
                try {
                    BiometricPrompt.Builder(a).setTitle(title).setDescription(what)
                        .setAllowedAuthenticators(BIOMETRIC_STRONG or DEVICE_CREDENTIAL).build()
                        .authenticate(signal, a.mainExecutor, object : BiometricPrompt.AuthenticationCallback() {
                            override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult) { answer.set(Answer.Yes); answered.countDown() }
                            override fun onAuthenticationError(code: Int, why: CharSequence?) { answer.set(Answer.No); answered.countDown() }
                        })
                } catch (e: Exception) { answer.set(Answer.Unavailable); answered.countDown() }
            }
        }
        // A prompt left open ends as a "no".
        if (!answered.await(3, TimeUnit.MINUTES)) { open?.cancel(); answer.set(Answer.No) }
        open = null
        return answer.get()
    }
}
