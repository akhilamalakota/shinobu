import SwiftUI

extension Nav.Tab {
    /// The tabs every build has, in order.
    static let everyday: [Nav.Tab] = [.home, .chat, .places, .people, .ask]
    /// With the optional wallet (WalletViews.swift): a sixth, last.
    static let withWallet: [Nav.Tab] = everyday + [.wallet]

    var title: String {
        switch self {
        case .home: return "Home"
        case .chat: return "Chat"
        case .places: return "Places"
        case .people: return "People"
        case .ask: return "Ask"
        case .wallet: return "Wallet"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .chat: return "bubble.left.and.bubble.right.fill"
        case .places: return "mappin.and.ellipse"
        case .people: return "person.2.fill"
        case .ask: return "sparkles"
        case .wallet: return "wallet.bifold.fill"
        }
    }
}

/// The tab bar: a small floating glass capsule above the bottom edge, icons only, the chosen tab on a lighter pill with
/// a brighter icon (each tab's name is for VoiceOver and, with a long press, the Large Content Viewer). Drawn by the app,
/// not by iOS: iOS shows at most five tabs on an iPhone and puts the others behind "More", and with the wallet there are
/// six. Each tab is 50 by 44 points to tap; all six fit the narrowest iPhone Shinobu runs on (375 points wide).
struct TabBar: View {
    /// The capsule's height.
    static let height: CGFloat = 50
    private static let tab = CGSize(width: 50, height: 44)
    /// Where the capsule's bottom sits, from the bottom of the safe area: on a phone with a home indicator it dips into
    /// that area, as iOS's own bar does; without one it floats above the edge. Either way about 22 points from the edge.
    static func lift(_ safeBottom: CGFloat) -> CGFloat { safeBottom > 0 ? min(0, 22 - safeBottom) : 22 }
    /// The room the bar takes above the bottom of the safe area: each tab's content stays above it (`UnderTabBar`).
    static func room(_ safeBottom: CGFloat) -> CGFloat { height + lift(safeBottom) }

    let tabs: [Nav.Tab]
    /// Unread messages in the group's chat: a red number on the Chat tab.
    let chatBadge: Int
    let safeBottom: CGFloat
    @ObservedObject private var nav = Nav.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.self) { item($0) }
        }
        .padding(3)
        // For VoiceOver a tab bar, as iOS's own: each item reads as a tab, with where it is ("2 of 6").
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .glassEffect(.regular.interactive(), in: Capsule())
        .animation(reduceMotion || Theme.lowPower ? nil : .spring(response: 0.32, dampingFraction: 0.82), value: nav.tab)
        .padding(.bottom, Self.lift(safeBottom))
    }

    private func item(_ t: Nav.Tab) -> some View {
        let on = nav.tab == t
        let badge = t == .chat ? chatBadge : 0
        return Button { nav.tab = t } label: {
            Image(systemName: t.symbol).font(.system(size: 19, weight: .semibold))
                .foregroundStyle(on ? Theme.text : Theme.dim)
                .overlay(alignment: .topTrailing) {
                    if badge > 0 {
                        Text(badge > 99 ? "99+" : "\(badge)").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.white)
                            .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                            .background(Capsule().fill(Theme.help))
                            .fixedSize().offset(x: 12, y: -8)
                    }
                }
                .frame(width: Self.tab.width, height: Self.tab.height)
                .background {
                    if on { Capsule().fill(Color.white.opacity(0.16)).matchedGeometryEffect(id: "pill", in: pill) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t.title)
        .accessibilityValue(badge > 0 ? "\(badge) unread" : "")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Label(t.title, systemImage: t.symbol) }
    }
}

/// A tab's content above the app's tab bar, with iOS's own bar hidden; scrolling still goes under the bar, as under
/// iOS's own. `room`: what the bar takes (0 while the keyboard is up: then the keyboard pushes the content up by itself).
/// A screen's header on frosted dark glass that reaches up behind the status bar: what lies or scrolls under it (the
/// map, the messages) shows through, blurred, instead of a solid black block. A hairline marks its bottom edge.
struct GlassHeader: ViewModifier {
    func body(content: Content) -> some View {
        content.background {
            ZStack(alignment: .bottom) {
                Rectangle().fill(.ultraThinMaterial)
                Rectangle().fill(Theme.bg.opacity(0.45))
                Rectangle().fill(Theme.line).frame(height: 0.5)
            }
            .ignoresSafeArea(edges: .top)
        }
    }
}

extension View {
    func glassHeader() -> some View { modifier(GlassHeader()) }
}

struct UnderTabBar: ViewModifier {
    let room: CGFloat
    func body(content: Content) -> some View {
        content.toolbar(.hidden, for: .tabBar).safeAreaPadding(.bottom, room)
    }
}
