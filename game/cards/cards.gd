extends RefCounted
## Every card, from its own data file in this folder, plus the card slots, types and rarities. To add a card: write its file
## (const CARD := {...}) and list it in FILES.
##   card: id, name, type (a SLOTS key or "passive"), rarity (a RARITIES key), art, desc; weapon (a weapon id) for weapon cards

const FILES := [preload("res://cards/no_scope.gd"), preload("res://cards/sword.gd"), preload("res://cards/divine_general.gd")]

const SLOTS := [["weapon", "Weapon"], ["companion", "Companion"], ["airDash", "Air Dash"], ["parry", "Parry"], ["ability", "Ability"]]
const TYPES := [["weapon", "Weapon"], ["companion", "Companion"], ["airDash", "Air Dash"], ["parry", "Parry"], ["ability", "Ability"], ["passive", "Passives"]]
const TABS := [["all", "All"], ["weapon", "Weapon"], ["companion", "Companion"], ["airDash", "Air Dash"], ["parry", "Parry"], ["ability", "Ability"], ["passive", "Passives"]]
## each rarity is a watercolour wash on the card; Ancient also gets gold brush strokes and a pulsing gold glow (the one glow in
## the game, by Ray's request)
const RARITIES := {
	"common": { "label": "Common", "rgb": Color8(150, 148, 142) },
	"uncommon": { "label": "Uncommon", "rgb": Color8(104, 150, 92) },
	"rare": { "label": "Rare", "rgb": Color8(86, 124, 170) },
	"epic": { "label": "Epic", "rgb": Color8(128, 96, 160) },
	"legendary": { "label": "Legendary", "rgb": Color8(214, 178, 64) },
	"mythic": { "label": "Mythic", "rgb": Color8(176, 64, 52) },
	"ancient": { "label": "Ancient", "rgb": Color8(184, 148, 66), "gold": true },
}
const RARITY_ORDER := ["common", "uncommon", "rare", "epic", "legendary", "mythic", "ancient"]

static var ALL: Array = []


static func _static_init() -> void:
	for f in FILES:
		ALL.append(f.CARD)


static func by_id(id: String) -> Dictionary:
	for c in ALL:
		if c.id == id:
			return c
	return {}


static func of_type(key: String) -> Array:
	if key == "all":
		return ALL
	return ALL.filter(func(c): return c.type == key)


## a rarity's label colour: its wash, darker
static func ink_of(rarity: String) -> Color:
	var c: Color = RARITIES.get(rarity, RARITIES.common).rgb
	return Color(c.r * 0.7, c.g * 0.7, c.b * 0.7)


static func type_label(key: String) -> String:
	for t in TYPES:
		if t[0] == key:
			return String(t[1]).trim_suffix("s")
	return key
