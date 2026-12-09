# Cards

Every card is its own small data file in this folder (`const CARD := {...}`), listed in `cards.gd`, which also holds the slots,
types and rarities. Weapon copies (rarity, rolled damage, modifiers) are `mods.gd`; what modifiers do in a fight is
`effects.gd`, called from fixed points in the sim (so no card is a special case anywhere else).
