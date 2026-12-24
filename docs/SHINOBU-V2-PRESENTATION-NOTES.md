# SHINOBU V2 — Judges Presentation Notes

Deck: `docs/Shinobu-V2-Judges-Presentation.pptx`
Generator: `tools/make_shinobu_v2_ppt.py`
Style: white and black, 20 slides, speaker notes on every slide.

## Positioning

SHINOBU V2 is the release-grade evolution of the native Android mesh messenger in `app.shinobu.mesh`, hosted at `https://github.com/akhilamalakota/shinobu.git`.

It is **not** a web wrapper and **not** a cosmetic rebrand. V2 turns the existing native mesh foundation into a protocol-clean, vector-clean, device-verified, security-reviewed release.

## V1 baseline (already implemented)

- Native Kotlin Android app, package `app.shinobu.mesh`, label `Shinobu`.
- Encrypted group chat, admin-approved joins, weekly/join/removal key rotation.
- Store-and-forward mesh: dedupe, TTL up to 16 relays, 7-day forwarding window.
- Transports: Google Nearby, custom BLE GATT, Wi-Fi mDNS/TCP, local Wi-Fi web board, Nostr relays over Tor, Meshtastic LoRa, MeshCore LoRa.
- Local-only SQLite packet store, Android Keystore secrets, no backups, no cleartext traffic.
- AES-256-GCM, HMAC/HKDF-SHA256, scrypt, P-256, RFC 9180 HPKE, ML-KEM-768 via BouncyCastle, Schnorr/BIP-340, per-message key tree.
- Offline AI via LiteRT-LM, offline maps via MapLibre, QR invites via ZXing + ML Kit, voice notes, check-ins, high-risk mode, app lock, two-pass erase.
- Optional wallet support is build-flagged (`-PheliusKeyFile`, `-PwalletLib`) and absent by default.

## Current measured status

Independent `./gradlew testDebugUnitTest` run on commit `9e09c97`:

- 681 tests executed
- 650 passed
- 31 failed

Failure clusters: shared-format vectors, KDF derivation, member IDs/fingerprints, Schnorr/Nostr signatures, MessageKeys, Hybrid PSK, timer/reply/voice vectors, relay intake/limits, MeshCore channel/command, BLE service UUID.

The README still says all unit tests pass; V2 must correct either the code/vectors or the documentation so the claim is true.

## Exact V2 convergence checklist

| Area | Current discrepancy | V2 target |
|---|---|---|
| Public code | Android `shinobu-public` vs spec/iOS `blackout-public` | One canonical Shinobu code |
| Public mailbox | Android `Nostr.PUBLIC_MAILBOX = 0x51B0` vs test/spec `0x9576` | One mailbox constant, `ProtocolTest.mailboxes` green |
| Nostr kind/tag | Android `31971` / `sh1-` vs spec/iOS `3871` / `dp1-` | One kind and tag prefix |
| BLE UUIDs | Android `c4a7... / 7d1f... / 8e2a...` vs spec/iOS `bec3... / 3382... / 94eb...` | One GATT profile |
| KDF vectors | Checked-in scrypt config does not reproduce `spec/test-vectors.txt` | Aligned salt/KDF/vectors, `FormatVectorsTest` green |

## V2 release gates

1. One canonical protocol constant table used by Android, iOS, spec, and vectors.
2. 681/681 unit tests passing.
3. `assembleDebug` and signed release build succeed.
4. Clean install, upgrade install, and reboot survival verified.
5. Real-device matrix: Android-to-iPhone BLE, real Wi-Fi mDNS, Meshtastic/MeshCore radios, Tor over mobile data.
6. External cryptographic review of the custom group model before claiming formal protection guarantees.
7. Battery and range benchmarks documented.
8. README status updated to match verified results.

## Judge Q&A

- **Offline?** Yes. Direct Nearby/BLE/Wi-Fi mesh is primary; Nostr relays are an optional bridge.
- **Servers?** No servers of ours. Optional public Nostr relays are reached through Tor.
- **Fork?** Our own GitHub repo, package, branding, app links, and build path; V2 resolves inherited protocol drift.
- **All tests passing?** Current baseline is 650/681; V2 release gate is 681/681.
- **Audited?** Not yet; external review is a V2 milestone.
- **New in V2?** Protocol convergence, vector-clean tests, real-device verification, security review, release hardening.
