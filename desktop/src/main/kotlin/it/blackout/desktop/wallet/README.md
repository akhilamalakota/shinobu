# The wallet in the desktop app

Stage 3 of the payments plan (`Shinobu-audit/PAYMENTS-PLAN-2026-11-25.md`): an optional wallet for private SOL
payments through Helius's Solana Privacy Rings, in the desktop app. Built in this local copy of the app
(`AndroidStudioProjects/Shinobu-payments-desktop`, branch `payments-desktop`, no remote), not in `Blackout`.

**State, 2026-11-26, first part:** switching it on, the 12 words, bringing a wallet back from them, the balances, the
address, listing the wallet so others can pay it privately, and the history. Not yet: paying, moving money in and out,
showing the words again, erasing only the wallet. Works on the test chain on this Mac only.
(Paying and moving came in the second part, below.)

Checked by a read-only review (three lenses, two skeptics each); what it found and was fixed the same night:
- The "confirm this?" sheet shows everything the move takes from the public balance, worked out by the core from a
  test run on the chain before signing (listing: the fee plus the listing's rent, about 0.0016 SOL, not 0.000005).
- A move whose outcome is unknown is kept on disk and checked every half minute until it settles; no new move starts
  meanwhile. The screen says so, and it is true.
- "I have 12 words" works also when the wallet on this computer can't be opened (it replaces it, and says so).
- "Erase everything" no longer waits for the wallet before deleting keys.
- A failed switch-on doesn't count as "on". In high-risk mode the wallet is not offered and its page closes.
- Wording no longer says the private balance is seen by no one; typed words hide while the window is in the background.

**Second part, 2026-11-26:** Pay (private, proved on this computer), Move in (public to private), Move out (private to a
public address, this wallet's own or another). Each is a short form: the address shown whole to compare, the amount
checked as it is typed ("All" keeps 0.01 SOL for fees when moving in), then "Review", which has the core prepare the move
and shows it in full, with its whole cost, before anything is signed. On the test chain, through the screens with the
real core, the desktop paid a second real wallet 0.3 SOL privately and moved 0.1 SOL out to its public address; the second
wallet saw both, and the first wallet's public balance came out to the lamport.

A read-only check of this part (three lenses, two skeptics each) kept 19 of 29 findings; fixed the same night: the form
can't be edited while a move is prepared; a move left behind (Back, another page, high-risk mode) is cancelled and its
sheet never opens elsewhere; the sheet shows only on the wallet's page and never in high-risk mode; an old refusal
clears when the address changes; amounts take a point only ("1,000" was read as 1); after a failed send the form stays
filled in; the kit's failures are named in plain words; the tests check the address shown whole, who each move went
to, and a slow payment abandoned with Back.

**Third part, 2026-11-26:** "Show the 12 words" again, only after the computer's own check that its owner is at it (on
a Mac, Apple's Touch ID or login-password prompt through a small helper, `desktop/unlock/main.swift`, built and signed on
the Mac by the build's `buildUnlock`; on Windows and Linux there is no such check yet, so the words are not shown there).
They show for two minutes at most and hide while the window is in the background. "Erase this wallet" alone, held like
"Erase everything", says what is in it and that only the 12 words bring it back; messages and groups stay. "Erase
everything" now says that the wallet goes too. With the real core on the test chain: the words shown again matched the
ones made at the start, and after erasing the wallet, its words brought it back with the same address and balance.

A read-only check of this part (three lenses, two skeptics each) kept 17 of 25 findings; fixed the same night: no
setting or variable can point the check at another program any more (the helper is taken from the app's own resources
only, and a packaged app loads only its own wallet library); one request for the words at a time, its answer going to
whichever words page is open, and the system prompt closed when the page is left, in high-risk mode, on an erase and when
the app ends; erasing waits for a move being sent, drops one being prepared, checks that its writes went through and
never says "erased" while files remain; a kept unconfirmed move is checked only for the wallet it belongs to; "Erase
everything" says the same sentence whether or not a wallet exists, so it gives nothing away in high-risk mode; the
helper is built for the Mac's own chip; the tests check the words' order and a page reopened while a prompt was open.

**The check before money leaves, 2026-11-26** (owner's "Yes, ask before paying"): Pay and Move out ask the same check
after "Confirm" and before anything is signed; the prompt names the amount and where it goes. Refused, or no check on
this computer, or the page left while the prompt is open: the prepared move is cancelled and nothing moves. Moving in
and listing are not checked: no money leaves the wallet. A read-only check of this change (two lenses, two skeptics
each) found no way for money to leave without a yes; it kept 9 smaller findings, fixed: a payment whose outcome is
unknown now goes back to the wallet's page, which says it is waiting for the chain; the button says what is happening
("Preparing…", "Waiting for your check…", "Sending…"); the "no check" message no longer blames Shinobu on a Mac whose
own check can't be used; the tests now cover Move out refused, the core's cancel after each refusal, and a slow payment.

## Files

| | |
|---|---|
| `Payments.kt` | the wallet's service: state, one thread of its own, files, device key, which chain |
| `PaymentsPage.kt` | Settings > Payments and the wallet's first page (the phone's twin is `app/.../PaymentsPhone.kt`, empty) |
| `WalletPane.kt` | the wallet's section in the middle pane, and the "confirm this?" sheet |
| `WalletMoves.kt` | Pay, Move in, Move out: the action row and the forms; the words again; erasing the wallet |
| `Unlock.kt`, `desktop/unlock/main.swift` | the computer's own check before the words show again |
| `WalletCore.kt`, `Json.kt` | copied unchanged from `Shinobu-wallet-core/kotlin/src/it/shinobu/wallet/`; change them there |

Hooks elsewhere: `Shell.kt` (sidebar row, middle pane, sheet), `Desktop.kt` (`Payments.setUp`), `standin/Wipe.kt`
(`Payments.halt` when everything is erased), `standin/Phone.kt` and `app/.../Device.kt` (`Here.payments`), `app/.../App.kt`
(the Settings line and page), `app/src/main/res/drawable/ic_wallet.xml`.

## What is kept where

- The 12 words, sealed by the core under a device key: `<data folder>/wallet/wallet.dpw`, written with a sync to disk.
- The device key: in the `Vault` (`vault.json`, encrypted under the vault key, which the computer's key store keeps),
  written at once, before the sealed words.
- Whether the words were checked, in `wallet.json`. Until they are, the wallet shows its words again, not itself.
- The proving keys, in `<data folder>/wallet/proving-keys`.
- "Erase everything" takes all of it with the data folder.

## The core's library

`Payments.library()`: `-Dshinobu.wallet.lib` or `DARKPROOF_WALLET_LIB`, else `<app resources>/wallet/` (nothing puts it
there yet: the build does not ship it). Loaded with `System.load` at the first call, only when a wallet exists or is
switched on.

## Which chain

A packaged app (which includes `./gradlew :desktop:run`) uses **mainnet** when its build packed a Helius key
(`-PheliusKeyFile`, below), else no chain. Outside a packaged app (tests) `DARKPROOF_WALLET_CHAIN` picks one:
- `local`: the test chain on this Mac (127.0.0.1:8899 and 8784), with a core built for tests.
- `devnet` (2026-11-26): Solana's test network, test SOL only, through Helius's nodes (`beta-devnet.helius-rpc.com`, and
  `devnet.helius-rpc.com/v1/spr` for the indexer) and Tor. The Helius key comes from the file named by
  `DARKPROOF_WALLET_HELIUS_KEY_FILE` (one key, letters, digits and dashes, nothing else), the Tor port from
  `DARKPROOF_WALLET_TOR_PORT` (a Tor running outside the app, on this computer). The key goes into the addresses given to
  the core and nowhere else: no screen text, message or log holds it, and `WalletSettings` prints only the hosts. No
  proving key is fetched there: they are copied from `DARKPROOF_WALLET_KEYS`, and Pay and Move out say so and stop if
  one is missing. The status line says "Up to date, Solana's test network", the first page "Test money on Solana's
  test network".
- `mainnet` (2026-11-26, the owner's choice: real SOL for everyone in the next release): Solana's real network through
  Helius's nodes (`mainnet.helius-rpc.com`, and `/v1/spr` there for the indexer) and Tor. In a packaged app the key is
  the one the build packed, and Tor is the app's own: the wallet holds it open (`Tor.hold`), also while the app's
  internet is switched off (the owner's choice), and opens again on Tor's new port if Tor starts again. The first Pay or
  Move out fetches the two proving keys (about 19 MB) through Tor, each checked against the kit's pinned hash. The first
  page says "Real SOL: payments move real money". A sheet the chain couldn't price, for a wallet without even the fee,
  says to send SOL first and offers no Confirm.
- Otherwise no payment service is set, and the wallet says so: it can be made and its words written down, not used.

## Packing the wallet into the app

`-PwalletLib=<libshinobu_wallet.dylib or shinobu_wallet.dll>` (the core built with JNI, without the test route; the
build refuses a test build) and `-PheliusKeyFile=<file with the key>` put both into `engine/<computer>/wallet/`, which
git never takes; the key is in the packed app, never in the code, and anyone with the app can take it out. The unlock
helper is built there too (`buildUnlock`). The app also needs Tor (`-Ptor`).

## Tests

- `WalletScriptTest`: the screens with a stand-in core (`FakeWalletCore`, a published test phrase). Pictures in
  `desktop/build/wallet/`.
- `WalletRealChainTest`: the real core on the test chain, through the screens. Opt-in; run it with
  `Shinobu-wallet-core/tools/desktop-wallet-test.sh`, which builds the core, starts the chain and runs both tests inside
  closed boxes. The proving keys come from DARKPROOF_WALLET_KEYS (the trial's keys), since the test route can't fetch them.

- `WalletDevnetTest`: the real core, built as the app has it (no test route), on the test network through real Tor,
  through the screens. Opt-in; run it with `Shinobu-wallet-core/tools/desktop-devnet-test.sh`, which starts Tor in its
  own box and runs the test in the desktop's closed box with read-only access to the key, the two test wallets and the
  proving keys, and no name lookups. The wallet is test wallet A of the core's own test-network test, brought back by
  typing its words; B is opened beside it with the core. A moves 0.002 SOL in, pays B 0.001 privately, moves 0.0005
  out to B and the rest of its private balance out to itself; after every move every balance must be exactly what the
  amounts and the shown costs say (B's checked from B's side). Then the words again, and erase. Passed 2026-11-26
  about 03:45 CET, and again after the review's fixes in the tighter box (the core's `run/desktop-devnet-run-*.out`);
  preparing a payment took 11 to 17 s through Tor, sending about 5 s. Pictures `desktop/build/wallet/devnet-*.png`.
  The test now runs without Gradle: Gradle compiles it in the box that can't read the key, and only its own Java runs,
  headless, in `box-devnet-desktop`, which reaches Tor's port and nothing else; the test checks that first.
- `WalletMainnetTest`: the same on Solana's real network, reading only (`tools/desktop-devnet-test.sh mainnet`): a fresh
  wallet switched on through the screens reads mainnet through Tor (0 SOL, not listed), the listing sheet says SOL is
  needed first, and the wallet is erased. Nothing is signed or sent. Passed 2026-11-26.
- `TorTest` covers the wallet's hold on the app's Tor (the relays stopping it leaves it running for the wallet; Erase
  everything stops it whoever holds it).

## Known gaps

- A deposit, before any private payment mixes with it, shows anyone what is in the private balance; the screens say that
  moving in and out is public, but not this consequence in so many words.
- Without a check on this computer (Windows, Linux for now) the wallet can't pay or move out at all.
- The words again work on a Mac only; Windows (Windows Hello) and Linux have no check yet, so they say so instead.
- The Mac's prompt names the helper ("shinobu-unlock"), not Shinobu. The owner answered it once with the helper on its
  own (it printed "yes", 2026-11-26); from inside the app it is answered by the tests so far.
- Screenshots and screen sharing can see the words while they show; they hide only while the window is in the background.
- The wallet on the app's own Tor is checked with a stand-in Tor (TorTest), not yet with the real one in a packed app;
  no packed app with the wallet has been built or opened yet.
- The sidebar can say "Internet: off" while the wallet reaches the network through Tor (by design: the wallet keeps
  going when the app is offline).
- No real-money move has been made: the owner's first payment, by hand, is the first.

## Shared with the phones (2026-11-26)

The wallet's service and screens are shared now: `app/src/main/java/it/blackout/mesh/Payments.kt` and
`WalletScreens.kt`, compiled by the Android app and by the desktop (its `shared` list). What differs lives in twin
files with the same names: `WalletHost` (where the key, the Tor port and the library come from; the check's wording)
and `Unlock` (the Mac's Touch ID helper here; Android's fingerprint, face or screen lock prompt on the phone, strict:
no screen lock, no words and no paying). The Kotlin layer of the core moved to `app/src/main/java/it/shinobu/wallet/`.
The desktop keeps its section with a title (`WalletPane.kt`) and its Settings door (`PaymentsPage.kt`); the phone shows
the wallet itself in Settings > Payments (`PaymentsPhone.kt`), holds the app's own Tor for it (`Tor.hold`), starts it
in `MainActivity` and halts it in Erase everything. An Android build carries the wallet only with
`-PwalletLib=<libshinobu_wallet.so for arm64>` and `-PheliusKeyFile=<file>` (BuildConfig, generated under build/);
without them Settings shows no Payments line. Checked on the Android emulator (Android 17, arm64), 2026-11-26: switched
on a throwaway wallet, read mainnet through the app's own Tor ("Up to date", 0 SOL), the listing sheet said SOL is
needed first, and the wallet was erased.
