extends RefCounted
## Carries world snapshots to one guest as changes since a snapshot that the guest confirmed.
## A whole snapshot takes many packets and is lost with any one of them. The changes usually fit
## in a single packet, so a poor connection costs far fewer frames and much less traffic.

const PAYLOAD := 1050
const PARTS_LIMIT := 96
const DECODE_LIMIT := 2 * 1024 * 1024
# A bigger update is sent reliably, because losing one of many packets would waste all of them.
const LOOSE_PARTS := 3
const HISTORY := 24
const KEPT_FRAMES := 128
const UNFINISHED := 4

## Host side: the snapshot that the changes are counted from, and those not confirmed yet.
class Sender extends RefCounted:
	var serial := 0
	var base := 0
	var base_frame := {}
	var pending := {}

	## Returns {"serial", "bytes", "reliable"}. The frame may refer to live records, so whatever has changed is copied.
	func pack(live: Dictionary) -> Dictionary:
		var frame := {}
		serial += 1
		var body: Dictionary
		if base > 0:
			body = Patch.between(base_frame, live, frame)
		else:
			frame = live.duplicate(true)
			body = frame
		var bytes := var_to_bytes([base, body]).compress(FileAccess.COMPRESSION_DEFLATE)
		var reliable := base == 0 or bytes.size() > PAYLOAD * LOOSE_PARTS
		if reliable:
			# The guest is certain to get this one, so the next changes can start from it at once.
			_rebase(serial, frame)
		else:
			pending[serial] = frame
			if pending.size() > HISTORY:
				pending.erase(pending.keys()[0])
		return {"serial": serial, "bytes": bytes, "reliable": reliable}

	func confirm(received: int) -> void:
		if pending.has(received):
			_rebase(received, pending[received])

	func _rebase(at: int, frame: Dictionary) -> void:
		base = at
		base_frame = frame
		for old: int in pending.keys():
			if old <= at:
				pending.erase(old)

## Guest side: gathers packets and restores whole snapshots.
class Receiver extends RefCounted:
	var latest := 0
	var frames := {}
	var unfinished := {}

	## Returns the compressed update once its last part has arrived, otherwise an empty array.
	func gather(serial: int, index: int, total: int, bytes: PackedByteArray) -> PackedByteArray:
		var empty := PackedByteArray()
		if serial <= latest or total < 1 or total > PARTS_LIMIT or index < 0 or index >= total:
			return empty
		if bytes.is_empty() or bytes.size() > PAYLOAD:
			return empty
		# Packets of neighbouring updates can overtake each other, so several are gathered at a time.
		if not unfinished.has(serial):
			if unfinished.size() >= UNFINISHED:
				var oldest: int = unfinished.keys().min()
				if serial < oldest:
					return empty
				unfinished.erase(oldest)
			unfinished[serial] = {"total": total, "parts": {}}
		var update: Dictionary = unfinished[serial]
		if update.total != total:
			return empty
		update.parts[index] = bytes
		if update.parts.size() < total:
			return empty
		var whole := PackedByteArray()
		for part in total:
			whole.append_array(update.parts[part])
		unfinished.erase(serial)
		return whole

	## Returns the restored snapshot, or an empty dictionary if the update is late, damaged or has no base here.
	func restore(serial: int, bytes: PackedByteArray) -> Dictionary:
		if serial <= latest or bytes.is_empty() or bytes.size() > PAYLOAD * PARTS_LIMIT:
			return {}
		var decoded := bytes.decompress_dynamic(DECODE_LIMIT, FileAccess.COMPRESSION_DEFLATE)
		if decoded.is_empty():
			return {}
		var update: Variant = bytes_to_var(decoded)
		if not update is Array or update.size() != 2 or not update[0] is int or not update[1] is Dictionary:
			return {}
		var base: int = update[0]
		if base != 0 and not frames.has(base):
			return {}
		var frame: Dictionary = update[1] if base == 0 else Patch.apply(frames[base], update[1])
		for old: int in frames.keys():
			if old < base or frames.size() > KEPT_FRAMES and old != base:
				frames.erase(old)
		for old: int in unfinished.keys():
			if old <= serial:
				unfinished.erase(old)
		frames[serial] = frame
		latest = serial
		# The caller may change its copy, while later updates still need the original.
		return frame.duplicate(true)

class Patch extends RefCounted:
	## What turns `before` into `after`: "set" holds new values, "inner" changes inside dictionaries, "gone" removed keys.
	## An empty `kept` becomes a copy of `after` that shares with `before` everything that did not change.
	static func between(before: Dictionary, after: Dictionary, kept := {}) -> Dictionary:
		var set_values := {}
		var inner := {}
		var gone := []
		for key: Variant in after:
			var value: Variant = after[key]
			var old: Variant = before.get(key)
			if typeof(old) == typeof(value) and before.has(key):
				if value == old:
					kept[key] = old
					continue
				if value is Dictionary:
					var copy := {}
					inner[key] = between(old, value, copy)
					kept[key] = copy
					continue
			if value is Dictionary or value is Array:
				value = value.duplicate(true)
			elif typeof(value) >= TYPE_PACKED_BYTE_ARRAY:
				value = value.duplicate()
			kept[key] = value
			set_values[key] = value
		for key: Variant in before:
			if not after.has(key):
				gone.append(key)
		var result := {}
		if not set_values.is_empty():
			result.set = set_values
		if not inner.is_empty():
			result.inner = inner
		if not gone.is_empty():
			result.gone = gone
		return result

	## Leaves `before` untouched. Parts that did not change are shared with it.
	static func apply(before: Dictionary, patch: Dictionary) -> Dictionary:
		var after := before.duplicate()
		for key: Variant in patch.get("gone", []):
			after.erase(key)
		after.merge(patch.get("set", {}), true)
		var inner: Dictionary = patch.get("inner", {})
		for key: Variant in inner:
			var old: Variant = before.get(key)
			if old is Dictionary and inner[key] is Dictionary:
				after[key] = apply(old, inner[key])
		return after
