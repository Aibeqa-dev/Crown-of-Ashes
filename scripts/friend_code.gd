extends RefCounted
## A short code that leads a friend to the host through Steam, such as "7K3QD-0XW5M".
## It holds the host's Steam account number and a secret of the open world, so an old code does not open a new world.
## The last character is a check digit (Luhn, base 32) that catches typing mistakes.

# Crockford's base 32: no letters that look like digits.
const SIGNS := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const LOOKALIKES := {"O": "0", "I": "1", "L": "1"}
const LENGTH := 10
const GROUP := 5
const BITS_PER_SIGN := 5
const SECRET_BITS := 13
const SECRETS := 1 << SECRET_BITS
const LAST_ACCOUNT := 0xFFFFFFFF
# What Steam adds to the account number of a person to get the full Steam ID.
const PERSON := 76561197960265728

static func make(steam_id: int, secret: int) -> String:
	var account := steam_id - PERSON
	if account <= 0 or account > LAST_ACCOUNT or secret < 0 or secret >= SECRETS:
		return ""
	var value := account << SECRET_BITS | secret
	var text := ""
	for _index in LENGTH - 1:
		text = SIGNS[value % SIGNS.length()] + text
		value >>= BITS_PER_SIGN
	return _grouped(text + SIGNS[_check_digit(text)])

## Whether the player meant a code. An address has dots or a port, and a computer name rarely has exactly this length.
static func resembles(typed: String) -> bool:
	var text := _plain(typed)
	if text.length() != LENGTH:
		return false
	for sign_ in text:
		if not sign_ in SIGNS:
			return false
	return true

## The code as the game writes it, or an empty text if it was mistyped.
static func tidy(typed: String) -> String:
	return "" if read(typed).is_empty() else _grouped(_plain(typed))

## Returns {"steam_id", "secret"}, or an empty dictionary if this is not a valid code.
static func read(typed: String) -> Dictionary:
	if not resembles(typed):
		return {}
	var text := _plain(typed)
	if SIGNS.find(text[-1]) != _check_digit(text.left(-1)):
		return {}
	var value := 0
	for sign_ in text.left(-1):
		value = value << BITS_PER_SIGN | SIGNS.find(sign_)
	var account := value >> SECRET_BITS
	if account <= 0 or account > LAST_ACCOUNT:
		return {}
	return {"steam_id": PERSON + account, "secret": value % SECRETS}

static func _plain(typed: String) -> String:
	var text := typed.strip_edges().to_upper()
	if text.length() == LENGTH + 1 and text[GROUP] in "- ":
		text = text.erase(GROUP)
	for sign_: String in LOOKALIKES:
		text = text.replace(sign_, LOOKALIKES[sign_])
	return text

static func _grouped(text: String) -> String:
	return text.insert(GROUP, "-")

static func _check_digit(text: String) -> int:
	var base := SIGNS.length()
	var sum := 0
	for index in text.length():
		var digit := SIGNS.find(text[-1 - index])
		if index % 2 == 0:
			digit = digit * 2 / base + digit * 2 % base
		sum += digit
	return (base - sum % base) % base
