<?php
// The holder check of the coin page (coin.html) and the dark room page (darkroom.html).
//
// GET holder.php?challenge gives a number to sign, good for ten minutes and for one message, and this server's time
// to sign with it. notes.php's messages carry such a number too.
// POST: the page sends three things: a Solana wallet address, a short message the wallet signed, and the signature.
// This script checks that the message is ours, whole, for this site, recent and not used before, that the signature
// was made by that wallet, and that the wallet holds some of the coin. It answers with one word.
//
// The checks themselves are in holder-lib.php, shared with notes.php. That file also says what is kept for a minute
// so that nobody can make this server ask the Solana node without limit. Beyond that nothing is stored: no file and
// no log line of its own about who asked.
//
// It is a soft lock: the pages it opens run in the visitor's browser, and the model the dark room loads is public on
// Hugging Face.
declare(strict_types=1);
require_once __DIR__ . '/holder-lib.php';

// The message ends with this sentence and nothing after it.
const LAST = 'Signing this proves the wallet is yours. It is not a transaction and costs nothing.';

function answer(string $state, int $code = 200, array $more = []): void {
    http_response_code($code);
    header('Content-Type: application/json');
    header('Cache-Control: no-store');
    wait_header($code);                 // an answer that means "later" says how many seconds (holder-lib.php)
    echo json_encode(['state' => $state] + $more), "\n";
    exit;
}

$method = $_SERVER['REQUEST_METHOD'] ?? '';
if ($method === 'GET' && isset($_GET['challenge'])) {
    [$state, $number] = challenge();
    if ($state !== 'ok') {
        answer($state, CODES[$state] ?? 502);
    }
    // The time goes with it, so the page signs this server's time and a visitor's wrong clock does not matter.
    answer('ok', 200, ['number' => $number, 'time' => gmdate('Y-m-d\TH:i:s\Z')]);
}
if ($method !== 'POST') {
    answer('post-only', 405);
}
if (!same_site()) {
    answer('other-site', 403);
}
$in = read_signed(600);
if ($in === null) {
    answer('bad-request', 400);
}
[$address, $message, $signature] = $in;

// The message has to be the one the page writes, to the last letter.
[$state] = check_signed('Shinobu dark room', $address, $message, $signature, '/\A' . preg_quote(LAST, '/') . '\z/');
if ($state !== 'ok') {
    answer($state, CODES[$state]);
}

// The wallet is theirs. Does it hold the coin? Any amount above zero counts.
$state = holds_coin($address);
answer($state, CODES[$state] ?? 200);
