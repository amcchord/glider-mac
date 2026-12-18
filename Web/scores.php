<?php
declare(strict_types=1);

// One SQLite database per installation. It must survive swaps of the public
// directory and must never be downloadable alongside the game.
ini_set('display_errors', '0');
umask(0077);
const BOARD_SIZE = 25;
const MAX_AGE = 30 * 86400;

function respond(int $status, array $result): never {
    http_response_code($status);
    echo json_encode($result, JSON_THROW_ON_ERROR);
    exit;
}

function database(bool $install): PDO {
    $file = getenv('GLIDER_SCORE_DB') ?: '/var/lib/mcchord-glider/scores.sqlite';
    $folder = realpath(dirname($file));
    $root = realpath($_SERVER['DOCUMENT_ROOT'] ?: __DIR__);
    if (!$folder || !$root || str_starts_with($folder . '/', $root . '/') || is_link($file)) {
        throw new RuntimeException('Use a private directory outside the document root.');
    }
    if (!$install && !is_file($file)) throw new RuntimeException('Missing database.');
    $db = new PDO('sqlite:' . $file, null, null, [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_TIMEOUT => 3,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC
    ]);
    if ($install) {
        $db->exec('CREATE TABLE IF NOT EXISTS settings (id INTEGER PRIMARY KEY, secret TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS scores (
                id INTEGER PRIMARY KEY AUTOINCREMENT, house TEXT NOT NULL, flight TEXT UNIQUE NOT NULL,
                name TEXT NOT NULL, points INTEGER NOT NULL, room INTEGER NOT NULL, played INTEGER NOT NULL
            );
            CREATE INDEX IF NOT EXISTS ranking ON scores(house, points DESC, id);
            CREATE TABLE IF NOT EXISTS limits (bucket TEXT PRIMARY KEY, expires INTEGER NOT NULL, posts INTEGER NOT NULL)');
        $db->prepare('INSERT OR IGNORE INTO settings VALUES (1, ?)')->execute([bin2hex(random_bytes(32))]);
    }
    return $db;
}

if (PHP_SAPI === 'cli') {
    if (($argv[1] ?? '') !== 'init') exit(1);
    database(true);
    exit;
}

function board(PDO $db, string $house): array {
    $read = $db->prepare('SELECT name, points, room, played FROM scores
        WHERE house = ? ORDER BY points DESC, id ASC LIMIT ' . BOARD_SIZE);
    $read->execute([$house]);
    return $read->fetchAll();
}

function requestBody(): array {
    $type = strtolower(trim(explode(';', $_SERVER['CONTENT_TYPE'] ?? '')[0]));
    $site = $_SERVER['HTTP_SEC_FETCH_SITE'] ?? 'same-origin';
    if ($site !== 'same-origin' || $type !== 'application/json') respond(403, ['error'=>'origin']);
    $raw = file_get_contents('php://input', false, null, 0, 1025);
    if (strlen($raw) > 1024) respond(413, ['error'=>'size']);
    $data = json_decode($raw, true, 4);
    if (!is_array($data)) respond(400, ['error'=>'request']);
    return $data;
}

function publish(PDO $db, array $body, array $house, string $key, int $now): array {
    $token = $body['ticket'] ?? '';
    $points = $body['points'] ?? null;
    $room = $body['room'] ?? null;
    $name = $body['name'] ?? '';
    if (!is_string($name) || !is_int($points) || $points < 1 || $points > 999999999 ||
        !is_int($room) || $room < 1 || $room > $house['rooms']) respond(400, ['error'=>'score']);
    $name = trim($name, ' ');
    if (!preg_match("/^[\p{L}\p{N}][\p{L}\p{N}\p{M} ._'’\-]{0,19}$/uD", $name)) {
        respond(400, ['error'=>'name']);
    }
    // A flight ticket is scoped to one house. The engine still runs on
    // the client; this prevents duplicate posts, not modified game clients.
    if (!is_string($token) || !preg_match('/^((\d{10})\.[0-9a-f]{32})\.([0-9a-f]{64})$/D', $token, $parts) ||
        !hash_equals(hash_hmac('sha256', $house['id'].':'.$parts[1], $key), $parts[3]) ||
        (int)$parts[2] > $now || (int)$parts[2] < $now-MAX_AGE) respond(403, ['error'=>'flight']);
    $flight = hash('sha256', $token);
    $id = $house['id'];
    // BEGIN IMMEDIATE serializes qualification and replacement. The first
    // player to post a tied score stays ahead, including at the cutoff.
    $db->exec('BEGIN IMMEDIATE');
    $existing = $db->prepare('SELECT id, points FROM scores WHERE flight = ?');
    $existing->execute([$flight]);
    $entry = $existing->fetch();
    $existing->closeCursor();
    if (!$entry) {
        $cutoff = $db->prepare('SELECT COUNT(*) FROM scores WHERE house = ? AND points >= ?');
        $cutoff->execute([$id,$points]);
        $ahead = $cutoff->fetchColumn();
        $cutoff->closeCursor();
        if ($ahead >= BOARD_SIZE) {
            $db->exec('ROLLBACK');
            respond(409, ['error'=>'cutoff']);
        }
        // Short-lived counter; no IP address is saved with an entry.
        $bucket = hash_hmac('sha256', intdiv($now,60).':'.($_SERVER['REMOTE_ADDR'] ?? ''), $key);
        $db->prepare('DELETE FROM limits WHERE expires <= ?')->execute([$now]);
        $db->prepare('INSERT INTO limits VALUES (?,?,1) ON CONFLICT(bucket)
            DO UPDATE SET posts=posts+1')->execute([$bucket,$now+60]);
        $limit = $db->prepare('SELECT posts FROM limits WHERE bucket=?');
        $limit->execute([$bucket]);
        $posts = $limit->fetchColumn();
        $limit->closeCursor();
        if ($posts > 10) {
            $db->exec('ROLLBACK');
            respond(429, ['error'=>'limit']);
        }
        $db->prepare('INSERT INTO scores(house,flight,name,points,room,played)
            VALUES(?,?,?,?,?,?)')->execute([$id,$flight,$name,$points,$room,$now]);
        $entry = ['id'=>(int)$db->lastInsertId(), 'points'=>$points];
        $db->prepare('DELETE FROM scores WHERE house=? AND id NOT IN
            (SELECT id FROM scores WHERE house=? ORDER BY points DESC,id LIMIT '.BOARD_SIZE.')')
            ->execute([$id,$id]);
    }
    $position = $db->prepare('SELECT 1+COUNT(*) FROM scores WHERE house=?
        AND (points>? OR (points=? AND id<?))');
    $position->execute([$id,$entry['points'],$entry['points'],$entry['id']]);
    $rank = (int)$position->fetchColumn();
    $position->closeCursor();
    $result = ['rank'=>$rank, 'scores'=>board($db,$id)];
    $db->exec('COMMIT');
    return $result;
}

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');
header('X-Content-Type-Options: nosniff');
try {
    $method = $_SERVER['REQUEST_METHOD'];
    if (!in_array($method,['GET','POST'],true)) respond(405,['error'=>'method']);
    $id = $_GET['house'] ?? '';
    $houses = json_decode(file_get_contents(__DIR__.'/houses.json'),true,16,JSON_THROW_ON_ERROR);
    $house = null;
    foreach ($houses as $candidate) {
        if ($id === $candidate['id']) $house = $candidate;
    }
    if (!$house) respond(404,['error'=>'house']);
    $db = database(false);
    if ($method === 'GET') respond(200,['scores'=>board($db,$id)]);
    $body = requestBody();
    $key = $db->query('SELECT secret FROM settings WHERE id=1')->fetchColumn();
    if (!$key) throw new RuntimeException('Missing key.');
    $now = time();
    if (($body['action'] ?? '') === 'start') {
        $nonce = $now.'.'.bin2hex(random_bytes(16));
        respond(200,['ticket'=>$nonce.'.'.hash_hmac('sha256',$id.':'.$nonce,$key)]);
    }
    if (($body['action'] ?? '') !== 'post') respond(400,['error'=>'request']);
    respond(200,publish($db,$body,$house,$key,$now));
} catch (Throwable $e) {
    respond(503,['error'=>'unavailable']);
}
