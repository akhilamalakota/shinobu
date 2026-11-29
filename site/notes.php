<?php
// The holders' notes of the coin page (coin.html): one short line per wallet that holds the coin, shown to everyone.
//
// GET gives the notes that are shown, each with its time and a tag that stands for the wallet.
// POST carries a message a wallet signed. Its first line says what it is:
//   "Shinobu holders' note" with a last line "Note: ..." leaves a note, or replaces this wallet's note;
//   "Shinobu holders' note" with a last line "Remove: my note" takes this wallet's note away;
//   "Shinobu notes moderation" with a last line "Do: ..." is a moderator listing, approving or hiding notes.
// Every message is checked the same way (holder-lib.php): it is ours, whole, for this site, recent, signed by the
// wallet it names, and it carries a number this server gave out (GET holder.php?challenge), so it works once.
// Leaving a note also needs the note to keep the rules below and the wallet to hold the coin; how often the Solana
// node is asked for that is limited in holder-lib.php.
//
// A note is shown only after a moderator approved it (APPROVE below). No pattern can tell a scam written in plain
// words from an honest line, and this is the coin's own page, so a person looks first. A note that is replaced
// waits again, and keeps the place in the order it had: nobody gets to the top by writing again.
// An approval is for one version of a note, not for a wallet. Every time a note is written the server gives that
// version a random mark; the moderator's list shows it, their approval names it, and a note that was written again in
// the meantime, even with the same words, has another mark and stays waiting. Otherwise a harmless line could be
// swapped for another one between the moderator's look and their approval. The mark is random and not made from the
// text, because whoever writes both lines could look for two that share a short fingerprint.
// A note that its holder removes is deleted whole, with its time. So where notes are shown at once (APPROVE off),
// removing a note and leaving it again gives it a new time and the top place: that is accepted, and one more reason
// to keep approval on.
// Only so many notes may wait at once (WAITING below). The coin can be moved from wallet to wallet, so one person
// could leave a note from each and bury the moderator's list. With the list full, a note that would add to it is
// refused until a moderator has approved or hidden some; writing again a note that already waits adds nothing and is
// still taken. Notes that are shown are not touched by this.
//
// The moderators are the wallets listed in moderators.txt in the data folder, one address per line. That file is
// put there by hand: it is never part of the site's files, so the list is not public. It may have been saved by any
// editor: marks at its start, spaces and comments after a # are ignored. A moderator approves or hides
// by signing a message with that wallet. No password exists. Hiding takes the note away and stops its wallet from
// leaving another.
//
// What is stored, in the data folder: the note, the time it first arrived, whether it is approved. Not the wallet
// address, which is never shown either: a note here would tie a person's wallet to this site in public. To keep one
// note per wallet the store uses a keyed hash of the address as the wallet's name; the key is 32 random bytes that
// exist only in the data folder. The page shows the first eight characters of the name as the note's tag. If the key
// file is lost, old notes can no longer be matched to their wallets: those wallets could then leave a second note
// and could not remove or replace the old one, which a moderator would have to hide.
// The data folder is beside the website's folder, not inside it, for two reasons: a deploy replaces the website's
// folder, and nobody should be able to download the files as they are.
//
// Without the moderator's wallet at hand, a note can also be taken down by putting its tag on a line of
// notes-hide.txt, which ships with the site, or by deleting its entry in the hosting's file manager.
declare(strict_types=1);
require_once __DIR__ . '/holder-lib.php';

const TITLE     = "Shinobu holders' note";       // first line of the message that leaves or removes a note
const MODERATES = 'Shinobu notes moderation';     // first line of a moderator's message
const LONGEST   = 120;                              // characters in a note
const SHOWN     = 200;                              // notes given to the page: the newest
const KEPT      = 5000;                             // notes kept in all (hidden wallets don't count); then wallets without one are refused
// Whether a note waits for a moderator, and how many may wait at once. A test on the developer's machine sets its own
// before this file loads; a visitor's request can't. (The data folder, NOTES_DIR, is named in holder-lib.php.)
if (!defined('APPROVE')) {
    define('APPROVE', true);
}
if (!defined('WAITING')) {
    define('WAITING', 200);
}
// Words a note may not contain. The same list and rules as the apps' filter for the Everyone chat
// (app/src/main/java/it/blackout/mesh/WordFilter.kt): space-separated, a trailing * matches any word that starts so.
const WORDS = 'fuck* motherfuck* shit* bitch* bastard* asshole* cunt* dickhead* wanker* twat* whore* slut* porn* blowjob* dildo* cumshot* nigger* nigga* faggot* kike* spic spics wetback* tranny trannies gook gooks retard retards retarded paki pakis cazz* minchi* vaffanculo* fanculo* stronz* coglion* puttana puttane puttaniere troia troie frocio froci ricchion* culatton* porcodio dioporco porcamadonna';
// Words that scams on a coin's page are made of. Same rules as above.
const SCAMS = 'telegram* discord* whatsapp* airdrop* giveaway* presale* dm dms ca contract* migrat* v2 v3 newcoin newtoken';

function answer(array $data, int $code = 200): void {
    http_response_code($code);
    header('Content-Type: application/json');
    header('Cache-Control: no-store');
    // An answer that means "later" says how many seconds (holder-lib.php). Where notes have to be worked through
    // first, nobody knows how long that takes: an hour is said.
    if (in_array($data['state'] ?? '', ['waiting-full', 'full'], true)) {
        wait_seconds(3600);
    }
    wait_header($code);
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES), "\n";
    exit;
}

// The key the wallets' names are made with (data_key) and the names themselves (name_of) are in holder-lib.php.
// The part of a name the page shows.
function tag(string $name): string {
    return substr($name, 0, 8);
}
// The mark of one version of a note: 16 random characters, made when the note is written. A moderator's approval
// names it, so it holds for the version they read and no other. The writer can neither choose nor guess it.
function new_mark(): string {
    return bin2hex(random_bytes(8));
}

// One thing per line of a list file, without empty lines and lines that start with #.
function lines(string $file): array {
    $out = [];
    foreach (@file($file, FILE_IGNORE_NEW_LINES) ?: [] as $line) {
        $line = trim($line);
        if ($line !== '' && $line[0] !== '#') {
            $out[] = $line;
        }
    }
    return $out;
}
// The notes notes-hide.txt takes down: by the tag the page shows, or by the whole name.
function hidden(): array {
    return array_fill_keys(array_map('strtolower', lines(__DIR__ . '/notes-hide.txt')), true);
}
function is_hidden(array $hidden, string $name): bool {
    return isset($hidden[$name]) || isset($hidden[tag($name)]);
}
function is_moderator(string $address): bool {
    foreach (@file(NOTES_DIR . '/moderators.txt', FILE_IGNORE_NEW_LINES) ?: [] as $line) {
        // Whatever the editor added: a mark at the start of the file, a comment, spaces, a second kind of line end.
        $line = explode('#', $line, 2)[0];
        if (preg_replace('/[^1-9A-HJ-NP-Za-km-z]/', '', $line) === $address) {
            return true;
        }
    }
    return false;
}

// The stored notes: the wallet's name => ['t' => when it first arrived, 'n' => the note, 'ok' => approved, 'v' => the
// mark of this version]. A wallet that was hidden keeps an entry ['t' => ..., 'x' => true] and no note.
function load(): array {
    $all = json_decode((string) @file_get_contents(NOTES_DIR . '/notes.json'), true);
    return is_array($all) && isset($all['notes']) && is_array($all['notes']) ? $all['notes'] : [];
}
// Opens the store for one writer. Gives the lock to keep until the script ends, or null.
function open_store() {
    if (!is_dir(NOTES_DIR) && !@mkdir(NOTES_DIR, 0700, true) && !is_dir(NOTES_DIR)) {
        return null;
    }
    $lock = @fopen(NOTES_DIR . '/notes.lock', 'c');
    return $lock !== false && flock($lock, LOCK_EX) ? $lock : null;
}
// Writes the notes: the file is swapped in whole, so a reader never sees half of it.
function save(array $notes): bool {
    $out = json_encode(['v' => 3, 'notes' => $notes], JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    $file = NOTES_DIR . '/notes.json';
    return $out !== false && file_put_contents($file . '.tmp', $out . "\n", LOCK_EX) !== false && rename($file . '.tmp', $file);
}
// The notes as rows for a page, newest first. $all also gives the ones that wait, for a moderator.
function rows(array $notes, bool $all): array {
    $hidden = hidden();
    $rows = [];
    foreach ($notes as $name => $note) {
        $name = (string) $name;
        if (!is_array($note) || !is_string($note['n'] ?? null) || !empty($note['x']) || is_hidden($hidden, $name)) {
            continue;
        }
        $ok = !empty($note['ok']);
        if (!$ok && !$all) {
            continue;
        }
        $row = ['i' => tag($name), 't' => (int) ($note['t'] ?? 0), 'n' => $note['n']];
        $rows[] = $all ? $row + ['ok' => $ok, 'v' => (string) ($note['v'] ?? '')] : $row;
    }
    usort($rows, static fn(array $a, array $b): int => $b['t'] <=> $a['t']);
    return $rows;
}
// True if a note from this wallet can't be taken because too many wait for a moderator already: as many as their
// list shows waiting. A wallet whose own note waits may write it again, since that adds nothing.
function queue_full(array $notes, string $name): bool {
    $own = $notes[$name] ?? null;
    if (!APPROVE || (is_array($own) && is_string($own['n'] ?? null) && empty($own['ok']) && empty($own['x']))) {
        return false;
    }
    return count(array_filter(rows($notes, true), static fn(array $row): bool => !$row['ok'])) >= WAITING;
}

// True if the text has a word of the list, also when written in capitals, with accents, l33t or stretched.
function has_word(string $list, string $text): bool {
    static $made = [];
    if (!isset($made[$list])) {
        $exact = $starts = [];
        foreach (explode(' ', $list) as $word) {
            if (substr($word, -1) === '*') {
                $starts[] = substr($word, 0, -1);
            } else {
                $exact[$word] = true;
            }
        }
        $made[$list] = [$exact, $starts];
    }
    [$exact, $starts] = $made[$list];
    $listed = static function (string $key) use ($exact, $starts): bool {
        if (isset($exact[$key])) {
            return true;
        }
        foreach ($starts as $start) {
            if (strncmp($key, $start, strlen($start)) === 0) {
                return true;
            }
        }
        return false;
    };
    // Accents are taken off the letters first, where this PHP can do it.
    $plain = class_exists('Normalizer') ? (string) Normalizer::normalize($text, Normalizer::FORM_D) : $text;
    $plain = (string) preg_replace('/\p{Mn}+/u', '', $plain);
    preg_match_all('/[\p{L}\p{N}@$]+/u', $plain, $tokens);
    foreach ($tokens[0] as $token) {
        if (!preg_match('/\p{L}/u', $token)) {
            continue;
        }
        $key = strtr(strtolower($token), ['0' => 'o', '1' => 'i', '3' => 'e', '4' => 'a', '5' => 's', '7' => 't', '@' => 'a', '$' => 's']);
        $key = (string) preg_replace('/[^a-z]/', '', $key);
        if ($key === '') {
            continue;
        }
        if ($listed($key) || $listed(strtolower($token))) {            // the second catches words with digits, like "v2"
            return true;
        }
        if (preg_match('/(.)\1\1/', $key)                              // stretched: runs of three or more letters
            && ($listed((string) preg_replace('/(.)\1{2,}/', '$1$1', $key)) || $listed((string) preg_replace('/(.)\1{2,}/', '$1', $key)))) {
            return true;
        }
    }
    return false;
}

// Why a note can't be kept, or '' when it can.
function refuse(string $note): string {
    if ($note === '' || !preg_match('//u', $note) || $note !== trim($note)) {
        return 'bad-note';                                             // empty, not text, or spaces at an end
    }
    if (preg_match('/[\p{C}\p{Zl}\p{Zp}]/u', $note)) {
        return 'bad-note';                                             // more than one line, or invisible characters
    }
    if (preg_match_all('/./us', $note) > LONGEST) {
        return 'too-long';
    }
    // Letters that only look like plain ones (full width letters, a dot that is not the full stop) are made plain
    // before the tests, where this PHP can do it. Without that, the commonest of them are refused outright.
    if (class_exists('Normalizer')) {
        $look = (string) Normalizer::normalize($note, Normalizer::FORM_KC);
    } elseif (preg_match('/[\x{FF01}-\x{FF5E}\x{2024}\x{FE52}\x{FF61}]/u', $note)) {
        return 'no-links';
    } else {
        $look = $note;
    }
    // No links, no names to write to, no wallet or contract addresses: this is where scams would go.
    if (preg_match('~https?:|www\.|[\p{L}\p{N}-]+\.\p{L}{2,}|@[\p{L}\p{N}_]{2,}|[1-9A-HJ-NP-Za-km-z]{32,}|0x[0-9a-f]{20,}|\b(dot|d0t|punto|punkt)\s*(com|net|org|io|xyz|app|fun|gg|me|co|ru|cn|info|link|top|site|online)\b~iu', $look)) {
        return 'no-links';
    }
    // An address written in pieces. Three signs: the coin's own address when everything but letters and digits is
    // taken out; one long word that mixes digits, capitals and small letters; or four words that mix digits and
    // letters, which plain sentences don't have.
    if (stripos((string) preg_replace('/[^\p{L}\p{N}]+/u', '', $look), MINT) !== false) {
        return 'no-links';
    }
    preg_match_all('/[\p{L}\p{N}]+/u', $look, $pieces);
    $mixed = 0;
    foreach ($pieces[0] as $piece) {
        if (!preg_match('/\d/', $piece) || !preg_match('/\p{L}/u', $piece)) {
            continue;
        }
        $mixed++;
        if ($mixed >= 4 || (strlen($piece) >= 12 && preg_match('/[A-Z]/', $piece) && preg_match('/[a-z]/', $piece))) {
            return 'no-links';
        }
    }
    if (has_word(WORDS, $look) || has_word(SCAMS, $look)) {
        return 'offensive';
    }
    return '';
}

$method = $_SERVER['REQUEST_METHOD'] ?? '';

if ($method === 'GET') {
    $rows = rows(load(), false);
    // "store" says whether a note could be saved here, so a broken folder shows before a holder tries.
    $folder = is_dir(NOTES_DIR) ? NOTES_DIR : dirname(NOTES_DIR);
    answer(['v' => 1, 'count' => count($rows), 'notes' => array_slice($rows, 0, SHOWN),
            'store' => is_dir($folder) && is_writable($folder) ? 'ready' : 'closed', 'approval' => APPROVE]);
}
if ($method !== 'POST') {
    answer(['state' => 'get-or-post'], 405);
}

// A page of another site has no business posting here (same_site in holder-lib.php).
if (!same_site()) {
    answer(['state' => 'other-site'], 403);
}

$in = read_signed(900);
if ($in === null) {
    answer(['state' => 'bad-request'], 400);
}
[$address, $message, $signature] = $in;

/* ---- A moderator: list, approve, hide ---- */
if (strncmp($message, MODERATES . "\n", strlen(MODERATES) + 1) === 0) {
    // "approve" names each note by its tag and the mark of the version that was read, at most 25 in one message
    // (more would not fit in it); "hide" names notes by their tag alone.
    $orders = '/\ADo: (list|(approve)((?: [0-9a-f]{8}\.[0-9a-f]{16}){1,25})|(hide)((?: [0-9a-f]{8}){1,60}))\n\z/';
    // The signature comes first. Only whoever holds a wallet's key may learn whether that wallet is a moderator:
    // asked the other way round, anyone could try addresses and find out whose wallet moderates.
    [$state, $rest] = check_signed(MODERATES, $address, $message, $signature, $orders);
    if ($state !== 'ok') {
        answer(['state' => $state], CODES[$state]);
    }
    if (!is_moderator($address)) {
        answer(['state' => 'not-moderator'], 403);
    }
    preg_match($orders, $rest, $m);
    if ($m[1] === 'list') {
        answer(['state' => 'ok', 'notes' => rows(load(), true)]);
    }
    $lock = open_store();
    if ($lock === null) {
        answer(['state' => 'store-error'], 500);
    }
    $approve = ($m[2] ?? '') === 'approve';
    $asked = [];                                // tag => the mark of the version the moderator read ('' for hide)
    foreach (explode(' ', trim($approve ? $m[3] : $m[5])) as $one) {
        [$tag, $print] = explode('.', $one . '.');
        $asked[$tag] = $print;
    }
    $notes = load();
    $done = $changed = 0;
    foreach ($notes as $name => $note) {
        $tag = tag((string) $name);
        if (!isset($asked[$tag]) || !is_array($note) || !empty($note['x'])) {
            continue;
        }
        if (!$approve) {
            $notes[$name] = ['t' => (int) ($note['t'] ?? time()), 'x' => true];   // the note goes, the wallet stays out
            $done++;
        } elseif (is_string($note['n'] ?? null)) {
            if (!is_string($note['v'] ?? null) || !hash_equals($note['v'], $asked[$tag])) {
                $changed++;                     // written again since the moderator read it: it keeps waiting
                continue;
            }
            $note['ok'] = true;
            $notes[$name] = $note;
            $done++;
        }
    }
    if ($done > 0 && !save($notes)) {
        answer(['state' => 'store-error'], 500);
    }
    answer(['state' => 'ok', 'done' => $done, 'changed' => $changed, 'notes' => rows($notes, true)]);
}

/* ---- A holder: leave a note, or take one's own away ---- */
[$state, $rest] = check_signed(TITLE, $address, $message, $signature, '/\A(?:Note: [^\r\n]+|Remove: my note)\n\z/');
if ($state !== 'ok') {
    answer(['state' => $state], CODES[$state]);
}

if ($rest === "Remove: my note\n") {
    // Whoever left a note can take it away, also after selling the coin: the node is not asked.
    if (!is_dir(NOTES_DIR)) {
        answer(['state' => 'none']);
    }
    $lock = open_store();
    $key = $lock === null ? null : data_key(false);
    if ($lock === null) {
        answer(['state' => 'store-error'], 500);
    }
    $notes = load();
    $name = $key === null ? '' : name_of($address, $key);
    if ($name === '' || !isset($notes[$name]) || !empty($notes[$name]['x'])) {
        answer(['state' => 'none']);
    }
    unset($notes[$name]);
    if (!save($notes)) {
        answer(['state' => 'store-error'], 500);
    }
    answer(['state' => 'removed']);
}

// What was signed is what is kept: the note is the message's last line.
if (!preg_match('/\ANote: ([^\r\n]+)\n\z/', $rest, $m)) {
    answer(['state' => 'bad-message'], 400);
}
$note = $m[1];
$why = refuse($note);
if ($why !== '') {
    answer(['state' => $why], 400);
}
$key = data_key(false);                 // there is none before the first note, and then nobody is hidden either
if ($key !== null) {
    $name = name_of($address, $key);
    $notes = load();
    if (is_hidden(hidden(), $name) || !empty($notes[$name]['x'])) {
        answer(['state' => 'blocked'], 403);
    }
    // Too many notes wait already: say so before the node is asked. It is looked at again below, with the store held.
    if (queue_full($notes, $name)) {
        answer(['state' => 'waiting-full'], 429);
    }
}
$state = holds_coin($address);
if ($state !== 'holder') {
    answer(['state' => $state], CODES[$state] ?? 403);
}

$lock = open_store();
$key = $lock === null ? null : data_key(true);
if ($key === null) {
    answer(['state' => 'store-error'], 500);
}
$name = name_of($address, $key);
$notes = load();
if (!empty($notes[$name]['x'])) {
    answer(['state' => 'blocked'], 403);
}
if (queue_full($notes, $name)) {
    answer(['state' => 'waiting-full'], 429);
}
// A hidden wallet keeps an entry so that it stays out, but that is not a note and does not count. Such entries come
// only from a moderator's own hiding, 60 at most in one signed message.
if (!isset($notes[$name]) && count(array_filter($notes, static fn($one): bool => is_array($one) && empty($one['x']))) >= KEPT) {
    answer(['state' => 'full'], 503);
}
// A replaced note keeps the time of the first one, so writing again does not move it to the top.
$notes[$name] = ['t' => (int) ($notes[$name]['t'] ?? time()), 'n' => $note, 'ok' => !APPROVE, 'v' => new_mark()];
if (!save($notes)) {
    answer(['state' => 'store-error'], 500);
}
answer(['state' => 'saved', 'shown' => !APPROVE]);
