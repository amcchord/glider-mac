[Handbook](../README.md) · [Playing and posting](../guide/play.md#saves-and-scores) · [Web build](../../Web/README.md)

# Host a global board

A static server runs the game, editor, local saves and personal scores. For shared boards, serve [scores.php](../../Web/scores.php) through PHP with PDO SQLite, on the **same origin** as the game. The PHP process needs read access to the packed `houses.json` and write access to a private directory **outside** the document root. No accounts or external service are required.

## Local test

[Build the web player](build.md#browser) first. From the repository root, with PHP 8.3 or later and Playwright WebKit installed:

```sh
php -l Web/scores.php
node Web/check-scores.mjs
```

The integration check launches a loopback server with its own database under `DerivedData/Web/`. It tests the cutoff, rejected requests, duplicate submissions and isolation between houses. A WebKit player finishes a flight and posts a name. A second browser checks the result. This script never targets the public site.

For a manual test, stop the static server first. Run the following in one terminal:

```sh
mkdir -p -m 700 DerivedData/Web/local-scores
export GLIDER_SCORE_DB="$PWD/DerivedData/Web/local-scores/scores.sqlite"
php DerivedData/Web/site/scores.php init
php -S 127.0.0.1:8767 -t DerivedData/Web/site
```

Open [the game](http://127.0.0.1:8767/). In a second terminal run:

```sh
curl -fsS 'http://127.0.0.1:8767/scores.php?house=classic-the-house'
```

Expect `{"scores":[]}` on a new database. Repeating `init` preserves scores and the signing secret. The CLI and web process must use the same database. Don’t put it in the packed site or source ZIP.

## Protocol

All requests specify a catalog ID, such as `scores.php?house=pro-slumberland`. Use the generated IDs rather than display names. The player never sends a local house, checkpoint or game file.

| Request | Response |
| --- | --- |
| GET | `scores` array in rank order. Each row has `name`, `points`, `room` and `played` (Unix seconds). |
| POST JSON with `action: "start"` | A short, signed flight ticket scoped to the house, valid for 30 days. No score row is created. |
| POST JSON with `action: "post"`, `ticket`, `name`, `points` and `room` | The player’s one-based `rank` and refreshed `scores`. Only sent after the player chooses **Post score**. |

The client checks eligibility against a fresh list. At submission the server takes a SQLite write lock, checks the rank again, inserts and trims to 25. Scores sort high to low, then by insertion order. An equal score at a full board’s cutoff doesn’t displace the earlier entry. Repeating an accepted ticket while its entry is present returns that entry’s current rank.

Names start with a letter or number and allow up to 20 characters. Scores must be positive integers. Room numbers are the one-based positions shown in the picker, not indices into a sparse house file. The database stores a hash of the ticket and uses a keyed per-minute address bucket for throttling. It does not attach IP addresses to scores. Expired buckets are cleared on subsequent successful writes.

## Failures and limits

- **404**: unknown house. Check that the endpoint and catalog come from the same build.
- **400 / 403 / 413**: invalid data, origin, ticket or body size. Send same-origin JSON.
- **409**: another entry has taken the last spot. **429**: a client address has already posted ten scores in the current minute.
- **503**: check PDO SQLite, database initialization and directory access. A response containing PHP source instead of JSON means the server isn’t executing PHP.
- The game runs in the browser. A signed ticket limits duplicate posts but cannot prove the score came from unmodified gameplay. Treat these as casual scores, not verified competition results.

The database contains player names and the signing secret. Back it up separately using SQLite’s backup facility. A code rollback should leave that directory alone.
