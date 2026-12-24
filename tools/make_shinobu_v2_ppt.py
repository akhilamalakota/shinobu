from pathlib import Path
from pptx import Presentation
from pptx.util import Inches, Pt
from pptx.dml.color import RGBColor
from pptx.enum.text import PP_ALIGN, MSO_ANCHOR
from pptx.enum.shapes import MSO_SHAPE, MSO_CONNECTOR

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs" / "Shinobu-V2-Judges-Presentation.pptx"
OUT.parent.mkdir(parents=True, exist_ok=True)

BLACK = RGBColor(0, 0, 0)
WHITE = RGBColor(255, 255, 255)
FONT = "Aptos"
FONT_BOLD = "Aptos Display"

prs = Presentation()
prs.slide_width = Inches(13.333)
prs.slide_height = Inches(7.5)
prs.core_properties.title = "SHINOBU V2 - Judges Presentation"
prs.core_properties.subject = "Next-generation offline-first private mesh messenger"
prs.core_properties.author = "akhilamalakota"
prs.core_properties.keywords = "SHINOBU V2, mesh, Android, privacy, Nostr, Tor, BLE, LoRa, Kotlin"

blank = prs.slide_layouts[6]


def bg(slide, color):
    f = slide.background.fill
    f.solid()
    f.fore_color.rgb = color


def text(slide, value, x, y, w, h, size=16, bold=False, color=BLACK,
         align=PP_ALIGN.LEFT, valign=MSO_ANCHOR.TOP, font=None, line_spacing=1.0):
    box = slide.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    tf = box.text_frame
    tf.clear()
    tf.word_wrap = True
    tf.margin_left = Inches(0.04)
    tf.margin_right = Inches(0.04)
    tf.margin_top = Inches(0.02)
    tf.margin_bottom = Inches(0.02)
    tf.vertical_anchor = valign
    p = tf.paragraphs[0]
    p.alignment = align
    p.line_spacing = line_spacing
    r = p.add_run()
    r.text = value
    r.font.size = Pt(size)
    r.font.bold = bold
    r.font.name = font or (FONT_BOLD if bold else FONT)
    r.font.color.rgb = color
    return box


def bullets(slide, items, x, y, w, h, size=14, color=BLACK, mark="-", space=3):
    box = slide.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    tf = box.text_frame
    tf.clear()
    tf.word_wrap = True
    tf.margin_left = Inches(0.04)
    tf.margin_right = Inches(0.04)
    tf.margin_top = Inches(0.02)
    for i, item in enumerate(items):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.text = f"{mark}  {item}"
        p.line_spacing = 1.06
        p.space_after = Pt(space)
        for r in p.runs:
            r.font.size = Pt(size)
            r.font.name = FONT
            r.font.color.rgb = color
    return box


def header(slide, title, kicker=None, number=None):
    text(slide, title, 0.55, 0.32, 12.15, 0.62, 27, True, BLACK, font=FONT_BOLD)
    if kicker:
        text(slide, kicker.upper(), 0.57, 0.96, 12.15, 0.25, 9.5, True, BLACK)
    line = slide.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, Inches(0.55), Inches(1.27), Inches(12.78), Inches(1.27))
    line.line.color.rgb = BLACK
    line.line.width = Pt(2.0)
    text(slide, "SHINOBU V2  /  NATIVE MESH", 0.55, 7.14, 8.5, 0.2, 8, True, BLACK)
    if number:
        text(slide, str(number), 12.3, 7.12, 0.5, 0.24, 9, True, BLACK, PP_ALIGN.RIGHT)


def slide(title=None, kicker=None, dark=False):
    s = prs.slides.add_slide(blank)
    bg(s, BLACK if dark else WHITE)
    if title:
        if dark:
            text(s, title, 0.75, 0.8, 11.8, 1.05, 38, True, WHITE, font=FONT_BOLD)
        else:
            header(s, title, kicker, len(prs.slides))
    return s


def notes(slide, value):
    slide.notes_slide.notes_text_frame.text = value


def card(slide, x, y, w, h, title, items, invert=False, title_size=14, body_size=11):
    fill = BLACK if invert else WHITE
    fg = WHITE if invert else BLACK
    sh = slide.shapes.add_shape(MSO_SHAPE.RECTANGLE, Inches(x), Inches(y), Inches(w), Inches(h))
    sh.fill.solid()
    sh.fill.fore_color.rgb = fill
    sh.line.color.rgb = fg
    sh.line.width = Pt(1.5)
    text(slide, title, x + 0.16, y + 0.12, w - 0.32, 0.32, title_size, True, fg, font=FONT_BOLD)
    bullets(slide, items, x + 0.16, y + 0.52, w - 0.32, h - 0.62, body_size, fg, mark="-")


def badge(slide, label, x, y, w=1.35, invert=True):
    sh = slide.shapes.add_shape(MSO_SHAPE.RECTANGLE, Inches(x), Inches(y), Inches(w), Inches(0.32))
    sh.fill.solid()
    sh.fill.fore_color.rgb = BLACK if invert else WHITE
    sh.line.color.rgb = BLACK
    text(slide, label.upper(), x, y + 0.055, w, 0.22, 9, True, WHITE if invert else BLACK, PP_ALIGN.CENTER, font=FONT_BOLD)


def table(slide, headers, rows, x, y, w, h, widths=None, size=9.5, head_size=10):
    sh = slide.shapes.add_table(len(rows) + 1, len(headers), Inches(x), Inches(y), Inches(w), Inches(h))
    t = sh.table
    if widths:
        total = sum(widths)
        for i, cw in enumerate(widths):
            t.columns[i].width = Inches(w * cw / total)
    for j, htext in enumerate(headers):
        c = t.cell(0, j)
        c.fill.solid(); c.fill.fore_color.rgb = BLACK
        c.margin_left = Inches(0.05); c.margin_right = Inches(0.05)
        c.margin_top = Inches(0.025); c.margin_bottom = Inches(0.025)
        p = c.text_frame.paragraphs[0]
        p.text = htext
        for r in p.runs:
            r.font.size = Pt(head_size); r.font.bold = True; r.font.name = FONT_BOLD; r.font.color.rgb = WHITE
    for i, row in enumerate(rows, start=1):
        for j, val in enumerate(row):
            c = t.cell(i, j)
            c.fill.solid(); c.fill.fore_color.rgb = WHITE
            c.margin_left = Inches(0.05); c.margin_right = Inches(0.05)
            c.margin_top = Inches(0.02); c.margin_bottom = Inches(0.02)
            p = c.text_frame.paragraphs[0]
            p.text = str(val)
            p.line_spacing = 1.0
            for r in p.runs:
                r.font.size = Pt(size); r.font.name = FONT; r.font.color.rgb = BLACK


# 1 Title
s = slide(dark=True)
text(s, "SHINOBU V2", 0.8, 1.2, 11.7, 1.35, 66, True, WHITE, PP_ALIGN.CENTER, font=FONT_BOLD)
text(s, "OFFLINE MESH. ZERO IDENTITY. VERIFIED BY DESIGN.", 1.0, 2.75, 11.3, 0.55, 17, False, WHITE, PP_ALIGN.CENTER)
line = s.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, Inches(4.4), Inches(3.7), Inches(8.95), Inches(3.7))
line.line.color.rgb = WHITE; line.line.width = Pt(2)
text(s, "NEXT-GENERATION NATIVE ANDROID MESSENGER", 1.0, 4.0, 11.3, 0.45, 13, True, WHITE, PP_ALIGN.CENTER)
text(s, "JUDGES PRESENTATION  |  WHITE & BLACK EDITION", 1.0, 4.55, 11.3, 0.35, 11, False, WHITE, PP_ALIGN.CENTER)
text(s, "app.shinobu.mesh  |  github.com/akhilamalakota/shinobu", 1.0, 6.5, 11.3, 0.35, 10.5, False, WHITE, PP_ALIGN.CENTER)
notes(s, "Introduce V2 as the release-grade evolution of the native Shinobu mesh app. V2 is built on the existing Android codebase, with measurable convergence and verification gates.")

# 2 Definition
s = slide("What SHINOBU V2 is", "Clear scope - no hype")
text(s, "V2 is the release-grade evolution of the native Shinobu mesh messenger: one protocol, aligned constants, passing vectors, real-device proof, and a security-reviewed privacy design.",
     0.9, 1.55, 11.5, 1.2, 22, True, BLACK, PP_ALIGN.CENTER)
card(s, 0.75, 3.2, 3.7, 2.25, "V1 BASELINE", ["Native Kotlin Android app", "Encrypted groups + multi-transport mesh", "Tor-first Nostr, LoRa, offline AI/maps"], invert=False)
card(s, 4.8, 3.2, 3.7, 2.25, "V2 UPGRADE", ["Protocol convergence across Android/iOS/spec", "Vector-clean build: 681/681 tests", "Real-device validation + release signing"], invert=True)
card(s, 8.85, 3.2, 3.7, 2.25, "NOT A REBRAND", ["Not a web wrapper", "Not a copy of another product", "Not claiming unverified crypto guarantees"], invert=False)
notes(s, "This slide sets expectations. V2 is about making the existing architecture consistent, verified, and release-ready; it is not a cosmetic rename.")

# 3 Problem / opportunity
s = slide("Why V2 is necessary", "From working prototype to trustworthy release")
bullets(s, [
    "The V1 foundation already implements real mesh messaging, crypto, relays, Tor, LoRa, offline AI, maps, and safety tools.",
    "Independent code review found unresolved protocol-constant drift after Shinobu-specific renames.",
    "A fresh unit-test run found 31 failing protocol vectors out of 681 tests.",
    "Judges and real users need a version where the constants, tests, and real-device claims all agree.",
], 0.85, 1.6, 11.6, 2.6, 17)
card(s, 0.85, 4.5, 5.6, 1.7, "V1 risk", ["README says all unit tests pass; current checkout does not match that claim."], invert=True)
card(s, 6.85, 4.5, 5.6, 1.7, "V2 answer", ["Make every claim test-backed, constant-backed, and device-backed before presentation."], invert=False)
notes(s, "Be honest about the 31 failing tests. Turning a known defect into a gated V2 milestone is stronger than hiding it.")

# 4 V1 -> V2 matrix
s = slide("V1 baseline -> V2 target", "What changes in V2")
table(s, ["Area", "V1 baseline (current checkout)", "V2 target"], [
    ("Protocol constants", "Android uses Shinobu values; spec/iOS still contain legacy values", "One canonical Shinobu constant table across Android, iOS, spec, vectors"),
    ("Public channel", "Android public code and mailbox disagree with shared vectors", "Single Public code + mailbox, validated by vectors"),
    ("Nostr relay identity", "Android kind/tag differ from spec/iOS", "One Nostr kind/tag prefix, one relay mailbox scheme"),
    ("BLE UUIDs", "Android service/RX/TX differ from spec/iOS", "One BLE GATT profile for Android and iPhone"),
    ("KDF vectors", "Checked-in KDF output does not match test-vectors.txt", "Regenerate/align vectors; FormatVectorsTest passes"),
    ("Test suite", "681 run / 650 pass / 31 fail", "681/681 pass in CI-style local run"),
    ("Device validation", "Mostly emulator + documented real-iPhone subset", "Android real-phone matrix, Android<->iPhone BLE, mDNS, Tor/mobile data"),
    ("Release", "Debug APK built and installed", "Signed release APK/AAB, reboot survival, battery/range notes"),
], 0.6, 1.5, 12.1, 5.1, [2.15, 5.0, 4.95], 10.2)
notes(s, "This is the core V2 differentiator. Use the left and middle columns to show evidence, and the right column to show the concrete release gate.")

# 5 Five V2 workstreams
s = slide("V2 workstreams", "Five disciplined engineering tracks")
tracks = [
    ("01", "PROTOCOL CONVERGENCE", "Align Public code, Public mailbox, Nostr kind/tag, BLE UUIDs, KDF salts and vectors."),
    ("02", "VECTOR-CLEAN BUILD", "Make all 681 unit tests pass; lock vector regression checks."),
    ("03", "REAL-DEVICE MATRIX", "Android<->iPhone BLE, real Wi-Fi mDNS, Meshtastic/MeshCore radios, mobile-data Tor."),
    ("04", "SECURITY REVIEW", "External review of custom group keys, rotation, sealing, and erase guarantees."),
    ("05", "RELEASE ENGINEERING", "Signed release build, clear permissions, battery/range benchmark, stable install."),
]
for i, (n, t, b) in enumerate(tracks):
    y = 1.5 + i * 1.05
    text(s, n, 0.75, y, 0.7, 0.45, 19, True, BLACK)
    text(s, t, 1.55, y + 0.02, 3.4, 0.38, 14, True, BLACK)
    text(s, b, 5.05, y - 0.02, 7.55, 0.75, 12.5, False, BLACK)
    line = s.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, Inches(0.75), Inches(y + 0.82), Inches(12.55), Inches(y + 0.82))
    line.line.color.rgb = BLACK; line.line.width = Pt(0.75)
notes(s, "Present these in order: convergence first, tests second, devices third, security fourth, release fifth.")

# 6 Architecture
s = slide("V2 architecture", "One packet format, many transports")
card(s, 0.6, 1.52, 2.7, 1.45, "COMPOSE UI", ["MainActivity / App", "Screens / Ui", "Compose + Material 3"], invert=True, title_size=12.5, body_size=10.5)
card(s, 3.6, 1.52, 2.7, 1.45, "APP ENGINE", ["AppState", "MeshEngine", "Core / Protocol / Groups"], invert=False, title_size=12.5, body_size=10.5)
card(s, 6.6, 1.52, 2.7, 1.45, "ROUTER + STORE", ["SQLite mesh.db", "Dedupe / TTL / queue", "Packet framing"], invert=True, title_size=12.5, body_size=10.5)
card(s, 9.6, 1.52, 3.05, 1.45, "TRANSPORTS", ["Nearby / BLE / Wi-Fi", "Nostr + Tor", "Meshtastic / MeshCore"], invert=False, title_size=12.5, body_size=10.5)
for x in [3.3, 6.3, 9.3]:
    ln = s.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, Inches(x), Inches(2.25), Inches(x + 0.3), Inches(2.25))
    ln.line.color.rgb = BLACK; ln.line.width = Pt(3)
card(s, 0.6, 3.45, 3.75, 1.75, "BACKGROUND", ["MeshService foreground service", "Quick tile + boot receiver", "Quiet check-in alarms"], invert=False, title_size=13, body_size=11)
card(s, 4.75, 3.45, 3.75, 1.75, "SECURITY", ["Android Keystore + Vault", "AES-GCM / HKDF / scrypt", "HPKE + ML-KEM-768"], invert=True, title_size=13, body_size=11)
card(s, 8.9, 3.45, 3.75, 1.75, "SAFETY", ["HighRisk + AppLock", "Two-pass Erase", "Moderation + blocking"], invert=False, title_size=13, body_size=11)
text(s, "V2 GATE: one canonical protocol table + one shared vector suite must drive every layer above.",
     0.75, 5.55, 11.85, 0.5, 14, True, BLACK, PP_ALIGN.CENTER)
text(s, "Packet path: UI -> encrypt -> SQLite -> route -> transport -> peer verify/dedupe -> forward or decrypt",
     0.75, 6.1, 11.85, 0.4, 11.5, False, BLACK, PP_ALIGN.CENTER)
notes(s, "Point out that the architecture already exists; V2 adds a single source of truth for protocol constants and vectors across all layers.")

# 7 Product features
s = slide("What the app does for users", "Capabilities already in the native codebase")
table(s, ["Capability", "User value", "V2 focus"], [
    ("Encrypted group chat", "Only members read messages", "Vector-verified group derivation and sealing"),
    ("Admin-approved joins", "Room code opens the door; admin approves", "Stable join/remove/key-rotation vectors"),
    ("Store-and-forward mesh", "Offline phones get messages later", "TTL/dedupe/forwarding regression suite"),
    ("Everyone / Public channel", "Broadcast plus filtering and reports", "Canonical Public code and mailbox"),
    ("Wi-Fi web board", "People without the app use a local browser board", "Real-phone hotspot adoption test"),
    ("Offline APK sharing", "Install the app without app store/internet", "Real-phone share flow verification"),
    ("Voice notes + photos", "Rich offline communication", "Full media encryption vectors"),
    ("Offline AI + maps", "Assistant and street maps without cloud", "Real-phone GPU/CPU + offline map checks"),
    ("Check-ins + quiet alarms", "Safety check-ins with battery/location context", "Timer and notice vector cleanup"),
], 0.6, 1.5, 12.1, 5.05, [2.7, 4.6, 4.8], 10.3)
notes(s, "Make clear these are real implemented features, not just a pitch. V2 hardens and verifies them.")

# 8 Transports
s = slide("Multi-transport mesh", "Direct first, bridge when available")
table(s, ["Transport", "Current Android identity", "V2 alignment target"], [
    ("Google Nearby 19.3.0", "app.shinobu.mesh.v1, P2P_CLUSTER", "Keep as Shinobu service id"),
    ("BLE GATT link", "SERVICE c4a7b1d2...; RX 7d1f8c2a...; TX 8e2a9d3b...", "One BLE UUID set across Android + iOS + spec"),
    ("Wi-Fi mDNS / TCP", "_shinobu._tcp, port 7777, 16,064-byte frames", "Real-phone Bonjour discovery test"),
    ("Wi-Fi web board", "Local-only port 8080, Everyone only", "Real-phone hotspot UX verification"),
    ("Nostr relays", "Android KIND 31971, TAG sh1-", "Align kind/tag/mailbox with shared spec"),
    ("Tor + SOCKS5", "Tor check enabled; per-scope circuits", "Real phone mobile-data Tor verification"),
    ("Meshtastic LoRa", "233-byte payload, hop limit 3", "Real radio integration test"),
    ("MeshCore LoRa", "0xFF45, channel #shinobu, 163-byte payload", "Real radio integration test"),
], 0.6, 1.5, 12.1, 5.0, [2.45, 4.9, 4.75], 10)
notes(s, "This table is the exact V2 protocol-convergence checklist. Do not claim Android/iPhone BLE or relay interop until the UUID/kind/tag rows are aligned and tested.")

# 9 Protocol convergence deep dive
s = slide("Protocol convergence checklist", "The exact V2 blockers")
table(s, ["Mismatch", "Current discrepancy", "V2 resolution"], [
    ("Public code", "Android shinobu-public vs spec/iOS blackout-public", "Pick one Shinobu code; update spec, iOS, Android, vectors"),
    ("Public mailbox", "Android Nostr.PUBLIC_MAILBOX 0x51B0 vs test/spec 0x9576", "Single mailbox constant; ProtocolTest.mailboxes green"),
    ("Nostr kind/tag", "Android 31971 / sh1- vs spec/iOS 3871 / dp1-", "Single kind + tag prefix; signed-event vectors green"),
    ("BLE UUIDs", "Android c4a7/7d1f/8e2a vs spec/iOS bec3/3382/94eb", "Single GATT profile; BleProtocolTest green"),
    ("KDF vectors", "Checked-in scrypt config does not reproduce test-vectors.txt", "Align salt/KDF/vectors; FormatVectorsTest green"),
], 0.6, 1.55, 12.1, 4.35, [2.15, 5.1, 4.85], 10.4)
card(s, 0.6, 6.1, 12.1, 0.75, "Why this is a V2 strength", ["These are specific, located, fixable engineering issues - not vague unknowns."], invert=True, title_size=12, body_size=10.5)
notes(s, "Judges respect specificity. This slide proves the team audited its own protocol and knows the exact lines/constants to converge.")

# 10 Verification gate
s = slide("Test and verification gate", "Measured, not assumed")
card(s, 0.7, 1.55, 3.8, 2.2, "CURRENT BASELINE", ["681 tests executed", "650 passed", "31 failed"], invert=True, title_size=14, body_size=12)
card(s, 4.75, 1.55, 3.8, 2.2, "V2 RELEASE GATE", ["681 / 681 passing", "0 shared-vector mismatches", "Regression suite locked"], invert=False, title_size=14, body_size=12)
card(s, 8.8, 1.55, 3.8, 2.2, "DEVICE GATE", ["Real Android phones", "Android<->iPhone BLE", "Tor over mobile data"], invert=True, title_size=14, body_size=12)
text(s, "Current failure clusters", 0.8, 4.1, 4.0, 0.4, 17, True, BLACK)
bullets(s, [
    "Format vectors: key derivation, fingerprints, member IDs, signed messages, introduction.",
    "Schnorr / Nostr signed-event vectors; MessageKeys and Hybrid PSK vectors.",
    "Timer, replies, and voice vectors; relay intake and restart behavior.",
    "MeshCore channel/command checks and BLE service UUID expectations.",
], 0.85, 4.55, 11.6, 1.8, 13)
notes(s, "State the actual run: 681 tests, 31 failed. V2's first measurable success criterion is 681/681 passing.")

# 11 Crypto and identity
s = slide("Encryption and identity", "Defense in depth")
table(s, ["Mechanism", "Where", "Why used", "V2 check"], [
    ("AES-256-GCM", "Core / QuietSeal / Vault", "Authenticated packet and local secret sealing with AAD", "Format + timer vectors"),
    ("HMAC / HKDF-SHA256", "Core", "Domain-separated derivation of mailbox, receipt, intro, rekey keys", "Derivation vectors"),
    ("scrypt N=32768, r=8, p=1", "Scrypt / Core", "Slow KDF against guessing group codes", "KDF vector match"),
    ("P-256 + Android Keystore", "Keystore / P256", "Non-exportable device identity and signing keys", "Member ID vectors"),
    ("HPKE RFC 9180 + ML-KEM-768", "Hpke / BouncyCastle", "Classical + post-quantum hybrid sealing", "Hybrid PSK vectors"),
    ("Per-message key tree", "MessageKeys", "Used keys deleted; supports out-of-order delivery", "MessageKeys vectors"),
    ("Schnorr / BIP-340", "Schnorr / Nostr", "Authenticates relay events", "Noble/Schnorr vectors"),
], 0.6, 1.5, 12.1, 4.8, [2.55, 2.35, 4.35, 2.85], 9.8)
text(s, "Honest boundary: custom group security is not MLS; V2 includes external cryptographic review before strong formal claims.",
     0.75, 6.45, 11.85, 0.4, 12.5, True, BLACK)
notes(s, "Describe mechanisms accurately and explicitly note that the custom group model needs outside review.")

# 12 Privacy defaults
s = slide("Privacy and safety defaults", "Built into the manifest, storage, and app flow")
table(s, ["Default", "Evidence", "Why it matters"], [
    ("usesCleartextTraffic=false", "AndroidManifest.xml", "No accidental plaintext network traffic"),
    ("allowBackup=false / fullBackupContent=false", "AndroidManifest.xml", "No cloud backup of local message store"),
    ("SQLite mesh.db local-only", "MeshEngine.kt", "Packets, keys, and queue stay on device"),
    ("Keystore Vault", "Keystore.kt", "Secrets encrypted by Keystore-backed key"),
    ("Tor enabled by default", "Tor.kt / PRIVACY.md", "Relay traffic only after Tor circuit is ready"),
    ("Per-group throwaway relay identity", "NostrLink.kt", "Fresh Schnorr keys and randomized Tor circuits"),
    ("High-risk mode", "HighRisk.kt / Device.kt", "Locks every open, hides previews, 24h retention"),
    ("Two-pass erase via Startup", "Erase.kt / Startup.kt", "Local wipe completes before UI starts"),
    ("Local AI + offline maps", "LocalAi.kt / OfflineMap.kt", "No cloud inference or map lookup needed"),
], 0.6, 1.5, 12.1, 5.0, [3.25, 3.25, 5.6], 10.2)
notes(s, "Also mention the limit: erase cannot remove copies already on other phones, notification history, radio pairing, or OS permissions.")

# 13 Technology matrix 1
s = slide("Technology matrix 1/2", "Platform, UI, networking, storage - with why")
table(s, ["Technology (version)", "Why used in Shinobu V2", "V2 verification"], [
    ("Kotlin 2.4.21", "Null-safe, concise native Android implementation", "Compile + unit suite"),
    ("Gradle 8.14.3 / AGP 8.13.2 / Kotlin DSL", "Build logic, dependency pinning, native library packaging", "assembleDebug + release build"),
    ("Android SDK 26-36 / Java 17", "Modern APIs with Android 8+ reach", "minSdk/targetSdk check"),
    ("Compose BOM 2024.12.01 + Material 3", "Declarative, adaptive UI across screen sizes", "UI smoke on real phones"),
    ("activity-compose 1.9.3", "Compose activity lifecycle integration", "Launch/restart test"),
    ("Google Nearby 19.3.0", "Direct phone discovery over Bluetooth/Wi-Fi without internet", "Two-phone offline demo"),
    ("Custom BLE GATT", "Cross-platform direct link with explicit HELLO/PACKET framing", "UUID convergence + real BLE"),
    ("Wi-Fi mDNS + Java TCP", "LAN mesh plus local browser board", "Real-phone mDNS test"),
    ("Nostr + OkHttp 4.12.0", "Public relay bridge; OkHttp used by MapLibre with UA and 4-connection cap", "Kind/tag convergence + live relay"),
    ("Tor Android 0.4.9.14 + SOCKS5", "IP privacy and per-group circuits", "Mobile-data Tor check"),
    ("Meshtastic + MeshCore protocols", "Long-range low-bandwidth radio extension", "Real radio test"),
    ("SQLite custom MeshEngine", "Persistent packet queue, dedupe, TTL, 7-day forwarding", "Store/forward vectors"),
    ("ZXing 3.5.3 + ML Kit scanner 16.1.0", "Offline invite QR share and scan without camera permission prompt", "Invite flow test"),
    ("JUnit 4.13.2 + org.json 20240303", "Protocol vectors and regression suite", "681/681 gate"),
], 0.5, 1.42, 12.35, 5.35, [3.6, 5.25, 3.5], 8.7, 9.3)
notes(s, "OkHttp is specifically declared as MapLibre's HTTP client with User-Agent and a 4-connection limit; do not describe it as a general chat transport.")

# 14 Technology matrix 2
s = slide("Technology matrix 2/2", "Crypto, offline intelligence, release options - with why")
table(s, ["Technology (version)", "Why used in Shinobu V2", "V2 verification"], [
    ("AES-256-GCM", "Authenticated confidentiality for every packet and local secret", "Format/Quiet/Timer vectors"),
    ("HMAC / HKDF-SHA256", "Domain-separated keys and Shinobu-labelled contexts", "Derivation vectors"),
    ("scrypt N=32768, r=8, p=1", "Brute-force resistance for group codes", "KDF vector alignment"),
    ("P-256 + Android Keystore", "Non-exportable identity keys; hardware-backed where available", "Member/signature vectors"),
    ("RFC 9180 HPKE", "Standard hybrid public-key encryption construction", "Hybrid vectors"),
    ("ML-KEM-768 / BouncyCastle 1.80.2", "Post-quantum KEM because Android has no built-in ML-KEM", "Hybrid PSK vectors"),
    ("Schnorr / BIP-340", "Compact signatures for Nostr events", "Noble/Schnorr vectors"),
    ("Per-message key tree", "Used leaves deleted; forward-secrecy-like behavior with out-of-order delivery", "MessageKeys vectors"),
    ("BiometricPrompt + AppLock", "Local protection for high-risk users", "HighRisk vectors"),
    ("HighRisk + two-pass Erase", "Short retention and verifiable local destruction", "Erase flow test"),
    ("LiteRT-LM 0.18.1", "On-device Gemma 4 AI without cloud/account", "Real-phone GPU/CPU test"),
    ("MapLibre 12.3.1", "Offline street maps during outages", "Airplane-mode map test"),
    ("Foreground service + tile + boot", "Always-available mesh, notifications, quick controls", "Reboot/restart test"),
    ("Optional wallet build flags", "Helius key via -PheliusKeyFile and arm64 libshinobu_wallet.so; absent by default", "Release policy check"),
], 0.5, 1.42, 12.35, 5.35, [3.75, 5.25, 3.35], 8.6, 9.3)
notes(s, "Explain that optional wallet support is build-flagged and refuses a test library; the default app has no wallet.")

# 15 Security model
s = slide("Group and threat model", "What Shinobu claims - and what it does not")
card(s, 0.7, 1.55, 5.7, 2.35, "GROUP MODEL", ["Code opens the door; admin approves joins", "Keys rotate weekly and on join/removal", "Removed/stolen phone access is time-limited", "Gone names and sealed check-in clocks tracked"], invert=True, title_size=14, body_size=11.5)
card(s, 6.85, 1.55, 5.7, 2.35, "THREAT BOUNDARIES", ["Server/relay sees ciphertext, not group plaintext", "Local database and backups are minimized", "Relay metadata and timing are reduced by Tor", "Erase cannot remove copies on other phones"], invert=False, title_size=14, body_size=11.5)
card(s, 0.7, 4.2, 11.85, 1.85, "V2 security gate", [
    "Resolve KDF/vector mismatch and external review of the custom group design before claiming formal protection guarantees."
], invert=False, title_size=14, body_size=12)
notes(s, "Use cautious language: strong privacy engineering, honest about custom-crypto review needs.")

# 16 Release engineering
s = slide("V2 release checklist", "What 'done' means")
table(s, ["Gate", "Definition of done", "Evidence"], [
    ("Protocol", "One canonical constant table used by Android, iOS, spec, vectors", "Diff + constant audit"),
    ("Tests", "681/681 unit tests pass", "Gradle testDebugUnitTest report"),
    ("Build", "assembleDebug and signed release build succeed", "APK/AAB + apksigner"),
    ("Install", "Clean install, upgrade install, reboot survival", "ADB / real-device check"),
    ("Device links", "Android<->iPhone BLE, Wi-Fi mDNS, LoRa, Tor mobile data", "Device matrix log"),
    ("Privacy", "No backups, no cleartext, Tor-first relays, erase verified", "Manifest + privacy checklist"),
    ("Performance", "Battery and range measured, LoRa limits documented", "Benchmark note"),
    ("Docs", "README status matches actual verified results", "README + PRIVACY.md"),
], 0.6, 1.5, 12.1, 5.05, [1.9, 6.4, 3.8], 10.3)
notes(s, "This slide tells judges exactly how V2 will be judged. It also prevents overclaiming.")

# 17 Demo script
s = slide("Judge demo script", "5 minutes, offline first")
for i, (t, b) in enumerate([
    ("01  OFFLINE OPEN", "Open app in airplane mode; show local-only storage and UI."),
    ("02  CREATE / JOIN", "Create group, share QR invite, admin approves join."),
    ("03  SEND / RELAY", "Send encrypted message; show delivery and store-and-forward."),
    ("04  TRANSPORTS", "Explain Nearby/BLE/Wi-Fi first, Nostr+Tor optional bridge, LoRa extension."),
    ("05  SAFETY", "Show app lock, high-risk mode, moderation and erase."),
    ("06  V2 PROOF", "Show constant-alignment table and 681/681 test report after V2 lock."),
]):
    x = 0.65 + (i % 2) * 6.2
    y = 1.5 + (i // 2) * 1.55
    card(s, x, y, 5.85, 1.25, t, [b], invert=(i % 2 == 0), title_size=12, body_size=10.5)
notes(s, "During the current build, present step 06 as the V2 target; after V2 convergence, show the green test report live.")

# 18 Judge Q&A
s = slide("Judge Q&A cheat sheet", "Short, honest answers")
table(s, ["Question", "Answer"], [
    ("Does it work without internet?", "Yes. Direct Nearby/BLE/Wi-Fi mesh is primary; Nostr relays are an optional bridge."),
    ("Do you run a server?", "No servers of ours. Optional public Nostr relays are accessed through Tor."),
    ("Is it a fork?", "Our own repo, package, branding, app links, and build path. V2 converges the shared protocol constants."),
    ("Are all tests passing now?", "Current baseline: 650/681 pass, 31 fail. V2 release gate: 681/681."),
    ("Has the crypto been audited?", "Not yet. External review of the custom group model is a V2 milestone."),
    ("What is new in V2?", "Protocol convergence, vector-clean tests, real-device matrix, security review, release hardening."),
    ("What is the main limitation?", "Real-phone Android/iPhone BLE, real LoRa radios, and mobile-data Tor still need full validation."),
], 0.6, 1.5, 12.1, 5.05, [3.5, 8.6], 10.5)
notes(s, "Keep answers crisp and truthful. Never claim an audit or 681/681 until the work is actually done.")

# 19 Ownership
s = slide("Ownership and identity", "Built as our own project")
bullets(s, [
    "GitHub: https://github.com/akhilamalakota/shinobu.git",
    "Own origin; earlier unrelated fork history/origin removed.",
    "Android namespace and applicationId: app.shinobu.mesh",
    "App label: Shinobu; visual identity: warm parchment + crimson in app UI.",
    "Own invite links: shinobu://join and https://shinobu.app/join.",
    "Own Nearby id app.shinobu.mesh.v1, Wi-Fi _shinobu._tcp, MeshCore #shinobu.",
    "Companion white-and-black judges deck: docs/Shinobu-V2-Judges-Presentation.pptx",
], 0.85, 1.65, 11.6, 3.8, 15)
card(s, 0.85, 5.45, 11.6, 1.05, "V2 positioning", ["Show our repo, our package, our branding, our measurable gates - not someone else's story."], invert=True, title_size=13, body_size=11)
notes(s, "Use this to answer ownership questions confidently without overstating protocol separation before convergence is complete.")

# 20 Closing
s = slide(dark=True)
text(s, "SHINOBU V2", 0.8, 1.0, 11.7, 0.9, 42, True, WHITE, PP_ALIGN.CENTER, font=FONT_BOLD)
text(s, "CONVERGE. VERIFY. RELEASE.", 0.8, 1.95, 11.7, 0.55, 20, True, WHITE, PP_ALIGN.CENTER)
for i, t in enumerate([
    "Mesh-first: works when the internet does not.",
    "Privacy-first: local storage, Tor-first relays, no servers of ours.",
    "Protocol-clean: one constant table, one vector suite, one truth.",
    "Evidence-first: 681/681 tests, real-device matrix, external review.",
    "Our own project, our own identity, our own release path.",
]):
    text(s, "-  " + t, 2.0, 2.85 + i * 0.65, 9.5, 0.45, 17, False, WHITE)
text(s, "AKHIL AMALAKOTA  |  FOUNDER & CEO / SHINOBU", 1.0, 6.55, 11.3, 0.35, 11, True, WHITE, PP_ALIGN.CENTER)
notes(s, "Close on the five commitments. Invite questions about architecture, protocol convergence, or validation.")

prs.save(OUT)
print(OUT)
