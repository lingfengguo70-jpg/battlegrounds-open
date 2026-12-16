extends RefCounted

const ExternalText = preload("res://domain/resources/external_content.gd")
const RNG = preload("res://domain/rules/deterministic_rng.gd")
const ID = "BG25_HERO_100pt"
const POWER = "BG25_HERO_100p"
const HANDLER = "undead_creation"
const HERO = "BG25_HERO_100"
const FIRST = "creation_first"
const SECOND = "creation_second"
const LIMIT = 3
const REBORN_CONFLICTS = ["REBORN", "POISONOUS", "VENOMOUS"]
const OPS = {
	"summon_and_get_creations": "deathrattle", "death_buff": "deathrattle",
	"swap_stats": "battlecry", "target_buff": "battlecry", "adjacent_health": "battlecry",
	"summon_tokens": "battlecry", "reborn_keyword": "battlecry", "personal_growth": "turn_start",
	"reborn_growth": "reborn", "summon_attack": "summoned", "death_growth": "any_death",
	"avenge_growth": "avenge", "avenge_keywords": "avenge", "avenge_refresh": "avenge",
	"avenge_give": "avenge", "copy_enemy": "rally", "other_undead_attack": "aura",
	"carapace": ""
}

static func supports(definition: Dictionary, spec: Dictionary) -> bool:
	if spec.get("handler", "") != HANDLER:
		return false
	var op = str(spec.get("op", ""))
	if definition.kind == "hero_power":
		return op == "craft" and spec.get("trigger", "") == ""
	if definition.kind == "spell":
		return op == "carapace" and spec.get("trigger", "") == ""
	if definition.kind != "minion":return false
	if op == "summon_tokens" and spec.get("trigger", "") == "deathrattle":return true
	return OPS.get(op, "invalid") == spec.get("trigger", "")

static func component(engine, id: String) -> Dictionary:
	var definition: Dictionary = engine.content.get_def(id)
	var overrides: Dictionary = engine.content.pack.undead_creation.overrides
	if overrides.has(id):
		definition = definition.duplicate(true)
		var patch: Dictionary = overrides[id].duplicate()
		if definition.name != id:patch.erase("name")
		if definition.get("_external_text", false):patch.erase("text")
		definition.merge(patch, true)
	return definition

static func component_ids(engine, p: Dictionary, pool_no: int, first: String = "", capped: bool = true) -> Array:
	var pool: Array = engine.content.pack.undead_creation.pools[pool_no - 1].duplicate()
	if not "龙" in engine.state.enabled_tribes:
		pool.erase("BG26_ICC_027")
	var first_keywords: Array = [] if first.is_empty() else component(engine, first).keywords
	return pool.filter(func(id):
		var row = component(engine, id)
		if capped and int(row.tier) > int(p.tier): return false
		if "REBORN" in first_keywords and row.keywords.any(func(word): return word in REBORN_CONFLICTS): return false
		return not ("REBORN" in row.keywords and first_keywords.any(func(word): return word in REBORN_CONFLICTS)))

static func craft(engine, owner: int, parts: Array) -> Dictionary:
	var first = component(engine, str(parts[0]))
	var second = component(engine, str(parts[1]))
	var card: Dictionary = engine.make_card(ID, owner)
	card["creation_parts"] = parts.duplicate()
	card["base_override"] = {"attack": int(first.attack) + int(second.attack), "health": int(first.health) + int(second.health)}
	card["damage_star"] = maxi(int(first.tier), int(second.tier))
	card["type_override"] = first.card_types.duplicate()
	for word in first.keywords + second.keywords:
		if word not in card.extra_keywords: card.extra_keywords.append(word)
	engine.printed_stats(card)
	return card

static func clear_form(card: Dictionary) -> void:
	for key in ["creation_parts", "damage_star", "type_override", "base_override"]:
		card.erase(key)

static func repair_evolution(engine, card: Dictionary) -> void:
	if not card.has("creation_parts") or card.def_id == ID: return
	# Older evolutions kept their components. Preserve printed stats without triggering gains on load.
	var printed = Vector2i(int(card.attack), int(card.health))
	clear_form(card)
	var delta: Vector2i = printed - engine.stats(card)
	if delta != Vector2i.ZERO:
		card.modifiers.append({"attack": delta.x, "health": delta.y, "duration": "permanent", "source": "evolve"})

static func fresh(engine, card: Dictionary, owner: int) -> Dictionary:
	return craft(engine, owner, card.creation_parts) if card.has("creation_parts") else engine.make_card(card.def_id, owner)

static func component_definition(engine, creation: Dictionary, definition: Dictionary) -> Dictionary:
	if not creation.has("creation_parts") and not creation.get("creation_option", false):
		return definition
	if creation.get("creation_option", false):
		return component(engine, str(creation.def_id))
	var first = component(engine, str(creation.creation_parts[0]))
	var second = component(engine, str(creation.creation_parts[1]))
	var combined = definition.duplicate()
	combined["effects"] = first.effects + second.effects
	combined["tier"] = int(creation.damage_star)
	combined["card_types"] = creation.type_override
	return combined

static func art_id(card: Dictionary) -> String:
	return str(card.creation_parts[0]) if card.has("creation_parts") else str(card.def_id)

static func stats_text(engine, card: Dictionary) -> String:
	var lines: Array[String] = []
	for id in card.creation_parts:
		var row = component(engine, str(id))
		lines.append(str(row.name) + ("\n" + str(row.text) if not str(row.text).is_empty() else ""))
	return "\n".join(lines)

static func random_parts(engine, p: Dictionary) -> Array:
	# Combat samples from the full eligible pools below the player's tier. The
	# closely ranked slots documented for the Hero Power are for its Discover UI.
	var first_pool = component_ids(engine, p, 1)
	if first_pool.is_empty(): return []
	var first = str(first_pool[RNG.next(engine.state.streams, "effects", first_pool.size())])
	var second_pool = component_ids(engine, p, 2, first)
	if second_pool.is_empty(): return []
	return [first, str(second_pool[RNG.next(engine.state.streams, "effects", second_pool.size())])]

static func grant_and_summon(engine, p: Dictionary, spec: Dictionary, source: Dictionary) -> void:
	var board = engine.Undead.board(engine, p)
	var index = int(spec.get("summon_index", board.find(source) + 1))
	for unused in int(spec.amount):
		var parts = random_parts(engine, p)
		if parts.is_empty(): return
		var body = craft(engine, int(p.id), parts)
		var summoned: Dictionary = engine.Beasts.summon(engine, p, ID, index, false, body)
		if not summoned.is_empty(): index += 1
		engine.receive_card(p, body, source)

static func execute(engine, p: Dictionary, spec: Dictionary, target: Dictionary) -> bool:
	if spec.get("handler", "") != HANDLER: return false
	var board: Array = engine.Undead.board(engine, p)
	var living = board.filter(func(card): return int(card.get("health", 1)) > 0)
	match str(spec.op):
		"summon_and_get_creations":
			grant_and_summon(engine, p, spec, target)
		"death_buff":
			if spec.get("random", false):
				living = living.filter(func(card): return engine.Undead.tribe(engine, card, str(spec.tribe)))
				if not living.is_empty():
					engine.Undead.local_buff(engine, living[RNG.next(engine.state.streams, "effects", living.size())], int(spec.attack), int(spec.health))
			else:
				for card in living:
					if not spec.has("tribe") or engine.Undead.tribe(engine, card, str(spec.tribe)):
						engine.Undead.local_buff(engine, card, int(spec.attack), int(spec.health), bool(spec.get("permanent", false)))
		"swap_stats", "target_buff", "reborn_keyword":
			var victim: Dictionary = engine.effect_target
			if victim.is_empty() and engine.Undead.is_combat(engine):
				var candidates: Array = engine.battlecry_candidates(p, target, spec)
				if not candidates.is_empty(): victim = candidates[RNG.next(engine.state.streams, "effects", candidates.size())]
			if victim.is_empty(): return true
			if spec.op == "reborn_keyword": engine.add_keyword(victim, "REBORN")
			elif spec.op == "target_buff": engine.buff(victim, int(spec.attack), int(spec.health))
			else:
				var value: Vector2i = engine.stats(victim) if not engine.Undead.is_combat(engine) else Vector2i(int(victim.attack), int(victim.max_health))
				engine.buff(victim, value.y - value.x, maxi(1, value.x) - value.y)
		"adjacent_health":
			for id in engine.Triggers.adjacent_instances(board, board.find(target)):
				var index: int = engine.find_index(board, int(id))
				if index >= 0 and int(board[index].get("health", 1)) > 0: engine.buff(board[index], 0, int(spec.health))
		"summon_tokens":
			var index = int(spec.get("summon_index", board.find(target) + 1))
			for unused in int(spec.amount):
				var token: Dictionary = {}
				if spec.has("attack"):
					token = engine.make_card(str(spec.id), int(p.id))
					token["base_override"] = {"attack": int(spec.attack), "health": int(spec.health)}
					engine.printed_stats(token)
				if not engine.Beasts.summon(engine, p, str(spec.id), index, false, token).is_empty(): index += 1
		"personal_growth", "death_growth", "reborn_growth", "avenge_growth":
			engine.Undead.local_buff(engine, target, int(spec.attack), int(spec.health), bool(spec.get("permanent", false)))
		"avenge_keywords":
			for word in ["TAUNT", "REBORN"]: engine.add_keyword(target, word)
		"avenge_refresh": p.free_refresh += int(spec.amount)
		"avenge_give": engine.receive_card(p, engine.make_card(str(spec.id), int(p.id)), target)
		"copy_enemy":
			if engine.Undead.is_combat(engine):
				var rivals: Array = engine.combat_context.boards[1 - engine.combat_context.players.find(p)]
				var candidates = rivals.filter(func(card): return int(card.health) > 0)
				if not candidates.is_empty():
					var card = candidates[RNG.next(engine.state.streams, "effects", candidates.size())]
					var copy: Dictionary = engine.R132.original(engine, p, card)
					engine.receive_card(p, copy, target)
		"carapace":
			var active = int(p.get("creation_carapace_round", -1)) == int(engine.state.round)
			p["creation_carapace_attack"] = int(spec.attack) + (int(p.get("creation_carapace_attack", 0)) if active else 0)
			p["creation_carapace_health"] = int(spec.health) + (int(p.get("creation_carapace_health", 0)) if active else 0)
			p["creation_carapace_round"] = int(engine.state.round)
			refresh_board_auras(engine,p)
		"other_undead_attack", "summon_attack": return true
		_: return false
	return true

static func after_summon(engine, p: Dictionary, card: Dictionary) -> void:
	if not engine.Undead.tribe(engine, card, "亡灵"): return
	for listener in engine.Undead.board(engine, p).duplicate():
		if not listener.has("creation_parts") or int(listener.instance_id) == int(card.instance_id) or int(listener.get("health", 1)) <= 0: continue
		for spec in engine.Triggers.effects(engine, listener):
			if spec.get("op", "") == "summon_attack": engine.buff(card, int(spec.attack), 0)

static func after_death(engine, players: Array, dead: Dictionary) -> void:
	for player in players:
		for card in engine.Undead.board(engine, player).duplicate():
			if not card.has("creation_parts") or int(card.instance_id) == int(dead.instance_id) or int(card.get("health", 1)) <= 0: continue
			for spec in engine.Triggers.effects(engine, card):
				if spec.get("op", "") == "death_growth": engine.effect(player, spec, card)

static func avenge(engine, p: Dictionary, source: Dictionary, spec: Dictionary) -> void:
	var count = int(source.get("creation_avenge", 0)) + 1
	source["creation_avenge"] = count % int(spec.threshold)
	if count >= int(spec.threshold):
		engine.emit("AvengeTriggered", int(p.id), {"source": source.instance_id, "handler": HANDLER, "op": spec.op})
		engine.effect(p, spec, source)

static func aura(engine, p: Dictionary, card: Dictionary, assume_on_board: bool = false) -> Vector2i:
	var board: Array = engine.Undead.board(engine, p)
	if not assume_on_board and engine.find_index(board, int(card.instance_id)) < 0:return Vector2i.ZERO
	var value = Vector2i.ZERO
	if int(p.get("creation_carapace_round", -1)) == int(engine.state.round):
		value = Vector2i(int(p.get("creation_carapace_attack", 0)), int(p.get("creation_carapace_health", 0)))
	if not engine.Undead.tribe(engine, card, "亡灵"):return value
	for listener in board:
		if not listener.has("creation_parts") or int(listener.instance_id) == int(card.instance_id) or int(listener.get("health", 1)) <= 0:continue
		for spec in engine.Triggers.effects(engine, listener):
			if spec.get("op", "") == "other_undead_attack":value.x += int(spec.attack)
	return value

static func refresh_board_auras(engine, p: Dictionary) -> void:
	var board: Array = engine.Undead.board(engine, p)
	if not engine.Undead.is_combat(engine):return
	if not board.any(func(card):return card.has("creation_aura") or card.has("creation_parts")) and int(p.get("creation_carapace_round", -1)) != int(engine.state.round):return
	for card in board:
		var previous: Vector2i = card.get("creation_aura", Vector2i.ZERO)
		var current = aura(engine, p, card, true)
		if previous == current:continue
		var delta = current - previous
		card["creation_aura"] = current
		card.attack += delta.x
		card.health += delta.y
		card.max_health += delta.y

static func offer_options(engine, p: Dictionary, pool: Array) -> Array:
	var selected: Array = []
	var tier = int(p.tier)
	for ceiling in [tier - 1, tier - 2, 1]:
		var eligible = pool.filter(func(id): return id not in selected and int(component(engine, str(id)).tier) >= ceiling)
		if eligible.is_empty(): eligible = pool.filter(func(id): return id not in selected)
		if not eligible.is_empty(): selected.append(eligible[RNG.next(engine.state.streams, "choice", eligible.size())])
	return selected

static func option(engine, p: Dictionary, id: String) -> Dictionary:
	var row = component(engine, id)
	var card: Dictionary = engine.make_card(id, int(p.id))
	card["creation_option"] = true
	card["base_override"] = {"attack": int(row.attack), "health": int(row.health)}
	card["extra_keywords"] = row.keywords.duplicate()
	engine.printed_stats(card)
	return card

static func open_choice(engine, p: Dictionary, first: String = "", previous: Dictionary = {}) -> void:
	var kind = FIRST if first.is_empty() else SECOND
	var pool = component_ids(engine, p, 1 if first.is_empty() else 2, first)
	var ids = offer_options(engine, p, pool)
	var choices = ids.map(func(id): return option(engine, p, str(id)))
	var spec = {"kind": kind, "tier": int(p.tier), "options": choices, "creation_first": first}
	engine.Choices.enqueue(engine, p, spec, previous)
	engine.emit("ChoiceOpened", int(p.id), {"kind": kind})

static func availability(engine, p: Dictionary) -> Dictionary:
	var cost = int(engine.power_cost(p))
	var reason = ""
	if remaining(engine, p) == 0 or engine.power_used(p): reason = "POWER_ALREADY_USED"
	elif int(p.coins) < cost: reason = "NOT_ENOUGH_COINS"
	elif p.hand.size() >= int(engine.content.rules.hand_limit): reason = "HAND_FULL"
	return {"available": reason.is_empty(), "reason": reason, "cost": cost, "targets": [], "handler": HANDLER}

static func use_power(engine, p: Dictionary) -> String:
	var cost = int(engine.power_cost(p))
	p.coins -= cost
	engine.consume_power(p, true)
	engine.Elementals.spent(engine, p, cost)
	open_choice(engine, p)
	engine.emit("HeroPowerUsed", int(p.id), {"hero": p.hero_id, "power_id": POWER})
	return ""

static func remaining(engine, p: Dictionary, slot_id: int = -1) -> int:
	return maxi(0, LIMIT - int(engine.Powers.ledger(engine, p, slot_id).get("game_used", 0)))

static func resolve_choice(engine, p: Dictionary, choice: Dictionary, index: int) -> String:
	var picked = str(choice.options[index].def_id)
	p.choices.pop_front()
	engine.emit("ChoiceResolved", int(p.id), {"kind": choice.kind, "id": picked})
	if choice.kind == FIRST:
		open_choice(engine, p, picked, choice)
	else:
		var body = craft(engine, int(p.id), [str(choice.creation_first), picked])
		engine.receive_card(p, body, {"def_id": POWER})
	return ""

static func previous_profile(engine,definitions: Dictionary={}) -> String:
	if definitions.is_empty():definitions=engine.content.definitions
	var config: Dictionary = engine.content.pack.get("undead_creation", {})
	var added = {}
	for id in config.get("added_definitions", []):
		var fields: Dictionary = ExternalText.schema().definitions[id].fields
		for field in fields:
			if field not in ["name", "text"] and int(definitions[id][field]) != int(fields[field].default):
				return ExternalText.numeric_hash(definitions)
		added[id] = true
	return ExternalText.numeric_hash(definitions, added)
