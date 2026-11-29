import SwiftUI
import CoreMotion
import CoreImage.CIFilterBuiltins

// The wallet's screens on the iPhone (the service is Payments.swift): its own tab, "Wallet", beside Home, Chat, Places,
// People and Ask, and a door to it in Settings > Payments (like the desktop's PaymentsPage.kt). Ported from the screens
// the desktop and Android share (app/.../WalletScreens.kt): the same pages in the same order, the same words, with
// "phone" for "computer". The tab and the Settings line are there only when this build carries the wallet
// (`Payments.available`) and high-risk mode is off.

#if canImport(CShinobuWallet)

/// The Wallet tab: the wallet, its pages, and its "send this?" sheet over them. Leaving the tab (another tab, an alert
/// that opens something else, high-risk mode) cancels what was prepared and closes an open prompt; the words leave the
/// screen (`walletLeft`, from MainView).
struct WalletTab: View {
    @ObservedObject private var pay = Payments.shared
    @ObservedObject private var ui = WalletUi.shared
    @ObservedObject private var risk = HighRisk.shared
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !risk.isOn { WalletBody() } // high-risk mode hides the wallet: someone made to open Shinobu sees no money in it
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
        }
        .safeAreaInset(edge: .top, spacing: 0) { // the header stays on glass at the top; the page scrolls under it
            header
                .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 10).backdropHeader().glassHeader()
        }
        .scrollDismissesKeyboard(.interactively)
        .tabBackdrop()
        .sheet(isPresented: confirming) { MoveSheet() }
        .fullScreenCover(isPresented: $ui.erasing) { EraseWalletScreen() }
        // Back on screen: Tor rested meanwhile, so the wallet reads again (and opens on Tor's new port).
        .onChange(of: phase) { _, now in if now == .active, pay.state.isOpen, ui.page == nil, pay.walletIsOpen { pay.refresh() } }
    }

    /// The tab's title; on one of the wallet's pages, the way back to the wallet; on the open wallet, Refresh.
    private var header: some View {
        HStack(spacing: 12) {
            if inPage {
                Button { back() } label: { RoundIcon(symbol: "chevron.left") }.accessibilityLabel("Back")
            }
            Text("Wallet").scaledFont(32, .heavy).tracking(-0.5).foregroundStyle(Theme.text)
                .lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if !inPage && pay.state.isOpen {
                Button(pay.reading ? "Reading…" : "Refresh") { pay.refresh() }.buttonStyle(GhostButton()).disabled(pay.reading)
            }
        }
        .frame(minHeight: 44)
    }

    private var inPage: Bool { ui.page != nil || ui.restoring }

    /// The move the wallet prepared, for the person's yes or no: closing the sheet is a no.
    private var confirming: Binding<Bool> {
        Binding(get: { pay.pending != nil && !risk.isOn }, set: { if !$0 { pay.cancel() } })
    }

    private func back() {
        if ui.page != nil { pay.abandon(); pay.forgetWords(); ui.page = nil; pay.outcome = nil } else { ui.restoring = false }
    }
}

/// Settings > Payments: what the wallet is, then into the Wallet tab (Settings closes), as the desktop's door does.
struct PaymentsPage: View {
    @ObservedObject private var pay = Payments.shared

    var body: some View {
        SettingsPage(title: "Payments") {
            if !pay.on {
                WalletIntro(create: { pay.create(); openTab() }, restore: { WalletUi.shared.restoring = true; openTab() })
            } else {
                Para("The wallet is on. Messaging never needs it.")
                Button { openTab() } label: { Label("Open the wallet", systemImage: "wallet.bifold.fill") }.buttonStyle(PrimaryButton())
            }
        }
    }

    private func openTab() { Nav.shared.sheet = nil; Nav.shared.tab = .wallet }
}

/// The wallet itself: its first page, its words, or the wallet.
private struct WalletBody: View {
    @ObservedObject private var pay = Payments.shared
    @ObservedObject private var ui = WalletUi.shared

    var body: some View {
        if ui.restoring && offOrFailed {
            RestorePage()
        } else {
            switch pay.state {
            case .off: WalletIntro(create: { pay.create() }, restore: { ui.restoring = true })
            case .busy(let what): Card { Text(what).scaledFont(16).foregroundStyle(Theme.dim) }
            case .words(let words, let asked): WordsPages(words: words, asked: asked).id(words)
            case .open(let address): OpenWallet(address: address)
            case .failed(let why):
                Card {
                    Para(why, 16, color: Theme.text)
                    HStack(spacing: 10) {
                        Button("Try again") { pay.retry() }.buttonStyle(GhostButton())
                        Button("I have 12 words") { ui.restoring = true }.buttonStyle(GhostButton())
                    }
                }
            }
        }
    }

    private var offOrFailed: Bool {
        switch pay.state { case .off, .failed: return true; default: return false }
    }
}

/// The wallet's first page, before it is switched on: what it does, in plain words, and the two ways in.
private struct WalletIntro: View {
    let create: () -> Void
    let restore: () -> Void
    @ObservedObject private var pay = Payments.shared

    var body: some View {
        Card {
            Text("Pay the people you talk to").scaledFont(20, .bold).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            Para("An optional wallet for SOL, with private payments through Solana Privacy Rings, made by Helius. Messaging never needs it.")
        }
        Card {
            WalletFact(icon: "eye.slash.fill", name: "Hidden", text: "How much you pay or get privately, and which coin.")
            WalletFact(icon: "globe", name: "Public", text: "Who pays whom, and when. Moving money in or out of the private balance is public, amount included.")
            WalletFact(icon: "shield.fill", name: "Through Tor", text: "The wallet always goes through Tor, on its own circuits. It needs the internet: it doesn't work in a blackout.")
            WalletFact(icon: "key.fill", name: "Your 12 words", text: "They are the only way back to this money. Shinobu can't recover them for you.")
        }
        if pay.chain == .mainnet { Chip("Real SOL: payments move real money") }
        Button(action: create) { Label("Switch on the wallet", systemImage: "wallet.bifold.fill") }.buttonStyle(PrimaryButton())
        Button("I have 12 words", action: restore).buttonStyle(SecondaryButton())
    }
}

/// A new wallet's words: shown, then three of them asked for. While Shinobu isn't in front (the app switcher, a
/// prompt, another app), and while the screen is recorded, mirrored or shared, the words are hidden, so a screen
/// glanced at or captured then shows nothing of them.
private struct WordsPages: View {
    let words: [String]
    let asked: [Int]
    @State private var step = 0 // 0: the words; 1 to 3: the word asked for
    @State private var wrong: String?
    @State private var shuffled: [String]
    @Environment(\.scenePhase) private var phase
    @State private var captured = CaptureWatch.now

    init(words: [String], asked: [Int]) {
        self.words = words; self.asked = asked
        _shuffled = State(initialValue: words.shuffled())
    }

    var body: some View {
        if step == 0 {
            Card {
                Text("Your 12 words").scaledFont(20, .bold).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                Para("Write them on paper, in this order. They are the only way back to this money if this phone is lost, broken or erased. Never type them anywhere else, and never show them to anyone: no one from Shinobu will ever ask for them.")
            }
            .background(CaptureWatch { captured = $0 })
            if phase == .active && !captured { WordGrid(words: words) } else { HiddenCard(captured: captured) }
            Button("I wrote them down") { step = 1; wrong = nil }.buttonStyle(PrimaryButton())
        } else {
            let at = asked[step - 1]
            Card {
                Text("Which is word \(at + 1)?").scaledFont(20, .bold).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                Para("Look at your paper. \(["First", "Second", "Last"][step - 1]) of three words.")
            }
            .background(CaptureWatch { captured = $0 })
            if phase == .active && !captured {
                ThreeColumns {
                    ForEach(shuffled, id: \.self) { word in
                        Button { pick(word, at: at) } label: {
                            Text(word).scaledFont(17, .semibold).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(Theme.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else { HiddenCard(captured: captured) }
            if let wrong { Para(wrong, 15, .semibold, color: Theme.text) }
            Button("Show the words again") { step = 0; wrong = nil }.buttonStyle(QuietButton())
        }
    }

    private func pick(_ word: String, at: Int) {
        if word != words[at] { wrong = "That's not word \(at + 1). Check your paper, or show the words again." }
        else if step == asked.count { Payments.shared.wordsChecked() }
        else { step += 1; wrong = nil }
    }
}

/// The 12 words in order, three to a line, numbered: the same look when they are shown again.
private struct WordGrid: View {
    let words: [String]
    var body: some View {
        ThreeColumns {
            ForEach(Array(words.enumerated()), id: \.offset) { i, word in
                HStack(spacing: 10) {
                    Text("\(i + 1)").scaledFont(13).foregroundStyle(Theme.dim).lineLimit(1)
                    Text(word).scaledFont(17, .semibold).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12).frame(minHeight: 48)
                .background(Theme.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct ThreeColumns<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) { content() }
    }
}

private struct HiddenCard: View {
    /// Hidden because the screen is recorded, mirrored or shared, not because Shinobu is in the background.
    var captured = false
    var body: some View {
        Card { Para(captured ? "Hidden while this screen is recorded or shared. Stop the recording or sharing to see them." : "Hidden while Shinobu is in the background.", 15) }
    }
}

/// Says whether this phone's screen is being recorded, mirrored or shared (screen recording, AirPlay, a cable to a
/// computer, a FaceTime screen share), now and whenever that changes. iOS can't stop any of them, but what is secret
/// can leave the screen meanwhile. Takes no room and can't be seen.
private struct CaptureWatch: UIViewRepresentable {
    let changed: (Bool) -> Void

    /// Whether the screen is captured right now: a page starts from this, so not even its first frame shows what it hides.
    static var now: Bool {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.contains { $0.traitCollection.sceneCaptureState == .active } || testing
    }

    #if DEBUG
    static let testing = CommandLine.arguments.contains("seemsCaptured") // for tests: as if the screen were recorded
    #else
    static let testing = false
    #endif

    func makeUIView(context: Context) -> Probe { Probe(changed) }
    func updateUIView(_ v: Probe, context: Context) { v.changed = changed }

    final class Probe: UIView {
        var changed: (Bool) -> Void
        init(_ changed: @escaping (Bool) -> Void) {
            self.changed = changed
            super.init(frame: .zero)
            isUserInteractionEnabled = false; isAccessibilityElement = false; isHidden = true
            registerForTraitChanges([UITraitSceneCaptureState.self]) { (v: Probe, _: UITraitCollection) in v.report() }
        }
        required init?(coder: NSCoder) { nil }
        override func didMoveToWindow() { super.didMoveToWindow(); if window != nil { report() } }
        private func report() {
            let on = traitCollection.sceneCaptureState == .active || CaptureWatch.testing
            DispatchQueue.main.async { self.changed(on) }
        }
    }
}

/// "I have 12 words": the wallet comes back from them. They are typed into a secure field: only the phone's own
/// keyboard (no keyboard from another app), no suggestions, no Copy or Cut. How many were typed shows under it, and the
/// words as typed can be shown to check them against the paper.
private struct RestorePage: View {
    @ObservedObject private var pay = Payments.shared
    @State private var words = ""
    @State private var why: String?
    @State private var busy = false
    @State private var showTyped = false
    @State private var captured = CaptureWatch.now
    @Environment(\.scenePhase) private var phase

    private var typed: [String] { words.split(whereSeparator: { $0.isWhitespace }).map(String.init) }
    private var count: Int { typed.count }

    var body: some View {
        Card {
            Text("Your 12 words").scaledFont(20, .bold).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            Para("Type them in order, with a space between them. In other Solana wallets the same words open this wallet's public balance; its private balance needs a wallet made for Privacy Rings, such as this one.")
            if pay.onDisk {
                Para("The wallet on this phone can't be opened. These words replace it here; its own 12 words still bring it back.", 15, .semibold, color: Theme.text)
            }
        }
        .background(CaptureWatch { captured = $0 })
        if phase == .active && !captured {
            InputField(label: "12 words") {
                SecureWords(text: $words, placeholder: "word word word …")
                    .frame(minHeight: 54)
                    .onChange(of: words) { _, _ in why = nil }
            }
            HStack(spacing: 12) {
                Para(count == 0 ? "Typed as dots. A space between words." : "\(count) of 12 words typed", 15)
                if count > 0 {
                    Button(showTyped ? "Hide them" : "Show them") { showTyped.toggle() }.buttonStyle(GhostButton())
                }
            }
            if showTyped && count > 0 { WordGrid(words: typed) } // to check against the paper; nothing here can be copied
        } else { HiddenCard(captured: captured) }
        Button(busy ? "Opening…" : "Open my wallet") { go() }.buttonStyle(PrimaryButton()).disabled(busy || count < 12)
        if let why { Para(why, 15, .semibold, color: Theme.text) }
    }

    private func go() {
        guard !busy, count >= 12 else { return }
        busy = true; why = nil
        pay.restore(words) { problem in
            busy = false; why = problem
            if problem == nil { words = ""; showTyped = false; WalletUi.shared.restoring = false }
        }
    }
}

/// The field the 12 words are typed into: a secure text field, so iOS uses only its own keyboard (never one from another
/// app, which could keep what is typed), learns and suggests nothing, and offers no Copy or Cut. iOS empties a secure
/// field when it is typed into again after leaving it; here each change is made by hand, so what was typed stays.
private struct SecureWords: UIViewRepresentable {
    @Binding var text: String
    let placeholder: String

    func makeUIView(context: Context) -> UITextField {
        let f = UITextField()
        f.isSecureTextEntry = true
        f.autocorrectionType = .no; f.autocapitalizationType = .none; f.spellCheckingType = .no
        f.smartDashesType = .no; f.smartQuotesType = .no; f.smartInsertDeleteType = .no
        f.keyboardType = .asciiCapable; f.returnKeyType = .done
        f.textContentType = nil
        f.font = .preferredFont(forTextStyle: .body); f.adjustsFontForContentSizeCategory = true
        f.textColor = UIColor(Theme.text); f.tintColor = UIColor(Theme.text)
        f.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.foregroundColor: UIColor(Theme.faint)])
        f.accessibilityLabel = "12 words"
        f.delegate = context.coordinator
        f.setContentHuggingPriority(.defaultLow, for: .horizontal)
        f.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return f
    }

    func updateUIView(_ f: UITextField, context: Context) {
        context.coordinator.text = $text
        if f.text != text { f.text = text }
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }

        func textField(_ f: UITextField, shouldChangeCharactersIn range: NSRange, replacementString s: String) -> Bool {
            let now = (f.text ?? "") as NSString
            let next = now.replacingCharacters(in: range, with: s)
            f.text = next
            text.wrappedValue = next
            // The caret goes where the change ended.
            if let at = f.position(from: f.beginningOfDocument, offset: range.location + (s as NSString).length) {
                f.selectedTextRange = f.textRange(from: at, to: at)
            }
            return false
        }

        func textFieldShouldReturn(_ f: UITextField) -> Bool { f.resignFirstResponder(); return true }
    }
}

/// The open wallet: what it holds, how others pay it, what happened.
private struct OpenWallet: View {
    let address: String
    @ObservedObject private var pay = Payments.shared
    @ObservedObject private var ui = WalletUi.shared

    var body: some View {
        Group {
            if let page = ui.page {
                if page == "words" { WordsAgainPage() } else { MovePage(kind: page, own: address) }
            } else {
                main
            }
        }
        // A wallet opened earlier reads again; one being opened right now reads by itself once it is open.
        .onAppear { if pay.walletIsOpen { pay.refresh() } }
    }

    @ViewBuilder private var main: some View {
        BalanceCard(address: address)
        MoveActions()
        if let p = pay.problem {
            Card {
                Para(p, 15, color: Theme.text)
                Button("Try again") { pay.refresh() }.buttonStyle(GhostButton())
            }
        }
        if pay.checking { Card { Para("Waiting for the phone's check (\(Unlock.checkYour)) before the money leaves…", 16) } }
        if pay.unsettled != nil {
            Card {
                Text("Waiting for the chain").scaledFont(16, .semibold).foregroundStyle(Theme.text)
                Para("The last move was sent and isn't confirmed yet. Shinobu checks it every half minute; nothing new can be sent until it settles.", 14)
            }
        } else if pay.inFlight != nil {
            Card {
                Text("Waiting for the chain").scaledFont(16, .semibold).foregroundStyle(Theme.text)
                Para("Shinobu stopped while the last move was being sent, so it may have reached the chain. Nothing new can be sent until Shinobu has read the chain again, a few minutes after that move.", 14)
            }
        }
        if let o = pay.outcome {
            Card {
                Para(o, 16, .semibold, color: Theme.text)
                Button("OK") { pay.outcome = nil }.buttonStyle(GhostButton())
            }
        }
        Card {
            Text("Receive").scaledFont(18, .bold).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            Para("This wallet's address. It is public: the same address is on the chain with every payment.", 14)
            Text(address).scaledFont(15, design: .monospaced).foregroundStyle(Theme.text).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Button("Copy address") { Clipboard.copy(address); Nav.shared.toast("Copied") }.buttonStyle(GhostButton())
            switch pay.registration {
            case .yes:
                WalletFact(icon: "checkmark.circle.fill", name: "Others can pay you privately", text: "They send to this address; how much stays hidden.")
            case .no:
                Para("Before others can pay you privately, your wallet is listed on the chain. Anyone can then see that this address has a private wallet.", 14)
                Button(pay.moving ? "Preparing…" : "Let others pay me privately") { pay.prepareRegister() }
                    .buttonStyle(PrimaryButton()).disabled(pay.moving || pay.waitingForChain)
            case .conflict:
                Para("The chain lists other keys for this address. Shinobu doesn't change them.", 14)
            case nil:
                EmptyView()
            }
        }
        Card {
            Text("History").scaledFont(18, .bold).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            if pay.history.isEmpty { Para("Nothing yet.", 15) }
            else { ForEach(Array(pay.history.enumerated()), id: \.offset) { _, e in HistoryRow(entry: e) } }
        }
        // This wallet: its words again (after the phone's own check), and erasing it alone.
        RowCard {
            Button { pay.outcome = nil; ui.page = "words" } label: {
                HStack(spacing: 8) {
                    RowLabel(icon: "key.fill", title: "Show the 12 words", detail: "After the phone's own check: \(Unlock.checkYour)")
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").scaledFont(14, .semibold).foregroundStyle(Theme.decor).accessibilityHidden(true)
                }
                .frame(minHeight: 44).padding(.vertical, 8).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            ActionRow(icon: "trash.fill", title: "Erase this wallet", tint: Theme.help) { ui.erasing = true }
        }
    }
}

/// The balance card: a tap turns it over, in 3D, to the wallet's address as a QR code to scan; another tap turns it
/// back, with a light tap of the phone at the half-turn. It leans a few degrees as the phone tilts, only while it can
/// be seen: in sight in the scroll view, with no "send this?" sheet and no lock over it, the app in front. Calm (Reduce
/// Motion, Low Power Mode, Battery saver): the two sides cross-fade and the card stays flat.
private struct BalanceCard: View {
    let address: String
    @State private var turned = false // the back is up
    @ObservedObject private var pay = Payments.shared
    @ObservedObject private var lock = AppLock.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @AppStorage("saver") private var saver = false
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var onScreen = false
    @State private var inSight = true // part of it within the scroll view's frame

    var body: some View {
        let calm = reduceMotion || lowPower || saver
        let seen = onScreen && inSight && pay.pending == nil && !lock.isLocked && phase == .active
        Tilting(active: seen && !calm) {
            Button {
                if calm { withAnimation(.easeInOut(duration: 0.25)) { turned.toggle() } }
                else { withAnimation(.spring(response: 0.6, dampingFraction: 0.78)) { turned.toggle() } }
            } label: {
                FlipCard(angle: calm ? 0 : turned ? 180 : 0, backUp: turned, calm: calm) {
                    BalanceFront().cardFace()
                } back: {
                    AddressBack(address: address).cardFace()
                }
            }
            .buttonStyle(PressScale())
        }
        .accessibilityHint(turned ? "Shows the balance" : "Shows this wallet's address as a QR code")
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .onScrollVisibilityChange(threshold: 0.05) { inSight = $0 }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }
}

/// `content`, leaning a few degrees as the phone tilts (`CardTilt`) while `active`; the phone's motion is read only
/// then. As the phone moves only this redraws, not what it holds.
private struct Tilting<Content: View>: View {
    let active: Bool
    let content: Content
    @StateObject private var tilt = CardTilt()

    init(active: Bool, @ViewBuilder content: () -> Content) {
        self.active = active; self.content = content()
    }

    var body: some View {
        content
            .rotation3DEffect(.degrees(tilt.lean.height), axis: (x: 1, y: 0, z: 0), perspective: 0.4)
            .rotation3DEffect(.degrees(tilt.lean.width), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
            .onAppear { if active { tilt.start() } }
            .onDisappear { tilt.stop() }
            .onChange(of: active) { _, now in if now { tilt.start() } else { tilt.stop() } }
    }
}

/// Two sides of a card turned `angle` degrees around its upright axis: the front up to the half-turn, then the back.
/// `calm`: no turning; `backUp` says which side shows, and the change of opacity cross-fades them.
private struct FlipCard<Front: View, Back: View>: View, Animatable {
    var angle: Double
    let backUp: Bool
    let calm: Bool
    @ViewBuilder let front: () -> Front
    @ViewBuilder let back: () -> Back

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        let showBack = calm ? backUp : cos(angle * .pi / 180) < 0
        SameHeight {
            front().opacity(showBack ? 0 : 1).accessibilityHidden(showBack)
            back().rotation3DEffect(.degrees(calm ? 0 : 180), axis: (x: 0, y: 1, z: 0)) // turned with the card, it reads the right way
                .opacity(showBack ? 1 : 0).accessibilityHidden(!showBack)
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        .sensoryFeedback(.impact(weight: .light), trigger: showBack) // at the half-turn, as the other side comes up
    }
}

/// Both sides of the card as tall as the taller one, one on top of the other.
private struct SameHeight: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for s in subviews { s.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
    }
}

private extension View {
    /// One side of the balance card: the logo's shape, filling the card.
    func cardFace() -> some View {
        padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(VaultShape().fill(Theme.card))
            .contentShape(VaultShape())
    }
}

/// The card's front: the balance, private first, then public, and whether it is up to date.
private struct BalanceFront: View {
    @ObservedObject private var pay = Payments.shared

    var body: some View {
        let b = pay.balances
        let fresh = b != nil && pay.problem == nil
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Circle().fill(fresh ? Theme.safe : Theme.faint).frame(width: 9, height: 9).accessibilityHidden(true)
                Text(pay.connecting ? "Connecting through Tor…" : pay.reading ? "Reading the chain…" : fresh ? "Up to date" : "Not connected")
                    .scaledFont(15, .semibold).foregroundStyle(fresh ? Theme.safe : Theme.dim)
                Spacer(minLength: 8)
                Image(systemName: "qrcode").scaledFont(15, .semibold).foregroundStyle(Theme.decor).accessibilityHidden(true)
            }
            HStack(alignment: .lastTextBaseline, spacing: 10) {
                Text(b.map { Payments.sol($0.privateLamports) } ?? "–").scaledFont(64, .black).foregroundStyle(Theme.text)
                    .lineLimit(1).minimumScaleFactor(0.4)
                Text("SOL").scaledFont(22, .bold).foregroundStyle(Theme.dim)
            }
            .accessibilityElement(children: .combine)
            Text("Private balance").scaledFont(15, .semibold).foregroundStyle(Theme.dim)
            Para("Public: \(b.map { Payments.sol($0.publicLamports) } ?? "–") SOL, for network fees and to move in. Anyone can see the public balance, and what is moved in or out.", 14)
        }
        .multilineTextAlignment(.leading)
    }
}

/// The card's back: the wallet's public address as a QR code, black on white, and in letters beside it (under it, at
/// the largest text sizes), with what paying it means: an ordinary wallet that scans it pays in public.
private struct AddressBack: View {
    let address: String
    @ObservedObject private var pay = Payments.shared
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var code: CGImage?

    var body: some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
                                                  : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
        layout {
            Group {
                if let code {
                    Image(decorative: code, scale: 1).resizable().interpolation(.none).aspectRatio(1, contentMode: .fit)
                } else {
                    Color.white
                }
            }
            .frame(width: 128, height: 128)
            .padding(10) // the white quiet zone scanners need around the code
            .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityLabel("QR code of this wallet's address")
            VStack(alignment: .leading, spacing: 8) {
                Text("Scan to pay this wallet").scaledFont(17, .bold).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                Text(address).scaledFont(13, design: .monospaced).foregroundStyle(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Address: \(address)")
                Text(pay.registration == .yes ? "Privately only from a wallet made for Privacy Rings; other wallets pay in public."
                                              : "Until this wallet is listed (under Receive), payments to it are public.")
                    .scaledFont(13).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: .infinity) // in the middle of the card, however tall the front makes it
        .task(id: address) {
            if let c = Self.made, c.address == address { code = c.image; return } // drawn on an earlier visit
            let text = address
            let image = await Task.detached(priority: .userInitiated) { Self.qr(text) }.value
            if let image { Self.made = (text, image) }
            code = image
        }
    }

    /// The last code drawn, so coming back to the Wallet tab doesn't draw it again. Main thread.
    private static var made: (address: String, image: CGImage)?
    /// One drawing context for every code: making one is costly, and it can be used from any thread.
    nonisolated private static let context = CIContext()

    /// One pixel per module: drawn without smoothing, it stays sharp at any size. Off the main thread.
    nonisolated private static func qr(_ text: String) -> CGImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage else { return nil }
        return context.createCGImage(out, from: out.extent)
    }
}

/// How far the card leans, in degrees, from the phone's tilt (Core Motion): it follows the phone as it turns and comes
/// back to flat as the phone is held still, so it doesn't matter how the phone is held. Main thread.
private final class CardTilt: ObservableObject {
    /// Around the upright axis (width) and the level one (height), at most `most` degrees each way.
    @Published private(set) var lean = CGSize.zero
    private let motion = CMMotionManager()
    private var rest: (x: Double, y: Double)?
    private static let most = 6.0

    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        rest = nil
        motion.deviceMotionUpdateInterval = 1.0 / 20
        motion.startDeviceMotionUpdates(to: .main) { [weak self] d, _ in
            guard let self, let g = d?.gravity else { return }
            var r = self.rest ?? (g.x, g.y)
            r = (r.x + (g.x - r.x) * 0.03, r.y + (g.y - r.y) * 0.03) // the resting hold follows slowly, over a second or two
            self.rest = r
            let m = Self.most
            let next = CGSize(width: max(-m, min(m, (g.x - r.x) * 40)), height: max(-m, min(m, -(g.y - r.y) * 40)))
            // Less than a quarter of a degree moves the card's edge by less than a pixel: not worth a redraw.
            if abs(next.width - self.lean.width) > 0.25 || abs(next.height - self.lean.height) > 0.25 { self.lean = next }
        }
    }

    func stop() {
        guard motion.isDeviceMotionActive || lean != .zero else { return }
        motion.stopDeviceMotionUpdates()
        rest = nil
        lean = .zero
    }

    deinit { motion.stopDeviceMotionUpdates() }
}

private struct HistoryRow: View {
    let entry: WalletActivity
    var body: some View {
        let (what, sign): (String, String) = {
            switch entry.kind {
            case "deposit": return ("Moved in", "+")
            case "received": return ("Received", "+")
            case "sent": return ("Paid", "−")
            case "withdrawal": return ("Moved out", "−")
            default: return ("To yourself", "")
            }
        }()
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(what).scaledFont(16, .semibold).foregroundStyle(Theme.text).lineLimit(1)
                if let t = entry.blockTime { Text(ago(t * 1000, Date())).scaledFont(13).foregroundStyle(Theme.dim).lineLimit(1) }
            }
            Spacer(minLength: 8)
            Text("\(sign)\(Payments.sol(entry.lamports)) SOL").scaledFont(16, .semibold).foregroundStyle(Theme.text).lineLimit(1)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

/// What "All" keeps back when moving in: the public balance pays every network fee.
private let feeReserve: UInt64 = 10_000_000 // 0.01 SOL

/// The wallet's three moves, under its balance. Until the wallet is listed, it has no private balance to move. On a
/// phone the words need the room: the three buttons go without icons.
private struct MoveActions: View {
    @ObservedObject private var pay = Payments.shared

    var body: some View {
        let listed = pay.registration == .yes
        let free = !pay.moving && !pay.waitingForChain
        HStack(spacing: 10) {
            move("Pay", "pay")
            move("Move in", "in")
            move("Move out", "out")
        }
        .disabled(!(listed && free))
        switch pay.registration {
        case .no: Para("Pay and move need the wallet listed first (below, under Receive).", 14)
        case .conflict: Para("This address is listed with other keys, so this wallet can't pay or move privately.", 14)
        default: EmptyView()
        }
    }

    private func move(_ title: String, _ page: String) -> some View {
        Button { pay.outcome = nil; WalletUi.shared.page = page } label: { Text(title).lineLimit(1).minimumScaleFactor(0.7) }
            .buttonStyle(SecondaryButton())
    }
}

/// Pay, Move in or Move out (`kind`: "pay", "in", "out"): the address and the amount, checked as they are typed, then
/// "Review", which has the core prepare the move (for a payment, with its proof) and shows it in full before anything is
/// signed (`MoveSheet`).
private struct MovePage: View {
    let kind: String
    let own: String
    @ObservedObject private var pay = Payments.shared
    @State private var to = ""
    @State private var amount = ""

    private var available: UInt64? {
        guard let b = pay.balances else { return nil }
        return kind == "in" ? (b.publicLamports > feeReserve ? b.publicLamports - feeReserve : 0) : b.privateLamports
    }

    private var why: String? {
        let lamports = Payments.lamports(amount)
        if kind != "in" && to.isEmpty { return "Paste the address." }
        if kind != "in" && !Payments.looksLikeAddress(to) { return "That isn't a Solana address." }
        if kind == "pay" && to == own { return "That is this wallet's own address." }
        if amount.trimmingCharacters(in: .whitespaces).isEmpty { return "Type an amount." }
        if amount.contains(",") { return "Use a point for decimals, like 0.25." }
        guard let lamports else { return "Type an amount like 0.25, with at most 9 digits after the point." }
        if let available, lamports > available { return "More than is available." }
        return nil
    }

    var body: some View {
        Card {
            Text(kind == "pay" ? "Pay" : kind == "in" ? "Move in" : "Move out").scaledFont(20, .bold).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            Para(kind == "pay" ? "Privately: how much stays hidden. Your address and theirs are public, and so is the time."
                 : kind == "in" ? "From your public balance into your private one. Moving in is public: anyone can see the amount."
                 : "From your private balance to a public address. Moving out is public: anyone can see the amount and the address.")
        }
        if kind != "in" {
            // While the move is prepared, what was typed can't change: the sheet that follows is about exactly this.
            InputField(label: "To") {
                TextField("", text: $to, prompt: Text("Solana address").foregroundColor(Theme.faint))
                    .autocorrectionDisabled(true).textInputAutocapitalization(.never).keyboardType(.asciiCapable)
                    .onChange(of: to) { _, now in
                        let clean = now.trimmingCharacters(in: .whitespacesAndNewlines)
                        if clean != now { to = clean }
                        pay.outcome = nil
                    }
            }
            .disabled(pay.moving)
            if kind == "out" && !pay.moving {
                Button("To this wallet's public balance") { to = own; pay.outcome = nil }.buttonStyle(GhostButton())
            }
            if Payments.looksLikeAddress(to) {
                Para("Check every letter against the address you were given:", 14)
                Text(to).scaledFont(15, design: .monospaced).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
            }
        }
        InputField(label: "Amount in SOL") {
            TextField("", text: $amount, prompt: Text("0.1").foregroundColor(Theme.faint))
                .keyboardType(.numbersAndPunctuation).autocorrectionDisabled(true)
                .onChange(of: amount) { _, _ in pay.outcome = nil }
        }
        .disabled(pay.moving)
        HStack(spacing: 12) {
            Para("Available: \(available.map(Payments.sol) ?? "–") SOL" + (kind == "in" ? ", keeping 0.01 SOL for network fees" : ""), 14)
            if let available, available > 0, !pay.moving {
                Button("All") { amount = Payments.sol(available); pay.outcome = nil }.buttonStyle(GhostButton())
            }
        }
        Button(pay.step ?? "Review") { review() }.buttonStyle(PrimaryButton())
            .disabled(why != nil || pay.moving || pay.waitingForChain)
        if let why, !to.isEmpty || !amount.isEmpty { Para(why, 14) }
        if pay.checking { Para("Waiting for the phone's check (\(Unlock.checkYour)) before the money leaves…", 15, .semibold, color: Theme.text) }
        if let o = pay.outcome { Para(o, 15, .semibold, color: Theme.text) }
    }

    private func review() {
        guard why == nil, let l = Payments.lamports(amount) else { return }
        pay.outcome = nil
        switch kind {
        case "pay": pay.prepareSend(to: to, l)
        case "in": pay.prepareDeposit(l)
        default: pay.prepareWithdraw(to: to, l)
        }
    }
}

/// "Show the 12 words", after the phone's own check. They show for two minutes at most, and hide while Shinobu isn't
/// in front; nothing of them is kept once the page closes.
private struct WordsAgainPage: View {
    @ObservedObject private var pay = Payments.shared
    @Environment(\.scenePhase) private var phase
    @State private var captured = CaptureWatch.now

    var body: some View {
        Group {
            if let shown = pay.shownWords {
                Card {
                    Text("Your 12 words").scaledFont(20, .bold).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                    Para("Check them against your paper. Never type them anywhere else, and never show them to anyone. They hide again in two minutes.")
                }
                .background(CaptureWatch { captured = $0 })
                if phase == .active && !captured { WordGrid(words: shown) } else { HiddenCard(captured: captured) }
                Button("Hide them") { WalletUi.shared.page = nil }.buttonStyle(PrimaryButton())
            } else if let why = pay.wordsWhy {
                Card { Para(why, 16, color: Theme.text) }
            } else {
                Card { Para("Waiting for the phone's check (\(Unlock.checkYour))…", 16) }
            }
        }
        // Asks once the page is open and no earlier request is still ending (one left behind by a page closed meanwhile).
        .onAppear(perform: ask)
        .onChange(of: pay.unlocking) { _, _ in ask() }
        .onDisappear { pay.forgetWords() }
        .task(id: pay.shownWords != nil) {
            guard pay.shownWords != nil else { return }
            try? await Task.sleep(for: .seconds(120))
            if !Task.isCancelled { WalletUi.shared.page = nil }
        }
    }

    private func ask() {
        if !pay.unlocking && pay.shownWords == nil && pay.wordsWhy == nil { pay.showWords() }
    }
}

/// Over the page: the move the wallet prepared, said in full, for the person's yes or no. Nothing is signed before.
private struct MoveSheet: View {
    @ObservedObject private var pay = Payments.shared

    var body: some View {
        FittedSheet {
            if let p = pay.pending {
                // The chain's test run couldn't price it, and the public balance can't even pay the fee: it would only fail.
                let noSol = p.publicCostLamports == nil && (pay.balances?.publicLamports ?? 0) < p.feeLamports
                VStack(alignment: .leading, spacing: 16) {
                    Image(systemName: "wallet.bifold.fill").scaledFont(18, .semibold).foregroundStyle(Theme.text)
                        .frame(width: 44, height: 44).background(Circle().fill(Theme.tile)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title(p)).scaledFont(22, .bold).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Para(noSol ? "Your public balance has no SOL for this yet. Send some SOL to this wallet's address first, then try again." : text(p), 15)
                    }
                    if noSol {
                        Button("OK") { pay.cancel() }.buttonStyle(PrimaryButton())
                    } else {
                        VStack(alignment: .leading, spacing: 14) {
                            if !p.publicFacts.isEmpty { WalletFact(icon: "globe", name: "Anyone can see", text: sentence(p.publicFacts)) }
                            if !p.hiddenFacts.isEmpty { WalletFact(icon: "eye.slash.fill", name: "Hidden", text: sentence(p.hiddenFacts)) }
                            if let cost = p.publicCostLamports {
                                WalletFact(icon: "bolt.fill", name: "From your public balance", text: costText(p, cost))
                            } else {
                                WalletFact(icon: "bolt.fill", name: "From your public balance", text: "At least \(Payments.sol(p.feeLamports)) SOL network fee. The full cost could not be worked out.")
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.tile.opacity(0.6), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        VStack(spacing: 4) {
                            Button("Confirm") { pay.confirm() }.buttonStyle(PrimaryButton())
                            Button("Cancel") { pay.cancel() }.buttonStyle(QuietButton())
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func costText(_ p: WalletSummary, _ cost: UInt64) -> String {
        switch p.kind {
        case "register": return "\(Payments.sol(cost)) SOL: the network fee, and storage for the listing on the chain."
        case "deposit": return "\(Payments.sol(cost)) SOL: the amount and the network fee."
        default: return "\(Payments.sol(cost)) SOL, network fee included."
        }
    }

    /// The core's facts ("this wallet's address", "the time") as one sentence.
    private func sentence(_ facts: [String]) -> String {
        let s = facts.joined(separator: ", ")
        return s.prefix(1).uppercased() + s.dropFirst() + "."
    }

    private func title(_ p: WalletSummary) -> String {
        let amount = p.lamports.map(Payments.sol) ?? ""
        switch p.kind {
        case "register": return "List your wallet?"
        case "deposit": return "Move \(amount) SOL in?"
        case "send": return "Pay \(amount) SOL?"
        case "withdraw": return "Move \(amount) SOL out?"
        default: return "Confirm?"
        }
    }

    private func text(_ p: WalletSummary) -> String {
        switch p.kind {
        case "register": return "Then others can pay you privately."
        case "send": return "To \(p.to ?? ""). Privately: the amount stays hidden."
        case "withdraw": return "To \(p.to ?? ""). In public: anyone can see the amount and the address."
        default: return "From your public balance into your private one."
        }
    }
}

/// "Erase this wallet": a whole screen, as "Erase everything" is, and held the same way (with VoiceOver, Switch Control
/// or a keyboard, asked once more). It says what is in the wallet now, and that only the 12 words bring it back.
private struct EraseWalletScreen: View {
    @ObservedObject private var pay = Payments.shared
    @ObservedObject private var ui = WalletUi.shared

    private var what: String {
        "Its sealed words, its key and its proving keys leave this phone. The money stays on the chain: only your 12 words bring it back. Without them it is lost for good."
            + (pay.balances.map { " Last read, it held \(Payments.sol($0.privateLamports)) SOL private and \(Payments.sol($0.publicLamports)) SOL public." } ?? " Its balance couldn't be read just now.")
            + (pay.waitingForChain ? " A move is still waiting for the chain; Shinobu stops checking it." : "")
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 16) {
                Image(systemName: "trash.fill").scaledFont(30, .semibold).foregroundStyle(Theme.help)
                    .frame(width: 84, height: 84).background(Circle().fill(Theme.help.opacity(0.16))).accessibilityHidden(true)
                Text("Erase this wallet").scaledFont(28, .heavy).foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                Text(what).scaledFont(17).foregroundStyle(Theme.dim).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Text("Messages, groups and everything else in Shinobu stay.").scaledFont(15, .semibold).foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                if pay.moving {
                    Text("A move is being sent right now. Wait until it's done, then erase.").scaledFont(15, .semibold).foregroundStyle(Theme.text)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 28)
            Spacer()
            HStack(spacing: 12) {
                Button("Cancel") { ui.erasing = false }.buttonStyle(SecondaryButton())
                if !pay.moving {
                    HoldToErase(erasing: false, name: "Erase this wallet", question: "Erase this wallet?", yes: "Erase the wallet", message: what) {
                        // The phone's own check first, as for paying and the words. A phone with no passcode can't
                        // check, and its wallet can still be erased (else it could never be).
                        Unlock.ask("erase your Shinobu wallet") { answer in
                            guard answer != .no else { return }
                            ui.erasing = false
                            pay.eraseWallet()
                        }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .modifier(ToastOverlay())
        .onDisappear { ui.erasing = false }
    }
}

/// One line of what is true about the wallet: an icon, a short name, and what it means.
private struct WalletFact: View {
    let icon: String
    let name: String
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).scaledFont(15, .semibold).foregroundStyle(Theme.text)
                .frame(width: 36, height: 36).background(Circle().fill(Theme.tile)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).scaledFont(16, .semibold).foregroundStyle(Theme.text)
                Text(text).scaledFont(14).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Text that wraps, grey by default.
private struct Para: View {
    let text: String
    var size: CGFloat = 15
    var weight: Font.Weight = .regular
    var color = Theme.dim
    init(_ text: String, _ size: CGFloat = 15, _ weight: Font.Weight = .regular, color: Color = Theme.dim) {
        self.text = text; self.size = size; self.weight = weight; self.color = color
    }
    var body: some View {
        Text(text).scaledFont(size, weight).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#else

/// A build without the wallet core's library: no Wallet tab and no Payments line, so these never show.
struct PaymentsPage: View {
    var body: some View { EmptyView() }
}

struct WalletTab: View {
    var body: some View { EmptyView() }
}

#endif
