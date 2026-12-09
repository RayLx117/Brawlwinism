extends RefCounted
## Cards: the card files load, weapon copies roll and add up as in the prototype, the card screen equips and unequips, the forge
## sets a copy by hand, and a loadout reaches the sim (the weapon and its damage) at round start.

const Cards = preload("res://cards/cards.gd")
const Mods = preload("res://cards/mods.gd")
const CardsView = preload("res://ui/cards_view.gd")
const Sim = preload("res://core/sim.gd")


class Host:
	var acted := []
	func act(id: String) -> void:
		acted.append(id)


static func _loadout() -> Dictionary:
	return { "weapon": "", "weapon_spec": {}, "companion": "", "airDash": "", "parry": "", "ability": "", "passives": [] }


func run(t) -> void:
	# the card files
	t.check(Cards.ALL.size() == 3, "three cards: No Scope, Sword, Divine General")
	t.check(Cards.by_id("sword").type == "weapon" and Cards.by_id("noScope").type == "passive", "card types")
	t.check(Cards.of_type("weapon").size() == 1 and Cards.of_type("all").size() == 3, "the gallery's categories")
	for c in Cards.ALL:
		t.check(Cards.RARITIES.has(c.rarity) and c.has("name") and c.has("desc"), "card %s has a rarity, name and description" % c.id)

	# weapon copies
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for r in Mods.WEAPON_RARITY:
		var w := Mods.roll("sword", r, rng.randf)
		var R: Dictionary = Mods.WEAPON_RARITY[r]
		t.check(w.mods.size() == R.mods, "a %s copy has %d modifiers" % [r, R.mods])
		t.check(w.base >= R.dmg[0] and w.base <= R.dmg[1] and fmod(w.base * 2.0, 1.0) == 0.0, "a %s copy's damage is in range, to 0.5" % r)
		var specials: Array = w.mods.filter(func(x): return Mods.MOD[x.key].tier != "common").map(func(x): return x.key)
		var uniq := {}
		for k in specials:
			uniq[k] = true
		t.check(uniq.size() == specials.size(), "a %s copy never repeats a special modifier" % r)
	var st := Mods.stats({ "id": "sword", "rarity": "epic", "base": 22.0, "mods": [{ "key": "keen" }, { "key": "keen" }, { "key": "heavy", "curse": "quick" }] })
	t.near(st.keen, 14.0, 0.001, "a second Keen adds 40% of its base (10 + 4)")
	t.near(st.heavy, 30.0, 0.001, "a cursed modifier is doubled")
	t.near(st.quick, -10.0, 0.001, "and its curse takes the other modifier's base away")
	t.check(st.dmg == 22.0 and st.has.is_empty(), "damage is the copy's base times the sword's weight")
	var ls := Mods.stats({ "id": "sword", "rarity": "epic", "base": 22.0, "mods": [{ "key": "lifesteal" }, { "key": "lifesteal" }, { "key": "lifesteal" }] })
	t.near(ls.lifesteal, 25.0, 0.001, "Life Steal stacks by 10 and caps at 25")
	t.check(Mods._num(12.25) == "12.25" and Mods._num(12.5) == "12.5" and Mods._num(12.0) == "12", "numbers print without trailing zeros")

	# the card screen
	var host := Host.new()
	var cv := CardsView.new()
	cv.host = host
	cv._ready()
	var l := _loadout()
	cv.open(0, l)
	cv._set_tab(Cards.TABS.find(["passive", "Passives"]))
	cv._activate(CardsView.R_GAL, 0)
	t.check(l.passives == ["noScope"], "selecting a passive in the gallery equips it")
	cv._activate(CardsView.R_GAL, 0)
	t.check(l.passives.is_empty(), "selecting it again takes it off")
	cv._set_tab(Cards.TABS.find(["weapon", "Weapon"]))
	cv._activate(CardsView.R_GAL, 0)
	t.check(cv.forge.is_open and l.weapon == "sword" and l.weapon_spec.rarity == "common", "a weapon card opens the forge on a common copy")
	cv.forge.act("r:epic")
	t.check(l.weapon_spec.rarity == "epic" and l.weapon_spec.base >= 20.0, "the forge sets the rarity (and rolls its damage)")
	cv.forge.act("m:0")
	cv.forge.pick_act("executioner")
	cv.forge.act("m:1")
	cv.forge.pick_act("executioner")
	t.check(l.weapon_spec.mods.size() == 1, "a special modifier can't go on twice")
	cv.forge.pick_act("keen")
	cv.forge.act("t:1")
	t.check(l.weapon_spec.mods[1].has("curse"), "Normal > Cursed")
	cv.forge.act("r:uncommon")
	t.check(l.weapon_spec.mods.size() == 1, "a lower rarity drops the modifiers past its slots")
	cv.forge.act("done")
	t.check(not cv.forge.is_open, "Done closes the forge")
	cv.step({ "back": true }, 0.016)
	t.check(host.acted == ["cards_back"], "back leaves the card screen")
	cv._activate(CardsView.R_GEAR, 0)
	t.check(l.weapon == "" and (l.weapon_spec as Dictionary).is_empty(), "selecting a filled slot unequips it")
	cv.free()

	# the loadout in the sim
	var game = load("res://main.tscn").instantiate()
	game.start_home = false
	game.sim = Sim.create()
	game.loadouts[0].weapon = "sword"
	game.loadouts[0].weapon_spec = { "id": "sword", "rarity": "rare", "base": 17.5, "mods": [] }
	game.loadouts[1].passives = ["noScope"]
	game.apply_loadout(0)
	game.apply_loadout(1)
	t.check(game.sim.fighters[0].wpn == "sword" and game.sim.fighters[0].wpn_dmg == 17.5, "the weapon card arms the fighter with its copy's damage")
	t.check(game.sim.fighters[1].wpn == "" and game.sim.fighters[1].cards == ["noScope"], "the bot's cards go in too")
	game.free()
