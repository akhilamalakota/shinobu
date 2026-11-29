<?php
// The door to the iPhone test build (Apple's TestFlight), for the iPhone part of the download page.
//
// POST: the page sends one thing, a Solana wallet address that the visitor pasted. This script asks a public Solana
// node whether that address holds some of the coin and answers with one word. When the word is "holder", the answer
// also carries the invite link of the test build. No other answer carries it, and it is in no file of the site.
//
// What this does not do: it does not show whose wallet the address is. Nothing is signed. Addresses that hold the
// coin can be read on the chain by anyone, so whoever pastes one of them gets the link. And Apple's link has no lock
// of its own: whoever has it can pass it on. This keeps the link off the public pages and asks for an address that
// holds the coin. It is a soft lock, and no page may say more of it.
//
// Because nothing is signed, anyone can send addresses, and every new address is a question to the Solana node, of
// which this server may ask only so many a minute (holder-lib.php). So:
//   - only a POST from a page of this site is looked at, and its address has to be a real one in form (32 bytes in
//     base58) before anything is asked;
//   - with no link to give, the node is not asked at all;
//   - a lookup made here counts toward the minute's lookups and toward a smaller count of its own
//     (PASTED_PER_MINUTE), so that addresses sent here can't use up what the coin page's signed check needs;
//   - the answer for an address is kept for a minute and given again without asking the node.
// Whoever sends addresses without end can keep this door busy. They can't open it and can't close the coin page.
//
// Stored: what holder-lib.php keeps for a minute (a keyed hash of the address with the answer, and the counts).
// No file and no log line of its own about who asked. The address arrives in the request's body, not in its
// address line, so it is in no access log.
declare(strict_types=1);
require_once __DIR__ . '/holder-lib.php';

// What an invite link of Apple's TestFlight looks like. Nothing else is ever given out as the link.
const INVITE = '~\Ahttps://testflight\.apple\.com/join/[A-Za-z0-9]{4,32}\z~';

// The invite link: the first line of testflight.txt in the data folder that is such a link. The file is put there by
// hand, like moderators.txt. It is never part of the site's files, so the link is in no page, no script and no
// public copy of the code, and a new link needs only that file changed. It may have been saved by any editor: a
// mark at its start, spaces and comments after a # are ignored.
// Gives '' when the file is not there or holds no such link.
function test_link(): string {
    foreach (@file(NOTES_DIR . '/testflight.txt', FILE_IGNORE_NEW_LINES) ?: [] as $line) {
        $line = trim(str_replace("\xEF\xBB\xBF", '', explode('#', $line, 2)[0]));
        if (preg_match(INVITE, $line)) {
            return $line;
        }
    }
    return '';
}

function answer(string $state, int $code = 200, array $more = []): void {
    http_response_code($code);
    header('Content-Type: application/json');
    header('Cache-Control: no-store');
    wait_header($code);                 // an answer that means "later" says how many seconds (holder-lib.php)
    echo json_encode(['state' => $state] + $more), "\n";
    exit;
}

if (($_SERVER['REQUEST_METHOD'] ?? '') !== 'POST') {
    answer('post-only', 405);
}
if (!same_site()) {
    answer('other-site', 403);
}
// One thing is read: the address. A few hundred bytes are more than it needs.
$in = json_decode((string) file_get_contents('php://input', false, null, 0, 512), true);
$address = is_array($in) && is_string($in['address'] ?? null) ? $in['address'] : '';
if (!preg_match('/\A' . ADDRESS . '\z/', $address)) {
    answer('bad-request', 400);
}
$key = b58decode($address);
if ($key === null || strlen($key) !== 32) {
    answer('bad-request', 400);
}
// Nothing to give: say so to everyone alike, and leave the node alone.
$link = test_link();
if ($link === '') {
    answer('no-link', 200);
}

$state = holds_coin($address, true);
if ($state === 'holder') {
    answer('holder', 200, ['testflight' => $link]);
}
answer($state, CODES[$state] ?? 200);
