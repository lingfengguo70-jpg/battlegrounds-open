extends RefCounted
"""S15 Timewarped Tavern spell rules for canonical local card definitions."""

const RNG = preload("res://domain/rules/deterministic_rng.gd")
const SCROLL := "BG34_Treasure_610"
const SCROLL_ENCHANTMENT := "BG34_Treasure_610e"
const WISDOMBALL := "BG37_Giant_887"
const WISDOMBALL_UTILITY := [
	"BG_LOE_077",
	"BG25_354",
	"BG26_ICC_901",
	"BG23_318",
	"BG25_016",
	"BGS_041",
	"BGS_018",
	"BG35_883",
]
const LAST_WARBAND := "user://last_solo_warband.json"
const WARBAND_SPELLS := ["KW_TW_TIMEWARPED_THIEF", "KW_TW_TIMEWARPED_MASTER_THIEF"]
const SPECIAL_SPELLS := {
	"KW_TW_TIMEWARPED_ARMOR_STASH": "armor_stash",
	"KW_TW_TIMEWARPED_B_A_N_A_N_A_S": "bananas",
	"KW_TW_TIMEWARPED_INVESTMENT": "investment",
	"KW_TW_TIMEWARPED_RAT_IN_A_CAGE": "rat_in_a_cage",
	"KW_TW_TIMEWARPED_STRIKE_OIL": "strike_oil",
	"KW_TW_TIMEWARPED_TRAINEE": "trainee",
	"KW_TW_TIMEWARPED_PIGGY_BANK": "piggy_bank",
	"KW_TW_TIMEWARPED_TELESCOPE": "telescope",
	"KW_TW_TIMEWARPED_FUEL": "fuel",
	"KW_TW_TIMEWARPED_RITE_OF_ATROCITY": "rite_of_atrocity",
	"KW_TW_TIMEWARPED_WISDOMBALL": "wisdomball",
	"KW_TW_TIMEWARPED_STORY": "story",
	"KW_TW_TIMEWARPED_EVOLUTION": "evolution",
	"KW_TW_TIMEWARPED_CHEFS_CHOICE": "chefs_choice",
	"KW_TW_TIMEWARPED_CORPSE": "corpse",
	"KW_TW_TIMEWARPED_EVOLVING_TAVERN": "evolving_tavern",
	"KW_TW_TIMEWARPED_GOLDENIZER": "goldenizer",
	"KW_TW_TIMEWARPED_MASTER_THIEF": "master_thief",
	"KW_TW_TIMEWARPED_ON_THE_HOUSE": "on_the_house",
	"KW_TW_TIMEWARPED_NEW_RECRUIT": "new_recruit",
	"KW_TW_TIMEWARPED_BIG_WINNER": "big_winner",
	"KW_TW_TIMEWARPED_LOOTER": "looter",
	"KW_TW_TIMEWARPED_REVELATION": "revelation",
	"KW_TW_TIMEWARPED_SECRECY": "secrecy",
	"KW_TW_TIMEWARPED_THIEF": "thief",
	"KW_TW_TIMEWARPED_BEANSTALK": "beanstalk",
	"KW_TW_TIMEWARPED_LASSO": "lasso",
	"KW_TW_TIMEWARPED_RITUAL": "ritual",
	"BG37_Giant_880": "piggy_bank",
	"BG37_Giant_882": "telescope",
	"BG37_Giant_885": "fuel",
	"BG37_Giant_886": "rite_of_atrocity",
	"BG37_Giant_887": "wisdomball",
	"BG37_Giant_889": "story",
	SCROLL: "scroll",
}
const PURCHASE_EFFECTS := {
	"armor_stash": true,
	"investment": true,
}
const BONUS_KEYWORDS = preload("res://domain/rules/round133_rules.gd").WORDS
const SPELL_HANDLER := "timewarp_spell"


static func spell_id(effect: Dictionary) -> String:
	return str(effect.get("spell_id", ""))


static func special_id_for_content(engine,id: String) -> String:
	if SPECIAL_SPELLS.has(id):return id
	var definition: Dictionary=engine.content.get_def(id)
	var row: Dictionary=definition.get("timewarp_effect",{})
	return str(row.get("spell_id", ""))


static func supports(definition: Dictionary, effect: Dictionary) -> bool:
	return str(definition.get("kind", "")) == "spell" \
		and str(effect.get("handler", "")) == SPELL_HANDLER \
		and str(effect.get("trigger", "")) == "" \
		and str(effect.get("spell_id", "")) in SPECIAL_SPELLS


static func casts_on_purchase(id: String) -> bool:
	return SPECIAL_SPELLS.get(id, "") in PURCHASE_EFFECTS


static func execute(engine, p: Dictionary, effect: Dictionary, target: Dictionary) -> bool:
	if str(effect.get("handler", "")) != SPELL_HANDLER:
		return false
	var id := str(effect.get("spell_id", ""))
	if not SPECIAL_SPELLS.has(id) and engine.content.get_def(id).get("kind", "") == "spell":
		id = special_id_for_content(engine,id)
	if not SPECIAL_SPELLS.has(id):
		return false
	resolve(engine, p, id, target)
	return true


static func purchase(engine, p: Dictionary, id: String) -> bool:
	var spell_id := special_id_for_content(engine,id)
	if not PURCHASE_EFFECTS.has(purchase_kind(spell_id)):
		return false
	resolve(engine, p, spell_id, {})
	return true


static func has_special_id(id: String) -> bool:
	return SPECIAL_SPELLS.has(id)


static func purchase_kind(id: String) -> String:
	return str(SPECIAL_SPELLS.get(id, ""))


static func resolves_on_purchase(id: String) -> bool:
	return casts_on_purchase(id)


static func requires_target(id: String) -> bool:
	return SPECIAL_SPELLS.get(id, "") in ["rat_in_a_cage", "evolution", "chefs_choice", "goldenizer", "rite_of_atrocity", "story"]


static func _needs_evolution_merge(engine, p: Dictionary, target: Dictionary) -> bool:
	if target.get("gold_route", "") != "野兽" or p.board.size() <= 7:
		return false
	var remaining: Array = p.board.filter(func(card): return card.instance_id != target.instance_id)
	return remaining.size() < p.board.size() and p.board.size() > engine.capacity(remaining)


static func _merges_on_evolution(engine, p: Dictionary, target: Dictionary, id: String) -> bool:
	if engine.triples_deferred():return false
	var form: Dictionary = engine.prospective_card(id, int(p.id))
	form.instance_id = target.instance_id
	var ordered: Array = p.board + p.hand
	ordered[engine.find_index(p.board, int(target.instance_id))] = form
	var triples: Array = engine.triple_candidates(p, ordered, [])
	return triples.any(func(triple): return form in triple.materials)


# Also runs on restore, where the choice may already hold reserved copies.
static func prepare_evolution_choice(engine, p: Dictionary, choice: Dictionary) -> bool:
	var target: Dictionary = engine.find_target(p, int(choice.get("target_instance", -1)))
	if target.is_empty():return false
	if not _needs_evolution_merge(engine, p, target):return true
	# Waiting discoveries draw only after the previous reservation is settled.
	if choice.has("waiting_stock_discovery"):return true
	for card in choice.options.duplicate():
		if not _merges_on_evolution(engine, p, target, card.def_id):
			engine.return_pool(card)
			choice.options.erase(card)
	return not choice.options.is_empty()


static func valid_target(engine, p: Dictionary, id: String, target: Dictionary) -> bool:
	match purchase_kind(id):
		"evolution":
			if not _needs_evolution_merge(engine, p, target):return true
			var candidates: Array = engine.generation_candidates(p, {"tier": 6})
			var available := candidates.filter(func(candidate): return int(engine.state.pool.get(candidate, 0)) > 0)
			# Preview the same three options without rerolling the pool for a guaranteed triple.
			var offers: Array = engine.draw_discovery_ids(available, engine.state.streams.duplicate())
			return offers.any(func(candidate): return _merges_on_evolution(engine, p, target, candidate))
		"goldenizer":
			var definition: Dictionary = engine.content.get_def(str(target.get("def_id", "")))
			var golden: Dictionary = engine.content.get_def(str(definition.get("golden_id", "")))
			return definition.get("kind", "") == "minion" and not definition.get("golden", false) and golden.get("golden", false) and golden.get("implemented", false)
		"chefs_choice":return not target.is_empty() and not engine.Naga.types(engine, target).is_empty()
		"rite_of_atrocity":return not _gift_ids(engine, p, engine.R13Items.original_id(engine, target)).is_empty()
	return true


static func on_turn_end(p: Dictionary) -> void:
	p.erase("timewarp_wisdomball_round")
	p.erase("timewarp_helpful_refreshes")
	p.erase("chromie_helpful_refreshes")
	for card in p.hand + p.pending_rewards:
		if purchase_kind(str(card.get("def_id", ""))) == "piggy_bank":
			card["timewarp_piggy_coins"] = int(card.get("timewarp_piggy_coins", 2)) + 2


static func requires_choice_action(id: String) -> bool:
	return SPECIAL_SPELLS.get(id, "") in ["rite_of_atrocity", "big_winner", "revelation", "secrecy", "thief", "looter", "master_thief", "ritual", "beanstalk", "corpse", "telescope", "chef"]


static func resolve_choice(engine, p: Dictionary, choice: Dictionary, index: int) -> String:
	if index < 0 or index >= choice.get("options", []).size():return "INVALID_OPTION"
	var selected: Dictionary = choice.options[index]
	match str(choice.kind):
		"timewarp_evolution":
			var target: Dictionary = engine.find_target(p, int(choice.target_instance))
			if target.is_empty():return "TARGET_MISSING"
			for other in choice.options:
				if other != selected:engine.return_pool(other)
			engine.return_pool(target)
			var instance_id := int(target.instance_id)
			selected["instance_id"] = instance_id
			for key in ["shop_price", "shop_price_source", "banker_discount", "frozen_card"]:
				if target.has(key):selected[key] = target[key]
			target.clear()
			target.merge(selected)
			p.choices.pop_front()
			preload("res://domain/rules/stat_reset.gd").perfect(engine, target, Vector2i(30, 30))
			engine.Naga.recruit_entered(engine, p, target)
			engine.emit("CardTransformed", int(p.id), {"instance_id": instance_id, "id": target.def_id, "source": choice.source})
			engine.check_triples(p)
			return ""
		"timewarp_reward", "timewarp_last_game", "timewarp_spell", "timewarp_beanstalk", "timewarp_seven", "timewarp_golden_seven", "timewarp_prize":
			return engine.resolve_acquisition_choice(p, choice, index)
	return "UNKNOWN_TIME_WARP_CHOICE"


static func _gift_definitions(engine) -> Array:
	var rows: Array = []
	for id in engine.content.definitions:
		var gift: Dictionary = engine.content.get_def(id)
		if gift.get("kind", "") == "dark_gift" and gift.get("implemented", false):
			rows.append({"id": int(gift.numeric_id), "min_turn": int(gift.min_turn), "max_turn": gift.get("max_turn", null)})
	return rows


static func _gift_ids(engine, p: Dictionary, id: String) -> Array:
	var definition: Dictionary = engine.content.get_def(id)
	if definition.get("kind", "") != "minion":return []
	return engine.Special.gift_ids(definition, _gift_definitions(engine), int(engine.state.round), engine.state.enabled_tribes, {"player": p, "tiers": range(1, 8), "special_free": true})


static func _discover_gifted(engine, p: Dictionary, ids: Array, id: String) -> void:
	var minions: Array = ids.filter(func(candidate):return int(engine.state.pool.get(candidate, 0)) > 0).map(func(candidate):return engine.content.get_def(candidate))
	var enabled: Array = engine.state.enabled_tribes
	var candidates: Array = engine.Selection.Choices.gift_options(minions, _gift_definitions(engine), int(engine.state.round), enabled, [], engine.state.streams, {"player": p, "tiers": range(1, 8), "special_free": true})
	var options: Array = []
	for candidate in candidates:
		engine.state.pool[candidate.id] -= 1
		var card: Dictionary = engine.make_card(candidate.id, int(p.id), 1)
		card["r13_gift_id"] = int(candidate.gift_id)
		options.append(card)
	_discovery(engine, p, id, options)


static func resolve(engine, p: Dictionary, id: String, target: Dictionary) -> void:
	var spell_id := special_id_for_content(engine,id) if not SPECIAL_SPELLS.has(id) else id
	match SPECIAL_SPELLS.get(spell_id, ""):
		"armor_stash":
			p["armor"] = int(p.get("armor", 0)) + 10
			engine.emit("HeroArmorGained", int(p.id), {"amount": 10, "source": id})
		"bananas":
			var amount := maxi(0, int(engine.content.rules.hand_limit) - p.hand.size())
			p["spell_bonus_attack"] = int(p.get("spell_bonus_attack", 0)) + 3
			p["spell_bonus_health"] = int(p.get("spell_bonus_health", 0)) + 3
			for unused in amount:
				engine.receive_card(p, engine.make_card("BG28_897", int(p.id)), {"def_id": id})
		"investment":
			var ledger: Dictionary = engine.Timewarp.ledger(p)
			ledger["next_bonus_chronum"] = int(ledger.get("next_bonus_chronum", 0)) + 1
		"rat_in_a_cage":
			if target.is_empty():
				return
			engine.buff(target, 2, 2)
			var stats: Vector2i = engine.stats(target)
			var desired := Vector2i(stats.x * 2, stats.y * 2)
			engine.buff(target, desired.x - stats.x, desired.y - stats.y)
		"strike_oil":
			engine.increase_coin_cap(p, 4)
			engine.gain_coins(p, 4)
		"trainee":
			_random_minions(engine, p, [1, 2, 3], "", id)
		"piggy_bank":
			var card: Dictionary = engine.current_spell.get("r134_card", {})
			engine.gain_coins(p, int(card.get("timewarp_piggy_coins", 2)))
		"telescope":
			var tribe: String = engine.Special.preference(p.hand, p.board, engine.content.definitions, engine.state.enabled_tribes)
			var candidates: Array = []
			for tier in range(1, int(p.tier) + 1):
				var spec := {"tier": tier}
				if tribe != "":spec["tribe"] = tribe
				candidates.append_array(engine.generation_candidates(p, spec))
			_discover_gifted(engine, p, candidates, id)
		"fuel":
			var candidates: Array = engine.generation_candidates(p, {"tier": 6})
			engine.resolve_discovery(p, candidates, "timewarp_reward", 2, {"def_id": id, "discover_dark_gifts": true}, false, 6, true)
		"rite_of_atrocity":
			var origin: String = engine.R13Items.original_id(engine, target)
			var options: Array = []
			for gift_id in RNG.shuffle(_gift_ids(engine, p, origin), engine.state.streams, "choice").slice(0, 3):
				var card: Dictionary = engine.make_card(origin, int(p.id))
				card["r13_gift_id"] = int(gift_id)
				options.append(card)
			_discovery(engine, p, id, options)
		"wisdomball":
			p["timewarp_wisdomball_round"] = int(engine.state.round)
			p.erase("timewarp_helpful_refreshes")
			engine.emit("TimewarpWisdomballActive", int(p.id), {"round": int(engine.state.round), "source": id})
		"story":
			for keyword in BONUS_KEYWORDS:
				engine.add_keyword(target, keyword)
		"evolution":
			var candidates: Array = engine.generation_candidates(p, {"tier": 6})
			var count: int = p.choices.size()
			engine.resolve_discovery(p, candidates, "timewarp_evolution", 1, {"def_id": id}, false, 6, true)
			if p.choices.size() > count:
				p.choices[-1]["target_instance"] = int(target.instance_id)
				p.choices[-1]["source"] = id
		"chefs_choice":
			_chef(engine, p, target, id)
		"corpse":
			var candidates: Array = []
			for tier in range(5, mini(7, maxi(6, int(p.tier))) + 1):
				candidates.append_array(engine.generation_candidates(p, {"deathrattle": true, "tier": tier}).filter(func(candidate: String):
					return tier == 7 or int(engine.state.pool.get(candidate, 0)) > 0))
			var options: Array = []
			for candidate in RNG.shuffle(candidates, engine.state.streams, "choice").slice(0, 3):
				var copies := int(int(engine.content.get_def(candidate).tier) < 7)
				if copies > 0:engine.state.pool[candidate] -= 1
				var card: Dictionary = engine.make_card(candidate, int(p.id), copies)
				card.extra_keywords.append("REBORN")
				options.append(card)
			_discovery(engine, p, id, options)
		"evolving_tavern", "lasso", "big_winner":
			var interval := 3 if purchase_kind(spell_id) == "big_winner" else 1
			var repeats: Array = p.get("timewarp_recurring_spells", [])
			repeats.append({"id": id, "interval": interval, "next_round": int(engine.state.round) + interval})
			p["timewarp_recurring_spells"] = repeats
			_give_recurring_reward(engine, p, id)
		"goldenizer":
			if not target.is_empty():
				engine.Pirates.transform_gold(engine, target)
		"master_thief":
			_thief(engine, p, id, true)
		"on_the_house":
			var candidates: Array = engine.generation_candidates(p, {"tier": int(p.tier)})
			engine.resolve_discovery(p, candidates, "timewarp_minion", 3, {"def_id": id}, false, int(p.tier), true)
		"new_recruit":
			p["timewarp_new_recruit"] = int(p.get("timewarp_new_recruit", 0)) + 1
			p["shop_growth_attack"] = int(p.get("shop_growth_attack", 0)) + 2
			p["shop_growth_health"] = int(p.get("shop_growth_health", 0)) + 2
			for card in p.shop:
				if str(engine.content.get_def(str(card.get("def_id", ""))).get("kind", "")) == "minion":
					engine.buff(card,2,2,"permanent",id)
			fill_shop(engine, p)
		"revelation":
			for cost in [1, 2]:
				_timewarp_discovery(engine, p, id, "minor", cost, true)
		"secrecy":
			var candidates: Array = engine.R13Items.seven_pool(engine, true)
			engine.resolve_discovery(p, candidates, "timewarp_minion", 1, {"def_id": id}, false, 7)
		"thief":
			_thief(engine, p, id, false)
		"beanstalk":
			_timewarp_discovery(engine, p, id, "major", 1, false)
		"ritual":
			var candidates: Array = engine.R13Items.seven_pool(engine)
			engine.resolve_discovery(p, candidates, "timewarp_minion", 2, {"def_id": id}, false, 7)
		"scroll":
			pass
		"power_of_alakir":
			_acquire_power(engine, p, "TB_BaconShop_HP_086")
		"power_of_elise":
			_acquire_power(engine, p, "TB_BaconShop_HP_047")
		"power_of_shudderwock":
			_acquire_power(engine, p, "TB_BaconShop_HP_022")
		"power_of_george":
			_acquire_power(engine, p, "TB_BaconShop_HP_010")
		"power_of_guff":
			_acquire_power(engine, p, "BG20_HERO_242p")
		"power_of_teron":
			_acquire_power(engine, p, "BG25_HERO_103p")
		"power_of_the_lich_king":
			_acquire_power(engine, p, "TB_BaconShop_HP_024")
		"power_of_zephrys":
			_acquire_power(engine, p, "TB_BaconShop_HP_102")
		"power_of_sylvanas":
			_acquire_power(engine, p, "BG23_HERO_306p")
		"power_of_snake_eyes":
			_acquire_power(engine, p, "BG28_HERO_400p")
		"power_of_clocksworth":
			_acquire_power(engine, p, "BG34_HERO_002p")
		"power_of_buttons":
			_acquire_power(engine, p, "BG32_HERO_002p")
		"power_of_murozond":
			_acquire_power(engine, p, "BG34_HERO_000p")
		"power_of_zerek":
			_acquire_power(engine, p, "BG31_HERO_005p")

static func on_turn_start(engine, p: Dictionary) -> void:
	_transform_scrolls(engine, p)
	var round_number := int(engine.state.round)
	for repeat: Dictionary in p.get("timewarp_recurring_spells", []):
		if int(repeat.next_round) > round_number:
			continue
		repeat.next_round = round_number + int(repeat.interval)
		_give_recurring_reward(engine, p, str(repeat.id))


static func _give_recurring_reward(engine, p: Dictionary, id: String) -> void:
	match purchase_kind(special_id_for_content(engine, id)):
		"evolving_tavern":
			engine.receive_card(p, engine.make_card("BGS_Treasures_006", int(p.id)), {"def_id": id})
		"lasso":
			engine.receive_card(p, engine.make_card("BG28_512", int(p.id)), {"def_id": id})
		"big_winner":
			engine.R134.earn(engine, p, id, [3])


static func _acquire_power(engine,p: Dictionary,power_id: String) -> void:
	var hero: Dictionary = engine.content.get_def(str(p.get("hero_id", "")))
	var own_id: String = str(hero.get("initial_power_id", ""))
	var own_root: String = str(engine.content.get_def(own_id).get("root_power_id", own_id))
	var power: Dictionary = engine.content.get_def(power_id)
	var power_root: String = str(power.get("root_power_id", power_id))
	if power.is_empty() or power_id in engine.Powers.active(engine, p) or power_root == own_root:
		return
	engine.Powers.timewarp_power(engine, p, power_id)


static func _discovery(engine, p: Dictionary, id: String, options: Array) -> void:
	if not options.is_empty():
		engine.enqueue_choice(p, {"kind": "timewarp_reward", "options": options, "acquisition_source": engine.Acquisition.context(engine, {"def_id": id})})


static func _timewarp_discovery(engine, p: Dictionary, id: String, size: String, cost: int, minions_only: bool) -> void:
	var offer_kind := "" if purchase_kind(id) == "revelation" else size
	var ids: Array = engine.Timewarp.stock_minions(engine, size).filter(func(candidate):return engine.Timewarp.eligible_minion(engine, p, candidate, offer_kind))
	if not minions_only:ids.append_array(engine.Timewarp.stock_spells(engine, size))
	ids = ids.filter(func(candidate):return engine.Timewarp.stored_cost(engine, candidate) == cost)
	var options: Array = []
	for candidate in RNG.shuffle(ids, engine.state.streams, "choice").slice(0, 3):
		var card: Dictionary = engine.make_card(candidate, int(p.id))
		if purchase_kind(id) == "beanstalk":card["locked_until_round"] = int(engine.state.round) + 1
		options.append(card)
	_discovery(engine, p, id, options)


static func _scroll_candidates(engine, p: Dictionary) -> Array:
	var ids: Array = engine.Timewarp.stock_minions(engine, "minor").filter(func(id):return engine.Timewarp.eligible_minion(engine, p, id))
	ids.append_array(engine.Timewarp.stock_spells(engine, "minor"))
	return ids.filter(func(id):return id != SCROLL and engine.Timewarp.stored_cost(engine, id) == 2)


static func transform_scroll_card(engine, p: Dictionary, old: Dictionary) -> bool:
	var ids: Array = _scroll_candidates(engine, p)
	if ids.is_empty():return false
	var id := str(ids[RNG.next(engine.state.streams, "effects", ids.size())])
	var card: Dictionary = engine.make_card(id, int(p.id))
	if str(engine.content.get_def(id).get("kind", "")) == "minion":
		card["timewarped"] = true
	for key in ["instance_id", "owner", "acquisition_source", "timewarp_hand", "card_lock", "locked_until_round"]:
		if old.has(key):card[key] = old[key]
	card["timewarp_scroll"] = true
	card["scroll_enchantment"] = SCROLL_ENCHANTMENT
	engine.return_pool(old)
	old.clear()
	old.merge(card)
	engine.emit("CardTransformed", int(p.id), {"instance_id": card.instance_id, "id": id, "source": SCROLL, "enchantment": SCROLL_ENCHANTMENT})
	return true


static func _transform_scrolls(engine, p: Dictionary) -> void:
	var held: Array = p.hand.filter(func(card):return card.def_id == SCROLL or card.get("timewarp_scroll", false))
	if held.is_empty():return
	for old in held:
		transform_scroll_card(engine, p, old)


static func _random_minions(engine, p: Dictionary, tiers: Array, tribe: String, id: String) -> void:
	for tier in tiers:
		var spec := {"tier": tier}
		if tribe != "":spec["tribe"] = tribe
		var candidates: Array = []
		for candidate in engine.generation_candidates(p, spec):
			for unused in int(engine.state.pool.get(candidate, 0)):candidates.append(candidate)
		if candidates.is_empty():continue
		var selected := str(candidates[RNG.next(engine.state.streams, "effects", candidates.size())])
		engine.state.pool[selected] -= 1
		engine.receive_card(p, engine.make_card(selected, int(p.id), 1), {"def_id": id})


static func fill_shop(engine, p: Dictionary) -> void:
	if int(p.get("timewarp_new_recruit", 0)) == 0:return
	while p.shop.size() < 7:
		var card: Dictionary = engine.Demons.draw_minion(engine, p)
		if card.is_empty():break
		p.shop.append(card)
	engine.Demons.sort_shop(engine, p)
	engine.R133.shop_sync(engine, p)


static func _wisdomball_draw(engine, p: Dictionary, ids: Array) -> Dictionary:
	var pool: Array = []
	for id in ids:
		var copies := int(engine.state.pool.get(id, 0))
		if copies > 0:
			for unused in copies:
				pool.append(id)
	if pool.is_empty():
		return {}
	var chosen := str(pool[RNG.next(engine.state.streams, "shop", pool.size())])
	engine.state.pool[chosen] = int(engine.state.pool[chosen]) - 1
	var card: Dictionary = engine.make_card(chosen, int(p.id), 1)
	engine.Pirates.growth(engine, p, card)
	engine.Demons.growth(engine, p, card)
	return card


static func _wisdomball_shop_count(engine, p: Dictionary) -> int:
	var count := 6 if engine.Demons.has(engine, p, "gauntlet") else int(engine.content.rules.shop_sizes[int(p.tier) - 1])
	if engine.has_power(p, "BG22_HERO_004p") and count + 1 >= 7:
		count -= 1
	if engine.has_power(p, "TB_BaconShop_HP_014"):
		count = maxi(0, count - 1)
	return mini(6, maxi(1, count))


static func _wisdomball_dominant_tribe(engine, p: Dictionary) -> String:
	var counts := {}
	for tribe in engine.state.enabled_tribes:
		counts[tribe] = 0
	for card in p.board:
		if engine.content.get_def(str(card.def_id)).get("kind", "") != "minion":
			continue
		var types: Array = engine.card_types(card)
		if "全部种族" in types:
			types = engine.state.enabled_tribes
		for tribe in types:
			if counts.has(tribe):
				counts[tribe] = int(counts[tribe]) + 1
	var best := ""
	var highest := 0
	for tribe in engine.state.enabled_tribes:
		var n := int(counts[tribe])
		if n > highest:
			highest = n
			best = str(tribe)
	return best


static func helpful_refresh(engine, p: Dictionary) -> bool:
	var chromie := int(p.get("chromie_helpful_refreshes", 0)) > 0
	var wisdomball := int(p.get("timewarp_wisdomball_round", -1)) == int(engine.state.round)
	if not chromie and not wisdomball:
		return false
	if chromie:
		p["chromie_helpful_refreshes"] = int(p.get("chromie_helpful_refreshes", 0)) - 1
	elif RNG.next(engine.state.streams, "shop", 3) == 0:
		# "Occasionally helpful" (~2/3 chance per refresh based on 37.2 replays; 1/3 ordinary).
		return false
	var enabled: Array = engine.state.enabled_tribes
	var maximum: int = engine.max_tavern_tier(p)
	var all_minions: Array = engine.stock_minion_ids() if maximum == 7 else engine.content.pool("minion", enabled)
	var current_tier := int(p.tier)
	var at_or_below: Array = all_minions.filter(func(id):
		return int(engine.content.get_def(id).tier) <= current_tier and int(engine.state.pool.get(id, 0)) > 0)
	var dominant := _wisdomball_dominant_tribe(engine, p)
	var tribe_ids: Array = []
	if not dominant.is_empty():
		tribe_ids = at_or_below.filter(func(id):
			var types: Array = engine.content.get_def(id).card_types
			return dominant in types or "全部种族" in types)
	var utility_ids: Array = WISDOMBALL_UTILITY.filter(func(id):
		return id in all_minions and int(engine.state.pool.get(id, 0)) > 0)
	var high_tier := mini(maximum, current_tier + 1)
	var higher_ids: Array = all_minions.filter(func(id):
		return int(engine.content.get_def(id).tier) == high_tier and int(engine.state.pool.get(id, 0)) > 0)
	var branches: Array = ["all_divine_shield"]
	if not at_or_below.is_empty():
		branches.append("all_one_minion")
	if not tribe_ids.is_empty():
		branches.append("dominant_tribe")
	if not p.board.is_empty():
		branches.append("warband_copy")
	if not utility_ids.is_empty():
		branches.append("utility_shop")
	if not higher_ids.is_empty():
		branches.append("higher_tier")
	var branch := str(branches[RNG.next(engine.state.streams, "shop", branches.size())])
	if branch == "all_divine_shield":
		engine.refill_shop(p, false)
		for card in p.shop:
			if str(engine.content.get_def(str(card.def_id)).get("kind", "")) == "minion":
				engine.add_keyword(card, "DIVINE_SHIELD")
		engine.emit("TimewarpWisdomballTriggered", int(p.id), {"branch": branch, "round": int(engine.state.round)})
		return true
	for old in p.shop:
		engine.return_pool(old)
	p.shop = []
	p["whistle_queue"] = []
	p.frozen = false
	var count := _wisdomball_shop_count(engine, p)
	match branch:
		"all_one_minion":
			var chosen := str(at_or_below[RNG.next(engine.state.streams, "shop", at_or_below.size())])
			for unused in 7:
				var take := 1 if int(engine.state.pool.get(chosen, 0)) > 0 else 0
				if take > 0:
					engine.state.pool[chosen] = int(engine.state.pool[chosen]) - 1
				var copy: Dictionary = engine.make_card(chosen, int(p.id), take)
				engine.Pirates.growth(engine, p, copy)
				engine.Demons.growth(engine, p, copy)
				p.shop.append(copy)
		"dominant_tribe":
			for unused in count:
				var drawn := _wisdomball_draw(engine, p, tribe_ids)
				if drawn.is_empty():
					break
				p.shop.append(drawn)
			if p.shop.size() < 7:
				var spell: Dictionary = engine.Demons.draw_spell(engine, p)
				if not spell.is_empty():
					p.shop.append(spell)
		"warband_copy":
			for unit in p.board:
				if p.shop.size() >= 7:
					break
				var copy: Dictionary = engine.R132.original(engine, p, unit)
				engine.Pirates.growth(engine, p, copy)
				engine.Demons.growth(engine, p, copy)
				p.shop.append(copy)
		"utility_shop":
			for unused in count:
				var drawn := _wisdomball_draw(engine, p, utility_ids)
				if drawn.is_empty():
					break
				p.shop.append(drawn)
			if p.shop.size() < 7:
				var spell: Dictionary = engine.Demons.draw_spell(engine, p)
				if not spell.is_empty():
					p.shop.append(spell)
		"higher_tier":
			for unused in count:
				var drawn := _wisdomball_draw(engine, p, higher_ids)
				if drawn.is_empty():
					drawn = _wisdomball_draw(engine, p, at_or_below)
				if drawn.is_empty():
					break
				p.shop.append(drawn)
			if p.shop.size() < 7:
				var spell: Dictionary = engine.Demons.draw_spell(engine, p)
				if not spell.is_empty():
					p.shop.append(spell)
	engine.emit("ShopRefreshed", int(p.id), {"special": "wisdomball_" + branch, "kept_instances": []})
	engine.emit("TimewarpWisdomballTriggered", int(p.id), {"branch": branch, "round": int(engine.state.round)})
	engine.trinket_effects(p, "refresh")
	engine.Elementals.refresh(engine, p)
	engine.Quilboar.refresh(engine, p)
	engine.Demons.feed(engine, p)
	engine.Demons.sort_shop(engine, p)
	fill_shop(engine, p)
	engine.R133.refreshed(engine, p)
	return true


static func _chef(engine, p: Dictionary, target: Dictionary, source_id: String) -> void:
	var types: Array = engine.Naga.types(engine, target)
	if types.is_empty():return
	var tribe := str(types[RNG.next(engine.state.streams, "effects", types.size())])
	_random_minions(engine, p, [4, 5, 6], tribe, source_id)


static func previous_warband(engine, p: Dictionary) -> Array:
	if int(p.id) != 0:
		return []
	var board: Array = engine.state.get("previous_solo_warband", [])
	if board.size() < 6:
		return []
	return board.filter(func(card: Dictionary):
		var definition: Dictionary = engine.content.get_def(str(card.id))
		return definition.get("kind", "") == "minion" and definition.get("implemented", false))


static func load_warband(path: String = LAST_WARBAND) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var board: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not board is Array:
		return []
	for card in board:
		if not card is Dictionary or not card.get("id") is String or not card.get("keywords") is Array:
			return []
		if typeof(card.get("attack")) not in [TYPE_INT, TYPE_FLOAT] or typeof(card.get("health")) not in [TYPE_INT, TYPE_FLOAT]:
			return []
	return board


static func store_warband(engine, path: String = LAST_WARBAND) -> Error:
	var p: Dictionary = engine.state.players[0]
	if p.alive and engine.state.phase != "finished":
		return ERR_UNAVAILABLE
	var board: Array = []
	for card in p.get("eliminated_board", p.board):
		if engine.content.get_def(str(card.def_id)).get("kind", "") != "minion":
			continue
		var value: Vector2i = engine.stats(card)
		var words: Array = engine.keywords(card).filter(func(word): return word in BONUS_KEYWORDS)
		board.append({"id": card.def_id, "attack": value.x, "health": value.y, "keywords": words})
	var temporary := ProjectSettings.globalize_path(path + ".tmp")
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(board))
	file.flush()
	var written := file.get_error()
	file.close()
	if written != OK:
		return written
	return DirAccess.rename_absolute(temporary, ProjectSettings.globalize_path(path))


static func _thief(engine, p: Dictionary, source_id: String, keep_stats: bool) -> void:
	var cards: Array = []
	var ids: Array = []
	for old in RNG.shuffle(previous_warband(engine, p), engine.state.streams, "choice"):
		if old.id in ids:
			continue
		ids.append(old.id)
		var card: Dictionary = engine.make_card(old.id, int(p.id))
		var definition: Dictionary = engine.content.get_def(old.id)
		var value := Vector2i(int(old.attack), int(old.health)) if keep_stats else Vector2i(20, 20)
		var base := Vector2i(int(definition.attack), int(definition.health))
		var override: Vector2i = value + base - engine.stats(card)
		card["base_override"] = {"attack": override.x, "health": override.y}
		if keep_stats:
			card["extra_keywords"] = old.keywords.filter(func(word): return word in BONUS_KEYWORDS)
		engine.printed_stats(card)
		cards.append(card)
		if cards.size() == 3:
			break
	_discovery(engine, p, source_id, cards)
