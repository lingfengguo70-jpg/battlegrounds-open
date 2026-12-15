extends RefCounted

const KERRIGAN = ["BG31_HERO_811p", "BG31_HERO_811p2", "BG31_HERO_811p3"]
const LARVA = "BG31_HERO_811t"
const RAYNOR = "BG31_HERO_801p"
const CRUISER = "BG31_HERO_801pt"
const SINGLE_UPGRADES = ["f", "h", "i", "j"]
const CRUISER_LEVELS = {"a": 1, "b": 1, "c": 1, "d": 1, "e": 1, "f": 4, "h": 5, "i": 6, "j": 6}
const ZERG_CHOICE = "s15_zerg_morph"
const FIXED_ZERG_CHOICE = "s15_fixed_zerg"
const ZERG_FORMS = [
	["BG31_HERO_811t2", "BG31_HERO_811t3", "BG31_HERO_811t4"],
	["BG31_HERO_811t5", "BG31_HERO_811t6", "BG31_HERO_811t7"],
	["BG31_HERO_811t8", "BG31_HERO_811t9", "BG31_HERO_811t10"],
]
const HANDLER = "s15_starcraft"
const TRIGGERS = {
	"zergling": "combat_start",
	"roach": "turn_end",
	"hydralisk": "rally",
	"baneling": "deathrattle",
	"mutalisk": "enemy_killed",
	"lurker": "avenge",
	"infestor": "card_play_finished",
	"ultralisk": "combat_start",
	"cleave": "passive",
	"cruiser_opening": "combat_start",
	"cruiser_rally": "rally",
	"cruiser_death": "deathrattle",
	"cruiser_magnetic": "turn_end",
}

static func supports(definition: Dictionary, effect: Dictionary) -> bool:
	var op: String = str(effect.get("op", ""))
	if effect.get("handler", "") != HANDLER:
		return false
	if definition.kind == "spell":
		return op == "cruiser_upgrade" and CRUISER_LEVELS.has(effect.get("upgrade", "")) and effect.get("trigger", "") == ""
	return definition.kind == "minion" and TRIGGERS.has(op) and effect.get("trigger", "") == TRIGGERS[op]

static func start(engine, p: Dictionary) -> void:
	if engine.has_power(p, KERRIGAN[0]):
		p.board.append(engine.make_card(LARVA, int(p.id)))
	if engine.has_power(p, RAYNOR):
		p.board.append(engine.make_card(CRUISER, int(p.id)))

static func cost(engine, slot: Dictionary, price: int) -> int:
	var began: int = int(slot.progress.get("zerg_stage_round", 1))
	return maxi(0, price - (int(engine.state.round) - began))

static func unlock(engine, p: Dictionary, slot: Dictionary, price: int) -> String:
	var current: String = slot.active_power_id
	p.coins -= price
	engine.consume_power(p)
	engine.Elementals.spent(engine, p, price)
	engine.emit("HeroPowerUsed", int(p.id), {"power_id": current, "slot_id": slot.slot_id, "epoch": slot.epoch, "cost": price})
	slot.active_power_id = KERRIGAN[KERRIGAN.find(current) + 1]
	slot.epoch += 1
	slot.progress["zerg_stage_round"] = int(engine.state.round)
	engine.Powers.ledger(engine, p).used = 0
	p.power_used = false
	engine.emit("HeroPowerTransformed", int(p.id), {"power_id": slot.active_power_id, "slot_id": slot.slot_id, "epoch": slot.epoch})
	return ""

static func zerg_tier(engine, p: Dictionary) -> int:
	var tier := 1
	for id in engine.active_powers(p):
		tier = maxi(tier, KERRIGAN.find(id) + 1)
	return tier

static func discover_fixed_zerg(engine, p: Dictionary, source: Dictionary, amount: int) -> void:
	var tier := zerg_tier(engine, p)
	var pool: Array = ZERG_FORMS[tier - 1].duplicate()
	if tier > 1:
		pool.append_array(ZERG_FORMS[tier - 2])
	engine.resolve_discovery(p, pool, FIXED_ZERG_CHOICE, amount, source)

static func fix_zerg(engine, card: Dictionary) -> void:
	var definition: Dictionary = engine.content.get_def(card.def_id)
	card["zerg_fixed"] = true
	card.modifiers.append({"attack": 6 - int(definition.attack), "health": 6 - int(definition.health),
		"duration": "permanent", "source": "BG31_HERO_811_Buddy"})
	engine.printed_stats(card)

static func morph_candidates(engine, tier: int, current: Dictionary) -> Array:
	var high: Array = ZERG_FORMS[tier - 1].duplicate()
	var rest: Array = [] if tier == 1 else ZERG_FORMS[tier - 2].duplicate()
	var current_base: String = str(current.get("base_id", ""))
	high.erase(current_base)
	rest.erase(current_base)
	var guaranteed: String = high.pop_at(engine.RNG.next(engine.state.streams, "choice", high.size()))
	var selection: Array = engine.RNG.shuffle(high + rest, engine.state.streams, "choice").slice(0, 2)
	selection.append(guaranteed)
	return engine.RNG.shuffle(selection, engine.state.streams, "choice")

static func on_turn_start(engine, p: Dictionary) -> void:
	var cards := pending_morphs(engine, p)
	if cards.is_empty():
		return
	p["zerg_offered_round"] = int(engine.state.round)
	for card in cards:
		offer_morph(engine, p, card)

static func pending_morphs(engine, p: Dictionary) -> Array:
	if int(engine.state.round) == 1 or int(p.get("zerg_offered_round", 0)) == int(engine.state.round):
		return []
	return p.board.filter(func(card): return engine.content.get_def(card.def_id).get("zerg", false) and not card.get("zerg_fixed", false))

static func offer_morph(engine, p: Dictionary, card: Dictionary) -> void:
	var definition: Dictionary = engine.content.get_def(card.def_id)
	var tier := zerg_tier(engine, p)
	var options := []
	for id in morph_candidates(engine, tier, definition):
		var option_id: String = str(engine.content.get_def(id).golden_id) if definition.golden else id
		options.append(engine.make_card(option_id, int(p.id)))
	engine.enqueue_choice(p, {"kind": ZERG_CHOICE, "tier": tier, "options": options,
		"source_instance": int(card.instance_id), "source_form": str(card.def_id)})

static func resolve_morph(engine, p: Dictionary, choice: Dictionary, index: int) -> String:
	var position: int = engine.find_index(p.board, int(choice.source_instance))
	p.choices.pop_front()
	if position < 0 or p.board[position].def_id != choice.source_form:
		return ""
	var card: Dictionary = p.board[position]
	var stats: Vector2i = engine.stats(card)
	card.def_id = str(choice.options[index].def_id)
	card.pool_base = str(engine.content.get_def(card.def_id).base_id)
	var delta: Vector2i = stats - engine.stats(card)
	if delta != Vector2i.ZERO:
		card.modifiers.append({"attack": delta.x, "health": delta.y, "duration": "permanent", "source": LARVA})
	engine.printed_stats(card)
	engine.emit("CardTransformed", int(p.id), {"instance_id": card.instance_id, "id": card.def_id, "source": LARVA})
	engine.emit("ChoiceResolved", int(p.id), {"kind": ZERG_CHOICE, "id": card.def_id})
	return ""

static func after_play(engine, p: Dictionary) -> void:
	if not engine.combat_context.is_empty() or engine.state.phase != "recruit":
		return
	engine.trigger(p, "card_play_finished", {})

static func after_enemy_killed(engine, p: Dictionary, dead: Dictionary) -> void:
	if int(dead.get("killed_by_owner", -1)) != int(p.id) or int(dead.get("killed_by", -1)) < 0:
		return
	for card in engine.Undead.board(engine, p):
		for effect in engine.Triggers.effects(engine, card):
			if effect.get("handler", "") == HANDLER and effect.get("op", "") == "mutalisk":
				engine.effect(p, effect, card)

static func execute(engine, p: Dictionary, effect: Dictionary, source: Dictionary) -> bool:
	if effect.get("handler", "") != HANDLER:
		return false
	var amount: int = int(effect.get("amount", 0))
	match str(effect.op):
		"zergling":
			var board: Array = engine.Undead.board(engine, p)
			var position: int = board.find(source) + 1
			for i in amount:
				engine.Beasts.summon(engine, p, str(source.def_id), position + i, false, source)
		"roach":
			engine.buff(source, 0, amount * int(p.tier))
		"hydralisk":
			engine.Undead.local_buff(engine, source, amount * int(p.tier), 0, true)
		"baneling":
			if not engine.combat_context.is_empty():
				for i in amount:
					var enemies := living_enemies(engine, p)
					if enemies.is_empty():
						break
					var victim: Dictionary = enemies[engine.RNG.next(engine.state.streams, "combat", enemies.size())]
					combat_damage(engine, source, victim, int(source.attack))
		"mutalisk":
			engine.Undead.local_buff(engine, source, amount, 0, true)
		"lurker":
			engine.Undead.local_buff(engine, source, amount, amount, true)
		"infestor":
			for card in p.board:
				engine.buff(card, amount, amount)
		"ultralisk":
			engine.buff(source, (amount - 1) * int(source.attack), (amount - 1) * int(source.max_health))
		"cruiser_upgrade":
			upgrade_cruisers(engine, p, effect)
		"cruiser_opening":
			var count := 2 if "i" in source.get("cruiser_upgrades", []) else 1
			for unused in count:
				var enemies := living_enemies(engine, p)
				if enemies.is_empty():
					break
				var highest: int = enemies.reduce(func(n, card): return maxi(n, int(card.health)), 0)
				var targets := enemies.filter(func(card): return int(card.health) == highest)
				combat_damage(engine, source, targets[engine.RNG.next(engine.state.streams, "combat", targets.size())], amount)
		"cruiser_rally":
			for card in engine.Undead.board(engine, p):
				if not is_same(card, source):
					engine.buff(card, amount, 0)
		"cruiser_death":
			var allies: Array = engine.Undead.board(engine, p).filter(func(card): return int(card.get("health", 1)) > 0)
			if not allies.is_empty():
				engine.buff(allies[0], amount, amount)
		"cruiser_magnetic":
			engine.Mechs.random_cards(engine, p, {"magnetic": true, "tribe": "机械", "amount": 1}, source)
		_:
			return false
	return true

static func living_enemies(engine, p: Dictionary) -> Array:
	var side: int = engine.combat_context.players.find(p)
	return engine.combat_context.boards[1 - side].filter(func(card): return int(card.health) > 0)

static func combat_damage(engine, source: Dictionary, victim: Dictionary, amount: int) -> void:
	var origin := {"instance_id": source.instance_id, "owner": source.owner}
	var group: int = engine.Combat.damage_group(engine)
	engine.Combat.hit(origin, victim, amount, false, engine)
	engine.Combat.mark_fatal(origin, victim, group)

static func cruiser_cards(engine, cards: Array) -> Array:
	return cards.filter(func(card): return engine.content.get_def(card.def_id).get("base_id", "") == CRUISER)

static func can_upgrade(engine, p: Dictionary, definition: Dictionary) -> bool:
	var family: String = str(definition.get("battlecruiser_upgrade", ""))
	return cruiser_cards(engine, engine.Undead.board(engine, p)).any(func(card):
		return family not in SINGLE_UPGRADES or family not in card.get("cruiser_upgrades", []))

static func on_shop_refresh(engine, p: Dictionary) -> void:
	if not engine.has_power(p, RAYNOR):
		return
	var cruisers := cruiser_cards(engine, p.board + p.hand)
	if cruisers.is_empty() or p.shop.any(func(card): return engine.content.get_def(card.def_id).has("battlecruiser_upgrade")):
		return
	var pool := cruiser_upgrade_pool(engine, p, cruisers, p.hand)
	if pool.is_empty():
		return
	var id: String = pool[engine.RNG.next(engine.state.streams, "shop" + str(p.id), pool.size())]
	p.shop.append(engine.make_card(id, int(p.id)))

static func grant_buddy_upgrades(engine, p: Dictionary, source: Dictionary, amount: int) -> void:
	var cruisers := cruiser_cards(engine, p.board + p.hand)
	for unused in amount:
		var pool := cruiser_upgrade_pool(engine, p, cruisers, p.hand + p.pending_rewards)
		if pool.is_empty():
			return
		var id: String = pool[engine.RNG.next(engine.state.streams, "effects", pool.size())]
		engine.receive_card(p, engine.make_card(id, int(p.id)), source)

static func cruiser_upgrade_pool(engine, p: Dictionary, cruisers: Array, held: Array) -> Array:
	var pool: Array = []
	for family in CRUISER_LEVELS:
		var offset: int = int(p.tier) - int(CRUISER_LEVELS[family])
		if offset < 0:
			continue
		var id: String = CRUISER + family + (str(offset + 1) if offset > 0 else "")
		if not engine.content.get_def(id).get("implemented", false):
			continue
		if family in SINGLE_UPGRADES:
			if held.any(func(card): return engine.content.get_def(card.def_id).get("battlecruiser_upgrade", "") == family):
				continue
			if not cruisers.is_empty() and cruisers.all(func(card): return family in card.get("cruiser_upgrades", [])):
				continue
		pool.append(id)
	pool.sort()
	return pool

static func first_upgrade_free(engine, p: Dictionary) -> bool:
	return int(p.get("cruiser_free_round", -1)) != int(engine.state.round) and cruiser_cards(engine, p.board).any(func(card):
		return "f" in card.get("cruiser_upgrades", []))

static func inherit_triple(merged: Dictionary, material: Dictionary) -> void:
	if material.get("zerg_fixed", false):
		merged["zerg_fixed"] = true
	for family in material.get("cruiser_upgrades", []):
		record_upgrade(merged, family)
	if "j" in merged.get("cruiser_upgrades", []):
		merged.enhanced_reborn_available = true

static func record_upgrade(card: Dictionary, family: String) -> void:
	if not card.has("cruiser_upgrades"):
		card["cruiser_upgrades"] = []
	if family not in card.cruiser_upgrades:
		card.cruiser_upgrades.append(family)

static func add_cruiser_effect(card: Dictionary, op: String, trigger: String, amount: int) -> void:
	if not card.has("attached_effects"):
		card["attached_effects"] = []
	for effect in card.attached_effects:
		if effect.get("handler", "") == HANDLER and effect.get("op", "") == op:
			if op != "cruiser_magnetic":
				effect.amount += amount
			return
	card.attached_effects.append({"handler": HANDLER, "op": op, "trigger": trigger, "amount": amount})

static func merge_upgrade_effect(merged: Dictionary, effect: Dictionary) -> bool:
	if effect.get("handler", "") != HANDLER or not str(effect.get("op", "")).begins_with("cruiser_"):
		return false
	add_cruiser_effect(merged, str(effect.op), str(effect.trigger), int(effect.amount))
	return true

static func upgrade_cruisers(engine, p: Dictionary, effect: Dictionary) -> void:
	var family: String = effect.upgrade
	var amount: int = int(effect.amount)
	for card in cruiser_cards(engine, engine.Undead.board(engine, p)):
		if family in SINGLE_UPGRADES and family in card.get("cruiser_upgrades", []):
			continue
		record_upgrade(card, family)
		match family:
			"a": engine.buff(card, amount, 0, "permanent", CRUISER)
			"b": engine.buff(card, 0, amount, "permanent", CRUISER)
			"c": add_cruiser_effect(card, "cruiser_opening", "combat_start", amount)
			"d": add_cruiser_effect(card, "cruiser_rally", "rally", amount)
			"e": add_cruiser_effect(card, "cruiser_death", "deathrattle", amount)
			"h": add_cruiser_effect(card, "cruiser_magnetic", "turn_end", 1)
			"j":
				engine.add_keyword(card, "REBORN")
				card.enhanced_reborn_available = true
