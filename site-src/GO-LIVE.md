# Going live with the new site

**Live since 2026-11-21, about 23:10 CET**, on the owner's "Yes, deploy" in the website session. Not committed, not
pushed. The checklist below was run right after: lines 1 to 8 and 10 to 12 passed on both CDN addresses; line 9
passed as far as it can be tried without a wallet that holds the coin (the three steps show and the coin's address
copies; the model button after a passed check was not seen). The live site now equals `site/`; the restore point
holds the site as it was before.

**The coin page is live since 2026-11-21, about 23:50 CET**, on the owner's "Yes deploy" in the website session: `/coin` with `coin.html`, `coin.css`, `coin.js` and `holder.js` (the browser's half of the holder check, shared with the dark room), a `[ Coin ]` link in every footer, one more question, a link in the dark room, version `?v=11`. 54 files. Checked right after on both CDN addresses: the checklist below again, plus `/coin` equal to `coin.html`, `/coin/` going to `/coin`, and the wallet check on the live `/coin` and `/darkroom` with a throwaway wallet, which the site's own `holder.php` answered with "not a holder". Not seen: the answer "holder" (needs a wallet with the coin), a real wallet app. The live site equals `site/`. The package before this one is kept in `../../shinobu-site-restore-2026-11-21-2310/`. Not committed, not pushed.

**The holders' notes are live since 2026-11-22, about 00:50 CET**, on the owner's "Yes, deploy" in the website session, after their decisions ("Short notes from holders", "One quiet line", "Approve first", the privacy policy sentence, the part "Notes on the website" in the terms, and their moderator wallet). 58 files. New on the site: `notes.php`, `notes.js`, `notes-hide.txt`, `holder-lib.php`; `holder.php` now uses `holder-lib.php`; the coin page has "Notes from holders" and one line in place of "What the coin is not"; `privacy.html` and `terms.html` carry the new wording and the date November 22, 2026; version `?v=12`.

Checked right after, first of all: `/notes.php` answers `"store":"ready"` and `"approval":true` with no notes. Then the checklist on both CDN addresses (pages, files, installers by full download, app link files, removed files, redirects), `holder.php` with the same three answers as before the deploy, `/notes-hide.txt` and `/holder-lib.php` 403, and the notes' door: a link refused, a wallet without the coin refused, a damaged signature refused, a stranger not a moderator, a post from another site's page refused. In a headless browser: all pages at both widths, the wallet check on `/coin` and `/darkroom`, and the notes with a throwaway wallet. NOT seen, because it needs a wallet that holds the coin: a note being saved, approved, shown and removed. That is the owner's test.

The moderators' file: `shinobu-data/moderators.txt` beside `public_html`, mode 600 in a folder of mode 700, holds the owner's public address. Hostinger keeps a marker file `DO_NOT_UPLOAD_HERE` beside `public_html`, so the file was not pushed in through the upload door: a one-use PHP script, uploaded into `public_html`, wrote it and deleted itself. To change the moderators later, do the same or edit the file in the hosting's file manager. The address is not written in this repository. The package that was live before is kept in `../../shinobu-site-restore-2026-11-21-2350/`. Not committed, not pushed.

The support mailbox: `support@shinobu.app` exists and is active, on a free trial of Hostinger's mail that ends on 2026-12-11. After that date the address on the site, in the privacy policy and in the terms may stop receiving mail unless the owner keeps the plan.

**The security fix for the holder check and the notes is live since 2026-11-22, about 16:28 CET**, on the owner's "Yes, deploy" in the website session, after their "Yes, use it" for the wording of what the wallet check keeps (`PRIVACY.md`, the coin page's fold, the dark room). Changed on the site: `holder-lib.php`, `holder.php`, `notes.php`, `holder.js`, `notes.js`, those three texts, version `?v=13`. 58 files.

Checked right after: the notes still there (`"store":"ready"`, `"approval":true`, the owner's note); `GET /holder.php?challenge` gives a number and the time; with throwaway wallets: a right message answers `not-holder` and the same message again `stale`; the old kind of message, another site's name, free words after the last sentence are `bad-message`; nine minutes ahead and a number nobody gave out are `stale`; a damaged signature `bad-signature`; another site's page `other-site`; a fresh message for a wallet checked a moment before is answered from memory; the sixth lookup in a minute is `busy` (429) and a minute later lookups pass again. The whole checklist on both CDN addresses, installers by full download, 37 browser checks, the notes on the live page.

FOUND, AND OPEN: the server sees ONE address for all visitors (a request from a second network landed in the same visitor entry of `guard.json`). So the limits "per visitor" are in effect shared by everyone: 5 lookups and 30 numbers a minute in all. The node is protected, but one person can use up everyone's minute. To count per visitor, the server has to read the visitor's address from the header Hostinger's CDN sets, which first has to be looked at.

The package that was live before is kept in `../../shinobu-site-restore-2026-11-22-0050/`. Not committed, not pushed. Not seen: a real wallet app with the longer message, Safari, Firefox, real phones.

**One limit for everyone is live since 2026-11-22, about 16:58 CET**, on the owner's "No, keep it simple" and then "Yes, deploy" in the website session. `holder-lib.php` counts 20 lookups and 300 numbers a minute for everyone together and nothing per visitor; the three sentences no longer mention an internet address; version `?v=14`. Checked right after: the notes still there; all the refusals of the security fix; 24 right messages sent at the same moment: exactly 20 were let through to the node and 4 answered `busy`, one more right after was `busy`, and a minute later a lookup passed; `guard.json` has only the parts `g`, `n`, `w`; the checklist on both CDN addresses, installers by full download, 37 browser checks, the notes on the live page.

SEEN IN THAT TEST: of the 20 lookups sent to Solana's public node at the same moment, the node answered 10 and refused 10 (they came back as `node-error`). It did not keep refusing afterwards. So the node's own limit for this question is about 10 at once from one address, and a ceiling of 10 a minute would never send it more than it takes. Put to the owner, who said yes: see the next paragraph.

**The ceiling is 10 lookups a minute since 2026-11-22, about 17:39 CET**, on the owner's "Yes, lower to 10" in the website session (the question was to lower it and deploy that). One number in `holder-lib.php` (`PER_MINUTE`); nothing else in the package differs except the outage list's fresh seed. Tested on a local bench with the file's own number: ten pass, the eleventh is refused, a minute later ten pass again. Checked live: 24 right messages at the same moment: 10 answered by the node (`not-holder`), 14 `busy`, none `node-error`; one more right after `busy`; a minute later a lookup passed. All the refusals of the security fix, one use, the kept answer. The checklist on both CDN addresses with no failed line, installers by full download, 37 browser checks, the wallet check on `/coin` and `/darkroom`, the notes on the live page, the owner's note still on the wall. The package live before it: `../../shinobu-site-restore-2026-11-22-1658/`. Not committed, not pushed.

Two traps of the test tools, not of the site: `verify.sh` reads `zip-names.txt`, so write only files into it (`unzip -Z1 site.zip | grep -v '/$'`), or every folder shows as a DIFF line with 403; and the first check `shoot.mjs` runs with a page script in a brand-new browser profile gives no reading, so put a throwaway shot first.

**The two fixes that were still queued from the review are live since 2026-11-22, about 18:08 CET**, built on the owner's "Yes, build them" and deployed on their "Yes, deploy" in the website session. (1) No framing: `.htaccess` sends `Content-Security-Policy: frame-ancestors 'none'; upgrade-insecure-requests` and `X-Frame-Options: DENY` on every answer (`_headers` says the same). (2) Notes: at most 200 wait at once (`WAITING` in `notes.php`, answer `waiting-full` 429, a sentence for it in `notes.js`), and the entries of hidden wallets no longer count toward the 5000. Version `?v=15`.

Tested: the 109 notes cases and the 44 rule cases on a PHP without intl, as before; 31 new cases on a bench where three notes may wait (refusal before the node is asked, rewriting a waiting note, room after approving, hiding, removing and `notes-hide.txt`, eight wallets at once for one place, 5000 hidden entries, 5000 notes); the page shows the new sentence; a local Apache with the real `.htaccess` sends both headers on pages, files, 404, 403 and redirects; in Chrome a page framed with both headers, or with either alone, is refused, and without them it shows. Before the deploy the live site could be framed: picture `shinobu-site-draft/pictures/2026-11-22-frames-before.png`.

CHECKED LIVE RIGHT AFTER: on both CDN addresses every kind of answer (page, `notes.php` by GET and POST, a style file, an installer, 404, 403, a redirect) carries ONE `content-security-policy: frame-ancestors 'none'; upgrade-insecure-requests` and `x-frame-options: DENY`. So our header REPLACES the hosting's own `upgrade-insecure-requests` header instead of standing beside it: keep that word in ours, or it is lost. In Chrome the live coin page, also with `#moderate`, is now refused inside a frame while the control frame still shows (picture `shinobu-site-draft/pictures/2026-11-22-frames-after.png`). `verify.sh` (it now checks these headers): no failed line, 72 ok lines, installers equal by full download. The security fix's refusals all hold; 37 browser checks without a problem; the wallet check on `/coin` and `/darkroom`; the notes on the live page; the owner's note still on the wall. NOT checked live: the cap itself, which would need 200 notes written (bench only). The package live before: `../../shinobu-site-restore-2026-11-22-1739/`. Not committed, not pushed.

For every later deploy: (a) the two headers on `/coin`, `/notes.php`, a `.css` file and the 404 page (in `verify.sh`); (b) the frame test page (`scratchpad/frame/frames.html` with `hdr-server.py`, both served locally) when `.htaccess` changed.

A trap in testing the limit on the live site: one lookup takes one to two seconds, so 30 in a row spread over more than a minute and never reach the ceiling. Prepare the signed messages first and send them together.

The package that was live before is kept in `../../shinobu-site-restore-2026-11-22-1628/`. Not committed, not pushed.

What follows was written before the deploy and is kept for the next one. The whole site switches at once: a deploy
replaces the website folder.

## Where things stand

- **LIVE since 2026-11-25, about 15:33 CET: the bitchat line stands under "Being built" on the roadmap page.** The
  main session reported that work on the bitchat bridge started on 2026-11-25 (its rules are written and tested in
  the iPhone core; no link to relays, no screen, in no build, nothing committed, no message ever sent or read through
  it). On the owner's "Yes, move it" in the website session, "A shared public chat with bitchat" left Era 1's list
  and got a row under "Being built" with the second line "Started in the iPhone code. In no build yet." Era 1 still
  says "Next" for its other two lines. Only `roadmap.html` was replaced on the server. Checked: the live page equals
  the local file on both CDN addresses, `check-live.sh` (the live site equals `site/`), the notes unchanged, the live
  page looked at on a computer and a phone. The page must not say or suggest that the bridge works; the line goes to
  "Live now" only when a build people can download has it. Not committed.

- **The roadmap page is LIVE in the site's own style since 2026-11-24, about 07:56 CET**, on the owner's "Yes, deploy"
  in the website session: `roadmap.html` and `roadmap.css` were replaced on the server, nothing else. Checked right
  after: the checklist on both CDN addresses with no failed line (174 lines), `check-live.sh` (the live site equals
  `site/`), the notes unchanged; in a browser on the live site the page measures like the live outages page (label
  12px, title 30px, lead 16px, column 560px, one green dot), on a computer, a tablet and a phone, the phone's menu
  lists seven pages, and a row link and the coin page's "Open the roadmap" lead where they should. A fresh test
  browser got the hosting's own "Checking your browser" page on its first visit from this computer; plain requests
  and a fetch from another network got the real pages, so this is taken to be the hosting reacting to the many check
  requests sent from here. Not tried: Safari, Firefox, a real phone. Not committed, not pushed.
  **Before that: the first version went live about 07:44 CET, and the owner rejected its look minutes later.** Deployed on the owner's "Show
  it" (Era 6) and "Yes, deploy" in the website session: 70 files, version `?v=19`, restore point of the state before
  `../../shinobu-site-restore-2026-11-24-0637/`. The checklist on both CDN addresses, `check-live.sh` and the notes
  comparison passed; the checklist found the eras twice in the page's source (once inside a comment), corrected at
  07:47 by replacing `roadmap.html` alone. Then the owner, with pictures of the outages page and the roadmap page,
  said in strong words that every other page keeps to one rule of small type and the roadmap did not, and asked what
  the green dots repeating everywhere were. The page was rebuilt with the site's own pieces only
  (standard head, one 560px column, the coin page's group labels and rows, bulleted lists, one green dot; the closed
  eras as three ordinary rows). **The rule: a new page has no size or look of its own.** The entry below was written for the first version: its words, checks and
  decisions hold, its description of the look does not.
- **The first version, as built 2026-11-24: the roadmap as its own page (`roadmap.html`, `/roadmap`).** Asked for through the main session: the owner wanted a very large roadmap, in the manner of a company's
  history page, and approved all seven eras. The text is the main session's `shinobu-site-design/roadmap-eras.md`.
  - **What it is.** The line above it all as the page's title, a list of contents, "Live now" (11 lines), "Being
    built" (2), the sentence "Plans, not promises. No dates." where the plans begin, then the eras, each with a number
    in dot matrix lettering, a picture made of dots (drawn by `dot_picture` in `make-pages.py`), its name, its
    sentence and its lines, then "Under the hood" (4) and the white Download button. One script, `field.js`. A
    seventh word, Roadmap, in the top bar and in the phone's menu. Version `?v=19`.
  - **The coin page.** Its short roadmap is gone: a few words and "Open the roadmap" stand in its place, so no second
    list can go out of date. With it went the three out of date lines ("An outside security review: None so far",
    "Relays and Tor on the desktop: Not in an installer yet", and the holders' row "The Tor build first") and, on the
    owner's word in the main session, "Tests on real phones and radios". The holders' list has five rows now.
  - **Checked before it was written.** Each "Live now" line against the three installers in `site/downloads`, by
    reading their packed code without running it: the on-screen words of voice notes, replies, the disappearing
    timer, the "If I go quiet" clock, high-risk mode, "I'm safe", "I need help", Places and the relays through Tor are
    in Android 0.4.3, Windows 0.4.16 and Mac build 16, and the Tor program itself is packed in both desktop
    installers. Saving a map is in the Android build and in the iPhone code; the desktop apps have no map, as the
    download page says. Whether the iPhone test build has each of these was not checked: it was uploaded from another
    Mac.
  - **Lines changed after checking, each told to the owner.** "Outside review by zauth, with the fixes" became
    "Outside review of the code by zauth" (not all findings are fixed; the review page says where each stands).
    "Space agencies talk to spacecraft the same way" became "Space agencies use the same idea to talk to spacecraft"
    (NASA's own page: store and forward, in use on one science spacecraft and a service of its two networks; the
    standard is shared by the space agencies; Shinobu does not use their protocol). "…is the kind that works on
    Mars" became "…is the kind being planned for Mars" (the same page: a Mars network on this idea is planned, not
    running). "off-grid" is written "off grid", by the site's rule on hyphens. "App Store and Google Play versions"
    stands under "Being built" with the iPhone build, not under "Under the hood". One line was added under Era 1:
    "bitchat, Meshtastic and MeshCore are other people's projects. Shinobu is separate from them."
  - **The satellite line** stands as written: it is a plan and says nothing about today. Public sources say small
    satellites with LoRa radios have flown and volunteers' ground stations hear them, and that radio amateurs'
    satellites have kept messages and handed them down later since 1990. No source read here says a hobby satellite
    with LoRa passed on people's messages.
  - **Three closed eras after the last written one**, added the same morning on the owner's words in the main
    session: "also add some secret eras where i can put later more ideas so people will think what else we will
    have". They stand side by side before "Under the hood": a number that is not lit, a padlock made of dots, bars
    of dots where a name will be (a slow light passes over them), and the one sentence "Still being written." They
    hold nothing, and no word on the page may say or hint that something decided is being kept back. A screen
    reader hears "Era 7, not written yet". They are the list `ROADMAP_LOCKED` in `make-pages.py` and are numbered
    after the written eras (8 to 10 as built, with Era 6 shown). To open one: write its era into
    `ROADMAP_ERAS` and take the first entry out of `ROADMAP_LOCKED`. The list of contents has one entry for them,
    and the page's title no longer counts eras ("Shinobu roadmap").
  - **Era 6 ("Its own economy") is on the page**, on the owner's "Show it" in the website session (2026-11-24, about
    07:38 CET): `ROADMAP_ERA6 = True` in
    `make-pages.py`. It is marked "Being explored" and carries the line "None of this exists. It is an idea, not an
    offer." So the page has seven written eras, and the closed ones are 8 to 10. `False` takes it off again.
  - **Looked at** in headless Chrome at computer, tablet and phone width, every part of the page and the coin page's
    new part, after the last change: no sideways scroll, no tap area under 44px, the bar fits at 900px, the phone's
    menu lists seven pages, no console errors. `test-join.mjs` and `test-field.mjs` pass. Not tried: Safari, Firefox,
    a real phone.
  - **At the deploy:** `.htaccess` knows `/roadmap`, `sitemap.xml` lists it; the checklist script in the scratchpad
    needs its lines for the new page and the version.

- **LIVE since 2026-11-24, about 06:37 CET, on the owner's "Yes, deploy" in the website session: the button ranks,
  the zauth button as a small label with the mark, and the background alive.** The three entries below this one say
  what each is; they were written while it was built and say "not live". 68 files (new: `field.js`), version
  `?v=18`. The zauth button changed once more before the deploy, on the owner's "Fix a little better the button":
  "Reviewed by" is now a small label in the fine print's type, level with the middle of the mark's small letters,
  and the mark is larger (five versions were drawn side by side, enlarged, to choose).
  Checked right after on both CDN addresses: the checklist with no failed line (158 lines ok; 56 of 58 files equal,
  `logo.png` and `og.png` as always); the three installers downloaded from each address and equal byte for byte;
  `check-live.sh`: the live site equals `site/`; the notes unchanged; the signed check answers. In a real browser on
  the live site, with pictures looked at for each width: on a computer no menu button in the bar, the six pages as
  words, the white main button, the zauth button, the background moving and lit around the pointer; on a tablet and
  a phone the menu button and the still picture, and the menu opens with six pages; the review page loads no script
  and keeps the still picture; the download page moves. No console errors. Not tried: Safari, Firefox, a real
  phone, a laptop on battery. The state before this deploy is the restore point
  `../../shinobu-site-restore-2026-11-24-0612/`. Nothing committed, nothing pushed.

- **Built 2026-11-24, about 07:20 CET, NOT live: the background, alive.** Handed over by the main session on the
  owner's words there ("Also i want that background"; earlier they picked "B4 · Follows you" on the main session's
  example board and said "the background i want to be live on the website"). It is today's picture that moves:
  `site/field.js` is `make-backdrop.py`'s maths line by line, and with no drift and no pointer it gives the same
  character in all 16132 cells (`node site-src/test-field.mjs`). The clouds drift sideways very slowly (0.2 cells a
  second; the light, the streak and the thinning behind the text stay in place), and the characters get denser and
  brighter in a soft circle around the pointer.
  - **Where it runs:** a screen 900px wide or more with a mouse or trackpad, on the six pages that may load a
    script: home, download, outages, coin, dark room, join. **Where the still picture stays:** the six pages that
    allow no script (how it travels, questions, review, privacy policy, terms, the page for an unknown address);
    phones and tablets (no pointer, and the battery matters more there: my choice); visitors who ask for less
    motion or more contrast or use their own colours; paper.
  - **Readability, measured in Chrome on the download page:** within 380px of the middle of the page, where every
    page's text is, the pointer changes nothing: the brightest pixel of the field there is 55 of 255 before the
    layer's 70 percent, with the pointer in the text, at its edge, in a margin or away. So the faintest text
    (`#8A8A8A`) stays at 6.08:1 on black and 4.4:1 on the brightest character behind it, as with the still
    picture. In the margins the glow lifts characters to 165 of 255.
  - **Cost, measured in a headless Chrome on this Mac, all of the browser's processes together:** the still picture
    0.2 percent of one processor core; clouds drifting, pointer at rest, 4.5 percent; pointer moving all the time,
    23 percent, only while it moves. On the home page, whose own motion already takes 8.9 percent, the field adds
    about 2.7. The canvas is the window's size at no more than 1.5 device pixels per pixel; two or three pictures a
    second for the drift, twenty-five while the pointer moves; nothing while the tab is hidden. Scrolling the
    download page by itself for five seconds: 301 pictures, 16.7 ms apart, none late, the same as with the still
    picture.
  - A fault found on the way: the canvas had the class `field`, which the demo's stylesheet uses for a text field
    44px high, so on the home page the whole picture was squeezed into a strip. It is `ascii-field` now.
  - One script file, 13.7 KB, loaded with `defer`, no inline code; it starts a quarter of a second after the page
    has loaded, so the still picture is what shows first. Version `?v=18`.
  Not tried: Safari, Firefox, a real graphics chip's numbers (the headless browser may draw without one), a laptop
  on battery. It waits for the owner's yes in the website session, together with the button ranks below.

- **Built 2026-11-24, about 06:40 CET, NOT live: clear ranks for the buttons.** The owner in the website session, on
  the live tidy-up: "Reviewed by zauth button it's a little bit off, can you make it better" and "It look like
  there is too much grey buttons idk, could you improve this somehow?".
  1. The zauth button: the words sat about 3px below the middle, because the mark's two tall letters counted in the
     height; they no longer do (`margin-top` on the mark in `simple.css`). The mark is 17px high, so its small
     letters are as tall as the words' capitals; the words are 15px.
  2. Ranks, so that not everything is the same grey glass: **the main action of a page is white** (`.p-sheen` in
     `pieces.css`: "Get Shinobu", "Download for ...", "Open the report", "Connect wallet", "Open in Shinobu"
     and the like, on every page), as Download in the bar already was; **dark glass is the second rank** (the
     zauth button, the device chips, the small chips); **the six pages in the bar are plain words again**, 14.5px,
     near white, each with a hover and the current page lit (they were glass chips for a few hours, which is what
     made the bar grey). The phone's menu is unchanged.
  Checked locally: pictures at computer and phone width (`ranks-preview/` in the shared notes), every page
  measured again (nothing under 44px to tap, no sideways scrolling), the join test, no console errors. Not tried:
  Safari, Firefox, a real phone. It waits for the owner's yes in the website session.

- **LIVE since 2026-11-24, about 06:07 CET, on the owner's "Yes, deploy" in the website session: the tidy-up.**
  67 files, version `?v=17`. Checked right after on both CDN addresses: the checklist with no failed line (136 lines
  ok, among them all eleven pages with the bar, the menu button and no bracket; 55 of 57 files equal, `logo.png`
  and `og.png` as always); the three installers downloaded from each address and equal byte for byte;
  `check-live.sh`: the live site equals `site/`; the notes unchanged; the signed check answers. As a visitor in a
  real browser: on a phone the messages and the main button are there at once, the zauth button says "Reviewed by"
  with the mark and has no arrow, no bracket is on the page, the foot has three links, and a tap on the menu
  button opens the six pages, also on `/review`, which loads no script.
  **One fault found by that check and fixed about 06:12:** on a computer the bar showed the phone's menu button
  beside Download (the capsule's own `display` in `pieces.css` beat the rule that hides it). `shell.css` was
  corrected (`.s-nav .s-menu-btn`) and that one file replaced on the server through the upload door, then the
  cache cleared; checked on both CDN addresses and in the browser: the button is gone on a computer, the menu still
  opens on a phone, the live site equals `site/`. The picture of the computer view sent to the owner before the
  deploy had this fault in it and was not looked at again: look at every picture after the last change.
  Not tried: Safari, Firefox, a real phone, a screen reader. The state before this deploy is the restore point
  `../../shinobu-site-restore-2026-11-24-0453/`. Nothing committed, nothing pushed. Handed over by the main session on the owner's words
  there ("just take what we have right now on the website and put in order like for example those buttons ... They
  don't have to be down there, maybe make a better tab, everything more accessible and smart and easy to use. Very
  user friendly that delivers the message in the same seconds that you open the website"; earlier "i want normal
  buttons or a bar, because they are pretty invisible" and, of the zauth line, "I want this button more premium and
  visible"). Not a redesign: the look, the words, the three messages, the background and every page's content stay.
  1. One top bar on every page (`menu()` in `make-pages.py`, the Menu block in `shell.css`): How it travels,
     Questions, Outages, Coin, Review, Code as glass chips with their own surface (36px high, 14px, near white,
     44px to hit; the page you are on is the lit one), then Download as the one white capsule, so Download comes
     first to the eye and the pages second. Below 900px wide (a phone, a tablet) the bar keeps the name,
     Download and one menu button, and the button opens all six pages (the owner, on seeing a swipe row there:
     "On the phone you could simply do a button that could give you all the options... With a cool animation or
     something researched on github or as a reference"). It needs no script, so it is the same on the pages that
     allow none: the button names a sheet with `popovertarget` and the browser opens and closes it, also on a tap
     beside it and on Esc. The sheet lies exactly over the bar and its first row repeats the bar, so the bar seems
     to unroll into the list: the sheet's cut opens downward, the button's two lines turn into a cross in place,
     the pages come up one after another, the page behind dims and blurs (the idea of the "morphing popover" in
     the Motion Primitives project on GitHub, github.com/ibelick/motion-primitives, done in plain CSS with
     `@starting-style` and `transition-behavior: allow-discrete`, as in Chrome's guide "Animate elements to and
     from the top layer"; the floating dark sheet over a blurred page as on supercut.ai and travelperk.com in
     Refero). With "reduce motion" it just appears. All of it sits inside `@supports selector(:popover-open)`: a
     browser that can't open the sheet shows the six chips on a second row that swipes sideways, the page you
     are on first. Known and not tried: in Firefox the closing may be instant while the opening animates. (A first version had them as plain words in the bar; the owner: "give them
     importance".)
  2. The six bracket links are gone from the foot of every page; the foot keeps the privacy policy, the terms, the
     contact address and its last line.
  3. No square bracket is left on any page (the owner: "Also i dont like that they are with those [ ] This is
     horrible"): the links ("The code on GitLab", "Copy the link", "About the coin", "Remove my note") are ordinary
     chips, the words the copy button changes to have none, the `.link` style is gone from `base.css`, and the 21
     small labels ("Download", "Android · early access test build", "Outside review", "Try the demo" and the rest)
     keep their words and their small capitals without the brackets.
  4. The zauth line is one button of the main button's glass that says only "Reviewed by" and zauth's mark, and
     opens the PDF (`.s-zauth` in `simple.css`). No count (the owner: "13 findings, none critical, no ones cares.
     make it simple"), no arrow (the owner: "the arrow inside there it's horrible"), and no "What we fixed" half:
     the page with the findings is "Review" in the bar. The counts stay on the review page and in the questions
     answer.
  5. The home page's three messages, the main button and everything under it are there when the page opens: the
     typing dots are gone, the messages pop within a third of a second, nothing fades in after a wait.
  6. Every button and link measured at phone width on every page: 44px to hit, none smaller (two on the home page
     were 36px and 42px and got a wider hit area); no sideways scrolling; no console errors.
  Version `?v=17`. Checked locally with real time pictures at computer, tablet and phone width (`tidy-preview/` in
  the shared notes) and by reading every built page: 12 pages have the bar with the right page marked, three links
  in the foot, no bracket link. Not tried: Safari, Firefox, a real phone, a screen reader. The site as it is live
  then was the restore point `../../shinobu-site-restore-2026-11-24-0453/`.

- **LIVE since 2026-11-24, about 04:53 CET, on the owner's "Yes, deploy" in the website session: Windows 0.4.16 in
  place of 0.4.15.** 67 files. Checked right after on both CDN addresses: the checklist with no failed line (114 lines
  ok, 55 of 57 files equal, `logo.png` and `og.png` as always); the three installers downloaded from each address
  and equal byte for byte; the addresses of 0.4.13, 0.4.14 and 0.4.15 lead to 0.4.16 (the 0.4.15 address followed to
  the end gives the new file's SHA-256); `check-live.sh`: the live site equals `site/`; the live pages read in a
  real browser (download page, review page, home page), no console errors; the notes unchanged; the signed check
  answers. Not tried: installing or opening the file, Safari, Firefox, a real phone. Handed over by the main
  session on the owner's "Send to website" there; built by the owner on their Windows machine and sent through
  their Google Drive. `site/downloads/shinobu-0.4.16-windows.msi`, 156722522 bytes, SHA-256
  `58657536f7697e82269d2b110411cdb7b00fc854167a4bc9a0841c483c7b5e01` (size and checksum checked here against the
  hand-over). Looked inside without running it (the packed files read out of the installer, the archive with the
  app's code opened): the classes `InviteFacts` and `BoardList` and the words "This link names" are in 0.4.16 and
  not in 0.4.15, so the code of the fixes after zauth's review is in it. Changed for it: the download page (the
  address, "Version 0.4.16", the checksum, the small line now "Has the fixes from zauth's review" like Android and
  Mac, and "the engine and both AI engines of an earlier build started" in place of "this build's", because nobody
  has that PC's output for 0.4.16), the home page ("Version 0.4.16"), the review page ("Android 0.4.3, Windows
  0.4.16 and Mac build 16. The iPhone test build is older and has none of these fixes yet."), and `.htaccess` (the
  addresses of 0.4.13, 0.4.14 and 0.4.15 lead to 0.4.16). Not known: the commit it was built from, and whether it
  starts; nobody has installed or opened it, and no page says so either way. Checked locally: every download button
  leads to a file whose SHA-256 is the one on the page; the redirect patterns; no leftover "0.4.15" on a page; no
  console errors. The site as it is live now is the restore point `../../shinobu-site-restore-2026-11-24-0430/`.

- **LIVE since 2026-11-24, about 04:25 CET, on the owner's "Yes, deploy" in the website session: one package with
  (1) the website's fixes after zauth's review, (2) Android 0.4.3 and Mac 1.4.16, (3) the outside review shown on
  the site, and the terms sentence that goes with it.** 67 files, version `?v=16`. The owner's question was "Deploy
  the whole package to shinobu.app with these words, including the new terms sentence?". `TERMS.md` line 17 now
  reads "An outside review of its code (zauth, November 2026) found weaknesses, and not all of them are fixed. Its
  cryptography has had no outside audit." and the terms are dated November 24, 2026.
  Checked right after, on both CDN addresses: the checklist with no failed line (114 lines ok; 55 of 57 files equal
  the local ones, `logo.png` and `og.png` differ as always); the three installers downloaded from each address and
  equal byte for byte; all eight older installer addresses lead to today's files; zauth's PDF served as
  `application/pdf` with the SHA-256 of their file; `/review` and `/review/`; `sh site-src/check-live.sh`: the live
  site equals `site/`. As a visitor, with a real browser: the home page's capsule reads "Reviewed by zauth · 13
  findings, none critical" (a phone: "· 13 findings"), opens the PDF, and "[ What we fixed ]" opens the review page
  with its 13 rows; the join page shows a name with a direction mark, a zero-width space and a fullwidth letter as
  "Family", with the code and "This link names 1 admin. Only they can let you in."; the download page offers 0.4.3,
  0.4.15 and 1.4.16 with the new small lines; no console errors. The holder check: 6 requests at once about one
  throwaway address all got `not-holder` (before, two of them would have been refused); 5 at once about 5 different
  addresses: 3 answered, 2 refused with `Retry-After: 57`; the signed check answers `not-holder`, then `stale` for
  the same message; the notes unchanged. Not tried: Safari, Firefox, a real phone, installing either new file, the
  answer `node-busy` on the live site (the Solana node did not say 429), a wallet that holds the coin after this
  deploy. The state before this deploy is the restore point `../../shinobu-site-restore-2026-11-24-0024/`.
  **About 04:30 CET, on the owner's "remove this" in the website session:** the bullet "Nobody outside has checked
  the fixes yet." was taken off the review page. Only `review.html` was replaced on the server, through the upload
  door (one file, create and upload; not the deploy that wipes the folder), then the cache was cleared. Checked on
  both CDN addresses: the sentence is gone, the page equals `site/review.html`, 13 rows; `check-live.sh`: the live
  site equals `site/`. The package as first deployed, with that bullet, is the restore point
  `../../shinobu-site-restore-2026-11-24-0425/`. Do not write "nobody has ..." sentences on a page: it is the
  second time the owner had one removed.
  Nothing committed, nothing pushed. What follows was written while it was being built.
  The report (`shinobu.pdf`, 19 pages) has two findings for the website, both graded low, and the join
  page follows the apps' fix for the report's medium finding.
  1. *"Dark-room holder check is free to pass and cheap to starve"* (`holder.php`). The reviewer's five points:
     (a) the numbers to sign behind a limit: **already there** since 2026-11-22 (300 a minute, 3000 out at most;
     their 30 at once were under it); (b) the answer kept per address for about a minute, "holds none" included:
     **already there** since 2026-11-22; (c) one lookup for many callers asking about the same address at the same
     moment: **done now** (`holds_coin` and `follow` in `holder-lib.php`: the first request asks, up to 16 others
     wait for its answer, more are told to come back in two seconds); (d) a `Retry-After` header on every 429:
     **done now** (and on the 503 below; `notes.php`'s `waiting-full` says an hour); (e) the node's own 429 told
     apart: **done now** (answer `node-busy`, 503, with the node's own wait or ten seconds, and the node is left
     alone that long; `node-error`, 502, stays for a node that fails or is silent; a failure is given again for the
     same wallet for five seconds). `test-build.php` shares all of it. **Left open, and why:** a wallet that holds
     nothing is free to make, and each new one that signs is one of the minute's ten lookups, so ten of them still
     use up the minute for everyone (their "40 at once: 31 refused" stays about that, now with `Retry-After`). This
     hosting shows the scripts one address for all visitors, so a limit per visitor is not possible here. What
     would close it is a holder list the server refreshes by itself, so that a visitor's check costs no lookup; that
     needs a paid or keyed Solana node, which is the owner's decision.
  2. *"The repository is behind production"*: the fix is the commit, which the main session asks the owner about.
     `site/` and `site-src/` were scanned for it on 2026-11-24: no invite link (only its shape, in `site/README.md`),
     no moderators file, no upload keys, no wallet address but the coin's, the installers ignored by `.gitignore`.
     One thing to keep out: `site-src/__pycache__/` (not ignored yet). New: `site-src/check-live.sh` compares the
     live site with `site/` file by file (the PHP scripts and `.htaccess` can't be read from outside, so for them it
     only checks that the source does not leak). GitLab runs no builds, so it is run by hand after a deploy.
  3. The join page: the group's name is cleaned as in the apps, and the page shows the code and how many admins the
     link names (`site/join.js`, `site-src/content/join.html`). The "Open in Shinobu" link hands on the cleaned
     name, and an admins item that is not in the apps' form names nobody, as in the apps.
  Changed in `site/`: `holder-lib.php`, `holder.php`, `test-build.php`, `notes.php`, `holder.js`, `test-build.js`
  (one new sentence for visitors: "The Solana node is busy. Try again in a minute."), `join.js`, `join.html`, and the
  version `?v=16` on every page. The sentences about what the check keeps stay true as they are (a fingerprint of
  the wallet with the answer, for a minute at most), so `PRIVACY.md` and the pages' folds are unchanged.
  Tests, all local: `zf-test.mjs` on the Docker bench, all 59 as expected (below); `tb-test.mjs`, the earlier cases, all 84 as expected;
  `node site-src/test-join.mjs`, all 83 as expected (the 20 `group-name` vectors three ways, the admins and code
  rules); the join page looked at in the Browser pane at phone and desktop width (a name with a direction mark, a
  zero-width space and a fullwidth letter shows as "Family"; a code of 200 characters wraps; markup stays text; no
  console errors). Not tried: the live site (nothing is deployed), Safari, Firefox, a real phone, and whether
  Hostinger passes a 502 or 503 answer's own text through (the page says "not available right now" if it doesn't).
  The numbers of `zf-test.mjs`, with a stand-in node that counts its questions: 12 pasted requests at once for one
  address, 12 signed checks at once for one wallet, and 6 signed with 6 pasted for one wallet: each time every
  request got the answer and the node was asked once. 40 at once for one address: the node was asked once, 17 got
  the answer (1 asked, 16 waited) and 23 got 429 with `Retry-After: 2`; the same 40 right after all got the kept
  answer with no lookup. A node failure: 10 at once, one lookup, all `node-error`. A node that never answers: given
  up after about eight seconds, one lookup. The node's 429 with `Retry-After: 7`: `node-busy` 503 with 7, the next
  requests `node-busy` with no lookup, working again after the seven seconds; a 429 with no time, and one inside a
  200 answer: `node-busy` with 10. With the file's own limits, the reviewer's burst: 6 pasted addresses at once,
  4 answered and 2 refused; 40 signed checks from 40 new wallets at once, 6 answered and 34 refused; ten lookups in
  all; every 429 with a `Retry-After` within the minute. Numbers to sign: 30 at once all given (under the limit),
  the 301st of the minute refused with `Retry-After`, then 30 at once all refused. In a real browser: the download
  page's door on the bench with the node saying 429 shows "The Solana node is busy. Try again in a minute."
  **Also in this package, prepared 2026-11-24 about 04:10 CET: Android 0.4.3 and Mac 1.4.16.** Handed over
  by the main session on the owner's "Send to website" there; both built from commit `633f5d7`, which has the apps'
  fixes for the same review (the Android file with its version line on top, signed by the owner). In
  `site/downloads/` in place of 0.4.2 and 1.4.15: `shinobu-0.4.3.apk`, 49847296 bytes, SHA-256
  `32ea2f8c5e91d3bce2bdd90f84d664bba5e0310c5f49e8081fe839aab0fb83b6`; `shinobu-1.4.16-mac.dmg`, 152853834 bytes,
  SHA-256 `a678a83177b5a380c5ba90d120d3f1b058dacff6cf4526a7fab5e6b057936139` (size and checksum checked here against
  the hand-over; the signature and the disk image were checked by the main session). Changed for them: the download
  page (the two addresses, "Version 0.4.3", "signed like versions 0.4, 0.4.1 and 0.4.2 ... an update of any of
  them", "Build 16", "shows as version 1.4.16", the two checksums), the home page ("Version 0.4.3", "Build 16"),
  and `.htaccess` (the addresses of 0.4, 0.4.1, 0.4.2 lead to 0.4.3; those of 1.4.13, 1.4.14, 1.4.15 to 1.4.16).
  Windows stays 0.4.15: there is no new Windows installer, and 0.4.15 has none of these fixes; whether the page says
  so is the owner's decision. The page says nothing about what is new in the builds, and nothing about who has or has
  not installed them (the owner's rule of 2026-11-23). Checked locally: every download button leads to a file whose
  SHA-256 is the one on the page; the redirect patterns; no `.idsig`, unsigned file or key under `site/`. The replaced
  installers are kept in `../../Shinobu-builds/2026-11-23-b/`. A restore point of the site as it is live now was
  written before any of this is deployed: `../../shinobu-site-restore-2026-11-24-0024/`.
  **Also in this package, built 2026-11-24 about 04:15 CET: the outside review on the site.** The owner's
  words in the main session: "Also we need to add that we were audited by them and the pdf with a clean button and
  their logo in our style", "On the website", "It has to be right where it says no audits yet and that you can open
  from there", and, asked whether zauth agreed to the logo and the report being shown, "Yes, i have it". In the
  website session, on seeing the first preview: "Adjust the zauth and make it one line with everything because it's
  little dropped down" (done: one line, the mark on the words' baseline). New files: `zauth-report-2026-11-23.pdf`
  (zauth's file byte for byte, SHA-256 `f7a3d2f1…53ff7`), `zauth-wordmark.svg` (their mark traced from the report's
  cover, one colour), `review.html` with `review.css` (short address `/review`, in the sitemap, `[ Review ]` in every
  footer). Home page: where "No outside security audit yet" stood there is one capsule, "Reviewed by [zauth] · 13
  findings, none critical" (on a phone "Reviewed by [zauth] · 13 findings"), which opens the PDF, and under it
  `[ What we fixed ]`, which opens the review page. Other sentences that said there was no audit: the download page's
  lead and its three small lines (now "Has the fixes from zauth's review" for Android and Mac, "Older: without the
  fixes from zauth's review" for Windows) and the questions page's answer. `TERMS.md` said "It has had no
  outside security audit yet" until the owner's yes; see the top of this entry. On the review page finding 05 says "Open: the website's newest files are not in the public code yet":
  change that row once the site is pushed. Checked locally: pictures at phone and computer width taken with a real
  browser in real time (`zauth-preview/` in the shared notes); no console errors; no sideways scrolling; the PDF is
  served whole with the same SHA-256; 13 rows; every page has the footer link; no page but the terms still has the
  old sentence. Not tried: Safari, Firefox, a real phone, the live site.

- **LIVE since 2026-11-24, about 00:14 CET, on the owner's "Yes, deploy" and "Signed in, deploy" in the website
  session: the iPhone test build's door on the download page (a pasted wallet address).** 63 files. Checked right
  after on both CDN addresses: no failed line; 51 of 53 files equal the local ones (`logo.png` and `og.png` differ as
  always); the door answers `no-link` to a throwaway address, refuses a wrong address, another site's page and a
  GET; `/testflight.txt` and `/moderators.txt` 403; the signed check answers `not-holder` to a throwaway wallet and
  `stale` to the same message again; the notes unchanged; the three installers downloaded and equal byte for byte;
  the live pages in a headless browser, no console errors.
  **The link file is on the server since 2026-11-24, about 00:20 CET, and the home page's iPhone card is live since
  about 00:24**, both on the owner's "Yes, finish it" (they had tried two addresses, got "not available right now",
  and asked why the home page still said "No download yet"). The file `shinobu-data/testflight.txt` was written
  by a one-use PHP script with a random name and key, uploaded into `public_html`, called once over HTTPS with the
  link in the request, and deleted by itself (404 afterwards); the link is in no file of ours. The home page's card
  now reads "[ iPhone · early test build ]", "Through Apple's TestFlight · For wallets that hold the Shinobu
  coin", "Get it" (to `download.html#iphone`). Checked after both: the two addresses the owner had pasted get
  `holder` with an invite link, a throwaway address `not-holder`; `/testflight.txt` 403, the data folder 404; the
  checklist again on both CDN addresses, no failed line; installers equal byte for byte; notes unchanged; no "No
  download yet" left on any page. Not tried by me: opening the link on an iPhone. The live site equals `site/`.
  Restore points: `../../shinobu-site-restore-2026-11-24-0014/` (the door live, the old home page card) and
  `../../shinobu-site-restore-2026-11-23-1645/` (before the door). To take the unlock away without a deploy: delete
  `testflight.txt` in the hosting's file manager; the door then says "not available right now".
  Still open: the privacy policy and terms sentences (the owner said "Not yet"). Not committed. What follows is the entry as written before the deploy.
  The iPhone test build, unlocked on the download page with a pasted wallet address. The owner's words, through the main session: "Put it here in a way that to
  have access to download it you have to paste the personal address of the wallet and we will check if you hold any
  coin and unlock the download". (A first version of the evening before, with the link behind the coin page's signed
  check, was taken out again; a copy is in the scratchpad's `tf-first-version/`.)
  `site/` differs from the live site in eight files: new `test-build.php`, `test-build.js`, `test-build.css`;
  changed `download.html`, `download.js` (a comment), `coin.html`, `holder-lib.php`, `.htaccess`.
  How it works: the iPhone part of the download page has a field for a Solana wallet address and a button. The page
  posts the address to `test-build.php`, which asks the Solana node whether it holds any of the coin. An address
  that does gets the invite link in that one answer, and the page puts it into "Open TestFlight" and a quiet
  "Copy the link". The link is kept in the page's memory only. The download page's Content-Security-Policy is now
  `connect-src 'self'` (it was `'none'`).
  **The link itself is one line in `shinobu-data/testflight.txt` beside `public_html`. It is never written in
  `site/`, in `site-src/`, in git, in this file or in any note.** Without the file the page says "The test build is
  not available right now" and the node is not asked. To change the link (a new one from App Store Connect after a
  leak), change that one line: no deploy.
  **What it does not do:** nothing is signed, so it shows that an address holds the coin, not whose address it is.
  Addresses that hold the coin are public on the chain; whoever pastes one gets the link. No page says more.
  **The limit:** anyone can send addresses, and each new one is a question to the Solana node, of which the server
  may ask ten a minute. Lookups for pasted addresses may use four of the ten (`PASTED_PER_MINUTE` in
  `holder-lib.php`), so six a minute are always left for the signed checks (coin page, dark room, notes). Someone
  who sends addresses without end can keep the iPhone door busy; they can't lock out the coin page.
  The coin page: an entry "The iPhone test build" in "For holders today" with a plain Open button to
  `download.html#iphone`; "Test builds first" is now "Desktop and Android test builds first"; the roadmap line
  about iPhone names the test build.
  `.htaccess`: one guard line, `/testflight.txt` and `/moderators.txt` answer 403 if ever saved into the website's
  own folder by mistake (tried on the Mac's own Apache).
  To go live, on the owner's word in the website session: (1) the deploy; (2) the file on the server, best made by
  the owner in the hosting's file manager (`domains/shinobu.app/shinobu-data/`, new file `testflight.txt`, the
  link as its only line), so the link passes through no file of ours; (3) whether it goes live at all, which the
  main session put to the owner.
  After a deploy check first: `/testflight.txt` answers 403 and `/shinobu-data/testflight.txt` 404;
  `POST /test-build.php` with a throwaway address answers `not-holder` (or `no-link` while the file is missing)
  and never a link; `holder.php` and the notes answer as before. A real address that holds the coin getting the
  link is the owner's test.
  Tested here (PHP 8.3 in Docker, a stand-in Solana node, throwaway keys, a made-up link): see the shared note
  `shinobu-testflight-holders-2026-11-23.md`. The bench: `~/.cache/shinobu-phptest/` (`README.txt` there says
  how to start it; the cases are `tb-test.mjs`). Not tried: a real address, a real iPhone, Apple's link inside a
  wallet app's own browser, Safari, Firefox.
  Proposed and NOT made: sentences for `PRIVACY.md` and `TERMS.md` (TestFlight is Apple's service and passes
  crash and usage data to the developer; a pasted address goes to the website and to a Solana node). They wait on
  the owner, sentence by sentence. Also open: the home page's iPhone card still says "No download yet".

- **LIVE since 2026-11-23, about 16:45 CET, on the owner's "Yes, deploy" in the website session: the second round
  of installers.** Android 0.4.2, Windows 0.4.15 and Mac 1.4.15, from commit `563fa0b` (three security fixes), in
  place of 0.4.1, 0.4.14 and 1.4.14; the download page (addresses, versions, checksums; the relays sentence without
  "New in this build"; the Mac opening steps "with an earlier build"; Android "signed like versions 0.4 and 0.4.1");
  the home page's three version lines; redirects in `.htaccess` from all six older addresses. The page says nothing
  about what is new: the owner was asked and deployed without such a line. No "nobody has installed or opened"
  sentences. Checked right after on both CDN addresses: no failed line; the three installers downloaded and equal to
  the local files byte for byte; the six older addresses answer 302 to today's files; the notes as before. The live
  site equals `Blackout/site`. The state before: `AndroidStudioProjects/shinobu-site-restore-2026-11-23-0609/`.
- **What happened during that deploy, for next time:** the first upload broke after 123 of 359 MB (curl's code 000),
  and for about a minute (16:41 to 16:42) the hosting's network answered 307 and 504 for the whole site: its own
  server did not respond. Nothing had been deployed. It came back by itself, the site unchanged, and the second
  upload went through. So: never run the deploy step unless the upload ended with the server's `upload-offset` equal
  to the file's size (the upload script now checks this and says COMPLETE or INCOMPLETE), and if the site answers
  504, wait and look again before doing anything else.
- **LIVE since 2026-11-23, about 06:09 CET, on the owner's "Yes, deploy" in the website session: the download page
  without three sentences.** The owner quoted the line "No person has installed or opened any of the three
  installers yet" and wrote "remove this". Off the page: "Nobody has installed this build on a real phone yet."
  (Android), "Nobody has installed it over the earlier build yet, and nobody has opened the app's window by hand."
  (Windows) and "Nobody has opened this build by hand yet." (Mac). Still on the page: "Nobody has yet reported
  linking a phone." and, about the relays through Tor, "Nobody has tried that in this build yet." Nothing was added:
  the page must not say or suggest that a build was tried. Checked right after on both CDN addresses: no failed line;
  the three installers equal the local files byte for byte; the notes as before. The live site equals
  `Blackout/site`. The state before: `AndroidStudioProjects/shinobu-site-restore-2026-11-23-0600/`.
- **LIVE since 2026-11-23, about 06:00 CET, on the owner's "Yes, deploy" in the website session: the Windows
  installer 0.4.14.** `downloads/shinobu-0.4.14-windows.msi` in place of 0.4.13, the Windows panel of the download
  page (version, size, checksum, what has and has not been tried, the relays through Tor as new, no more "older
  build" sentence), the home page's Windows chip and card, and a third redirect in `.htaccess`. All three downloads
  now come from commit `47c6b13`. Checked right after on both CDN addresses: no failed line in the check script; the
  three installers downloaded and equal to the local files byte for byte; all three older addresses answer 302 to
  today's files; the holders' notes as before. Not checked: nobody has installed 0.4.14 or opened its window. The
  live site equals `Blackout/site`. The state before, with the 0.4.13 installer, is the restore point
  `AndroidStudioProjects/shinobu-site-restore-2026-11-23-0528/`.
- **LIVE since 2026-11-23, about 05:28 CET, on the owner's "Yes, deploy all" in the website session: the installers of 2026-11-23, the privacy policy and terms of November 23, and
  the ASCII background.** One deploy, 60 files. On the site now: `downloads/shinobu-0.4.1.apk` (Android) and
  `downloads/shinobu-1.4.14-mac.dmg` (Mac) in place of 0.4 and 1.4.13, the Windows 0.4.13 installer as before; the
  download page and home page with their versions, sizes, checksums and the sentences that say what has not been
  tried (nobody has installed the Android build on a real phone; nobody has opened the Mac build by hand; the Windows
  build is older and has none of the newer features or fixes); two redirects in `.htaccess` from the older addresses;
  the legal pages built from `PRIVACY.md` and `TERMS.md`; `backdrop-wide.svg`, `backdrop-narrow.svg` and the rules at
  the end of `base.css` (drawn by `site-src/make-backdrop.py`).
  Checked right after, on both CDN addresses: no failed line in the check script; 49 of 51 files equal the local ones
  (the other two are `logo.png` and `og.png`, which the hosting recompresses, as before); the three installers
  downloaded and equal to the local files byte for byte; both older addresses answer 302 to today's files and end at
  them; both legal pages say November 23, 2026; the holders' notes are as before the deploy; a picture of the live
  download page shows the background. Not checked: Safari, Firefox, real phones; and no person has installed or
  opened either new installer yet.
  The live site equals `Blackout/site` again. The state before this deploy, with the two older installers, is the
  restore point `AndroidStudioProjects/shinobu-site-restore-2026-11-23-0520/`.
- `site/` holds the new site: ten pages in the new style, with the server files it needs.
- `site-src/` holds the sources and tools. It is never uploaded.
- `PRIVACY.md` and `TERMS.md` say what the live pages say (dated November 23, 2026: the next app version's texts,
  approved by the owner that morning; the sentences and what they were checked against are in the shared notes,
  `shinobu-legal-sentences-2026-11-23.md`). Not committed.
- From now on the live home page no longer equals `site/index.html`. What equals the live site is the restore
  point.

## The restore point, and going back

`../../shinobu-site-restore-2026-11-21/` (beside this repository's folder) is `site/` exactly as it was live on
2026-11-21 (checked against the live site file by file), with the two legal sources as they were and a list of every
file's SHA256 and size, the three installers included.

To put the old site back in the working copy, in one step:

```bash
../shinobu-site-restore-2026-11-21/restore.sh    # from the repository's root
```

If the new site is already live and the old one must come back there too: run that, then deploy as usual.

## How to deploy (only on the owner's own yes)

The usual routine, unchanged: renew the outage data (`python3 -I site/make-outages.py seed`), pack `site/`
without `README.md`, `make-icons.py`, `make-outages.py`, `_headers`, `.nojekyll`, upload, deploy, clear the
cache. The three installers must be in `site/downloads/`.

## What a deploy uploads

What a deploy of Blackout/site would upload now: 50 files, 354,365,735 bytes

NEW, not on the live site (11)
          959  anchors.js
        4,723  base.css
        1,905  copy.js
       15,083  download.html
        2,947  download.js
       21,662  pieces.css
        6,781  questions.html
       10,221  shell.css
        3,815  simple.css
       13,003  simple.js
        7,958  travels.html

CHANGED, same name as on the live site (11)
        2,859  .htaccess
        3,006  404.html
        4,650  darkroom.css
       23,122  darkroom.html
       28,531  index.html
        4,406  join.html
        4,232  outages.css
        7,223  outages.html
       17,395  privacy.html
          512  sitemap.xml
       14,213  terms.html

UNCHANGED, byte for byte (28)
          302  .well-known/apple-app-site-association
          355  .well-known/assetlinks.json
        1,092  LICENSE-phosphor-icons.txt
       14,345  darkroom.js
       23,212  demo.css
       38,271  demo.js
  151,994,521  downloads/shinobu-0.4.13-windows.msi
   49,375,472  downloads/shinobu-0.4.apk
  141,930,695  downloads/shinobu-1.4.13-mac.dmg
        5,775  favicon-dark.png
        5,398  favicon.png
        3,932  favicon.svg
       69,576  fonts/Geist-Variable.woff2
       71,272  fonts/GeistMono-Variable.woff2
        4,368  fonts/LICENSE-Geist.txt
        9,131  globe.js
        5,014  holder.php
        2,559  join.js
        7,515  logo.png
       52,765  og.png
       18,927  outage-map.js
        3,264  outages-refresh.php
        6,988  outages.js
          548  outages.json
           67  robots.txt
        1,071  vendor/wllama/LICENCE
      275,466  vendor/wllama/esm/index.js
   10,244,628  vendor/wllama/esm/wasm/wllama.wasm

GONE from the live site after a deploy (11)
       82,714  clips/chat.jpg
      243,702  clips/chat.mp4
       71,668  clips/home.jpg
       61,452  clips/home.mp4
       77,967  clips/people.jpg
      359,872  clips/people.mp4
       98,194  clips/places.jpg
      272,412  clips/places.mp4
       28,751  home.css
        9,319  home.js
       13,893  style.css
The recordings in `clips/` are gone on purpose: no page plays them any more.

## Right after a deploy: the checklist

Run every line; each has one right answer.

1. **Pages, short addresses.** Each answers 200 and shows the new page: `/`, `/download`, `/travels`,
   `/questions`, `/join`, `/outages`, `/darkroom`, `/privacy`, `/terms`. With a slash at the end
   (`/download/`) each goes to the short one. An unknown address answers 404 with the new "This page went dark."
2. **Files equal the local ones.** Download every file from each CDN address and compare its SHA256 with `site/`
   (the hosting recompresses pictures, so compare those by size and by eye).
3. **The installers.** `/downloads/shinobu-0.4.2.apk` 49,843,200 bytes, SHA256 `ce280d82…9997`;
   `/downloads/shinobu-0.4.15-windows.msi` 156,714,328 bytes, `4a050020…13f5`;
   `/downloads/shinobu-1.4.15-mac.dmg` 152,859,809 bytes, `1cc2e647…a136`. Each with its file type. And the six
   older addresses (Android 0.4 and 0.4.1, Mac 1.4.13 and 1.4.14, Windows 0.4.13 and 0.4.14): each answers 302 to
   the file of today. (Until the deploy of the 2026-11-23 installers the live site has 0.4 and 1.4.13 themselves.)
4. **The apps' link files.** `/.well-known/apple-app-site-association` and `/.well-known/assetlinks.json`: 200,
   `application/json`, 302 and 355 bytes, no redirect.
5. **Invites.** `https://shinobu.app/join#name=Test&code=ABCDEFGH12` shows "Join “Test”" and an "Open in
   Shinobu" button; `/join#code=short` shows the "incomplete" text.
6. **Old addresses.** `/#install` lands on the download page, `/#online`, `/#offline` and `/#how` on "How it
   travels", `/#questions` on the questions page, `/#stage` on the demo.
7. **Outage refresh (PHP).** `/outages-refresh.php` answers `{"state":"fresh"}` or `{"state":"updated"}`, and
   the outages page shows a green dot with "Updated …".
8. **Holder check (PHP).** `/holder.php` with no data answers `{"state":"post-only"}` (405). With a signed test
   message it must answer as before the change; the PHP extension `sodium` must still be on.
9. **Dark room.** The three steps show, the coin's address copies, and the model button appears after the check.
10. **No kept copies.** `/`, `/base.css` and `/simple.js` answer with `Cache-Control: no-cache`.
11. **Gone on purpose.** `/style.css`, `/home.css`, `/home.js` and `/clips/home.mp4` answer 404.
12. **Search engines.** `/sitemap.xml` lists seven pages; the home page has no "noindex".

## Tried here, and not

Tried on this Mac with the real `.htaccess` on a local Apache: every short address, the slash redirect, the 404
page, no folder listing, the http to https redirect, the headers, the file types of the link files, installers and
the engine. Tried in a headless browser at 1360 x 800 and 375 x 812: all ten pages (no sideways scroll, no console
message), the download switch, the Copy buttons, an invite, the outage list, the dark room's steps, the old
addresses.

Not tried, because this Mac has no PHP: `holder.php` and `outages-refresh.php` with the new pages (the two files
are unchanged, byte for byte). Not tried anywhere: real phones, Safari, Firefox; the www redirect; the hosting's CDN.
`make-icons.py` was not run against the new home page.

## A way to try it first, without touching the live site

Hostinger can add a subdomain with its own folder to this website (for example `new.shinobu.app`). The package
could be put there and tried with PHP and the real server before the switch. It is a change to the hosting and adds
a DNS name, so it needs the owner's yes; the test address would have to tell search engines to stay away, and the
apps' link files only count on the main address. Not used.
