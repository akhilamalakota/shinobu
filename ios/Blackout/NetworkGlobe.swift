import SwiftUI

/// Connections, with the internet on: a small globe of dots turning slowly. Three green dots joined by an arc light up
/// one after the other, again and again (the three Tor steps), and white dots stand for the relays linked now. A picture,
/// not a map: the dots stand for no real place, and the line under it says so.
struct NetworkGlobeCard: View {
    @ObservedObject var engine: Engine
    @AppStorage("tor") private var torOn = true

    var body: some View {
        let relays = engine.relaysLinked
        let tor = torOn && engine.throughTor == true // only once traffic is known to leave through Tor
        VStack(spacing: 12) {
            NetworkGlobe(torSteps: tor, relays: relays).frame(width: 176, height: 176)
                .accessibilityHidden(true) // the line under it says the same
            Text(caption(tor: tor, relays: relays))
                .scaledFont(14).foregroundStyle(Theme.dim).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 18).padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// "Without Tor" only when the Tor switch is off: with it on nothing leaves without Tor, so while Tor isn't known to
    /// work yet (it is starting or checked again) the line says that, whatever relays are linked.
    private func caption(tor: Bool, relays n: Int) -> String {
        let r = n == 1 ? "1 relay" : "\(n) relays"
        if torOn && !tor { return "Starting Tor. This is a picture, not a map." }
        if n == 0 { return "No relay linked right now. Not a map." }
        return tor ? "Your messages pass three Tor steps, then \(r). Not a map." : "Your messages go straight to \(r), without Tor. Not a map."
    }
}

/// The globe itself, drawn with Canvas. It turns and its steps light up only while it can be seen: on screen and in sight
/// in the scroll view, with the app in front and not locked. Calm (Reduce Motion, Low Power Mode, Battery saver) it holds
/// still, all steps lit. A drag turns it either way.
struct NetworkGlobe: View {
    /// Whether to draw the three Tor steps; how many relays.
    let torSteps: Bool
    let relays: Int
    @State private var turned = 0.0          // radians added by dragging
    @State private var dragFrom: Double?     // `turned` when the drag began
    @State private var flick: (speed: Double, at: Date)? // the turn a drag left behind, slowing down
    @State private var onScreen = false
    @State private var inSight = true // part of it within the scroll view's frame
    @ObservedObject private var lock = AppLock.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @AppStorage("saver") private var saver = false
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    /// One turn in 40 seconds; a flick slows down over about half a second.
    private static let speed = 2 * Double.pi / 40, slowing = 0.5

    var body: some View {
        let calm = reduceMotion || lowPower || saver
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm || !onScreen || !inSight || lock.isLocked || phase != .active)) { t in
            let now = t.date
            Canvas { ctx, size in
                GlobeDrawing(torSteps: torSteps, relays: relays, yaw: yaw(at: now, calm: calm), clock: calm ? nil : now.timeIntervalSinceReferenceDate)
                    .draw(in: &ctx, size: size)
            }
        }
        .contentShape(Circle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 4)
                .onChanged { v in
                    if dragFrom == nil { turned = yawOffset(at: Date(), calm: calm); flick = nil; dragFrom = turned }
                    turned = (dragFrom ?? 0) + Double(v.translation.width) / 70
                }
                .onEnded { v in
                    dragFrom = nil
                    if !calm { flick = (Double(v.velocity.width) / 70, Date()) }
                }
        )
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .onScrollVisibilityChange(threshold: 0.01) { inSight = $0 }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .accessibilityElement()
        .accessibilityLabel("Picture of the route: \(torSteps ? "three Tor steps, then " : "")\(relays) \(relays == 1 ? "relay" : "relays"). Not a map.")
    }

    /// Dragging and its flick, on top of the slow turn.
    private func yawOffset(at now: Date, calm: Bool) -> Double {
        guard let f = flick, !calm else { return turned }
        let s = now.timeIntervalSince(f.at)
        return turned + f.speed * Self.slowing * (1 - exp(-s / Self.slowing))
    }

    private func yaw(at now: Date, calm: Bool) -> Double {
        // Still: turned so the steps and the relays face the viewer together (towards their mean longitude, 49 degrees).
        (calm ? GlobeDrawing.stillYaw : now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 40) * Self.speed) + yawOffset(at: now, calm: calm)
    }
}

/// One frame of the globe: a sphere of dots on latitude rings, seen a little from above, far dots fainter and smaller;
/// the steps and relays sit on it at fixed made-up places and turn with it. Drawn in a few dozen fills and strokes, not
/// one per dot: the dots and the arcs' segments are gathered by how bright they are, each group drawn at once.
private struct GlobeDrawing {
    let torSteps: Bool
    let relays: Int
    let yaw: Double
    /// Seconds, for the steps' loop; nil: everything lit, nothing moving.
    let clock: Double?

    typealias P3 = (x: Double, y: Double, z: Double)

    /// The grid: rings every 12 degrees, dots about as far apart along each ring.
    private static let grid: [P3] = {
        var all: [P3] = []
        for lat in stride(from: -72.0, through: 72.0, by: 12.0) {
            let n = max(6, Int((30 * cos(lat * .pi / 180)).rounded()))
            for i in 0..<n { all.append(point(lat, Double(i) * 360 / Double(n) + (lat / 12).truncatingRemainder(dividingBy: 2) * 6)) }
        }
        all.append(point(90, 0)); all.append(point(-90, 0))
        return all
    }()

    /// Made-up places on the sphere (degrees), not on any map: the three Tor steps along one arc, and room for relays.
    static let stepPlaces: [(lat: Double, lon: Double)] = [(14, -30), (34, 0), (10, 30)]
    /// The relays sit past the last step, about 20 to 80 degrees on, so their arcs stay short and the steps and the
    /// relays fit on the half of the globe that faces the viewer. A phone links at most six (the relay lists' length).
    static let relayPlaces: [(lat: Double, lon: Double)] = zip([-12.0, 30, -4, 42, -20, 15, -18, 50, 2, -24, 24, -10],
                                                               [22.0, 38, 55, 30, 70, 46, 62, 26, 78, 50, 34, 66]).map { ($0, 30 + $1) }
    private static let steps: [P3] = stepPlaces.map { point($0.lat, $0.lon) }
    private static let relaySpots: [P3] = relayPlaces.map { point($0.lat, $0.lon) }
    /// The turn the globe holds still at: towards the mean longitude of the steps and the first six relays.
    static let stillYaw: Double = {
        let lons = (stepPlaces + relayPlaces.prefix(6)).map(\.lon)
        return -(lons.reduce(0, +) / Double(lons.count)) * .pi / 180
    }()
    /// Seen a little from above: the north pole leans towards the viewer.
    static let tilt = 0.42

    /// How bright the grid's dots are, by how near they are, in bands from the back to the front.
    private static let bands = 6
    private static let gridShades: [Color] = (0..<bands).map { Color.white.opacity(0.08 + 0.55 * pow((Double($0) + 0.5) / Double(bands), 1.6)) }
    /// The arcs' brightness, in steps that are finer where they are faint.
    private static let arcLevels = 10
    private static func arcLevel(_ alpha: Double) -> Int { min(arcLevels - 1, max(0, Int((max(0, alpha)).squareRoot() * Double(arcLevels)))) }
    private static func arcAlpha(_ level: Int) -> Double { let a = (Double(level) + 0.5) / Double(arcLevels); return a * a }

    private static func point(_ lat: Double, _ lon: Double) -> P3 {
        let a = lat * .pi / 180, o = lon * .pi / 180
        return (cos(a) * sin(o), sin(a), cos(a) * cos(o))
    }

    /// The loop, 4.8 s, in parts of it: the first step lights, a light runs along the arc to the second, which lights,
    /// then to the third, then on to the relays. Each light takes `run`.
    private static let loop = 4.8, run = 0.18
    private static let litAt: [Double] = [0.0, 0.22, 0.44], arcAt: [Double] = [0.04, 0.26], relaysArcAt = 0.48

    func draw(in ctx: inout GraphicsContext, size: CGSize) {
        let r = min(size.width, size.height) / 2 * 0.86
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let cy = cos(yaw), sy = sin(yaw), ct = cos(Self.tilt), st = sin(Self.tilt)

        func turn(_ p: P3) -> P3 {
            let x = p.x * cy + p.z * sy, z = -p.x * sy + p.z * cy
            return (x, p.y * ct - z * st, p.y * st + z * ct)
        }
        func screen(_ p: P3) -> (CGPoint, Double) { // and how near: 0 at the back, 1 at the front
            let f = 1 / (1 - 0.16 * p.z)
            return (CGPoint(x: c.x + p.x * r * f, y: c.y - p.y * r * f), (p.z + 1) / 2)
        }
        func dot(_ at: CGPoint, _ radius: Double, _ color: Color) {
            ctx.fill(Path(ellipseIn: CGRect(x: at.x - radius, y: at.y - radius, width: radius * 2, height: radius * 2)), with: .color(color))
        }

        // A faint body, lit from the upper left, and its rim.
        let body = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        ctx.fill(body, with: .radialGradient(Gradient(colors: [Color.white.opacity(0.07), Color.white.opacity(0.01)]),
                                             center: CGPoint(x: c.x - r * 0.35, y: c.y - r * 0.4), startRadius: 0, endRadius: r * 1.3))
        ctx.stroke(body, with: .color(Color.white.opacity(0.08)), lineWidth: 1)

        // The grid, back to front: one fill per band of nearness.
        var gridBands = Array(repeating: Path(), count: Self.bands)
        for p in Self.grid {
            let (at, near) = screen(turn(p))
            let b = min(Self.bands - 1, max(0, Int(near * Double(Self.bands))))
            let radius = 0.6 + 1.0 * (Double(b) + 0.5) / Double(Self.bands)
            gridBands[b].addEllipse(in: CGRect(x: at.x - radius, y: at.y - radius, width: radius * 2, height: radius * 2))
        }
        for b in 0..<Self.bands { ctx.fill(gridBands[b], with: .color(Self.gridShades[b])) }

        let s = clock.map { $0.truncatingRemainder(dividingBy: Self.loop) / Self.loop }
        let green = Theme.safe
        let exit = Self.steps[2]

        // The arcs: lifted a little above the sphere, fainter behind it; a light runs along each in its turn. Each
        // segment goes into the path of its brightness (`into`); each path is stroked once, below.
        func arc(_ a: P3, _ b: P3, base: Double, from start: Double, lift height: Double, into paths: inout [Path]) {
            let n = 28
            var pts: [(CGPoint, Double)] = []
            pts.reserveCapacity(n + 1)
            let dotAB = max(-1, min(1, a.x * b.x + a.y * b.y + a.z * b.z)), w = acos(dotAB), sw = sin(w)
            for i in 0...n {
                let t = Double(i) / Double(n)
                let (k1, k2) = sw < 1e-6 ? (1 - t, t) : (sin((1 - t) * w) / sw, sin(t * w) / sw)
                let lift = 1 + height * sin(.pi * t)
                pts.append(screen(turn((( k1 * a.x + k2 * b.x) * lift, (k1 * a.y + k2 * b.y) * lift, (k1 * a.z + k2 * b.z) * lift))))
            }
            let head = s.map { ($0 - start) / Self.run } // 0…1 while the light runs
            for i in 0..<n {
                let (p0, n0) = pts[i], (p1, n1) = pts[i + 1]
                let depth = 0.12 + 0.88 * pow((n0 + n1) / 2, 1.5) // behind the globe: faint
                var alpha = base * depth
                if let h = head, h > 0, h < 1.4 {
                    let d = Double(i) / Double(n) - h
                    if d <= 0 && d > -0.35 { alpha = max(alpha, (1 + d / 0.35) * depth * (h < 1 ? 1 : 1 - (h - 1) / 0.4)) }
                }
                let level = Self.arcLevel(alpha)
                paths[level].move(to: p0); paths[level].addLine(to: p1)
            }
        }
        func strokeAll(_ paths: [Path], _ color: Color) {
            for (level, path) in paths.enumerated() where !path.isEmpty {
                ctx.stroke(path, with: .color(color.opacity(Self.arcAlpha(level))), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }
        }

        let shownRelays = Array(Self.relaySpots.prefix(max(0, min(relays, Self.relaySpots.count))))
        if torSteps {
            var greens = Array(repeating: Path(), count: Self.arcLevels), whites = greens
            arc(Self.steps[0], Self.steps[1], base: 0.3, from: Self.arcAt[0], lift: 0.16, into: &greens)
            arc(Self.steps[1], Self.steps[2], base: 0.3, from: Self.arcAt[1], lift: 0.16, into: &greens)
            for spot in shownRelays { arc(exit, spot, base: 0.14, from: Self.relaysArcAt, lift: 0.06, into: &whites) }
            strokeAll(greens, green)
            strokeAll(whites, .white)
        }

        // The relays: white dots, brighter as the light reaches them.
        let relayLit = s.map { since in since < Self.relaysArcAt + Self.run ? 0.0 : exp(-(since - Self.relaysArcAt - Self.run) * 3.2) } ?? 0
        for spot in shownRelays {
            let (at, near) = screen(turn(spot))
            let depth = 0.3 + 0.7 * near
            if relayLit > 0.02 { dot(at, 5 + 2 * relayLit, Color.white.opacity(0.16 * relayLit * depth)) }
            dot(at, 1.7 + 1.1 * near, Color.white.opacity((0.7 + 0.3 * relayLit) * depth))
        }
        // The steps: green dots, each glowing as the light reaches it, dim between.
        if torSteps {
            for (i, p) in Self.steps.enumerated() {
                let (at, near) = screen(turn(p))
                var lit = 1.0
                if let s {
                    let since = s - Self.litAt[i]
                    lit = since >= 0 ? max(0.3, exp(-since * 3.2)) : 0.3
                }
                let depth = 0.35 + 0.65 * near
                dot(at, 8 + 4 * lit, green.opacity(0.2 * lit * depth))
                dot(at, 4.8, green.opacity((0.45 + 0.55 * lit) * depth))
                dot(at, 1.8, Color.white.opacity(0.75 * lit * depth))
            }
        }
    }

}
