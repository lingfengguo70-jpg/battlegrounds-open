extends RefCounted
# Keyword normalization. Content authors write keywords the way the card text
# shows them ("Divine Shield", "Taunt", Deathrattle ...); the combat engine only
# understands the always-on TAG form (DIVINE_SHIELD, TAUNT, ...). Only the eight
# persistent keyword tags are aliasable; trigger words (Avenge, Deathrattle,
# End of Turn, Battlecry, ...) drive trigger_rules and must stay out of the tag
# list, otherwise every printed trigger word would buff/taunt the minion.
const ALIASES={
	"Divine Shield":"DIVINE_SHIELD",
	"Taunt":"TAUNT",
	"Reborn":"REBORN",
	"Windfury":"WINDFURY",
	"Venomous":"VENOMOUS",
	"Poisonous":"POISONOUS",
	"Stealth":"STEALTH",
	"Magnetic":"MAGNETIC",
}
static func to_tag(keyword: String) -> String:
	return ALIASES.get(keyword,keyword)
# Trigger words (Avenge, Deathrattle, End of Turn, Battlecry ...) are card-text
# markers, not tags: the combat unit drops them like UI text.
static func is_trigger_word(keyword: String) -> bool:
	return not keyword.is_empty() and keyword==keyword.capitalize() and not to_tag(keyword) in ALIASES.values()
static func normalize(raw: Array) -> Array:
	var result=[]
	for keyword in raw:
		var tag=to_tag(str(keyword))
		if not tag in result: result.append(tag)
	return result
