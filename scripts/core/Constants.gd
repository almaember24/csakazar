class_name AtlasConstants
extends RefCounted
## Shared constants for ATLAS AR. No engine singletons are touched here.

const GAME_VERSION := "2.0.0-dev"

enum Team { NONE = -1, RED = 0, BLUE = 1 }
enum GameMode { TEAM_DEATHMATCH = 0, FREE_FOR_ALL = 1, CAPTURE_ZONE = 2, ELIMINATION = 3, PRACTICE = 4 }

const MODE_NAMES := {
	GameMode.TEAM_DEATHMATCH: "Team Deathmatch",
	GameMode.FREE_FOR_ALL: "Free For All",
	GameMode.CAPTURE_ZONE: "Capture The Zone",
	GameMode.ELIMINATION: "Elimination",
	GameMode.PRACTICE: "Practice",
}

const MODE_IDS := {
	"tdm": GameMode.TEAM_DEATHMATCH,
	"ffa": GameMode.FREE_FOR_ALL,
	"ctz": GameMode.CAPTURE_ZONE,
	"elimination": GameMode.ELIMINATION,
	"practice": GameMode.PRACTICE,
}

const MODE_STRINGS := {
	GameMode.TEAM_DEATHMATCH: "tdm",
	GameMode.FREE_FOR_ALL: "ffa",
	GameMode.CAPTURE_ZONE: "ctz",
	GameMode.ELIMINATION: "elimination",
	GameMode.PRACTICE: "practice",
}

const TEAM_NAMES := {
	Team.NONE: "NONE",
	Team.RED: "RED",
	Team.BLUE: "BLUE",
}

const TEAM_COLORS := {
	Team.NONE: Color(0.85, 0.85, 0.85),
	Team.RED: Color(1.0, 0.18, 0.22),
	Team.BLUE: Color(0.93, 0.9, 0.86),
}

## Target classification. Only ACTIVE_CONSENTED players can be hit.
enum TargetState { DETECTED_HUMAN = 0, REGISTERED_PLAYER = 1, ACTIVE_CONSENTED = 2 }

enum TrackingState { UNAVAILABLE = 0, LIMITED = 1, TRACKING = 2 }

enum ARInitResult {
	OK = 0,
	UNSUPPORTED_DEVICE = 1,
	PERMISSION_DENIED = 2,
	CAMERA_FAILURE = 3,
	UNKNOWN_ERROR = 4,
}

const PROTOCOL_VERSION := 1
# Cloudflare gateway; /ws is proxied to the authoritative Node backend.
# The Worker itself must have a healthy BACKEND origin configured.
const DEFAULT_SERVER_URL := "wss://atlas-ar-network.apakutya111.workers.dev/ws"

static func mode_from_string(value: String) -> int:
	var key := value.to_lower()
	if MODE_IDS.has(key):
		return MODE_IDS[key]
	return GameMode.TEAM_DEATHMATCH

static func mode_to_string(mode: int) -> String:
	return MODE_STRINGS.get(mode, "tdm")

static func team_from_string(value: String) -> int:
	match value.to_upper():
		"RED":
			return Team.RED
		"BLUE":
			return Team.BLUE
		_:
			return Team.NONE

static func team_to_string(team: int) -> String:
	return TEAM_NAMES.get(team, "NONE")

static func team_color(team: int) -> Color:
	return TEAM_COLORS.get(team, Color(0.85, 0.85, 0.85))
