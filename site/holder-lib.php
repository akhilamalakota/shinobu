<?php
// What the server scripts for holders share: holder.php (the holder check), notes.php (the holders' notes) and
// test-build.php (the iPhone test build's link, for a pasted address).
//
// It reads what a page sends (a Solana wallet address, a short message the wallet signed, and the signature), checks
// that the message is ours, for this site, recent, not used before, and signed by the wallet it names, and asks a
// public Solana node whether the wallet holds the coin. It only defines things: opened in a browser it shows nothing.
//
// The node is asked from here and not from the visitor's browser because Solana's public node refuses requests that
// come from a web page (tested 2026-11-19: 403 with a browser Origin, "ok" without one). So this server, not the
// visitor, asks the node, and the node sees this server's address and the wallet address.
//
// Asking the node is the one thing here that spends something that is not ours: the public node limits how often one
// address may ask, and that address is this server's. So nobody gets to make this server ask without limit:
//   - a message can be used once. It has to carry a number this server gave out a moment before (challenge()), and
//     the number is struck off when the message is accepted. A copy of the message is worth nothing;
//   - a message names this site, so a text signed for another site does not fit here;
//   - the answer for a wallet is kept for a minute and given again without asking the node, "holds none" included;
//   - while the node is being asked about a wallet, another request about the same wallet does not ask too: it waits
//     for that one answer. So many requests about one wallet at the same moment cost one lookup. Waiting holds a
//     place on this server, so only so many may wait at once (WAITERS);
//   - all visitors together may cause so many lookups a minute and no more. Above that the answer is "busy" and the
//     node is not asked. The same goes for the numbers to sign;
//   - a lookup for an address that was only pasted (test-build.php) costs its sender nothing, not even a signature.
//     So such lookups get a smaller share of the minute's lookups (PASTED_PER_MINUTE): whoever sends addresses
//     without end can keep that one check busy, and can't use up what the signed checks need;
//   - when the node itself says "too many requests", that is its own answer here ("node-busy"), apart from a node
//     that fails or is silent ("node-error"), and the node is then left alone for as long as it asked.
// Every answer that means "later" (busy, node-busy) goes out with a Retry-After header that says how many seconds.
// When any of this can't be kept track of, the answer is "node-error" and the node is not asked.
//
// What this does not stop: a wallet that holds nothing is free to make, and each new one that signs our message is
// one of the minute's lookups. Ten of them at once use up the minute for everyone else. That is the price of the
// limit being for everyone together, see below.
//
// The limits are for everyone together and not per visitor, because this server can't tell visitors apart: on this
// hosting every request arrives from the same address, the hosting's own (seen on 2026-11-22: requests from two
// networks counted as one visitor). A limit "per visitor" by that address was one shared pot, and a small one. So
// nothing about a visitor is counted or kept. The price: whoever uses up the minute's lookups keeps everyone else
// waiting until the minute is over.
//
// What is kept for that, in the data folder beside the website's folder (guard.json), and for how long: the numbers
// given out and not yet used (ten minutes); for a wallet that was checked, a keyed hash of its address with the answer
// (one minute; a few seconds for "the node is being asked" and for a node that gave no answer); four counts for
// everyone (one minute); until when the node is left alone (a minute at most). No wallet address is written down as
// such, no internet address in any form, and nothing older is kept: every use of the file throws out what has run out.
declare(strict_types=1);

// The answers are data for a script on the page: a warning of PHP's own must never be printed into them.
ini_set('display_errors', '0');
clearstatcache();

const MINT    = '7pZ5HMPTFQsLP6D8Zg6VfgjbKRycitG3H4Dq7cmBpump';   // the coin: the address shown on the coin page
const WINDOW  = 600;                                              // a signed message, and its number, hold for ten minutes
const AHEAD   = 60;                                               // a visitor's clock may be a minute ahead, no more
const B58     = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';
const ADDRESS = '[1-9A-HJ-NP-Za-km-z]{32,44}';                    // a Solana address, as a pattern
// The HTTP code that goes with each answer that is not a plain 200.
const CODES   = ['bad-request' => 400, 'bad-message' => 400, 'stale' => 400, 'no-sodium' => 500, 'bad-signature' => 403,
                 'node-error' => 502, 'node-busy' => 503, 'busy' => 429, 'other-site' => 403];

// The settings below can be named by a test on the developer's machine before this file loads. A visitor's request
// can't name them.
foreach ([
    'NODES'               => ['https://api.mainnet-beta.solana.com'],   // the Solana nodes to ask, in order
    'SITE'                => 'shinobu.app',                           // the site a signed message has to name
    'NOTES_DIR'           => dirname(__DIR__) . '/shinobu-data',      // the data folder, beside the website's folder
    'REMEMBER'            => 60,                                        // seconds a wallet's answer is given again
    // Node lookups in a minute, for everyone together. Ten, because Solana's public node answered ten of twenty
    // lookups sent to it at the same moment and refused the rest (seen on 2026-11-22).
    'PER_MINUTE'          => 10,
    // Of those, how many may be for an address that was only pasted, with no signature. Four, so that six a minute
    // are always left for the checks a wallet signed (the coin page, the dark room, the notes).
    'PASTED_PER_MINUTE'   => 4,
    'NUMBERS_PER_MINUTE'  => 300,                                       // numbers to sign given out in a minute, for everyone
    'NUMBERS_KEPT'        => 3000,                                      // numbers given out and not yet used, at most
    // Requests that may wait at once for an answer another request is fetching (holds_coin). Each holds a place on
    // this server while it waits, a few seconds at most.
    'WAITERS'             => 16,
    'FAILED'              => 5,                                         // seconds a "the node gave no answer" is given again for that wallet
    'NODE_REST'           => 10,                                        // seconds the node is left alone after its "too many requests", when it names no time
] as $setting => $value) {
    if (!defined($setting)) {
        define($setting, $value);
    }
}

// How many seconds a caller is told to wait when the answer means "later". Set where that answer is made, read
// where it is sent (wait_header). Between a second and an hour.
function wait_seconds(?int $set = null): int {
    static $wait = 60;
    if ($set !== null) {
        $wait = max(1, min(3600, $set));
    }
    return $wait;
}

// The header that goes with an answer that means "later": every 429, and a 503.
function wait_header(int $code): void {
    if ($code === 429 || $code === 503) {
        header('Retry-After: ' . wait_seconds());
    }
}

// The longest the node is waited for, in seconds: each node gets eight (ask_node), and a little on top.
function ask_time(): int {
    return count(NODES) * 8 + 2;
}

// A Solana address is 32 bytes written in base58.
function b58decode(string $text): ?string {
    $bytes = [];
    $n = strlen($text);
    for ($i = 0; $i < $n; $i++) {
        $carry = strpos(B58, $text[$i]);
        if ($carry === false) {
            return null;
        }
        for ($j = 0, $m = count($bytes); $j < $m; $j++) {
            $carry += $bytes[$j] * 58;
            $bytes[$j] = $carry & 0xff;
            $carry >>= 8;
        }
        while ($carry > 0) {
            $bytes[] = $carry & 0xff;
            $carry >>= 8;
        }
    }
    for ($i = 0; $i < $n && $text[$i] === '1'; $i++) {
        $bytes[] = 0;
    }
    return implode('', array_map('chr', array_reverse($bytes)));
}

// The key the keyed hashes are made with: 32 random bytes in the data folder, made the first time it is needed.
// Without it nobody can tell which wallet a hash stands for.
function data_key(bool $make): ?string {
    $file = NOTES_DIR . '/key';
    $key = (string) @file_get_contents($file);     // read it or get nothing: no "is it there?" first, which can be stale
    if (strlen($key) === 32) {
        return $key;
    }
    if (!$make || (!is_dir(NOTES_DIR) && !@mkdir(NOTES_DIR, 0700, true) && !is_dir(NOTES_DIR))) {
        return null;
    }
    // Two first requests at the same moment must not make two keys: the second one reads what the first one wrote.
    $lock = @fopen(NOTES_DIR . '/key.lock', 'c');
    if ($lock === false || !flock($lock, LOCK_EX)) {
        return null;
    }
    $key = (string) @file_get_contents($file);
    if (strlen($key) !== 32) {
        $key = random_bytes(32);
        if (@file_put_contents($file, $key, LOCK_EX) !== 32) {
            $key = '';
        }
        @chmod($file, 0600);
    }
    flock($lock, LOCK_UN);
    fclose($lock);
    return strlen($key) === 32 ? $key : null;
}

// What a wallet is called in the notes: a keyed hash of its address.
function name_of(string $address, string $key): string {
    return substr(hash_hmac('sha256', $address, $key), 0, 24);
}

// Opens what is kept track of (guard.json) for one writer, throws out what has run out, lets $work read and change it,
// and writes it back. Gives what $work gives, or null when the file can't be kept: then nothing must be allowed.
//   n: number => when it runs out          w: wallet's hash => [answer, when it runs out]
//   g: [since, lookups, numbers, lookups for pasted addresses] for everyone, counted over one minute
//   h: until when the node is left alone, after it said "too many requests" (0: it may be asked)
// In w the answer is 'holder' or 'not-holder' (kept REMEMBER seconds), 'node-error' or 'node-busy' (a few seconds),
// or 'asking' while a request is asking the node; that one has a third item, how many other requests wait for it.
function guard(callable $work) {
    if (!is_dir(NOTES_DIR) && !@mkdir(NOTES_DIR, 0700, true) && !is_dir(NOTES_DIR)) {
        return null;
    }
    $lock = @fopen(NOTES_DIR . '/guard.lock', 'c');
    if ($lock === false || !flock($lock, LOCK_EX)) {
        return null;
    }
    $file = NOTES_DIR . '/guard.json';
    $s = json_decode((string) @file_get_contents($file), true);
    $s = (is_array($s) ? $s : []) + ['n' => [], 'w' => [], 'g' => [0, 0, 0, 0], 'h' => 0];
    unset($s['a']);                                 // an older version kept a count per visitor here
    $now = time();
    foreach ($s['n'] as $number => $until) {
        if (!is_int($until) || $until <= $now) {
            unset($s['n'][$number]);
        }
    }
    foreach ($s['w'] as $wallet => $kept) {
        if (!is_array($kept) || !is_string($kept[0] ?? null) || !is_int($kept[1] ?? null) || $kept[1] <= $now) {
            unset($s['w'][$wallet]);
        }
    }
    if (!is_int($s['h']) || $s['h'] <= $now) {
        $s['h'] = 0;
    }
    // Four whole numbers, or it starts over. (An older version kept three: its file starts over once, which only
    // gives that minute a fresh count.)
    $whole = is_array($s['g']) && array_keys($s['g']) === [0, 1, 2, 3] && $s['g'] === array_filter($s['g'], 'is_int');
    if (!$whole || $s['g'][0] <= $now - 60) {
        $s['g'] = [$now, 0, 0, 0];
    }
    $out = $work($s, $now);
    $json = json_encode($s);
    $saved = $json !== false && @file_put_contents($file . '.tmp', $json, LOCK_EX) !== false && @rename($file . '.tmp', $file);
    flock($lock, LOCK_UN);
    fclose($lock);
    return $saved ? $out : null;
}

// A page of another site has no business posting here. A browser says where a request comes from; when it does, it
// has to be this site. (A program can leave that out, which is why every message also names the site and is signed.)
function same_site(): bool {
    if (!isset($_SERVER['HTTP_ORIGIN'])) {
        return true;
    }
    $from = (string) parse_url($_SERVER['HTTP_ORIGIN'], PHP_URL_HOST);
    return $from === SITE || $from === explode(':', $_SERVER['HTTP_HOST'] ?? '')[0];
}

// Gives out a number to sign, good for ten minutes and for one message. Gives [state, number]: 'ok' with the number,
// 'busy' when too many were asked for in this minute or too many are out, 'node-error' when it can't be kept.
function challenge(): array {
    $number = bin2hex(random_bytes(16));
    $out = guard(static function (array &$s, int $now) use ($number): string {
        if ($s['g'][2] >= NUMBERS_PER_MINUTE) {
            wait_seconds($s['g'][0] + 60 - $now);                   // until the minute is over
            return 'busy';
        }
        if (count($s['n']) >= NUMBERS_KEPT) {
            wait_seconds($s['n'] ? min($s['n']) - $now : 60);       // until the oldest one runs out
            return 'busy';
        }
        $s['g'][2]++;
        $s['n'][$number] = $now + WINDOW;
        return 'ok';
    });
    return $out === 'ok' ? ['ok', $number] : [$out ?? 'node-error', ''];
}

// The three things a page posts, as [address, message, signature], or null when one is missing or malformed.
// $longest is the most bytes the message may have.
function read_signed(int $longest): ?array {
    $in = json_decode((string) file_get_contents('php://input', false, null, 0, 4096), true);
    $address   = is_array($in) && is_string($in['address'] ?? null) ? $in['address'] : '';
    $message   = is_array($in) && is_string($in['message'] ?? null) ? $in['message'] : '';
    $signature = is_array($in) && is_string($in['signature'] ?? null) ? base64_decode($in['signature'], true) : false;
    if (!preg_match('/^' . ADDRESS . '$/', $address) || strlen($message) > $longest || $signature === false || strlen($signature) !== 64) {
        return null;
    }
    return [$address, $message, $signature];
}

// Checks a signed message. It has to be the one the page writes, whole: $title on its first line, then the wallet,
// the time it was signed, this site, a number this server gave out, and then what is asked, which has to fit
// $asked (a pattern for everything after the line with the number). Gives [state, rest]. The state is 'ok', or the
// word to answer with: 'bad-message', 'stale', 'bad-request', 'no-sodium', 'bad-signature' or 'node-error'. The
// rest is what the message says after the line with the number.
// The number is struck off only when everything else held: the message can't be used a second time, and a message
// that is refused for another reason does not use up anything of anyone's.
function check_signed(string $title, string $address, string $message, string $signature, string $asked): array {
    $shape = '/\A' . preg_quote($title, '/') . '\nWallet: (' . ADDRESS . ')\nTime: (\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,3})?Z)'
           . '\nSite: ([a-z0-9.\-]{1,100})\nNumber: ([0-9a-f]{32})\n/';
    if (!preg_match($shape, $message, $m) || $m[1] !== $address || $m[3] !== SITE) {
        return ['bad-message', ''];
    }
    $rest = substr($message, strlen($m[0]));
    if (!preg_match($asked, $rest)) {
        return ['bad-message', ''];
    }
    // Not older than ten minutes, and not from the future beyond what a clock may be off.
    $signedAt = strtotime($m[2]);
    if ($signedAt === false || $signedAt - time() > AHEAD || time() - $signedAt > WINDOW) {
        return ['stale', ''];
    }
    $key = b58decode($address);
    if ($key === null || strlen($key) !== 32) {
        return ['bad-request', ''];
    }
    if (!function_exists('sodium_crypto_sign_verify_detached')) {
        return ['no-sodium', ''];
    }
    if (!sodium_crypto_sign_verify_detached($signature, $message, $key)) {
        return ['bad-signature', ''];
    }
    $number = $m[4];
    $fresh = guard(static function (array &$s) use ($number): bool {
        if (!isset($s['n'][$number])) {
            return false;                           // never given out, run out, or used already
        }
        unset($s['n'][$number]);
        return true;
    });
    if ($fresh === null) {
        return ['node-error', ''];
    }
    return $fresh ? ['ok', $rest] : ['stale', ''];
}

// Does the wallet hold the coin? Any amount above zero counts. Gives 'holder', 'not-holder', 'busy' when the node
// may not be asked right now, 'node-busy' when the node itself said "too many requests", or 'node-error'. With an
// answer that means "later", wait_seconds() says how long. $pasted says that nobody signed for this address: it was
// only pasted into a page. Such a lookup counts toward the minute's lookups like any other, and toward a smaller
// count of its own.
// The node is asked once for a wallet however many requests ask about it at the same moment: the first one asks, the
// others wait for its answer (follow). $again is this function's own: a request that waited for nothing starts over
// once.
function holds_coin(string $address, bool $pasted = false, bool $again = false): string {
    $key = data_key(true);
    if ($key === null) {
        return 'node-error';
    }
    $wallet = substr(hash_hmac('sha256', 'check:' . $address, $key), 0, 24);   // not the name the notes use for it
    $go = guard(static function (array &$s, int $now) use ($wallet, $pasted): string {
        if (isset($s['w'][$wallet])) {
            $kept = $s['w'][$wallet];
            if ($kept[0] !== 'asking') {
                wait_seconds($kept[1] - $now);                                  // for a kept "the node gave no answer"
                return $kept[0];                                                // asked within the last minute
            }
            // Another request is asking the node about this very wallet right now. This one asks nothing and waits
            // for that answer, if there is room to wait.
            $waiting = 0;
            foreach ($s['w'] as $other) {
                $waiting += $other[0] === 'asking' ? (int) ($other[2] ?? 0) : 0;
            }
            if ($waiting >= WAITERS) {
                wait_seconds(2);
                return 'busy';
            }
            $s['w'][$wallet][2] = (int) ($kept[2] ?? 0) + 1;
            return 'wait';
        }
        if ($s['h'] > $now) {                                                   // the node asked to be left alone
            wait_seconds($s['h'] - $now);
            return 'node-busy';
        }
        if ($s['g'][1] >= PER_MINUTE || ($pasted && $s['g'][3] >= PASTED_PER_MINUTE)) {
            wait_seconds($s['g'][0] + 60 - $now);                               // until the minute is over
            return 'busy';
        }
        $s['g'][1]++;                                                           // counted before the node is asked
        if ($pasted) {
            $s['g'][3]++;
        }
        $s['w'][$wallet] = ['asking', $now + ask_time(), 0];                    // so nobody else asks about it meanwhile
        return 'ask';
    });
    if ($go === null) {
        return 'node-error';
    }
    if ($go === 'wait') {
        $go = follow($wallet);
        if ($go === 'gone') {
            // Whoever was asking left no answer behind. Start over, once: this request asks, or waits for the one
            // that now does.
            return $again ? 'node-error' : holds_coin($address, $pasted, true);
        }
    }
    if ($go !== 'ask') {
        return in_array($go, ['holder', 'not-holder', 'busy', 'node-busy'], true) ? $go : 'node-error';
    }
    [$state, $rest] = ask_node($address);
    // The answer takes the place of the "asking" mark: a minute for what the wallet holds, a few seconds for a node
    // that gave no answer, so that whoever waited, and whoever asks again at once, gets it without another lookup.
    $keep = $state === 'holder' || $state === 'not-holder' ? REMEMBER : ($state === 'node-busy' ? $rest : FAILED);
    guard(static function (array &$s, int $now) use ($wallet, $state, $keep): bool {
        $s['w'][$wallet] = [$state, $now + $keep];
        if ($state === 'node-busy') {
            $s['h'] = max($s['h'], $now + $keep);                               // nobody asks the node until then
        }
        return true;
    });
    if ($state === 'node-busy' || $state === 'node-error') {
        wait_seconds($keep);
    }
    return $state;
}

// Waits for the answer another request is fetching for the same wallet. It looks at what is kept a few times a
// second and holds nothing meanwhile. Gives that answer, or 'gone' when there is none to be had: whoever was asking
// left none, or took too long.
function follow(string $wallet): string {
    $file = NOTES_DIR . '/guard.json';
    $until = microtime(true) + ask_time() + 1;
    while (microtime(true) < $until) {
        usleep(200000);
        $s = json_decode((string) @file_get_contents($file), true);            // written whole or not at all (guard)
        $kept = is_array($s) ? ($s['w'][$wallet] ?? null) : null;
        if (!is_array($kept) || !is_string($kept[0] ?? null) || !is_int($kept[1] ?? null) || $kept[1] <= time()) {
            return 'gone';
        }
        if ($kept[0] !== 'asking') {
            wait_seconds($kept[1] - time());
            return $kept[0];
        }
    }
    return 'gone';
}

// Asks the nodes. Gives [answer, seconds]: 'holder' or 'not-holder'; 'node-busy' with the seconds to leave the node
// alone when no node answered and one of them said "too many requests"; else 'node-error'. Short waits, so a slow
// node does not hold a place on this server for long.
function ask_node(string $address): array {
    $ask = json_encode([
        'jsonrpc' => '2.0',
        'id'      => 1,
        'method'  => 'getTokenAccountsByOwner',
        'params'  => [$address, ['mint' => MINT], ['encoding' => 'jsonParsed', 'commitment' => 'confirmed']],
    ]);
    $busy = 0;                  // above zero: a node said "too many requests"; the shortest rest one of them asked for
    foreach (NODES as $node) {
        $rest = 0;              // what this node's Retry-After header says, in seconds
        $ch = curl_init($node);
        curl_setopt_array($ch, [
            CURLOPT_POST           => true,
            CURLOPT_POSTFIELDS     => $ask,
            CURLOPT_HTTPHEADER     => ['Content-Type: application/json'],
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_CONNECTTIMEOUT => 4,
            CURLOPT_TIMEOUT        => 8,
            CURLOPT_FOLLOWLOCATION => false,
            CURLOPT_USERAGENT      => 'holder-check/1',
            CURLOPT_HEADERFUNCTION => static function ($ch, string $line) use (&$rest): int {
                if (preg_match('/\Aretry-after:\s*(\d{1,6})\s*\z/i', $line, $m)) {
                    $rest = (int) $m[1];
                }
                return strlen($line);
            },
        ]);
        $body = curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_RESPONSE_CODE);
        curl_close($ch);
        $data = is_string($body) ? json_decode($body, true) : null;
        // The node's "too many requests": the HTTP code 429, or the same number as the error in its answer. It is
        // not a failure of the node: it works and wants to be asked less. Its wait is taken, within a minute.
        if ($code === 429 || (is_array($data) && is_array($data['error'] ?? null) && ($data['error']['code'] ?? null) === 429)) {
            $rest = max(1, min(60, $rest > 0 ? $rest : NODE_REST));
            $busy = $busy > 0 ? min($busy, $rest) : $rest;
            continue;
        }
        if ($code !== 200 || !is_array($data) || !isset($data['result']['value']) || !is_array($data['result']['value'])) {
            continue;
        }
        foreach ($data['result']['value'] as $account) {
            $amount = $account['account']['data']['parsed']['info']['tokenAmount']['amount'] ?? '0';
            if (is_string($amount) && ctype_digit($amount) && ltrim($amount, '0') !== '') {
                return ['holder', 0];
            }
        }
        return ['not-holder', 0];
    }
    return $busy > 0 ? ['node-busy', $busy] : ['node-error', 0];
}
