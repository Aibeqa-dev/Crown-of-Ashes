extends RefCounted
## The separate parts of the picture that a player can turn down to win frames.
## A quality level is only a set of values for them, so a level and hand-picked values go the same way.

const LEVELS := {
	"high": {
		"render_scale": 100, "shadows": "high", "corner_shading": "high", "grass": "high",
		"water_reflections": true, "haze": true, "glow": true, "smooth_edges": true,
		"dense_weather": true, "screen_drops": true,
	},
	"medium": {
		"render_scale": 67, "shadows": "medium", "corner_shading": "medium", "grass": "medium",
		"water_reflections": true, "haze": true, "glow": true, "smooth_edges": false,
		"dense_weather": true, "screen_drops": true,
	},
	"low": {
		"render_scale": 77, "shadows": "off", "corner_shading": "off", "grass": "off",
		"water_reflections": false, "haze": false, "glow": false, "smooth_edges": false,
		"dense_weather": false, "screen_drops": false,
	},
}
## What a value may be. Switches are not listed.
const CHOICES := {
	"render_scale": [100, 85, 77, 67, 50],
	"shadows": ["high", "medium", "off"],
	"corner_shading": ["high", "medium", "off"],
	"grass": ["high", "medium", "off"],
}

static func level(quality: String) -> Dictionary:
	return LEVELS.get(quality, LEVELS.high).duplicate()

static func allowed(option: String, value: Variant) -> bool:
	if CHOICES.has(option):
		# `in` compares only values of one type without a warning.
		return typeof(value) == typeof(CHOICES[option][0]) and value in CHOICES[option]
	return value is bool

## Only the parts of the picture out of all settings. A missing or broken one follows the quality level.
static func of(values: Dictionary, quality: String) -> Dictionary:
	var result := level(quality)
	for option: String in result:
		if allowed(option, values.get(option)):
			result[option] = values[option]
	return result

static func matches(values: Dictionary, quality: String) -> bool:
	return of(values, quality) == level(quality)
