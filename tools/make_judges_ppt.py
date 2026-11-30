from pathlib import Path
from pptx import Presentation
from pptx.util import Inches, Pt
from pptx.dml.color import RGBColor
from pptx.enum.text import PP_ALIGN, MSO_ANCHOR
from pptx.enum.shapes import MSO_SHAPE, MSO_CONNECTOR
from pptx.enum.dml import MSO_LINE_DASH_STYLE

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs" / "Shinobu-Judges-Presentation.pptx"
OUT.parent.mkdir(parents=True, exist_ok=True)

BLACK = RGBColor(0, 0, 0)
WHITE = RGBColor(255, 255, 255)
FONT = "Aptos"
FONT_BOLD = "Aptos Display"

prs = Presentation()
prs.slide_width = Inches(13.333)
prs.slide_height = Inches(7.5)
prs.core_properties.title = "Shinobu (DeepProof) - Judges Presentation"
prs.core_properties.subject = "Offline-first private mesh messaging for Android"
prs.core_properties.author = "akhilamalakota"
prs.core_properties.keywords = "Shinobu, DeepProof, Android, mesh, privacy, Nostr, Tor, BLE, LoRa"

blank_layout = prs.slide_layouts[6]


def set_bg(slide, color):
    fill = slide.background.fill
    fill.solid()
    fill.fore_color.rgb = color


def add_text(slide, text, x, y, w, h, size=18, bold=False, color=BLACK,
             align=PP_ALIGN.LEFT, valign=MSO_ANCHOR.TOP, font=None,
             line_spacing=1.0, margin=0.05):
    box = slide.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    tf = box.text_frame
    tf.clear()
    tf.word_wrap = True
    tf.margin_left = Inches(margin)
    tf.margin_right = Inches(margin)
    tf.margin_top = Inches(margin)
    tf.margin_bottom = Inches(margin)
    tf.vertical_anchor = valign
    p = tf.paragraphs[0]
    p.alignment = align
    p.line_spacing = line_spacing
    run = p.add_run()
    run.text = text
    run.font.size = Pt(size)
    run.font.bold = bold
    run.font.name = font or (FONT_BOLD if bold else FONT)
    run.font.color.rgb = color
    return box


def add_bullets(slide, items, x, y, w, h, size=15, color=BLACK,
                bullet="■", line_spacing=1.08, gap=0):
    box = slide.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    tf = box.text_frame
    tf.clear()
    tf.word_wrap = True
    tf.margin_left = Inches(0.05)
    tf.margin_right = Inches(0.05)
    tf.margin_top = Inches(0.02)
    tf.margin_bottom = Inches(0.02)
    for i, item in enumerate(items):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.text = f"{bullet}  {item}"
        p.level = 0
        p.line_spacing = line_spacing
        p.space_after = Pt(gap)
        for r in p.runs:
            r.font.size = Pt(size)
            r.font.name = FONT
            r.font.color.rgb = color
    return box


def add_header(slide, title, kicker=None):
    add_text(slide, title, 0.55, 0.35, 12.2, 0.62, 27, True, BLACK, font=FONT_BOLD)
    if kicker:
        add_text(slide, kicker.upper(), 0.57, 0.98, 12.2, 0.26, 9.5, True, BLACK)
    line = slide.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, Inches(0.55), Inches(1.28), Inches(12.78), Inches(1.28))
    line.line.color.rgb = BLACK
    line.line.width = Pt(2.0)


def add_footer(slide, number, label="SHINOBU / DEEPPROOF"):
    add_text(slide, label, 0.55, 7.14, 8.0, 0.2, 8, True, BLACK)
    add_text(slide, str(number), 12.35, 7.12, 0.45, 0.24, 9, True, BLACK, PP_ALIGN.RIGHT)


def new_slide(title=None, kicker=None, dark=False, footer=True):
    slide = prs.slides.add_slide(blank_layout)
    set_bg(slide, BLACK if dark else WHITE)
    if title:
        if dark:
            add_text(slide, title, 0.75, 0.75, 11.8, 1.1, 38, True, WHITE, font=FONT_BOLD)
        else:
            add_header(slide, title, kicker)
    if footer and not dark:
        add_footer(slide, len(prs.slides))
    return slide


def add_notes(slide, text):
    tf = slide.notes_slide.notes_text_frame
    tf.text = text


def add_card(slide, x, y, w, h, title, body, invert=False, title_size=15, body_size=12):
    fill = BLACK if invert else WHITE
    txt = WHITE if invert else BLACK
    shape = slide.shapes.add_shape(MSO_SHAPE.RECTANGLE, Inches(x), Inches(y), Inches(w), Inches(h))
    shape.fill.solid()
    shape.fill.fore_color.rgb = fill
    shape.line.color.rgb = txt
    shape.line.width = Pt(1.5)
    add_text(slide, title, x + 0.18, y + 0.14, w - 0.36, 0.34, title_size, True, txt, font=FONT_BOLD)
    add_bullets(slide, body, x + 0.18, y + 0.56, w - 0.36, h - 0.7, body_size, txt, bullet="-")


def add_table(slide, headers, rows, x, y, w, h, col_widths=None, font_size=9.5, header_size=10):
    shape = slide.shapes.add_table(len(rows) + 1, len(headers), Inches(x), Inches(y), Inches(w), Inches(h))
    table = shape.table
    if col_widths:
        total = sum(col_widths)
        for i, cw in enumerate(col_widths):
            table.columns[i].width = Inches(w * cw / total)
    for j, header in enumerate(headers):
        cell = table.cell(0, j)
        cell.fill.solid()
        cell.fill.fore_color.rgb = BLACK
        cell.margin_left = Inches(0.05)
        cell.margin_right = Inches(0.05)
        cell.margin_top = Inches(0.03)
        cell.margin_bottom = Inches(0.03)
        tf = cell.text_frame
        tf.clear()
        tf.word_wrap = True
        p = tf.paragraphs[0]
        p.text = header
        p.alignment = PP_ALIGN.LEFT
        for r in p.runs:
            r.font.size = Pt(header_size)
            r.font.bold = True
            r.font.name = FONT_BOLD
            r.font.color.rgb = WHITE
    for i, row in enumerate(rows, start=1):
        for j, value in enumerate(row):
            cell = table.cell(i, j)
            cell.fill.solid()
            cell.fill.fore_color.rgb = WHITE
            cell.margin_left = Inches(0.05)
            cell.margin_right = Inches(0.05)
            cell.margin_top = Inches(0.025)
            cell.margin_bottom = Inches(0.025)
            tf = cell.text_frame
            tf.clear()
            tf.word_wrap = True
            p = tf.paragraphs[0]
            p.text = str(value)
            p.alignment = PP_ALIGN.LEFT
            p.line_spacing = 1.0
            for r in p.runs:
                r.font.size = Pt(font_size)
                r.font.name = FONT
                r.font.color.rgb = BLACK
    return table


# 01 Title
s = new_slide(dark=True, footer=False)
add_text(s, "SHINOBU", 0.8, 1.25, 11.7, 1.2, 62, True, WHITE, PP_ALIGN.CENTER, font=FONT_BOLD)
add_text(s, "(DEEPPROOF)", 0.8, 2.42, 11.7, 0.55, 25, False, WHITE, PP_ALIGN.CENTER)
add_text(s, "Offline-first private mesh messaging for Android", 1.25, 3.25, 10.8, 0.6, 22, False, WHITE, PP_ALIGN.CENTER)
line = s.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, Inches(4.6), Inches(4.15), Inches(8.75), Inches(4.15))
line.line.color.rgb = WHITE
line.line.width = Pt(2)
add_text(s, "JUDGES PRESENTATION  |  BLACK & WHITE EDITION", 1.0, 4.45, 11.3, 0.4, 13, True, WHITE, PP_ALIGN.CENTER)
add_text(s, "Native repo: C:\\Users\\akhil\\darkproof  |  app.shinobu.mesh", 1.0, 6.55, 11.3, 0.35, 11, False, WHITE, PP_ALIGN.CENTER)
add_notes(s, "Introduce Shinobu as the native DeepProof project we built, separate from the Akhisan Chat web app. Keep the focus on offline resilience, privacy, and multi-transport mesh messaging.")

# 02 Problem
s = new_slide("The problem", "Why this matters")
add_bullets(s, [
    "Disasters, protests, travel, and remote areas can remove mobile data and internet.",
    "Normal chat apps depend on servers, phone numbers, accounts, and always-on connectivity.",
    "People still need to coordinate safely when networks are congested, censored, or unavailable.",
    "A useful messenger must work phone-to-phone first, and use the internet only as an optional bridge.",
], 0.8, 1.65, 11.7, 2.5, 18)
add_card(s, 0.8, 4.45, 5.65, 1.9, "Design target", ["No servers of ours", "No internet required", "Android + iPhone one format"], invert=True)
add_card(s, 6.85, 4.45, 5.65, 1.9, "Judge takeaway", ["Built for real outages", "Privacy is a default", "Not a simple chat demo"], invert=False)
add_notes(s, "Frame the problem as continuity of communication when infrastructure fails. Mention that the app is designed around direct device-to-device links rather than a central backend.")

# 03 One sentence
s = new_slide("Shinobu in one sentence", "Product definition")
add_text(s, "A native Android mesh messenger that encrypts group messages on-device, passes them phone-to-phone through BLE / Wi-Fi / Nearby / LoRa, and optionally bridges them through Nostr over Tor when the internet exists.",
          1.0, 1.75, 11.3, 1.55, 24, True, BLACK, PP_ALIGN.CENTER)
for i, (t, b) in enumerate([
    ("OFFLINE FIRST", "Direct links are the primary path; internet is optional."),
    ("PRIVATE BY DEFAULT", "Local storage, no backups, Tor-first relays, app lock."),
    ("MULTI-TRANSPORT", "Nearby, BLE, Wi-Fi TCP, Nostr, Meshtastic, MeshCore."),
    ("OUR OWN NETWORK", "Shinobu package, icons, links, UUIDs, mDNS, LoRa channel."),
]):
    add_card(s, 0.65 + i * 3.15, 4.15, 2.9, 1.9, t, [b], invert=(i % 2 == 0), title_size=12, body_size=10.5)
add_notes(s, "Use this as the memorizable definition. Do not call it a web wrapper; this is the native Kotlin Android app under app.shinobu.mesh.")

# 04 Four pillars
s = new_slide("What judges should remember", "Four pillars")
items = [
    ("1", "RESILIENCE", "Works without mobile network or internet; store-and-forward keeps packets moving."),
    ("2", "PRIVACY", "No central server, no cloud backup, local SQLite, no cleartext traffic, Tor-first relay path."),
    ("3", "INTEROPERABILITY", "One packet format across BLE, Wi-Fi, Nostr, Meshtastic, and MeshCore transports."),
    ("4", "OWNERSHIP", "Our own repo, package ID, branding, app links, protocol constants, and release path."),
]
for i, (n, t, b) in enumerate(items):
    x = 0.7 + (i % 2) * 6.2
    y = 1.65 + (i // 2) * 2.55
    shape = s.shapes.add_shape(MSO_SHAPE.OVAL, Inches(x), Inches(y + 0.15), Inches(0.75), Inches(0.75))
    shape.fill.solid(); shape.fill.fore_color.rgb = BLACK
    shape.line.color.rgb = BLACK
    add_text(s, n, x, y + 0.25, 0.75, 0.35, 18, True, WHITE, PP_ALIGN.CENTER)
    add_text(s, t, x + 1.0, y, 4.8, 0.4, 16, True, BLACK, font=FONT_BOLD)
    add_text(s, b, x + 1.0, y + 0.5, 4.75, 1.1, 13, False, BLACK)
add_notes(s, "These are the four claims to repeat in the conclusion. Be precise: the app has strong Shinobu identity, but some shared protocol constants still need alignment before claiming full cross-platform interop.")

# 05 Features
s = new_slide("Core product features", "What the app actually does")
add_table(s, ["Feature", "User value", "Implementation evidence"], [
    ("Encrypted group chat", "Messages readable only by group members", "Core.kt, Groups.kt, MeshEngine.kt"),
    ("Admin-controlled joins", "Group code opens the door; admin approves entry", "Protocol.kt, MeshEngine.kt"),
    ("Key rotation", "Weekly and on join/removal; limits old-device access", "DESIGN-v0.6-groups.md, Keys logic"),
    ("Store-and-forward mesh", "Packets kept up to 7 days; TTL up to 16 hops", "MeshEngine.kt, Core.kt"),
    ("Everyone / Public channel", "Wide broadcast plus local filtering and reports", "Moderation.kt, Core.kt"),
    ("Offline APK sharing", "Install app for people nearby without internet", "Android sharing flow / README"),
    ("Wi-Fi web board", "People without the app can read/post on local hotspot", "WifiBoard.kt, port 8080"),
    ("Offline AI + maps", "Useful tools without cloud connectivity", "LocalAi.kt, OfflineMap.kt"),
], 0.65, 1.55, 12.05, 4.95, [2.6, 4.5, 4.95], 11)
add_notes(s, "Mention that these are implemented features in the Android source, not just roadmap items. The Wi-Fi board is local-only and exposes Everyone messages only; group messages are never shown to visitors.")

# 06 Architecture
s = new_slide("Android architecture", "How the pieces connect")
add_card(s, 0.6, 1.55, 2.7, 1.45, "UI LAYER", ["MainActivity", "App / Screens / Ui", "Compose + Material 3"], invert=True, title_size=13, body_size=11)
add_card(s, 3.6, 1.55, 2.7, 1.45, "STATE + ENGINE", ["AppState", "MeshEngine", "Core / Protocol / Groups"], invert=False, title_size=13, body_size=11)
add_card(s, 6.6, 1.55, 2.7, 1.45, "ROUTING + STORE", ["SQLite mesh.db", "Dedupe / TTL / queue", "Packet serialization"], invert=True, title_size=13, body_size=11)
add_card(s, 9.6, 1.55, 3.05, 1.45, "TRANSPORT ADAPTERS", ["Nearby / BLE / Wi-Fi", "Nostr + Tor", "Meshtastic / MeshCore"], invert=False, title_size=13, body_size=11)
for x in [3.3, 6.3, 9.3]:
    line = s.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, Inches(x), Inches(2.27), Inches(x + 0.3), Inches(2.27))
    line.line.color.rgb = BLACK; line.line.width = Pt(3)
add_card(s, 0.6, 3.55, 3.75, 1.75, "BACKGROUND LIFECYCLE", ["MeshService foreground service", "Quick tile + boot receiver", "Quiet check-in alarms"], invert=False, title_size=13, body_size=11)
add_card(s, 4.75, 3.55, 3.75, 1.75, "SECURITY LAYER", ["Android Keystore + Vault", "AES-GCM / HKDF / scrypt", "HPKE + ML-KEM-768"], invert=True, title_size=13, body_size=11)
add_card(s, 8.9, 3.55, 3.75, 1.75, "PRIVACY + SAFETY", ["HighRisk + AppLock", "Erase / wipe flow", "Moderation + blocking"], invert=False, title_size=13, body_size=11)
add_text(s, "Data path: Compose UI → MeshEngine → Core/Protocol encryption → router → transport adapter → peer device → local SQLite queue",
         0.8, 5.75, 11.8, 0.55, 14, True, BLACK, PP_ALIGN.CENTER)
add_notes(s, "Explain that transports are adapters around one packet format. The foreground service keeps routes alive; the security layer protects keys and packets; privacy/safety features are part of the app state machine.")

# 07 Message lifecycle
s = new_slide("Message lifecycle", "From tap to delivery")
steps = [
    ("1", "Compose", "User writes in a group screen."),
    ("2", "Encrypt", "Group keys + per-message keys seal packet."),
    ("3", "Store", "SQLite writes id, timestamp, TTL, ciphertext."),
    ("4", "Route", "Transport adapters send to nearby peers/relays."),
    ("5", "Verify", "Peers check magic, signatures, size, replay, TTL."),
    ("6", "Forward", "Unreadable packets are relayed, not opened."),
    ("7", "Deliver", "Recipient decrypts and removes used message keys."),
]
for i, (n, t, b) in enumerate(steps):
    x = 0.55 + i * 1.83
    add_card(s, x, 2.0, 1.65, 2.65, n + ". " + t, [b], invert=(i % 2 == 0), title_size=11.5, body_size=10)
    if i < len(steps) - 1:
        add_text(s, "→", x + 1.65, 3.0, 0.2, 0.4, 17, True, BLACK, PP_ALIGN.CENTER)
add_text(s, "Packet rules: magic 0xB3, 8-byte id, 64-bit timestamp, TTL byte, max ciphertext 16,000 bytes, padded LoRa sizes 163 / 233.",
         0.8, 5.25, 11.8, 0.7, 14, True, BLACK, PP_ALIGN.CENTER)
add_bullets(s, ["Dedupe by packet id", "Max TTL 16 relays", "Future clock tolerance 10 minutes", "Up to 500 packets retained for 7 days"], 2.0, 6.0, 9.3, 0.75, 12)
add_notes(s, "Walk judges through one message. Emphasize that unreadable packets are intentionally forwardable; each relay cannot read group content but can still carry the sealed ciphertext.")

# 08 Direct transports
s = new_slide("Direct mesh transports", "No internet, no router, no server")
add_table(s, ["Transport", "Shinobu identifier", "Why it is used"], [
    ("Google Nearby Connections 19.3.0", "app.shinobu.mesh.v1", "Fast phone-to-phone discovery over Bluetooth/Wi-Fi; P2P_CLUSTER."),
    ("BLE custom GATT", "SERVICE c4a7b1d2-9e3f-4a8b-b2c1-5d6e7f8091a2", "Cross-platform link with iPhone-style devices; chunked frames and central/peripheral tie-break."),
    ("BLE RX / TX", "RX 7d1f8c2a-4b6e-4a1d-9f3c-2a8b7c6d5e4f / TX 8e2a9d3b-5c7f-4b2e-af4d-3b9c8d7e6f5a", "Distinct characteristics for send/receive with versioned HELLO/PACKET framing."),
    ("Wi-Fi mDNS + TCP", "_shinobu._tcp, port 7777, 16,064-byte frames", "LAN mesh over hotspot or shared Wi-Fi without internet; max 32 links."),
    ("Wi-Fi web board", "Local board on port 8080", "Lets people without the app see/post Everyone messages only; visitor posts signed by host phone."),
], 0.65, 1.55, 12.05, 4.6, [3.0, 4.55, 4.5], 10.5)
add_notes(s, "These identifiers are the Android Shinobu constants. Flag that BLE UUIDs differ from the shared spec/iOS and need alignment before declaring full Apple interop.")

# 09 Nostr + Tor
s = new_slide("Internet fallback: Nostr over Tor", "Optional bridge, not a dependency")
add_card(s, 0.7, 1.55, 5.7, 2.25, "NOSTR RELAY LAYER", ["Kind 31971, tag prefix sh1-", "Per-group mailbox, key, subscriptions", "7-day expiration on relay events", "Relay packets are not sent back to relays"], invert=True, title_size=14, body_size=11.5)
add_card(s, 6.85, 1.55, 5.7, 2.25, "TOR + SOCKS5 PRIVACY", ["Tor check enabled by default", "SOCKS port only after circuit is ready", "Per-scope random Tor username", "Hostnames resolved inside Tor, not by phone DNS"], invert=False, title_size=14, body_size=11.5)
add_card(s, 0.7, 4.15, 5.7, 1.8, "WHY NOSTR?", ["Public relays are free and decentralized", "Works as store-and-forward mailbox", "Useful when direct peers are offline"], invert=False, title_size=14, body_size=11.5)
add_card(s, 6.85, 4.15, 5.7, 1.8, "WHY TOR?", ["Hides source IP from relay operators", "Separates groups into separate circuits", "Privacy remains intentional, not accidental"], invert=True, title_size=14, body_size=11.5)
add_notes(s, "Explain that the internet path is a bridge of last resort. The app still works fully offline; relays help when people are far apart. Note the Android Nostr kind/tag differ from the shared spec/iOS and are part of the alignment backlog.")

# 10 LoRa
s = new_slide("Long-range bridge: LoRa radios", "Meshtastic + MeshCore")
add_card(s, 0.7, 1.6, 5.7, 2.35, "MESHTASTIC", ["BLE GATT client using radio UUIDs", "Hand-encoded ToRadio / FromRadio subset", "233-byte payload cap, private app port", "Broadcast with hop limit 3"], invert=True, title_size=15, body_size=12)
add_card(s, 6.85, 1.6, 5.7, 2.35, "MESHCORE", ["Data type 0xFF45", "Channel #shinobu", "Channel key from SHA-256(#shinobu)", "163-byte payload cap, firmware minimum 11"], invert=False, title_size=15, body_size=12)
add_text(s, "Why LoRa?", 0.8, 4.35, 2.2, 0.45, 18, True, BLACK)
add_bullets(s, [
    "Reaches far beyond phone Bluetooth when no infrastructure exists.",
    "Extremely low bandwidth, so only small sealed packets are sent.",
    "Radio links extend the same encrypted mesh format rather than creating a separate chat system.",
    "Known limit: short messages, roughly one every 20 seconds, last 30 minutes only.",
], 0.85, 4.85, 11.6, 1.6, 14)
add_notes(s, "Position LoRa as an optional range extender, not the main chat path. Mention the documented bandwidth and retention limits so judges see realistic engineering.")

# 11 Crypto
s = new_slide("Encryption and identity", "Layers of protection")
add_table(s, ["Layer", "Mechanism", "Purpose"], [
    ("Packet sealing", "AES-256-GCM with AAD id|timestamp", "Confidentiality + integrity for each packet."),
    ("Key derivation", "HMAC / HKDF-SHA256 with Shinobu labels", "Separates mailbox, receipt, intro, rekey, and signature contexts."),
    ("Code resistance", "scrypt N=32768, r=8, p=1, salt shinobu-group-v2", "Makes brute-force from group codes expensive."),
    ("Device identity", "P-256 keys in Android Keystore", "Private signing keys do not leave the device."),
    ("Hybrid sealing", "RFC 9180 HPKE + P-256 + ML-KEM-768", "Combines classical and post-quantum key encapsulation."),
    ("Message keys", "16-level per-sender tree", "Used leaves are deleted for forward-secrecy-like behavior."),
    ("Relay signatures", "Schnorr / BIP-340", "Authenticates Nostr events without exposing group content."),
], 0.65, 1.55, 12.05, 4.75, [2.15, 5.0, 4.9], 10.5)
add_notes(s, "Be careful here: the group security design is custom and the repo itself says it needs outside review before strong public claims. Present the mechanisms, then point to the roadmap slide for review.")

# 12 Group model
s = new_slide("Group security model", "Code opens the door; admin controls the room")
for i, (t, b) in enumerate([
    ("GROUP CODE", "Used to derive/access the group, but it is not the sole authorization."),
    ("ADMIN APPROVAL", "Join requests are approved by an admin; approval triggers rekey."),
    ("KEY ROTATION", "Weekly plus on join/removal; removed phone access is time-limited."),
    ("REMOVAL", "Gone members are tracked; keys change so old access expires."),
]):
    add_card(s, 0.65 + i * 3.15, 1.65, 2.9, 2.5, t, [b], invert=(i % 2 == 0), title_size=13, body_size=11)
add_card(s, 0.65, 4.55, 12.0, 1.45, "Engineering honesty", [
    "The spec explicitly says this is not MLS and needs outside cryptographic review before Shinobu claims formal protection guarantees."
], invert=True, title_size=14, body_size=12)
add_notes(s, "Judges often ask about group messaging standards. Say plainly: this is a custom design influenced by real constraints, not MLS; independent review is the next maturity step.")

# 13 Privacy
s = new_slide("Privacy by default", "Data minimization in the manifest and app")
add_table(s, ["Design choice", "Where", "Why it matters"], [
    ("No backups / no cleartext traffic", "AndroidManifest.xml", "Prevents cloud copies and unencrypted network paths."),
    ("Local SQLite mesh.db", "MeshEngine.kt", "Messages and packet queue stay on device."),
    ("Keystore Vault", "Keystore.kt", "Small secrets encrypted by hardware-backed key where available."),
    ("Tor enabled by default", "Tor.kt / PRIVACY.md", "Relay traffic only after Tor circuit check passes."),
    ("Per-group relay identities", "NostrLink.kt", "Throws away Schnorr keys and randomizes circuits per scope."),
    ("High-risk mode", "HighRisk.kt / Device.kt", "Locks every open, hides previews, keeps only 24h messages."),
    ("Two-pass erase", "Erase.kt / Startup.kt", "Deletes local data and completes wipe on restart."),
    ("Local-only AI and maps", "LocalAi.kt / OfflineMap.kt", "No cloud inference or map lookup required."),
], 0.65, 1.55, 12.05, 4.85, [3.0, 3.45, 5.6], 10.5)
add_notes(s, "Mention that privacy is enforced in code and manifest defaults, not only marketing. Also mention the limit: erase cannot remove copies already stored on other phones, notification history, radio pairing, or OS permissions.")

# 14 Safety
s = new_slide("Safety controls", "For high-risk users and group admins")
add_card(s, 0.7, 1.6, 3.75, 2.2, "APP LOCK", ["Device unlock / biometrics", "No grace period in high-risk mode", "Hides app-switcher content"], invert=True, title_size=14, body_size=11.5)
add_card(s, 4.8, 1.6, 3.75, 2.2, "HIGH-RISK MODE", ["Keeps messages for 24 hours", "Omits extra link identifiers", "Reduces exposed metadata"], invert=False, title_size=14, body_size=11.5)
add_card(s, 8.9, 1.6, 3.75, 2.2, "ERASE", ["Two-pass with restart marker", "Runs before UI via Startup", "Local data destruction"], invert=True, title_size=14, body_size=11.5)
add_card(s, 1.9, 4.35, 9.55, 1.55, "MODERATION TOOLS", ["Local word filtering", "Reports and blocking", "Everyone channel safety controls", "Report intake limits to prevent forged relay evidence"], invert=False, title_size=14, body_size=11.5)
add_notes(s, "Explain that safety is both user-facing and protocol-facing: app lock and wipe protect the device; report-intake rules stop relays or peers from injecting names/events into reports.")

# 15 Technology matrix 1
s = new_slide("Technology matrix 1/2", "Platform, UI, networking, storage")
add_table(s, ["Technology (version)", "Used in", "Why used"], [
    ("Kotlin 2.4.21", "All native Android source", "Concise, null-safe, first-class Android language."),
    ("Jetpack Compose + Material 3 (BOM 2024.12.01)", "MainActivity, App, Screens, Ui", "Declarative, adaptive UI with consistent components."),
    ("Android SDK 26-36 / Java 17", "app/build.gradle.kts", "Modern APIs with support back to Android 8."),
    ("Gradle 8.14.3 + AGP 8.13.2 + Kotlin DSL", "Build system", "Dependencies, signing, native library packaging, variants."),
    ("Google Nearby Connections 19.3.0", "MeshService", "Discover and connect phones directly without internet."),
    ("Android BLE / GATT", "BleLink, BleProtocol, LoraLink, MeshCoreLink", "Cross-platform and radio links with explicit framing."),
    ("Wi-Fi mDNS + Java TCP sockets", "WifiLink, WifiLinks, WifiBoard", "LAN mesh, peer discovery, local browser board."),
    ("Nostr + OkHttp 4.12.0", "Nostr, NostrLink", "Relay-style store-and-forward bridge over WebSockets/HTTP."),
    ("Tor Android 0.4.9.14 + SOCKS5", "Tor, Socks5", "IP privacy and per-group circuit separation."),
    ("Meshtastic + MeshCore protocols", "Meshtastic, LoraLink, MeshCoreLink", "Long-range low-power message transport."),
    ("SQLite via custom MeshEngine", "MeshEngine.kt", "Persistent packet queue, dedupe, TTL, 7-day forwarding."),
    ("ZXing 3.5.3 + ML Kit scanner 16.1.0", "QR invite flows", "Share and scan group invites quickly."),
    ("JUnit 4.13.2 + org.json 20240303", "Unit tests", "Protocol vectors and regression checks."),
], 0.5, 1.45, 12.35, 5.3, [3.65, 3.7, 5.0], 9.1, 9.6)
add_notes(s, "This table is the main 'every technology and why' slide for platform and networking. Use it if judges ask about the stack.")

# 16 Technology matrix 2
s = new_slide("Technology matrix 2/2", "Cryptography, privacy, offline intelligence")
add_table(s, ["Technology (version)", "Used in", "Why used"], [
    ("AES-256-GCM", "Core, QuietSeal, Vault", "Authenticated encryption for packets and local secrets."),
    ("HMAC / HKDF-SHA256", "Core", "Domain-separated derivation of keys, mailbox, receipts, signatures."),
    ("scrypt N=32768, r=8, p=1", "Scrypt, Core", "Slow KDF so group codes resist offline guessing."),
    ("P-256 + Android Keystore", "P256, Keystore", "Non-exportable identity/signing keys and encrypted vault."),
    ("RFC 9180 HPKE", "Hpke", "Standard hybrid public-key encryption construction."),
    ("ML-KEM-768 via BouncyCastle 1.80.2", "Hpke", "Post-quantum KEM component in hybrid sealing."),
    ("Schnorr / BIP-340", "Schnorr, Nostr", "Compact Nostr event signatures."),
    ("Per-message key tree", "MessageKeys", "Deletes used keys; supports out-of-order delivery."),
    ("BiometricPrompt / AppLock", "Device, Unlock", "Local access control for sensitive users."),
    ("HighRisk + two-pass wipe", "HighRisk, Erase, Startup", "Reduces retained data and destroys local data on command."),
    ("LiteRT-LM 0.18.1", "LocalAi", "On-device AI without cloud or account."),
    ("MapLibre 12.3.1", "OfflineMap", "Offline maps for navigation during outages."),
    ("Foreground service + notifications + tile + boot receiver", "MeshService, Quick", "Keeps mesh, alerts, and quick controls available."),
    ("No backup + no cleartext manifest flags", "AndroidManifest.xml", "Prevents data leakage through backup and plaintext traffic."),
], 0.5, 1.45, 12.35, 5.3, [4.0, 3.25, 5.1], 8.8, 9.5)
add_notes(s, "This table covers crypto and privacy technologies. Mention BouncyCastle is specifically used for ML-KEM-768, and LiteRT-LM/MapLibre are offline utilities.")

# 17 Verification
s = new_slide("Build and verification status", "What is proven and what is not")
add_card(s, 0.7, 1.55, 3.8, 2.2, "BUILD", ["Debug APK built successfully", "Installed on connected Android device", "Version 0.4.3 / code 7"], invert=True, title_size=14, body_size=11.5)
add_card(s, 4.75, 1.55, 3.8, 2.2, "UNIT TESTS", ["681 tests executed", "650 passed", "31 failed in current tree"], invert=False, title_size=14, body_size=11.5)
add_card(s, 8.8, 1.55, 3.8, 2.2, "DOCUMENTED DEMOS", ["Emulator-to-emulator chat", "Wi-Fi/TCP + simulated BLE", "Nostr/Tor in emulator"], invert=True, title_size=14, body_size=11.5)
add_text(s, "Failure clusters", 0.8, 4.1, 3.0, 0.4, 17, True, BLACK)
add_bullets(s, [
    "Shared-format vectors (group derivation, fingerprints, members, signatures).",
    "Schnorr / Nostr signature vectors and MessageKeys vector.",
    "Timer, replies, and voice vectors.",
    "Relay intake/limits and relay restart behavior.",
    "MeshCore channel/command and BLE service UUID expectations.",
], 0.85, 4.55, 11.6, 1.5, 13)
add_text(s, "Interpretation: failures are concentrated in protocol vectors/constants after Shinobu renames; the app builds, but vector-clean cross-platform compatibility is not yet proven.",
         0.85, 6.25, 11.6, 0.5, 12.5, True, BLACK)
add_notes(s, "Be transparent. If a judge runs tests, they will see 31 failures. Present this as a known, mapped backlog rather than hiding it. Do not claim all tests pass.")

# 18 Roadmap
s = new_slide("Next engineering milestones", "From strong prototype to release-ready")
milestones = [
    ("01", "CONSTANT ALIGNMENT", "Align Android, iOS, spec, and vectors for Public code, Public mailbox, Nostr kind/tag, BLE UUIDs."),
    ("02", "VECTOR-CLEAN BUILD", "Regenerate shared vectors and make all 681 unit tests pass."),
    ("03", "REAL-DEVICE MATRIX", "Android↔iPhone BLE, real Wi-Fi mDNS, real Meshtastic/MeshCore radios, mobile-data Tor."),
    ("04", "SECURITY REVIEW", "External review of the custom group model and key rotation design."),
    ("05", "RELEASE HARDENING", "Signed release build, battery/range benchmarks, crash reporting policy, store readiness."),
]
for i, (n, t, b) in enumerate(milestones):
    y = 1.5 + i * 1.05
    add_text(s, n, 0.75, y, 0.8, 0.45, 18, True, BLACK)
    add_text(s, t, 1.65, y, 3.0, 0.4, 14, True, BLACK)
    add_text(s, b, 4.7, y - 0.03, 7.8, 0.75, 12.5, False, BLACK)
    line = s.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, Inches(0.75), Inches(y + 0.82), Inches(12.55), Inches(y + 0.82))
    line.line.color.rgb = BLACK; line.line.width = Pt(0.75)
add_notes(s, "This slide turns limitations into a credible plan. Judges usually reward teams that know their remaining risks and have a concrete order of work.")

# 19 Demo script
s = new_slide("Judge demo script", "A 5-minute live walkthrough")
for i, (t, b) in enumerate([
    ("1. INSTALL", "Install debug APK on two or three Android phones; show package app.shinobu.mesh."),
    ("2. AIRPLANE MODE", "Turn off mobile data and Wi-Fi; show that the app still opens and works."),
    ("3. JOIN GROUP", "Share invite via QR / shinobu://join; admin approves join."),
    ("4. SEND MESSAGE", "Send an encrypted group message; show it appears on a second phone."),
    ("5. DIRECT LINK", "Show Nearby/BLE/Wi-Fi path; explain store-and-forward and dedupe."),
    ("6. OPTIONAL BRIDGE", "Enable internet; explain Nostr mailbox over Tor, not a server of ours."),
    ("7. SAFETY", "Show app lock, high-risk mode, and erase flow."),
]):
    x = 0.65 + (i % 2) * 6.2
    y = 1.5 + (i // 2) * 1.35
    add_card(s, x, y, 5.85, 1.1, t, [b], invert=(i % 2 == 0), title_size=12, body_size=10.5)
add_notes(s, "Keep the demo offline first. The strongest moment is sending a message with airplane mode on; then explain the optional relay bridge as an extension, not a dependency.")

# 20 Delivery / repo
s = new_slide("Delivery and ownership", "Our project, our path")
add_bullets(s, [
    "Repository: https://github.com/akhilamalakota/shinobu.git",
    "Origin is our own GitHub account; earlier unrelated fork history/origin were removed.",
    "Native Android package: app.shinobu.mesh; app label: Shinobu.",
    "Shinobu visual identity: warm parchment surfaces with crimson accent in the app UI.",
    "Separate app links: shinobu://join and https://shinobu.app/join.",
    "Separate transport identifiers: Nearby app.shinobu.mesh.v1, Wi-Fi _shinobu._tcp, MeshCore #shinobu.",
    "Pushed progress includes commit 9d9c500: Android UI warm Shinobu palette, red accent, light system bars.",
], 0.85, 1.7, 11.6, 3.6, 15)
add_card(s, 0.85, 5.5, 11.6, 1.0, "Clearly not a fork presentation", ["Show our repo, our package, our branding, our app links, and our own build/install path."], invert=True, title_size=13, body_size=11)
add_notes(s, "Use this slide to answer ownership questions. Avoid showing inherited repository names; focus on our GitHub repo and our identifiers.")

# 21 Closing
s = new_slide(dark=True, footer=False)
add_text(s, "WHY SHINOBU?", 0.8, 1.0, 11.7, 0.8, 36, True, WHITE, PP_ALIGN.CENTER, font=FONT_BOLD)
for i, t in enumerate([
    "Works when the internet does not.",
    "Privacy is built into defaults, not added as a setting.",
    "One encrypted format across many transports.",
    "Our own project, our own identity, our own release path.",
    "Known risks are mapped and prioritized.",
]):
    add_text(s, "■  " + t, 2.0, 2.15 + i * 0.72, 9.3, 0.5, 18, False, WHITE, PP_ALIGN.LEFT)
add_text(s, "SHINOBU / DEEPPROOF  |  OFFLINE-FIRST PRIVATE MESH MESSAGING", 1.0, 6.55, 11.3, 0.35, 11, True, WHITE, PP_ALIGN.CENTER)
add_notes(s, "Close with the five points. Invite questions about architecture, privacy, or validation Status.")

prs.save(OUT)
print(OUT)
