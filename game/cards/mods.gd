extends RefCounted
## Weapon copies, from the prototype. Every weapon is equal: a weapon's rarity isn't which weapon it is, it's how good a copy you
## got. Each rarity rolls its per-hit damage at random from its own range and gets one modifier per rarity step above Common; the
## weapon then scales the damage by its own weight (WEAPONS mult: the sword is 1.0).
## A copy: { id, rarity, base (damage %), mods: [{ key, curse?: the common modifier it takes away, blessed? }] }

const WEAPON_RARITY := {
	"common": { "dmg": [8.0, 12.0], "mods": 0 },
	"uncommon": { "dmg": [10.0, 15.0], "mods": 1 },
	"rare": { "dmg": [13.0, 25.0], "mods": 2 },
	"epic": { "dmg": [20.0, 30.0], "mods": 3 },        # weapons top out at 30% (Ray: longer fights, fewer one-shots); past Epic
	"legendary": { "dmg": [25.0, 30.0], "mods": 4 },   # a rarity brings more modifiers and better odds of a high roll
	"mythic": { "dmg": [30.0, 30.0], "mods": 5 },      # always the cap
	"ancient": { "dmg": [35.0, 35.0], "mods": 6 },     # the one exception, since it's so rare
}
const WEAPONS := { "sword": { "name": "Sword", "mult": 1.0 } }
## tier sets how often one rolls (CHANCE). Common ones are stat boosts: they can roll more than once (each extra copy adds 40% of
## its base), can come cursed (double the boost, plus the negative of another common modifier at its base), and on an Ancient can
## come blessed (triple). base = the boost in %
const MODS := [
	{ "key": "keen", "name": "Keen", "tier": "common", "base": 10.0 },
	{ "key": "heavy", "name": "Heavy-handed", "tier": "common", "base": 15.0 },
	{ "key": "quick", "name": "Quick", "tier": "common", "base": 10.0 },
	{ "key": "long", "name": "Long", "tier": "common", "base": 15.0 },
	{ "key": "light", "name": "Light", "tier": "common", "base": 10.0 },
	{ "key": "steady", "name": "Steady", "tier": "common", "base": 30.0 },
	{ "key": "lifesteal", "name": "Life Steal", "tier": "common", "base": 15.0, "cap": 25.0, "step": 10.0, "no_penalty": true },
	{ "key": "executioner", "name": "Executioner", "tier": "uncommon", "text": "+25% damage to anyone over 100%" },
	{ "key": "opener", "name": "Opener", "tier": "uncommon", "text": "the first hit after 3 s without landing one does double damage" },
	{ "key": "riposte", "name": "Riposte", "tier": "uncommon", "text": "hits within 1 s of a successful parry do +50%" },
	{ "key": "momentum", "name": "Momentum", "tier": "uncommon", "text": "damage grows with your speed, up to +50% at full dash speed" },
	{ "key": "skyborne", "name": "Skyborne", "tier": "uncommon", "text": "+20% damage in the air" },
	{ "key": "bleed", "name": "Bleeding Ink", "tier": "uncommon", "text": "hits keep adding +1% a second for 3 s" },
	{ "key": "dazing", "name": "Dazing", "tier": "uncommon", "text": "hits stun 0.15 s longer" },
	{ "key": "echo", "name": "Echo", "tier": "rare", "text": "every 3rd hit strikes twice" },
	{ "key": "rending", "name": "Rending", "tier": "rare", "text": "kill blows send them 25% further" },
	{ "key": "splash", "name": "Splash", "tier": "rare", "text": "hits spray ink that does 3% to anyone else nearby" },
	{ "key": "inkpool", "name": "Ink Pool", "tier": "rare", "text": "kill blows leave a puddle that slows anyone in it for 4 s" },
	{ "key": "phantom", "name": "Phantom", "tier": "rare", "text": "a ghost of each swing follows 0.3 s later for half damage" },
	{ "key": "guardbreak", "name": "Guard Breaker", "tier": "rare", "text": "beats a parry, once every 5 s" },
	{ "key": "anchor", "name": "Anchor", "tier": "veryrare", "text": "the first time each round a launch would take you off the screen, you stop dead in the air" },
	{ "key": "mirror", "name": "Mirror", "tier": "veryrare", "text": "a successful parry sends the blocked hit’s damage back" },
	{ "key": "thunderclap", "name": "Thunderclap", "tier": "veryrare", "text": "kill blows send a shockwave along the floor (4% and a pop)" },
	{ "key": "fate", "name": "Wheel of Fate", "tier": "veryrare", "text": "each hit has a 10% chance to trigger a random other modifier" },
]
const TIERS := [["common", "Common"], ["uncommon", "Uncommon"], ["rare", "Rare"], ["veryrare", "Very rare"]]
## placeholder chances until Ray sets them: tier weights, the chance a common one comes cursed, the chance one on an Ancient
## comes blessed
const CHANCE := { "common": 10.0, "uncommon": 5.0, "rare": 2.0, "veryrare": 0.5, "curse": 0.08, "blessed": 0.3 }
const COMMON := ["keen", "heavy", "quick", "long", "light", "steady", "lifesteal"]

static var MOD := {}


static func _static_init() -> void:
	for m in MODS:
		MOD[m.key] = m


## what a modifier does at strength v (common ones), or its fixed text
static func text(key: String, v := 0.0) -> String:
	var m: Dictionary = MOD[key]
	if m.has("text"):
		return m.text
	var s := "+" if v >= 0.0 else "−"
	var a := _num(absf(v))
	match key:
		"keen": return "%s%s%% damage" % [s, a]
		"heavy": return "%s%s%% knockback" % [s, a]
		"quick": return "attacks wind up %s%% %s" % [a, "faster" if v >= 0.0 else "slower"]
		"long": return "%s%s%% reach" % [s, a]
		"light": return "%s%s%% run speed" % [s, a]
		"steady": return "%s%% %s recovery when you miss" % [a, "shorter" if v >= 0.0 else "longer"]
		"lifesteal": return "heals %s%% of the damage you deal" % a
	return ""


static func _num(v: float) -> String:   # 12, 12.5, 12.25 (no trailing zeros)
	var r := roundf(v * 100.0) / 100.0
	if absf(r - roundf(r)) < 0.001:
		return str(int(roundf(r)))
	var s := "%.2f" % r
	return s.trim_suffix("0")


## rolls one copy: its rarity's damage at random (to the nearest 0.5%) and its modifiers by weight. Common modifiers can
## repeat; the others can't. rnd: a Callable returning 0..1
static func roll(id: String, rarity: String, rnd: Callable) -> Dictionary:
	var R: Dictionary = WEAPON_RARITY[rarity]
	var lo: float = R.dmg[0]
	var hi: float = R.dmg[1]
	var base := roundf((lo + (hi - lo) * float(rnd.call())) * 2.0) / 2.0
	var mods := []
	while mods.size() < int(R.mods):
		var pool := MODS.filter(func(m): return m.tier == "common" or not mods.any(func(x): return x.key == m.key))
		var total := 0.0
		for m in pool:
			total += float(CHANCE[m.tier])
		var x: float = float(rnd.call()) * total
		var i := 0
		while i < pool.size() - 1:
			x -= float(CHANCE[pool[i].tier])
			if x <= 0.0:
				break
			i += 1
		var m: Dictionary = pool[i]
		var inst := { "key": m.key }
		if m.tier == "common":
			if rarity == "ancient" and float(rnd.call()) < CHANCE.blessed:
				inst["blessed"] = true
			elif float(rnd.call()) < CHANCE.curse:
				var pen := penalties(m.key)
				inst["curse"] = pen[mini(pen.size() - 1, int(float(rnd.call()) * pen.size()))]
		mods.append(inst)
	return { "id": id, "rarity": rarity, "base": base, "mods": mods }


## the common modifiers a curse on key can take away
static func penalties(key: String) -> Array:
	return COMMON.filter(func(k): return k != key and not MOD[k].get("no_penalty", false))


## one modifier copy's strength: its base, doubled if cursed, tripled if blessed
static func value(inst: Dictionary) -> float:
	return float(MOD[inst.key].base) * (3.0 if inst.get("blessed", false) else (2.0 if inst.has("curse") else 1.0))


## what a copy adds up to: damage per hit, the common stat totals (in %), and which special modifiers it has
static func stats(w: Dictionary) -> Dictionary:
	var st := { "dmg": float(w.base) * float(WEAPONS.get(w.id, { "mult": 1.0 }).mult), "has": {} }
	for k in COMMON:
		var m: Dictionary = MOD[k]
		var vals := []
		for x in w.mods:
			if x.key == k:
				vals.append(value(x))
		vals.sort()
		vals.reverse()
		var v := 0.0
		if not vals.is_empty():
			if m.has("step"):
				v = vals[0] + float(m.step) * (vals.size() - 1)
			else:
				v = vals[0]
				for j in range(1, vals.size()):
					v += 0.4 * vals[j]
		if m.has("cap"):
			v = minf(float(m.cap), v)
		for x in w.mods:   # curses on other modifiers pull this one negative
			if x.get("curse", "") == k:
				v -= float(m.base)
		st[k] = roundf(v * 10.0) / 10.0
	for x in w.mods:
		if MOD[x.key].tier != "common":
			st.has[x.key] = true
	return st


static func label(x: Dictionary) -> String:
	return String(MOD[x.key].name) + (" (blessed)" if x.get("blessed", false) else (" (cursed)" if x.has("curse") else ""))
