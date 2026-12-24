extends RefCounted
## Easy or medium. Medium is the game as it was made; easy hits you less, and
## what you shoot goes down sooner. Kept in the settings file.

const HARM: float = 0.85 ## how much of a hit gets through on easy
const BITE: float = 1.25 ## how much more your shots count for on easy

static var easy: bool = false


static func harm() -> float:
	return HARM if easy else 1.0


static func bite() -> float:
	return BITE if easy else 1.0


static func label() -> String:
	return "DIFFICULTY:  " + ("EASY" if easy else "MEDIUM")
