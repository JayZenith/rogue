extends RefCounted
## Named for the kind of game you want: STORY, ACTION, SOULSLIKE (easy, medium,
## hard in the code). The same moves and the same tells on all three: what
## changes is how much a mistake costs you and how long you get to answer.
##   STORY      four or five big mistakes.
##   ACTION     the game as it was made.
##   SOULSLIKE  two big hits and you are down, they give you no rest, nothing is
##              handed back. It hits hard; it is never a sponge and never unfair.
## Kept in the settings file.

enum { EASY, MEDIUM, HARD }

const NAMES: Array[String] = ["STORY", "ACTION", "SOULSLIKE"]
const LINES: Array[String] = [
	"Fights go easy on you.",
	"A fair fight.",
	"Two big hits and you're dead.",
]
const HARM: Array[float] = [0.55, 1.0, 1.7] ## how much of a hit gets through
const BITE: Array[float] = [1.4, 1.0, 0.9] ## how much your shots count for
const WARN: Array[float] = [1.25, 1.0, 0.85] ## how long a tell lasts
const REST: Array[float] = [1.3, 1.0, 0.7] ## how long they leave you between attacks
const MEND: Array[float] = [1.5, 1.0, 0.5] ## how much health comes back, when it does
const MOST: float = 80.0 ## no one hit takes more than this: never down from full in one

static var level: int = MEDIUM

static var easy: bool:
	get:
		return level == EASY
	set(on):
		level = EASY if on else MEDIUM

static var hard: bool:
	get:
		return level == HARD


## What a hit of `amount` really takes.
static func hurt(amount: float) -> float:
	return minf(amount * harm(), maxf(MOST, amount))


static func harm() -> float:
	return HARM[level]


static func bite() -> float:
	return BITE[level]


static func warn() -> float:
	return WARN[level]


static func rest() -> float:
	return REST[level]


static func mend() -> float:
	return MEND[level]


## One of three, by level.
static func pick(on_easy: Variant, on_medium: Variant, on_hard: Variant) -> Variant:
	return [on_easy, on_medium, on_hard][level]


static func label() -> String:
	return "MODE:  " + NAMES[level]


## The one plain sentence that goes under it.
static func line() -> String:
	return LINES[level]
