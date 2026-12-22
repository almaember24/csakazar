# ATLAS AR — Network protocol (v1)

Transport: WebSocket (`ws://` dev, `wss://` prod), JSON text frames.
Envelope: `{"t": "<type>", "d": { ... }, "v": 1}` (`t` = type, `d` = data object, `v` = protocol version).
Code: client `scripts/multiplayer/Protocol.gd`, server `backend/src/protocol.ts` (subset checked by `backend/tests/compat.test.ts`).

REST (HTTP, same server/port):

| Method | Path | Response |
|---|---|---|
| GET | `/health` | `{ "ok": true, "service": "atlas-ar-backend", "version": "1.0.0" }` |
| GET | `/api/status` | service status: version, uptime, connected clients, rooms, active matches, db driver |
| GET | `/api/versions` | `{ protocol: 1, minClient: "1.0.0", server: "1.0.0", game: "1.0.0" }` |
| GET | `/api/leaderboard?mode=<mode>&limit=<n>` | top entries `[{ rank, playerId, name, score, kills, wins, ... }]` |
| GET | `/api/profile/:id` | public profile + stats (404 if unknown) |

## Client → Server

| `t` | `d` fields | Meaning |
|---|---|---|
| `auth_guest` | `{ token?: string, name?: string }` | Create guest account (no token) or resume with token. Reply: `auth_ok`. |
| `rename` | `{ name }` | Change display name (1–20 chars). Reply: `profile`. |
| `get_profile` | `{}` | Reply: `profile`. |
| `get_leaderboard` | `{ mode?, limit? }` | Reply: `leaderboard`. |
| `create_room` | `{ mode, weapon?, maxPlayers? }` | Create room in mode (`tdm`, `ffa`, `ctz`, `elimination`). Reply: `room_state`. |
| `join_room` | `{ code }` | Join room by 6-char code. Reply: `room_state` or `error`. |
| `leave_room` | `{}` | Leave current room. Reply: `room_left`. |
| `quick_match` | `{ mode }` | Enter matchmaking queue. Reply: `queue_state`. |
| `cancel_queue` | `{}` | Leave queue. Reply: `queue_state`. |
| `set_consent` | `{ consented: bool }` | Update AR/consent state stored in the profile and broadcast in room. Reply: `profile`. |
| `set_ready` | `{ ready: bool, weapon? }` | Ready up in room. Broadcast: `room_state`. |
| `set_weapon` | `{ weapon }` | Select weapon id (validated against WeaponDB/weapons.ts). Reply: `room_state` / `profile`. |
| `start_match` | `{}` | Host starts the match (all players ready & consented). Broadcast: `match_start`. |
| `position` | `{ pos: [x,y,z], rot: [x,y,z,w], ts }` | Player pose in match. Throttled client-side; server clamps speed (anti-teleport) and rebroadcasts in `match_state`. |
| `fire` | `{ origin:[x,y,z], dir:[x,y,z], weapon, seq }` | Request to fire. Server validates mag/cooldown, range, cone against target hit zones. Reply: `shot_result`. |
| `reload` | `{}` | Reload weapon. Broadcast in `match_state`. |
| `ping` | `{ ts }` | Reply: `pong` with same `ts` (RTT). |

## Server → Client

| `t` | `d` fields | Meaning |
|---|---|---|
| `welcome` | `{ protocol, server, clientId?, ts }` | First message after connection. |
| `auth_ok` | `{ token, profile }` | Authenticated; token is stored by client for reconnect. |
| `profile` | `{ profile }` | `{ id, name, consented, stats: {kills, deaths, assists, bestStreak, shots, hits, matches, wins, score}, weapon? }` |
| `leaderboard` | `{ mode, entries: [ ... ] }` | Leaderboard slice. |
| `room_state` | `{ room: { code, mode, hostId, state: "lobby"\|"in_match", maxPlayers, players: [{ id, name, team, ready, consented, connected, weapon }] } }` | Full room snapshot (also sent on join/leave/ready/consent changes). |
| `room_left` | `{}` | Left room. |
| `queue_state` | `{ mode, inQueue, position?, players? }` | Matchmaking state; when a match is formed the server creates a room and the player receives `room_state`. |
| `match_start` | `{ matchId, mode, roomCode, durationSec, scoreLimit, players: [{ id, name, team, weapon, spawn:[x,y,z] }] }` | Match begins. Team: `0` RED, `1` BLUE, `-1` none. |
| `match_state` | `{ matchId, t, phase, scores: [red, blue], zone?: { pos, radius, owner }, players: [{ id, pos, rot, health, shield, alive, weapon, ammo, reloading }] }` | Authoritative state snapshot (10 Hz). |
| `match_event` | `{ event, ... }` | `hit`, `kill`, `assist`, `streak`, `zone_capture`, `respawn`, `player_left`, `player_rejoined`. |
| `shot_result` | `{ seq, hit, targetId?, zone?, damage?, shieldDamage?, killed?, ammo, reason? }` | Result of a `fire` request; `reason` explains rejections (`cooldown`, `empty`, `range`, `no_line_of_sight`, `not_consented`, `dead`). |
| `damage` | `{ amount, shieldAbsorbed, health, by, zone, killed }` | Sent to the victim (and `shot_result` to the shooter). |
| `match_end` | `{ matchId, winnerTeam, scores, players: [{ id, name, kills, deaths, assists, bestStreak, score, xp? }] }` | Final results; stats are persisted to profiles/leaderboards. |
| `pong` | `{ ts, serverTs }` | Reply to `ping`. |
| `error` | `{ code, message, ref? }` | `code` ∈ `bad_request`, `unauthorized`, `not_in_room`, `room_full`, `room_not_found`, `invalid_state`, `rate_limited`, `version_mismatch`. |

## Rules and constants (shared with gameplay)

* Protocol version `1`; the server rejects envelopes with an unknown `t` or `v != 1` (`version_mismatch`).
* Weapons (ids `standard`, `rapid`, `heavy`, `precision`, `experimental`) match `scripts/combat/WeaponDB.gd`; stats mirrored in `backend/src/combat/weapons.ts`.
* Modes: `tdm` (first to 75 kills or 10 min), `ffa` (first to 30 kills), `ctz` (first to 60 points, +1/s while one team holds the 3 m zone), `elimination` (best of rounds, no respawn in round), `practice` (offline / not matchmade).
* Combat validation on the server: fire cooldown per weapon, magazine/ammo and reload time, max range, hit cone vs target hit zones, consent (`ACTIVE_CONSENTED`) and aliveness of target, movement speed clamp. Invalid hits are rejected with a `reason`.
* Reconnect: on WebSocket close the player stays in room/match for a 30 s grace period (`connected=false`); after `auth_guest` with the stored token the client receives `room_state`/`match_state` again and the seat is restored (`player_rejoined` event). After the grace period the player is removed and counted as left.

## Example exchange

```
C: {"t":"auth_guest","d":{"name":"Nova"},"v":1}
S: {"t":"auth_ok","d":{"token":"<hmac-signed>","profile":{...}},"v":1}
C: {"t":"create_room","d":{"mode":"tdm"},"v":1}
S: {"t":"room_state","d":{"room":{"code":"K7Q2MX","mode":"tdm","state":"lobby",...}},"v":1}
C: {"t":"set_consent","d":{"consented":true},"v":1}
C: {"t":"set_ready","d":{"ready":true,"weapon":"standard"},"v":1}
C: {"t":"start_match","d":{},"v":1}
S: {"t":"match_start","d":{"matchId":"...","mode":"tdm","players":[...]},"v":1}
```
