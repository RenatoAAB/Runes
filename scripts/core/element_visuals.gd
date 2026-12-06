class_name ElementVisuals
extends RefCounted
## Shared palette for light emitted by elemental effects, in display sRGB.
const PALETTE := {
	GameEnums.Element.FIRE: Color("#ff293c"),
	GameEnums.Element.EARTH: Color("#bd723b"),
	GameEnums.Element.AIR: Color("#d9dce7"),
	GameEnums.Element.WATER: Color("#18cbff"),
	GameEnums.Element.SPIRIT: Color("#c794ff"),
}

static func color_for(element: int, palette: Dictionary = PALETTE) -> Color:
	return palette.get(element, PALETTE.get(element, Color.WHITE))

## One entry per effective element, in the order supplied by the rune.
static func colors_for(elements: Array[GameEnums.Element], palette: Dictionary = PALETTE) -> PackedColorArray:
	var colors := PackedColorArray()
	for element in GameEnums.normalize_elements(elements):
		colors.append(color_for(element, palette))
	return colors
