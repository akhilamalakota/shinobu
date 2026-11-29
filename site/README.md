# shinobu.app

The website. Ten pages in one style: the home page, the downloads, how messages travel, questions, the page behind
invite links (`https://shinobu.app/join#name=…&code=…`, see spec/FORMAT.md "Invites"), the outages globe, the dark
room, page not found, the privacy policy and the terms of use. Plain static files plus two small PHP files: no
cookies, no analytics, no outside fonts or scripts.

**This folder is what gets uploaded.** The pages' sources and the tool that writes them are beside it, in
`../site-src/`, so they can never be uploaded by mistake. See `../site-src/README.md` and `../site-src/GO-LIVE.md`.

## Who writes what

| Page | Written by | Its own part |
|---|---|---|
| `index.html` (home) | by hand; only its menu and footer, between the `shell:menu` and `shell:footer` marks, come from the generator | this file |
| `download.html`, `travels.html`, `questions.html`, `join.html`, `outages.html`, `darkroom.html`, `coin.html`, `roadmap.html`, `404.html` | `python3 site-src/make-pages.py` | `../site-src/content/<page>.html` |
| `privacy.html`, `terms.html` | the same command | `../PRIVACY.md`, `../TERMS.md`, word for word |

Never edit a generated page by hand: edit its source and run the command from the repository root. The one menu and
the one footer are in `make-pages.py`, and so is each page's Content-Security-Policy line.

## The files

| File | What it is |
|---|---|
| `base.css` | Typefaces, tokens for color, spacing and radius, text styles. Every page starts from it. |
| `shell.css` | What every page shares: the floating menu, the footer, the one narrow column, page head, sections, folds, steps, long documents. Classes start with `s-`. |
| `pieces.css` | The premium pieces, one block each: the dark glass main button with its band of light, chips, ribbon, floating bar, glass switch, decode line, device cards, typing dots, the phone's body with depth, the two small phones. Classes start with `p-`. To drop a piece, remove its block and its class in the page. |
| `simple.css`, `simple.js` | The home page's own layout and its small jobs (device name on the main button, ribbon, switch, decode line, cards, turning phones, floating bar). |
| `anchors.js` | Sends the old one-page site's addresses on: `/#install` to the download page, `/#online`, `/#offline` and `/#how` to "How it travels", `/#questions` to the questions page, `/#stage` to the demo. Posts and films made before 2026-11-22 point at those. |
| `download.js` | The device switch of the download page. Without JavaScript all four devices follow one another. It sends nothing; the iPhone part's check is `test-build.js`. |
| `copy.js` | The Copy buttons: the two build prompts on the download page, the coin's contract address on the coin page and in the dark room. |
| `demo.css`, `demo.js` | The phone demo on the home page, also the phone in the dark room. A simulation: made up people, scripted answers, and it sends nothing anywhere (`connect-src 'none'`). Screens and wording follow the iPhone app, so update it when they change. |
| `join.js` | Reads the invite from the `#fragment` in the browser only and builds the `shinobu://` link. Since 2026-11-24 it shows the group's name as the apps keep it (`cleanName`: NFKC, characters that draw nothing left out, single spaces, 24 characters, "Group" if nothing is left; the same lists as `isSpace` and `drawsNothing` in `app/src/main/java/it/blackout/mesh/Protocol.kt`), the code, and how many admins the link names, in the apps' words (`InviteFacts.admins`). The link it builds hands the app the cleaned name. Test: `node site-src/test-join.mjs` (the 20 `group-name` vectors of `spec/test-vectors.txt`, and the admins and code rules). |
| `outages.css`, `outages.js`, `globe.js`, `outage-map.js`, `outages.json` | The outages page: a globe of dots (drawn on a canvas, no library) that can unroll into a flat map, with the countries where IODA detected a drop in connectivity in red, and the same as a list. `outage-map.js` is made by `make-outages.py map`; `outages.json` is our copy of IODA's summary (`python3 site/make-outages.py seed` renews it; do that right before building an archive). The data is © Georgia Tech Research Corporation. |
| `outages-refresh.php` | Renews `outages.json` on the server, at most once an hour. Needs PHP with curl and the right to write in the website folder. It also writes `outages.try`. |
| `darkroom.css`, `darkroom.js` | The dark room, at `https://shinobu.app/darkroom`: three steps (connect a Solana wallet, sign a message, download the model, 1.27 GB), then the app's Ask screen. The coin's contract address is shown in the second step. |
| `holder.php`, `holder-lib.php` | The holder check: verifies the signed message and asks a public Solana node whether the wallet holds the coin (`MINT` in `holder-lib.php`, the address shown on the coin page and in the dark room). `holder-lib.php` holds the checks themselves, shared with `notes.php`; visitors can't open it. **A signed message works once and only here:** `GET holder.php?challenge` gives a number and the server's time; the message is title, wallet, time, `Site: shinobu.app`, `Number: …`, then what is asked, and it is checked whole before the number is struck off. A time more than a minute ahead is refused. **The node is not asked without limit:** a wallet's answer is kept for 60 seconds; all visitors together may cause 10 lookups a minute and get 300 numbers a minute; above that the answer is `busy` (429). Ten, not more, because the public node answered only 10 of 20 lookups sent to it at the same moment (seen on 2026-11-22). The limits are for everyone together because the hosting hands every request to PHP from one and the same address, so visitors can't be told apart (seen on 2026-11-22); nothing about a visitor is counted or kept. For this `shinobu-data/guard.json` holds, and empties itself of: the numbers not yet used (ten minutes), a keyed hash of a checked wallet with the answer (one minute), two counts for everyone (one minute). No wallet address is written down as such and no internet address in any form. If that file can't be kept, the answer is `node-error` and the node is not asked. Needs PHP with curl and the `sodium` extension (off by default on Hostinger: switch it on again after any PHP version change). |
| `holder.js` | The browser's half of the holder check, shared by the coin page and the dark room: finds a Solana wallet, has it sign the message `holder.php` expects, sends it and gives back the one word answer. A passed check is kept as one mark in the tab's session storage. |
| `test-build.php`, `test-build.js`, `test-build.css` | The door to the iPhone test build (Apple's TestFlight), in the iPhone part of the download page (live since 2026-11-24). The visitor pastes a Solana wallet address; `test-build.js` posts it to `test-build.php`, which asks the Solana node through `holds_coin()` in `holder-lib.php` and answers an address that holds the coin with `"testflight": "<the link>"` beside `"state": "holder"`. No other answer carries the link. **The link is one line in `shinobu-data/testflight.txt` beside `public_html`, put there by hand like `moderators.txt`. It is never written in the site's files, in this repository or in these notes.** Only an address of the shape `https://testflight.apple.com/join/<letters and digits>` is ever given out; with no such line the answer is `no-link` and the node is not asked. A new link needs only that file changed. Nothing is signed, so this shows that an address holds the coin, not whose it is: addresses that hold the coin are public on the chain, and no page may say more. Because anyone can send addresses, lookups made here have a smaller share of the minute's ten (`PASTED_PER_MINUTE`, four), so they can't use up what the signed checks need; the address must be 32 bytes in base58 before anything is asked. The page keeps the link in a variable and in the button only. The download page's Content-Security-Policy is `connect-src 'self'` for this. Tests: `~/.cache/shinobu-phptest/tb-test.mjs` (see `../site-src/GO-LIVE.md`). |
| after zauth's review (2026-11-24) | Live since 2026-11-24. In `holder-lib.php`: many requests about one wallet at the same moment cost one lookup (the first asks the node, up to `WAITERS` = 16 others wait for its answer, more are told to come back in two seconds); the node's own "too many requests" is the answer `node-busy` (503), apart from `node-error` (502), and the node is then left alone for as long as it asked (`NODE_REST` = 10 seconds when it names no time); a node failure is given again for the same wallet for `FAILED` = 5 seconds; every 429 and 503 carries a `Retry-After` header (`wait_seconds`, `wait_header`). Already there since 2026-11-22: the numbers to sign have their own limit (300 a minute), and an answer is kept per wallet for a minute, "holds none" included. Not closed: a wallet that holds nothing is free to make and each new one is one of the minute's ten lookups, because this hosting shows one address for all visitors. Tests: `~/.cache/shinobu-phptest/zf-test.mjs` (see its `README.txt`). `../site-src/check-live.sh` compares the live site with `site/` file by file. |
| `field.js` | The background, alive (live since 2026-11-24): the same picture as `backdrop-wide.svg`, drawn on a canvas (`.ascii-field`) so that the clouds drift slowly and the characters light up around the pointer. Only on a screen 900px wide or more with a mouse or trackpad, on the pages that load it (home, download, outages, coin, dark room, join); everywhere else the still picture stays (the rules at the end of `base.css`). Its maths is `../site-src/make-backdrop.py`'s: after changing one, change the other and run `node site-src/test-field.mjs`, which checks that the first picture is the still one, cell by cell. Within 380px of the middle of the page the pointer changes nothing, so text is as readable as on the still picture. Do not name another class `field`: the demo's stylesheet has one. |
| `review.html`, `review.css`, `zauth-wordmark.svg`, `zauth-report-2026-11-23.pdf` | The outside review (live since 2026-11-24, built on the owner's words in the main session). `zauth-report-2026-11-23.pdf` is zauth's own report, **byte for byte**: 618526 bytes, SHA-256 `f7a3d2f149821cdb72dc86142aceb242c06a0a630e1147966b79849f41753ff7`. Never edit it. `zauth-wordmark.svg` is zauth's wordmark traced dot for dot from the report's cover (233 dots on its own grid), in one colour; it is their mark, shown with their OK (the owner's word of 2026-11-24): change only its size or colour, never its shape. `review.html` (source `../site-src/content/review.html`, short address `/review`) has the report's counts, the button to the PDF, what the review is and is not, and one row per finding with where it stands; the rows come from `Shinobu-audit/zauth-2026-11-23/FIXES.md`, which is not public. **Keep the rows true**: when a build with the fixes comes out (Windows, the iPhone test build) or the website's files reach the public code (finding 05), change the row and the paragraph above the list. On the home page the capsule under the main button (`.s-zauth` in `simple.css`) stands where "No outside security audit yet" stood and opens the PDF; `[ What we fixed ]` goes to `review.html`. No page may say more than the report does: no "secure", "passed", "certified"; it is not an audit of the cryptography, and nothing was tried on real phones. |
| `roadmap.html`, `roadmap.css` | The roadmap, at `https://shinobu.app/roadmap` (2026-11-24, on the owner's words in the main session). It has no look of its own: the standard head, one column, and the coin page's group labels and rows (the page loads `coin.css` for `.c-group` and `.c-road`); `roadmap.css` only fits those to this page and draws the bars of an era that is not written yet. One green dot on the page, beside "Live now". The eras and their numbers come from the list `ROADMAP_ERAS` in `../site-src/make-pages.py`; the rest of the page is `../site-src/content/roadmap.html`. `ROADMAP_ERA6` decides whether the era about money is shown: the owner decided on 2026-11-24 to show it, marked "Being explored". After the written eras come the closed ones (`ROADMAP_LOCKED`): they hold nothing yet and say only "Still being written."; to open one, write its era into `ROADMAP_ERAS` and take the first entry out of `ROADMAP_LOCKED`. A line goes under "Live now" only when a build people can download has it, and under "Being built" only when the work has really started. No company or person is named that the project has no agreement with. The page loads one script, `field.js`, for the background. |
| `coin.css`, `coin.js` | The coin page, at `https://shinobu.app/coin`: what the coin opens, the contract address, the wallet check (the two steps look as in the dark room, so the page also loads `darkroom.css`), the holders' area and the roadmap. A new holders' feature is one `<li data-open="page.html">` in the list `#area` of `../site-src/content/coin.html`. Under it, the list `#planned` holds what the owner plans for holders: rows with no button and no link, because none of it is built. |
| `notes.php`, `notes.js`, `notes-hide.txt` | The holders' notes on the coin page: one line per wallet that holds the coin. `notes.js` reads the notes and has the wallet sign what it sends; `notes.php` checks every signed message like the holder check does. **Leaving a note:** at most 120 characters, one line, no links, names or addresses (also not spelled out or in pieces), none of the words on the apps' filter list or on a short list of scam words, and the wallet has to hold the coin. **Approval:** a note shows only after a moderator approved it (`APPROVE` in `notes.php`); a rewritten note waits again and keeps its place in the order. **Moderators** are the wallets listed in `shinobu-data/moderators.txt` on the server, one address per line; the file is put there by hand and is never part of the site's files. A moderator opens `https://shinobu.app/coin#moderate`, signs with that wallet, and approves or hides notes; no password exists. To check that `moderators.txt` took: "Show all notes" on that page works for the wallet in it, and says "This wallet is not a moderator." for any other. The file may be saved by any editor: marks at its start, spaces and comments after a `#` are ignored. An approval holds for the version of the note the moderator read, not for the wallet: every time a note is written the server gives it a random mark, the approval names that mark, and a note written again in the meantime stays waiting and the page says so. One approval message takes up to 25 notes. Hiding removes the note and keeps its wallet out. **At most 200 notes wait at once** (`WAITING` in `notes.php`): the coin can be moved from wallet to wallet, so one person could leave a note from each and bury the moderator's list. With 200 waiting, a note that would add to them is refused with `waiting-full` (429) before the node is asked, and the page says "Too many notes are waiting for approval. Try again later."; approving, hiding or a holder removing their note makes room, a note that already waits can still be written again, and shown notes are not touched. The wall holds 5000 notes in all; the entries that keep hidden wallets out do not count toward that. A request posted by another site's page is refused. **A holder removes their own note** with the same wallet ("Remove my note"); that needs no coin. **This is the one thing the website stores:** the note, the time it first arrived, whether it is approved. Not the wallet address, which is never shown: one note per wallet is held by a keyed hash of the address, and the page shows its first eight characters as the note's tag. The files (`notes.json`, the hash's key `key`, `moderators.txt`) are in `shinobu-data/` beside `public_html`, so a deploy does not wipe them and nobody can download them. If `key` is lost, old notes can't be matched to their wallets any more. Without the moderator's wallet at hand, a note's tag on a line of `notes-hide.txt` plus a deploy takes it down too. `https://shinobu.app/notes.php` shows the approved notes as data, with `"store":"ready"` when the folder can be written and `"approval":true` when notes wait for approval. |
| `vendor/wllama/` | The AI engine, wllama 3.13.0 (MIT, `LICENCE` beside it), taken unchanged from the npm package `@wllama/wllama`. Outside code: update it on purpose, never by hand. |
| `downloads/` | The test builds: Android (`shinobu-0.4.3.apk`), Windows (`shinobu-0.4.16-windows.msi`) and Mac (`shinobu-1.4.16-mac.dmg`). **Not in git**, and they must be here at every deploy. See the three download sections below. |
| `backdrop-wide.svg`, `backdrop-narrow.svg` | The background behind every page: an ASCII field as in the apps, two pictures made of plain characters. Drawn by `../site-src/make-backdrop.py`; the rules that show them are at the end of `base.css`. No script, nothing moves. Do not edit by hand. |
| `fonts/` | Geist and Geist Mono (SIL Open Font License, see `fonts/LICENSE-Geist.txt`), served from this site. |
| `make-icons.py`, `LICENSE-phosphor-icons.txt` | The icons are Phosphor Icons (MIT), plus a few of our own drawings for the phone's system icons. The script copies them into `index.html`, between the `icons:start` and `icons:end` marks, so nothing loads from outside; the dark room takes its icons from there through the generator. |
| `favicon.png`, `favicon-dark.png`, `favicon.svg`, `logo.png`, `og.png` | The icon in the browser tab, the logo, and the picture shown when the site is shared (1200 x 630). |
| `robots.txt`, `sitemap.xml` | For search engines. Add a page to the sitemap when one is added. |
| `.well-known/apple-app-site-association`, `.well-known/assetlinks.json` | Let the iPhone and Android apps open `https://shinobu.app/join…` links. The apps depend on them: never change them without a reason from the apps. |
| `.htaccess` | For Hostinger (Apache or LiteSpeed): privacy headers, two headers that stop other sites from showing these pages inside a frame (`Content-Security-Policy: frame-ancestors 'none'` and `X-Frame-Options: DENY`; the first repeats the hosting's own `upgrade-insecure-requests`, which comes in a header of the same name), no kept copies of pages, styles and scripts, file types, the 404 page, the www and https redirects, and the short addresses `/join`, `/privacy`, `/terms`, `/outages`, `/darkroom`, `/download`, `/travels`, `/questions`, `/coin`. Keep it in step with `_headers`. |
| `_headers`, `.nojekyll` | The same headers for Netlify and Cloudflare Pages; and what makes GitHub Pages publish `.well-known/`. Not uploaded to Hostinger. |
| `make-icons.py`, `make-outages.py`, `README.md` | Tools and notes. The deploy routine leaves them out, together with `_headers` and `.nojekyll`. |

The code is public at https://gitlab.com/shinobu-group/shinobu. Every pointer to the code on the site goes
there: the `[ Code ]` link in every footer, the link and the two build prompts on the download page, the
`git clone` lines.

## Before going live

1. **Store links**: the iPhone part of the download page and the iPhone card on the home page say "coming soon", so
   there are no dead links. Once the apps are out, replace those items with store buttons
   (`https://apps.apple.com/app/id` followed by the App Store id, and
   `https://play.google.com/store/apps/details?id=it.shinobu.mesh`) and update the "When can I download it?" answer.
2. **iPhone**: in `.well-known/apple-app-site-association`, replace `TEAMID` with the Apple Developer Team ID (the Xcode
   project currently signs with team `MT94WQCB6S`). The app needs the Associated Domains entitlement
   `applinks:shinobu.app`.
3. **Android**: in `.well-known/assetlinks.json`, replace `RELEASE_KEY_SHA256` with the SHA-256 of the release signing
   certificate (with Play App Signing: Play Console → Test and release → App integrity → App signing key certificate).
   The other entry is the debug key of the development Mac (`keytool -list -v -keystore ~/.android/debug.keystore
   -alias androiddebugkey -storepass android`), so debug builds can be tested; remove it for the public release. The
   app needs an intent filter with `android:autoVerify="true"` for `https://shinobu.app` with path prefix `/join`.
4. **Privacy policy and terms of use**: after any change to `PRIVACY.md` or `TERMS.md`, run
   `python3 site-src/make-pages.py` from the repo root. It writes both pages. The terms have to match what the app
   really does; they name no company, address or court, because none has been decided.

## Hosting

Any static host with HTTPS works (Cloudflare Pages, Netlify, GitHub Pages, a plain web server). Requirements:

- `https://shinobu.app/join` (no `.html`) must show `join.html`. Cloudflare Pages, Netlify and GitHub Pages do this on
  their own; on nginx use `try_files $uri $uri.html $uri/ =404;`.
- `/.well-known/apple-app-site-association` and `/.well-known/assetlinks.json` must be served over HTTPS **without
  redirects**, as `application/json`. `_headers` sets this on Netlify and Cloudflare Pages; GitHub Pages can't set
  headers, so prefer one of the others.
- If `www.shinobu.app` is used too, redirect it to `shinobu.app` for normal pages (the apps accept both in links,
  but the app-link files are only checked on `shinobu.app`).
- Keep access logs short or off if the host allows it. Browsers never send the `#fragment`, so logs don't contain
  invites, but they do contain visitors' IP addresses. Consider adding a line about the website to `PRIVACY.md`.

Steps on Cloudflare Pages (free): create a project, upload the contents of `site/` (or connect the repo with build
output directory `site`), add the custom domain `shinobu.app`, done. Netlify: drag the `site` folder onto
app.netlify.com/drop, then add the domain.

### Hostinger

The site runs on Hostinger web hosting (website `shinobu.app`, files in `public_html`). `.htaccess` covers the
requirements above; `_headers` and `.nojekyll` do nothing there.

To update the site: make a zip with the contents of `site/` at its top level, including `.htaccess` and
`.well-known/`, without `README.md`, `make-icons.py`, `make-outages.py`, `_headers` and `.nojekyll`. Upload it to
`public_html` and deploy it as a static site (hPanel, or the Hostinger plugin's "deploy static site archive"). The
deploy **replaces everything** in `public_html`, so anything changed by hand on the server is lost.

If the upload or the site gives no answer while a VPN is on, switch the VPN server or turn it off. On 2026-11-10
Hostinger's file server and the site gave no answer over Mullvad's Milan server (`it-mil-wg-002`), but answered over
its Zurich server (`ch-zrh-wg-202`) and without a VPN. Visitors on some VPN servers may see the same.

Caching: Hostinger tells browsers to keep styles, scripts, fonts and pictures for 7 days, and its CDN keeps copies
too. A visitor who came before an update would then get the new page with old styles and scripts (seen on
2026-11-10: icons missing in the demo). So `.htaccess` sends `Cache-Control: no-cache` for `.html`, `.css` and `.js`.
After every deploy:

1. Clear the website cache (hPanel, or the plugin's "clear website cache"). Without it one CDN address can go on
   serving an old file.
2. Compare a changed file with the local one, for example `curl -s https://shinobu.app/demo.js | shasum -a 256`
   against `shasum -a 256 site/demo.js`.

Fonts and pictures are still kept for 7 days: give a changed font or picture a new file name. The CDN also
recompresses PNG files, so the live pictures are smaller than the local ones; that is expected.

Check after deploying:

```
curl -sI https://shinobu.app/.well-known/apple-app-site-association   # 200, application/json, no redirect
curl -s  https://app-site-association.cdn-apple.com/a/v1/shinobu.app   # what iPhones will see (Apple caches it)
curl -s 'https://digitalassetlinks.googleapis.com/v1/statements:list?source.web.site=https://shinobu.app&relation=delegate_permission/common.handle_all_urls'
adb shell pm verify-app-links --re-verify it.shinobu.mesh && adb shell pm get-app-links it.shinobu.mesh
```

### Android APK download

The install section of the home page has a "Download Android APK" button for an early access test build. The file is
`downloads/shinobu-0.4.3.apk` and is served at `https://shinobu.app/downloads/shinobu-0.4.3.apk`. The addresses
of the files before it, `/downloads/shinobu-0.4.apk`, `/downloads/shinobu-0.4.1.apk` and
`/downloads/shinobu-0.4.2.apk`, lead there too (a redirect in `.htaccess`), so older links get the current build.

- **The file is not in git** (`.gitignore` has `*.apk`), and every deploy replaces the whole website folder. So the
  file must be in `site/downloads/` when the archive is made, or the download disappears from the site. Check with
  `unzip -l` that the archive lists it.
- Only the `.apk` goes in that folder. Never put signing keys, keystores, password files or the signing folder
  anywhere under `site/`: everything in it becomes public.
- `.htaccess` serves `.apk` files as `application/vnd.android.package-archive`, so phones offer to install them.
- For a new version: put the new file beside the old one under a new name (`shinobu-<version>.apk`; browsers keep a
  downloaded address for 7 days), then in `../site-src/content/download.html` change the button's address, the version, the size and the
  SHA256 line. Remove the old file once nothing links to it.
- The page must not say the app is on Google Play until it is. It says that this is a test build, that it does not
  update by itself, and that installing it does not count toward the Google Play closed test.

**Current: version 0.4.3** (version code 7, from commit `633f5d7` (the fixes for zauth's review: the join prompt shows the code and how many admins an invite names and warns about look-alike group names, the Wi-Fi board answers when it is busy, a block covers a phone and its Wi-Fi board; `Shinobu-builds/2026-11-24/`), plus the version line, which was not committed when it was built): 49847296 bytes, SHA-256
`32ea2f8c5e91d3bce2bdd90f84d664bba5e0310c5f49e8081fe839aab0fb83b6`; signed by the owner; checked by the main session with `apksigner`: signature v2 and v3, one signer, the same certificate as before (`CN=Shinobu Upload`, SHA-256 `675eac77af5d021b8dd102b3b2b241bf04b111557e7ea7e0aa65345c531ad055`), every file inside equal to the unsigned build; the website session checked size and SHA-256. Not installed on a phone or an emulator by anyone. The page says it is signed like 0.4, 0.4.1 and 0.4.2. Live since 2026-11-24, about 04:25 CET; downloaded from both CDN addresses and equal byte for byte.

Version 0.4.2 (version code 6, from commit `563fa0b` (three security fixes: a clock set back keeps the stored messages, another key under a known
member id is ignored, a Wi-Fi dial place is freed once the HELLOs are exchanged; `Shinobu-builds/2026-11-23-b/`): 49843200 bytes, SHA-256
`ce280d825aabb3602d8f184c6ec7006d91e799e11148e87337e2cc1006fc9997`; checked with `apksigner` and `aapt2`: signature v2
and v3, the same certificate, not debuggable, asks for exactly what 0.4.1 asks for; not installed on a phone by
anyone. What follows describes 0.4.1, the file before it, kept in
`AndroidStudioProjects/shinobu-site-restore-2026-11-23-0609/downloads/`.

Version 0.4.1 (version code 5, package `it.shinobu.mesh`, Android 8 or newer, built from commit `47c6b13`, prepared
for the site on 2026-11-23): 49843200 bytes, SHA-256
`24ccb07c6e5416f2e940907f8a671e46f02045d7113c3cf42f748e662fad9838`. New in what it asks for: the microphone
(`RECORD_AUDIO`, for voice notes). Checked on 2026-11-23 with `apksigner` and `aapt2`: signature v2 and v3, not
debuggable, the same certificate as 0.4, so Android should take it as an update of 0.4. Not done: installing it on a
real phone, or over 0.4. On 2026-11-23 the owner had the panel's sentence about that removed ("remove this"); the panel must still not say or suggest that it was tried. The file before it was version 0.4 (version
code 4): 49375472 bytes, SHA-256 `54544dfde6f92527c82c5f1b96cc9469e377524cc020bee05747e0f0dd6e648e`, kept in
`AndroidStudioProjects/shinobu-site-restore-2026-11-23-0520/downloads/`. Both are signed with the upload certificate
(SHA-256 `675eac77af5d021b8dd102b3b2b241bf04b111557e7ea7e0aa65345c531ad055`). A build from Google Play may be signed
with another key (Play App Signing); Android then refuses to install one over the other.

Check after deploying:

```
curl -sI https://shinobu.app/downloads/shinobu-0.4.3.apk   # 200, application/vnd.android.package-archive, 49847296 bytes
curl -s  https://shinobu.app/downloads/shinobu-0.4.3.apk | shasum -a 256
curl -sI https://shinobu.app/downloads/shinobu-0.4.2.apk   # 302 to /downloads/shinobu-0.4.3.apk (and so do shinobu-0.4.1.apk and shinobu-0.4.apk)
```

### Windows installer download

Under the Android panel the install section has a second one, "Download for Windows", for the desktop app. The file
is `downloads/shinobu-0.4.16-windows.msi`, served at `https://shinobu.app/downloads/shinobu-0.4.16-windows.msi`.
The addresses of the files before it, `/downloads/shinobu-0.4.13-windows.msi`, `/downloads/shinobu-0.4.14-windows.msi`
and `/downloads/shinobu-0.4.15-windows.msi`, lead there too (a redirect in `.htaccess`).

- **Never commit the file.** It is 157 MB, over GitHub's limit of 100 MB for one file (`.gitignore` has `*.msi`).
  Like the APK it must be in `site/downloads/` whenever an archive is made, or the link dies at the next deploy.
  With the three downloads the archive is about 360 MB.
- 0.4.14 was built on 2026-11-23 on the owner's own Windows machine with `desktop/build-windows.ps1`, from commit
  `47c6b13`, the same source as Android 0.4.1 and Mac 1.4.14 (`Shinobu-builds/2026-11-23/`, whose README has the
  facts). Checked on this Mac: size and SHA-256 as the Windows machine printed them; inside the file the version
  0.4.14 and the update ID `47564acc-4ff5-4925-be87-f8f7e3a80ba7`, the same ID as 0.4.13, which is what lets it go
  over an installed 0.4.13. 0.4.13 before it was the installer GitHub built (`Shinobu-0.4.13.msi`, run
  44833529072, commit `1f2cd37`).
- Earlier builds, no longer on the site: two under the name `shinobu-0.4.1-windows.msi` on 2026-11-20 (117386189
  bytes from `ca6dbf8`, without the offline AI, then 138356217 bytes from `0de8948` with it). That address answers
  "not found" since 0.4.13 went up. When a file is ever replaced under the same address, clear the website cache and
  check the live file's size and SHA256; the server sends no caching header for `.msi`.
- `.htaccess` serves `.msi` files as `application/x-msi`, so a browser saves the file.
- The installer is not signed, so Windows shows its blue warning; the panel says how to get past it.
- The wording keeps to what is known. The panel says "early access" and lists what this build does not do
  (Bluetooth, the map, recording or playing voice notes). For 0.4.14 it says: on the PC it was built on, the engine
  and both AI engines started, with no model loaded (the app's own self-test; relays off, Tor not connected);
  nobody has reported linking a phone; no AI model has been loaded on Windows; nothing has run on a real graphics card; and the
  internet relays through Tor, new in this build and on unless turned off, have not been tried in it. Change those
  sentences only when someone has done it. No words about how fast or how clever the AI is.
- The offline AI of the desktop app offers five models the person downloads in the app (1.3 GB to 16.8 GB). They are
  uncensored versions of Qwen 3.5 and Gemma 4 made by other people, and the panel says so, with the warning that they
  can be wrong, also about medicine doses. Don't describe the phones' AI that way: the phone apps use Google's Gemma.
- Since 0.4.13 every build has its own number, so a new installer goes over the old one. GitHub's Windows machine
  installed 0.4.1 and then 0.4.13 over it: one Shinobu was left and it started. That is why the panel no longer
  says to remove the earlier build first. 0.4.14 over 0.4.13 has NOT been tried, and nobody has opened its window by
  hand. On 2026-11-23 the owner had the panel's sentence about that removed ("remove this"); the panel must still not say or suggest that it was tried.
- For a new version: new file under a new name, then the button's address, the version, the size and the SHA256
  line in `../site-src/content/download.html`, the device's line on the home page (`data-fine` on its chip and its
  card in `index.html`), and run `python3 site-src/make-pages.py`. Remove the old file once nothing links to it.

**Current: version 0.4.16** (64-bit, built by the owner on their Windows machine and sent through their Google Drive; `Shinobu-builds/2026-11-24/`): 156722522 bytes, SHA-256 `58657536f7697e82269d2b110411cdb7b00fc854167a4bc9a0841c483c7b5e01`. Checked by the main session without running it: an MSI, x64, version 0.4.16, the same update ID as 0.4.14 and 0.4.15. Checked by the website session without running it (`msi-look/look.py` in its scratchpad: the packed files are read out and the archive with the app's code is opened): the classes `InviteFacts` and `BoardList` and the words "This link names" are inside, and they are not inside 0.4.15, so the code of the fixes after zauth's review is in it; the page's small line says "Has the fixes from zauth's review" on that ground. **Not known:** the commit it was built from (the owner did not paste the Windows machine's output this time; the command given to them names `633f5d7` and build 16), and whether its engine started on that PC, which is why the panel now says "the engine and both AI engines of an earlier build started". Nobody has installed or opened it. Live since 2026-11-24, about 04:53 CET; downloaded from both CDN addresses and equal byte for byte.

Version 0.4.15 (64-bit, built by the owner on their Windows machine from commit `563fa0b` (three security fixes: a clock set back keeps the stored messages, another key under a known
member id is ignored, a Wi-Fi dial place is freed once the HELLOs are exchanged; `Shinobu-builds/2026-11-23-b/`): 156714328 bytes,
SHA-256 `4a05002024b98d885049bfce46e89f5acc71f7ec763a1b6878d17e33d24313f5`; inside the file the version 0.4.15 and the
same update ID; the same size as 0.4.14 to the byte, with another checksum. What the notes above say of 0.4.14 (what
was tried, what was not) holds for 0.4.15 too.

Version 0.4.14 (Windows 10 and 11, 64-bit): 156714328 bytes, SHA-256
`b05ab13c0b06c322a5f23598d83f3a86c11c59517d14d06ba5b777c1b4a3e06b`, kept in
`AndroidStudioProjects/shinobu-site-restore-2026-11-23-0609/downloads/`. Version 0.4.13 before it: 151994521 bytes, SHA-256
`2e305e28dd8ce1c07c605aec2ee833b800f6a72e399375d34f01674e69cb4835`, kept in
`AndroidStudioProjects/shinobu-site-restore-2026-11-23-0528/downloads/`.

Check after deploying:

```
curl -sI https://shinobu.app/downloads/shinobu-0.4.16-windows.msi   # 200, application/x-msi, 156722522 bytes
curl -s  https://shinobu.app/downloads/shinobu-0.4.16-windows.msi | shasum -a 256
curl -sI https://shinobu.app/downloads/shinobu-0.4.15-windows.msi   # 302 to /downloads/shinobu-0.4.16-windows.msi (and so do 0.4.14 and 0.4.13)
```

### Mac download

The third panel, "Download for Mac", is the same desktop app as a disk image. The file is
`downloads/shinobu-1.4.16-mac.dmg`, served at `https://shinobu.app/downloads/shinobu-1.4.16-mac.dmg`. The addresses
of the files before it, `/downloads/shinobu-1.4.13-mac.dmg`, `/downloads/shinobu-1.4.14-mac.dmg` and
`/downloads/shinobu-1.4.15-mac.dmg`, lead there too (a redirect in `.htaccess`).

- **Never commit the file** (153 MB; `.gitignore` has `*.dmg`). It must be in `site/downloads/` whenever an archive
  is made.
- Build 14 was made on the owner's Mac on 2026-11-23 from commit `47c6b13` (`Shinobu-builds/2026-11-23/`, whose
  README has the build command), renamed and nothing else. Build 13 before it was the disk image GitHub built
  (`Shinobu-1.4.13.dmg`, run 44833529072, commit `1f2cd37`).
- The Mac shows the version as 1.4.14, because a Mac app's version may not start with 0. The panel says "Build 14"
  and names 1.4.14 once. Since Windows 0.4.14 it is the same build as the Windows installer again (both from
  commit `47c6b13`).
- New in build 14 and said in the panel: the internet relays through Tor, on unless the person turns them off (the
  disk image carries the Tor Project's program). It can't record or play voice notes.
- Apple Silicon only (every program inside is arm64). The panel says so, and that it has only run on macOS 26.
- It is signed "ad hoc": no Apple developer certificate, and Apple has not checked it. `spctl --assess` says
  rejected, so a Mac refuses the first open with the notice "Shinobu" Not Opened. It can't be signed for now:
  Apple gives the certificate and its check only to paid developer members. The panel gives the way past the notice
  in three steps ("Done", then System Settings, Privacy & Security, Security, "Open Anyway", then "Open Anyway"
  again with the Mac's password; the button is there for about an hour). The steps follow Apple's help page "Open
  a Mac app from an unknown developer"; the notice's title, its sentence and the button names are also in macOS
  26.6's own system text. In the notice "Move to Trash" is the highlighted button and "Done" is the plain one under
  it (seen on a screenshot of 2026-11-21), so the Return key would move the app to the Trash: step 3 warns about
  that. It says "highlighted", not a colour, because the highlight takes the colour the person chose for their Mac.
- The app asks to find devices on the local network (it has the text for that question); the panel says to allow it.
- `.htaccess` serves `.dmg` files as `application/x-apple-diskimage`.
- Known and said in the panel, for build 14: its engine and its AI engine started from the opened disk image on one
  Mac (the app's own self-test; relays and Tor were not started). Nobody has opened build 14 by hand: that is true
  but no longer said in the panel, since the owner had the sentence removed on 2026-11-23. The opening
  steps were done once with build 13, on 2026-11-21, by one person on one Mac with macOS 26.6.2, and that app opened:
  that is the person's word ("It opened"). The panel says exactly that, not "tested" and not "works on macOS 26".
  Still not known: what the window showed, whether the local network question came, linking a phone, the relays
  through Tor in this build. Change those sentences only when someone has done it.

**Current: build 16** (version 1.4.16, from commit `633f5d7` (the fixes for zauth's review: the join prompt shows the code and how many admins an invite names and warns about look-alike group names, the Wi-Fi board answers when it is busy, a block covers a phone and its Wi-Fi board; `Shinobu-builds/2026-11-24/`): 152853834 bytes, SHA-256
`a678a83177b5a380c5ba90d120d3f1b058dacff6cf4526a7fab5e6b057936139`; checked by the main session: the image verifies, the app says 1.4.16 and `app.shinobu.desktop`, its self-test passed from the mounted image (relays and Tor not started); the website session checked size and SHA-256. No Apple certificate, like build 15. Nobody has opened its window. The panel says "Build 16" and names 1.4.16 once; its other sentences are those of build 15 and hold for build 16 too. Live since 2026-11-24, about 04:25 CET; downloaded from both CDN addresses and equal byte for byte.

Build 15 (version 1.4.15, from commit `563fa0b` (three security fixes: a clock set back keeps the stored messages, another key under a known
member id is ignored, a Wi-Fi dial place is freed once the HELLOs are exchanged; `Shinobu-builds/2026-11-23-b/`): 152859809 bytes, SHA-256
`1cc2e647b138f4f814a93d7e22ac40357815718a79faa6d640797202cd22a136`; the image verifies; its self-test passed from the
mounted image. The panel says "Build 15" and names 1.4.15 once, and says the opening steps were done "with an earlier
build" (it was build 13). What the notes above say of build 14 holds for build 15 too.

Build 14 (version 1.4.14, bundle id `app.shinobu.desktop`): 152852963 bytes, SHA-256
`080c04143323981dc39eec75c7b10a13f15b4dc1c2ee0fe72777618a52b3b125`, kept in
`AndroidStudioProjects/shinobu-site-restore-2026-11-23-0609/downloads/`. Build 13 before it (version 1.4.13): 141930695
bytes, SHA-256 `8ec6912ecae231c648ea2cc2f5244146d9f0d9d4f329d11169928e63493133a0`, kept in
`AndroidStudioProjects/shinobu-site-restore-2026-11-23-0520/downloads/`.

Check after deploying:

```
curl -sI https://shinobu.app/downloads/shinobu-1.4.16-mac.dmg   # 200, application/x-apple-diskimage, 152853834 bytes
curl -s  https://shinobu.app/downloads/shinobu-1.4.16-mac.dmg | shasum -a 256
curl -sI https://shinobu.app/downloads/shinobu-1.4.15-mac.dmg   # 302 to /downloads/shinobu-1.4.16-mac.dmg (and so do 1.4.14 and 1.4.13)
```

## support@shinobu.app

The address is on every page and in the privacy policy. Set it up before the site goes live:

1. At the domain's DNS provider, turn on mail forwarding to the team's inbox (Cloudflare Email Routing and ImprovMX
   are free; a mail host such as Fastmail or Proton also works). This adds the MX and SPF (TXT) records.
2. To answer from the same address, set it up as a sending identity in the mail host and add its DKIM record.
3. Send a test message from an outside account and check that it arrives and that replies are not marked as spam.
