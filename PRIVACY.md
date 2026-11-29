# Shinobu privacy policy

Last updated: November 25, 2026

Shinobu is a messaging app that keeps working when there is no internet. It has no servers of ours, no accounts, no analytics, no ads and no tracking. The developer receives no data from the app; only the emails you choose to send us.

Shinobu for Windows and Mac follows this policy too: where it says "phone", it means your computer as well. The computer app has no lock, no alerts, no Bluetooth links, no position, no camera and no voice recording yet. What it stores is in your user folder on the computer, so backups of your computer can include it.

## What stays on your phone

- Your group codes, encrypted with a key held by the phone's secure storage. The name you enter is saved in the app's own storage and is not encrypted by Shinobu; on iPhone the same goes for the names of your groups. Group codes and keys never go into a phone backup, and on Android nothing from Shinobu does. On iPhone, your messages, the list of your groups' members and your conversation with the AI assistant are kept out of backups too; your name and your groups' names are not.
- Your groups' message keys from the last two weeks or so, and your member keys, one set per group, protected by the phone's secure storage (Android Keystore, iPhone Keychain and Secure Enclave), and the public keys of the other members your phone has heard from.
- Every message packet your phone receives or sends. This includes encrypted packets from other groups that your phone passes on but cannot read. Your groups' messages, including your own, are deleted from your phone one to two weeks after they were written, when the key that opens them is deleted. If a group's admin sets a timer, your phone deletes each message that long after it arrived (from 1 hour to 1 week). In high-risk mode your phone deletes them 1 day after they arrive. A timer is not a promise about other people's phones: anyone in the group can copy or photograph a message, and phones on an older Shinobu keep messages one to two weeks. The newest 2,000 Everyone messages are kept, and packets your phone can't read are removed after 7 days. The store is capped at about 40 MB: when it is full, packets your phone can't read go first.
- Your conversation with the AI assistant, and any AI models you download.
- The LoRa radios you paired, if any.
- The people you blocked and the messages you reported or hid.
- The people you checked, and whether you checked them in person or by emoji. This is never sent.
- Check-in clocks: your own, and those of people in your groups, with the position if one was added. They are kept for up to 36 hours and removed when you leave the group. A position is removed sooner if the group has a timer, and at once in high-risk mode.
- For your own messages, over which kind of link each one first left your phone, and when. This is never sent.
- Your choices for the background and for voice note playback speed.

## Messages between phones (no internet needed)

Messages travel to nearby phones running Shinobu over Bluetooth, Wi-Fi peer-to-peer, Wi-Fi networks and LoRa radios. Every phone passes messages on to the phones it meets, for up to 7 days.

- **Group messages** are encrypted end to end with a random key that changes whenever someone joins or is removed, and at least every week. Phones and relays that pass them on cannot read them. The group code doesn't read messages: it lets a phone ask to join. Anyone who has the code can ask; once an admin lets them in, they read what is written from then on, and the group sees that they joined. They can't read what was written before.
- **While your phone is waiting to join a group**, what you write is not sent until an admin lets you in. Your request to join carries your name and your public key, encrypted with a key made from the group code, so anyone who has the code can read it.
- **Admins** of a group can remove people. A removed person can't read what is written afterwards, and the group gets a new code. What their phone already received stays on it.
- **Everyone messages** (the Public channel) can be read by anyone who has Shinobu. Treat them as public.
- **Places you share** (water, shelter, charging, medical) are Everyone messages: anyone with Shinobu can read them, including the position if you choose to add yours.
- Each message carries the name you entered, a random ID that is different in each group, and a signature made with your member key for that group, so others can tell it really comes from you. Every few days your phone also sends each group its public key, encrypted for that group like a message.
- **Photos you send** are group messages too: shrunk to a few hundred pixels and encrypted for your group.
- **Voice notes** are group messages too: up to 10 seconds, encrypted for your group. They can't be sent to Everyone. A voice can identify you, even to someone who later gets a phone from your group.
- **Replies and reactions** are group messages. A reply names the message it answers, and a reaction names the message and carries one emoji.
- **Check-ins** ("I'm safe", "I need help") carry your battery level, and for "I need help" the needs you tick (for example injured or need water) and how many people are with you.
- **"I need help" check-ins carry a link id only when the Finder is turned on.** The Finder is a test feature and is off in this version. When it is on, the link id (a random number your phone makes each time Shinobu starts) lets people in your group who are near you tell which nearby phone is yours and how strong its Bluetooth signal is, until Shinobu restarts on your phone or you send "I'm safe". If Shinobu restarts within a day of your call, your phone may send the call again by itself, with a new link id. Nobody outside your group learns anything from it, and the signal readings stay on the searcher's phone. In high-risk mode it is never sent.
- **Check-ins for someone else** ("Grandma is safe") carry that person's name and status, and the position if you add one. They are shown as reported by you, never as that person's own check-in.
- **Your position, only if you turn on "Share my location in check-ins"** in Settings. Each check-in then carries where you were and how precise the phone was. Like every group message, it is encrypted for your group.
- **A check-in clock ("If I go quiet")** is a group message that carries a time. If no check-in from you reaches a group member's phone by then, that phone can alert its owner. It carries your position only if location sharing is on and you leave "Add where I am" on. Phones in your group keep the clock even after the message itself is deleted.
- **Delivery receipts:** your phone tells your group which of their messages it received, so they can see "Delivered". Receipts are encrypted for your group too. A receipt also says how the message reached your phone: over Bluetooth, Wi-Fi, a radio or the internet, and after about how many phones. Everyone in your group can read this, and with the time it can show whether you were near another phone or online. It never names a phone that carried the message. In high-risk mode your phone leaves this out.
- **When you leave a group or erase Shinobu**, your phone can send the group a note that says you left and asks its admins to remove you and change the key. It does not say whether you left or erased. What other phones already received stays on them.

## Internet relays (when you have internet)

With **Internet** on (Connections screen, on unless you turn it off), and while your phone has Wi-Fi or mobile data, messages also travel through free public relays that use the Nostr protocol. This lets the group and Everyone chats work across any distance. Turn Internet off and Shinobu uses no relays.

- **The relays** are run by other people, not by us: nos.lol, relay.damus.io, relay.primal.net, nostr.mom, nostr.oxtr.dev and relay.ditto.pub (with Tor: relay.damus.io, relay.primal.net, nostr.oxtr.dev, relay.ditto.pub, relay.nostr.net and nostr.data.haus). Their own privacy policies apply to what they receive.
- **What your phone sends them:** each message packet once, exactly as it travels between phones. Group messages stay encrypted; the relays cannot read them. Everyone messages and places can be read by anyone with Shinobu, so relays and anyone using them could read them too. Your phone also passes on packets of other groups it is carrying, which it cannot read. That helps a neighbourhood without internet reach the rest of the world.
- **What the relays can see:** your internet (IP) address, unless you use Tor; about when each packet was sent and which of a few fixed sizes it has; a random key your phone makes new for each group every time the app starts; and short "mailbox" tags for each of your saved groups and for Everyone, which let your phone ask only for packets that might be for you. Each group uses its own connections and, through Tor, its own route, so a relay can't tell they are yours; if you turn Tor off, a relay sees they come from the same internet address. A tag can be shared with other groups, though few groups may share one while Shinobu has few users.
- **Who else can get them:** relays give stored packets to anyone who asks, so anyone can download and keep the encrypted packets and their timing. They can't read group messages without a group's keys.
- **How long they keep it:** each packet is marked to be deleted after 7 days. Relays are asked to delete it then, but we cannot check or force them to.
- **Reports:** when you report an Everyone message, your phone hides it, and sends the relays a standard Nostr report that names that message and its random sender key. It does not include your name.

## Tor (on by default)

With **Connect through Tor** on, Shinobu runs Tor inside the app and sends all its relay traffic through it. The relays then see the address of a Tor exit node instead of yours. Tor nodes see that you use Tor, not what you send. Before linking to any relay, Shinobu asks the Tor Project's check service (check.torproject.org), through Tor, whether the connection really goes through Tor. Nothing goes to the relays until it does.

## High-risk mode

High-risk mode (Settings) is for when your phone could be taken or searched. Shinobu then asks for the phone's unlock every time you open it, shows no names or message text in alerts or in the app switcher, deletes your groups' messages from your phone 1 day after they arrive, leaves the link id out of "I need help", and leaves out of receipts how a message arrived. It changes only your phone: copies on other phones are not affected. A message of your own that has not yet left your phone is kept until it has.

## Other ways Shinobu uses the internet

Only when you ask for them:

- **AI model downloads**, when you tap Download. Models come from Hugging Face (huggingface.co), which sees your IP address like any website. Your questions to the AI never leave the phone.
- **Street maps**, when you tap Download map, or open the map while you have internet. Map data comes from OpenFreeMap (tiles.openfreemap.org), which sees your IP address and which map area is loaded. The saved map stays on your phone. With Connect through Tor on, the iPhone app loads the map only through Tor, so OpenFreeMap sees a Tor address, not yours. The Android app stays offline and shows only what you saved.
- **Send via another app**, when you tap Share "I'm safe" or Share "I need help" (Connections screen). Shinobu hands the app you pick a short plain-text message with your name, battery and, if location is allowed, your position. It is not encrypted: that app, and whoever receives it, can read it.
- **Wi-Fi board (Android only).** When you turn it on, anyone who joins your phone's Wi-Fi network can read Everyone messages and post new ones from a browser, and download the Shinobu Android app from your phone. Group messages are never shown there; blocked, reported and filtered words are hidden there as in the app.

## Invite links and the website

Invite links and QR codes carry your group's name and code. Anyone who has one can ask to join the group. An admin has to let them in; from then on they read what is written, and the group sees them join: share them only with people you trust. Links to shinobu.app keep the group code after a `#`, a part of the address that browsers never send to the website. The website (shinobu.app) has no trackers. It stores nothing about visitors, with two exceptions. If you leave a note on the coin page, it keeps the note and the time and, once it is approved, shows them to everyone until you remove the note or it is taken down. It does not keep your wallet address: to hold one note per wallet it keeps a scrambled fingerprint of the address instead. You can remove your note on that page with the wallet that left it. And when a wallet is checked, it keeps for about a minute a scrambled fingerprint of that wallet with the answer, so that nobody can overload the check. Its host may keep ordinary access logs.

## Person codes

A person code is a QR code that carries your public key in one group, so that someone standing next to you can check that your messages are really yours. It is shown on your screen only and is never sent in a message.

## Keeping the Everyone chat safe

- **Filter:** in other people's Everyone messages and places, offensive words are masked with bullets on your phone. Nothing is sent anywhere for this.
- **Report:** hold an Everyone message and tap Report. It is hidden on your phone, and if it came through the internet relays, it is also reported to them (see above).
- **Block:** hold any message and tap Block. That person's messages, places and check-ins are hidden on your phone. Unblock in Settings.
- **Contact us** about abuse or anything else at support@shinobu.app.

## Permissions

- **Bluetooth**: to connect to nearby phones and to LoRa radios and, when the Finder is turned on and you search for someone who asked for help, to read how strong the signal of their phone is.
- **Local network**: for Wi-Fi peer-to-peer connections between iPhones, and to find and link Shinobu phones on the same Wi-Fi network (router, hotspot or community network).
- **Internet (Android)**: for the relays, Tor, AI model downloads and maps described above.
- **Microphone (optional)**: only to record a voice note, from when you press the mic button until the note is sent or cancelled. Nothing is recorded at any other time, and never in the background.
- **Camera (iPhone, optional)**: only when you tap Take photo, Scan QR code, or scan a person's code to check them. The QR code is read on the phone. Photos you choose from your library are picked by the system: Shinobu sees only the one you choose. On Android, photos come only from the system photo picker, and QR codes are scanned by Google Play services on the phone, with no camera or photo library permission for Shinobu.
- **Add to Photos (iPhone, optional)**: only if you save a photo from the chat.
- **Face ID, fingerprint or your phone's passcode (optional)**: only if you turn on Lock Shinobu in Settings. The phone itself does the check; Shinobu never sees your face, fingerprint or passcode. While the lock is on, notifications don't show who wrote or what they said, and alerts offer only "I need help": to say you're safe, open Shinobu and unlock it.
- **Notifications (optional)**: alerts for new group messages and check-ins, made on your phone. Also alerts when a check-in clock in your group runs out. These are made on your phone too. On Android they can come a few minutes late. No push server is involved and nothing is sent to Apple, Google or us. An alert is removed when its message is deleted from your phone, and a week after the message at the latest.
- **Location (optional)**: only while the app is open: to add your position to check-ins if you turned that on, to add it to a place you share if you choose, to sort shared places by distance, and to point you toward a friend or a place. Never in the background.
- **Android only**:
  - **Location and nearby devices**: Android requires these to search for other phones over Bluetooth and Wi-Fi.
  - **Notifications**: to keep the mesh running in the background, and for the message alerts above. The notification has a Stop button; unless you stop it, Shinobu starts again after the phone restarts or the app updates, so it keeps passing messages on.

## Shortcuts and quick buttons

The "I'm safe" and "I need help" shortcuts (Siri, Spotlight, the Action button and Shortcuts on iPhone; the quick-settings tile and app shortcuts on Android) send a check-in to your group like the buttons in the app. On a locked phone, "I'm safe" from a shortcut, a tile or an alert is sent only after you unlock the phone. With Lock Shinobu on, the Android "I'm safe" app shortcut sends only if you unlock Shinobu within 2 minutes. Alerts on the iPhone carry a fingerprint of the group, never its code. When a group gets a new code, the iPhone keeps a note linking the old fingerprint to the new one, so an answer to an older alert goes to that group and never to another. The battery estimate on Home is worked out on your phone from its own battery level and is never sent.

Shinobu sends your location only where you choose: to your group in check-ins if you turn that on, or to everyone when you share a place with your position.

## Children

Shinobu is not meant for children under 13. The Everyone chat is open to anyone with the app.

## Deleting your data

"Erase everything" in Settings removes what Shinobu stored on your phone: messages, groups, keys, your name, the people you checked or blocked, the AI model and conversation, and saved maps. It can first send your groups the note described above. It cannot remove what is outside Shinobu: photos you saved to your photo library, the phone's own notification history, or copies on other phones. "Leave" in Settings removes one group, its messages and its keys from your phone.

Delete the app to remove what it stored on your phone. One exception on iPhone: iOS keeps your group codes and keys in its Keychain after the app is deleted. No other app can read them, and Shinobu deletes them the first time it starts after being installed again. Copies of your messages on other phones are not deleted, but those phones stop passing them on after 7 days. Copies on internet relays are marked for deletion after 7 days.

## Changes

If this policy changes, the new version will be published at https://shinobu.app/privacy with a new date.

## Contact

Email support@shinobu.app.
