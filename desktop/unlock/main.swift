// shinobu-unlock: asks the Mac's owner to prove it is them, with Touch ID or the login password, through Apple's own
// prompt (LocalAuthentication). The wallet shows its 12 words again only after a yes. Built by the desktop app's build
// (desktop/build.gradle.kts, buildUnlock) on a Mac; nothing else uses it.
//
//   shinobu-unlock "<what it is for>"   exit 0: the owner proved it, 1: they cancelled or failed, 2: this Mac can't ask
//   shinobu-unlock --check              exit 0 if this Mac can ask, 2 if not; never shows a prompt
import Foundation
import LocalAuthentication

let arguments = CommandLine.arguments.dropFirst()
let context = LAContext()
var problem: NSError?
guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &problem) else {
    print("unavailable")
    exit(2)
}
if arguments.first == "--check" {
    print("available")
    exit(0)
}
let reason = arguments.first ?? "show your Shinobu wallet's 12 words"
let answered = DispatchSemaphore(value: 0)
var yes = false
context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
    yes = success
    answered.signal()
}
answered.wait()
print(yes ? "yes" : "no")
exit(yes ? 0 : 1)
