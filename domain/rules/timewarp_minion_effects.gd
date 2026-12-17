extends RefCounted
"""Runtime effects for the S15 Timewarped minion roster."""

const ExternalText = preload("res://domain/resources/external_content.gd")
const RNG = preload("res://domain/rules/deterministic_rng.gd")
const U = preload("res://domain/rules/undead_rules.gd")
const BOAR = "KW_TW_TIMEWARPED_BOAR"
# Artanis's four rewards that a Mothership can generate during combat.
const PROTOSS_REWARDS = ["BG31_HERO_802pt", "BG31_HERO_802pt1", "BG31_HERO_802pt4", "BG31_HERO_802pt5"]
const OPS = [
	"undead_play_attack", "elemental_play_growth", "elemental_play_shop",
	"play_elemental_invocation", "stat_spell_cost", "battlecry_minion_cost",
	"extra_tavern_stock",
	"buy_demon_board_buff",
	"play_attack_health", "eot_random_minion", "eot_get_token",
	"friendly_beast_death_grow", "eot_self_by_battlecries",
	"eot_per_type_buff", "eot_global_buff_improve_small_card",
	"damaged_tribe_health", "damaged_tavern_spell_discount", "eot_summon_base_copy",
	"next_turn_coins_on_trigger", "next_turn_coins_on_deathrattle",
	"deathrattle_random_tribe_card", "cast_spell", "play_tier_buff", "elise_promote",
	"traveler_reward", "winner_reward", "scout_improve", "scout_reward",
	"hand_pirate_buff", "high_tier_pirate_buff", "damage_highest_health_enemy",
	"rally_multiply_stats", "elemental_sale_reward", "spend_shop_growth",
	"play_quilboar_gems", "spend_quilboar_gems", "restore_shield", "shield_gem_power",
	"sale_tier_reward", "avenge_gem_power", "murloc_sale_spell_power",
	"buy_elemental_stats", "consumed_minion_stats", "copy_cast_tavern_spell",
	"damaged_gem_power", "gem_target_resilient", "hand_murloc_stats", "play_murloc_buff",
	"eot_friendly_battlecries", "get_keyword_gem", "damaged_menagerie_stats",
	"damaged_undead_attack", "shield_prevented_attack", "combat_summon_multiplier", "enhanced_reborn_neighbor",
	"adjacent_battlecries", "mech_play_buff", "recycle_satellite", "eot_chromadrake_battlecry",
	"deathrattle_spell_attack", "summon_skeletons_with_overflow",
	"deathrattle_self_growth", "deathrattle_warband_growth", "reincarnate_in_undead",
	"pagle_triple_reward", "henchman_second_kill", "summon_and_get_pirates", "adjacent_deathrattles",
	"rally_rightmost_triggers", "summoned_beast_growth", "kiljaeden_improve",
	"start_wheel", "boar_reward", "played_deathrattle_and_rally", "sergeant_warband_health",
	"senior_scout_discover", "senior_scout_improve", "wallow_discover",
	"reflect_tavern_spell", "crew_ship",
	"protoss_reward", "carrier_interceptor", "colossus_splash", "void_ray_grow",
	"graverobber_activate", "graverobber_summon", "combat_copy_left", "mythrax_opening_stats", "phalanx_menagerie"
]
const TRIGGERS = {
	"undead_play_attack": ["card_played"],
	"elemental_play_growth": ["card_played"],
	"elemental_play_shop": ["card_played"],
	"play_elemental_invocation": ["card_play_finished"],
	"stat_spell_cost": ["passive"],
	"battlecry_minion_cost": ["passive"],
	"extra_tavern_stock": ["passive"],
	"buy_demon_board_buff": ["card_bought"],
	"play_attack_health": ["stats_changed"],
	"eot_random_minion": ["turn_end"],
	"eot_get_token": ["turn_end"],
	"friendly_beast_death_grow": ["friendly_death"],
	"eot_self_by_battlecries": ["turn_end"],
	"eot_per_type_buff": ["turn_end"],
	"eot_global_buff_improve_small_card": ["turn_end"],
	"damaged_tribe_health": ["hero_damage"],
	"damaged_tavern_spell_discount": ["hero_damage"],
	"eot_summon_base_copy": ["turn_end"],
	"next_turn_coins_on_trigger": ["battlecry"],
	"next_turn_coins_on_deathrattle": ["deathrattle"],
	"deathrattle_random_tribe_card": ["deathrattle"],
	"cast_spell": ["turn_end", "deathrattle", "friendly_beast_attack", "battlecry"],
	"play_tier_buff": ["card_played"],
	"elise_promote": ["manual_refresh"],
	"traveler_reward": ["avenge"],
	"winner_reward": ["turn_start"],
	"scout_improve": ["turn_start"],
	"scout_reward": ["sell"],
	"hand_pirate_buff": ["hand_entered"],
	"high_tier_pirate_buff": ["card_play_finished"],
	"damage_highest_health_enemy": ["combat_start"],
	"rally_multiply_stats": ["rally"],
	"elemental_sale_reward": ["minion_sold"],
	"spend_shop_growth": ["coins_spent"],
	"play_quilboar_gems": ["card_play_finished"],
	"spend_quilboar_gems": ["coins_spent"],
	"restore_shield": ["divine_shield_lost"],
	"shield_gem_power": ["divine_shield_lost"],
	"sale_tier_reward": ["minion_sold"],
	"avenge_gem_power": ["avenge"],
	"murloc_sale_spell_power": ["minion_sold"],
	"buy_elemental_stats": ["card_bought"],
	"consumed_minion_stats": ["minion_consumed"],
	"copy_cast_tavern_spell": ["tavern_spell_resolved"],
	"damaged_gem_power": ["damaged"],
	"gem_target_resilient": ["blood_gem_played"],
	"hand_murloc_stats": ["stats_changed"],
	"play_murloc_buff": ["card_play_finished"],
	"eot_friendly_battlecries": ["turn_end"],
	"get_keyword_gem": ["battlecry", "deathrattle"],
	"damaged_menagerie_stats": ["damaged"],
	"damaged_undead_attack": ["damaged"],
	"shield_prevented_attack": ["shield_prevented"],
	"combat_summon_multiplier": ["summoned"],
	"enhanced_reborn_neighbor": ["combat_start"],
	"adjacent_battlecries": ["deathrattle", "turn_end"],
	"mech_play_buff": ["card_played"],
	"recycle_satellite": ["sell"],
	"eot_chromadrake_battlecry": ["turn_end"],
	"deathrattle_spell_attack": ["friendly_death"],
	"summon_skeletons_with_overflow": ["deathrattle"],
	"deathrattle_self_growth": ["deathrattle_resolved"],
	"deathrattle_warband_growth": ["deathrattle_resolved"],
	"reincarnate_in_undead": ["deathrattle"],
	"pagle_triple_reward": ["attack_kill"],
	"henchman_second_kill": ["enemy_killed"],
	"summon_and_get_pirates": ["deathrattle"],
	"adjacent_deathrattles": ["deathrattle"],
	"rally_rightmost_triggers": ["rally"],
	"summoned_beast_growth": ["summoned"],
	"kiljaeden_improve": ["turn_start"],
	"start_wheel": ["turn_start"],
	"boar_reward": ["friendly_death"],
	"played_deathrattle_and_rally": ["card_played"],
	"sergeant_warband_health": ["deathrattle"],
	"reflect_tavern_spell": ["tavern_spell_resolved"],
	"senior_scout_discover": ["sell"],
	"senior_scout_improve": ["turn_end"],
	"wallow_discover": ["activate"],
	"crew_ship": ["turn_start"],
	"protoss_reward": ["avenge"],
	"carrier_interceptor": ["avenge"],
	"colossus_splash": ["rally"],
	"void_ray_grow": ["friendly_attack"],
	"graverobber_activate": ["activate"],
	"graverobber_summon": ["deathrattle"],
	"combat_copy_left": ["combat_start"],
	"mythrax_opening_stats": ["combat_start"],
	"phalanx_menagerie": ["deathrattle"]
}

static func supports(definition: Dictionary, spec: Dictionary) -> bool:
	var op = str(spec.get("op", ""))
	return definition.get("kind", "") == "minion" and spec.get("handler", "") == "timewarp_minion" and op in OPS and str(spec.get("trigger", "")) in TRIGGERS.get(op, [])

static func execute(engine, p: Dictionary, spec: Dictionary, target: Dictionary) -> bool:
	if spec.get("handler", "") != "timewarp_minion" or str(spec.get("op", "")) not in OPS:
		return false
	match str(spec.get("op", "")):
		"cast_spell":
			var spell: Dictionary = engine.content.get_def(str(spec.id)).duplicate(true)
			spell["automatic"] = true
			var repeats = 1
			if spec.has("repeat_for_keyword"):
				for ally in U.board(engine, p):
					if spec.repeat_for_keyword in engine.keywords(ally):
						repeats += 1
			for unused in int(spec.get("amount", 1)) * repeats:
				var aim: Dictionary = engine.effect_target if spec.has("target") else {}
				engine.cast(p, spell, aim)
		"next_turn_coins_on_trigger", "next_turn_coins_on_deathrattle":
			p["next_coins"] = int(p.get("next_coins", 0)) + int(spec.get("amount", 1))
		"deathrattle_random_tribe_card":
			for unused in int(spec.get("amount", 1)):
				var pool = engine.generation_candidates(p, {"tribe": str(spec.get("tribe", "恶魔"))}, target)
				if not pool.is_empty():
					var id = str(pool[RNG.next(engine.state.streams, "effects", pool.size())])
					engine.receive_card(p, engine.make_card(id, int(p.id)), target)
		"eot_random_minion":
			var pool = engine.generation_candidates(p, {"tier": int(p.tier)}, target)
			for unused in int(spec.get("amount", 1)):
				if not pool.is_empty():
					var id = str(pool[RNG.next(engine.state.streams, "effects", pool.size())])
					engine.receive_card(p, engine.make_card(id, int(p.id)), target)
		"eot_get_token":
			for unused in int(spec.get("amount", 1)):
				engine.receive_card(p, engine.make_card(str(spec.get("token_id", "")), int(p.id)), target)
		"protoss_reward":
			for unused in int(spec.amount):
				var id = PROTOSS_REWARDS[RNG.next(engine.state.streams, "effects", PROTOSS_REWARDS.size())]
				engine.receive_card(p, engine.make_card(id, int(p.id)), target)
		"carrier_interceptor":
			var position = U.board(engine, p).find(target)
			engine.Beasts.summon(engine, p, str(spec.id), position, false, {}, protoss_power(target, spec))
			engine.Beasts.increment(engine, p, target, "carrier_upgrades")
		"start_wheel":
			engine.R134.wheel(engine, p, target, int(spec.multiplier))
		"boar_reward":
			_boar_reward(engine, p, spec, target)
		"eot_self_by_battlecries":
			var multiplier = 1 + int(p.get("battlecry_count", 0))
			engine.buff(target, int(spec.get("attack", 2)) * multiplier, int(spec.get("health", 2)) * multiplier)
		"eot_per_type_buff":
			_eot_per_type_buff(engine, p, spec)
		"eot_global_buff_improve_small_card":
			var attack = int(target.get("timewarp_painter_attack", spec.get("attack", 1)))
			var health = int(target.get("timewarp_painter_health", spec.get("health", 1)))
			for card in p.board.duplicate():
				engine.buff(card, attack, health)
		"eot_summon_base_copy":
			var source_stats = engine.stats(target)
			var position = p.board.find(target) + 1
			var token_id = str(spec.get("token_id", ""))
			for index in int(spec.get("amount", 1)):
				var child = engine.make_card(token_id, int(p.id))
				child["base_override"] = {"attack": source_stats.x, "health": source_stats.y}
				engine.Beasts.summon(engine, p, token_id, position + index if position > 0 else -1, false, child)
		"buy_demon_board_buff":
			for card in p.board.duplicate():
				if _has_type(engine, card, "恶魔"):
					engine.buff(card, int(spec.get("attack", 4)), int(spec.get("health", 4)))
		"traveler_reward":
			_give_minor_cards(engine, p, target, int(spec.amount))
		"winner_reward":
			if int(target.get("timewarp_survived_round", -1)) == int(engine.state.round) - 1:
				target.erase("timewarp_survived_round")
				for unused in int(spec.amount):
					engine.grant_triple_reward_card(p, target, "timewarp_winner:" + str(engine.state.next_instance))
		"scout_improve":
			target["timewarp_scout_bonus"] = int(target.get("timewarp_scout_bonus", 0)) + int(spec.amount)
		"scout_reward":
			U.random_cards(engine, p, {"tier": 7, "amount": int(spec.amount) + int(target.get("timewarp_scout_bonus", 0))}, target)
		"senior_scout_improve":
			var before = int(target.get("discovery_tier", spec.initial))
			var maximum: int = engine.max_tavern_tier(p)
			if before < maximum:
				target["discovery_tier"] = mini(before + int(spec.amount), maximum)
				engine.emit("EffectLevelIncreased", int(p.id), {"source_instance": target.instance_id, "field": "discovery_tier", "before": before, "after": target.discovery_tier})
		"senior_scout_discover":
			var tier = int(target.get("discovery_tier", spec.initial))
			var pool = engine.discovery_candidates(p, {"tier": tier}, target)
			engine.resolve_discovery(p, pool, "r13_gift", int(spec.amount), target, false, tier, true)
		"damage_highest_health_enemy":
			_damage_highest_health_enemy(engine, p, target, int(spec.multiplier))
		"enhanced_reborn_neighbor":
			var board = U.board(engine, p)
			var position = engine.find_index(board, int(target.instance_id))
			if position < 0:
				return true
			for neighbor in ([position - 1, position + 1] if spec.left_and_right else [position + 1]):
				if neighbor >= 0 and neighbor < board.size() and _has_type(engine, board[neighbor], "亡灵"):
					engine.add_keyword(board[neighbor], "REBORN")
					board[neighbor]["enhanced_reborn_available"] = true
		"rally_multiply_stats":
			var times = int(target.get("timewarp_sea_glass_rallies", 0))
			if U.is_combat(engine) and times < int(spec.limit):
				target["timewarp_sea_glass_rallies"] = times + 1
				var extra = int(spec.multiplier) - 1
				U.local_buff(engine, target, int(target.attack) * extra, int(target.max_health) * extra)
		"elemental_sale_reward":
			var sales = int(target.get("timewarp_elemental_sales", 0)) + 1
			var threshold = int(spec.threshold)
			target["timewarp_elemental_sales"] = sales % threshold
			if sales >= threshold:
				U.random_cards(engine, p, {"tribe": "元素", "amount": int(spec.amount)}, target)
		"sale_tier_reward":
			U.random_cards(engine, p, spec, target)
		"murloc_sale_spell_power":
			var sales = int(target.get("timewarp_murloc_sales", 0)) + 1
			var threshold = int(spec.threshold)
			target["timewarp_murloc_sales"] = sales % threshold
			if sales >= threshold:
				engine.R16.add_spell_bonus(p, Vector2i(int(spec.attack), int(spec.health)))
		"avenge_gem_power":
			for unused in int(spec.amount):
				engine.receive_card(p, engine.make_card("BG20_GEM", int(p.id)), target)
			engine.Quilboar.enhance(engine, p, int(spec.attack), int(spec.health))
		"recycle_satellite":
			var stats: Vector2i = engine.stats(target)
			var words: Array = engine.keywords(target).filter(func(word): return word in engine.R133.WORDS)
			for unused in int(spec.amount):
				var satellite: Dictionary = engine.make_card(str(spec.id), int(p.id))
				var printed = engine.content.get_def(satellite.def_id)
				var base = Vector2i(int(printed.attack), int(printed.health)) + stats - engine.stats(satellite)
				satellite["base_override"] = {"attack": base.x, "health": base.y}
				satellite["extra_keywords"] = words.duplicate()
				engine.printed_stats(satellite)
				engine.receive_card(p, satellite, target)
		"eot_chromadrake_battlecry":
			var pool: Array = engine.content.definitions.keys().filter(func(id): return str(id).begins_with("BG_CHROMADRAKE_") and not engine.content.get_def(id).get("golden", false))
			for unused in int(spec.amount):
				if pool.is_empty(): break
				var id = pool[RNG.next(engine.state.streams, "effects", pool.size())]
				var drake: Dictionary = engine.make_card(str(id), int(p.id))
				engine.receive_card(p, drake, target)
				engine.repeat_battlecry(p, drake, 1)
		"summon_skeletons_with_overflow":
			var board = U.board(engine, p)
			var position = int(spec.get("summon_index", board.size()))
			var count = int(spec.amount)
			var summoned = 0
			for offset in count:
				var skeleton: Dictionary = engine.Beasts.summon(engine, p, str(spec.id), position + offset)
				if skeleton.is_empty(): continue
				summoned += 1
			if summoned < count:
				U.add_global(engine, p, (count - summoned) * int(spec.attack))
		"reincarnate_in_undead":
			var candidates: Array = U.board(engine, p).filter(func(ally): return U.valid_different_victim(engine, p, ally, target))
			if not candidates.is_empty():
				var ally: Dictionary = candidates[RNG.next(engine.state.streams, "effects", candidates.size())]
				if not ally.has("attached_effects"):
					ally["attached_effects"] = []
				ally.attached_effects.append({"handler": "summon", "trigger": "deathrattle", "id": str(spec.id), "amount": 1})
		"eot_friendly_battlecries":
			for card in p.board.duplicate():
				for unused in int(spec.amount):
					engine.run_effects(p, card, "battlecry", {}, false)
		"adjacent_battlecries":
			var board = U.board(engine, p)
			for instance in _adjacent_instances(engine, board, target, spec):
				var index = engine.find_index(board, instance)
				if index < 0 or int(board[index].get("health", 1)) <= 0:
					continue
				if engine.Triggers.has_battlecry(engine, board[index]):
					engine.repeat_battlecry(p, board[index], int(spec.amount))
		"rally_rightmost_triggers":
			_greenskeeper(engine, p, spec, target)
		"kiljaeden_improve":
			target["timewarp_kiljaeden_bonus"] = int(target.get("timewarp_kiljaeden_bonus", 0)) + int(spec.amount)
		"graverobber_summon":
			_summon_graverobber_copies(engine, p, target, spec)
		"combat_copy_left":
			var live = _rows(engine, target, "combat_copy_left")
			_copy_left_combat_form(engine, p, target, bool(spec.golden if live.is_empty() else live[0].golden))
		"mythrax_opening_stats":
			# Earlier opening effects, such as Stolen Gold, can upgrade this card.
			var live = _rows(engine, target, "mythrax_opening_stats")
			var current = spec if live.is_empty() else live[0]
			for ally in U.menagerie_targets(engine, p, true, "combat", "KW_TW_TIMEWARPED_MYTHRAX").slice(0, int(current.amount)):
				U.local_buff(engine, target, int(ally.attack) * int(current.multiplier), int(ally.max_health) * int(current.multiplier))
		"phalanx_menagerie":
			var amount = phalanx_bonus(target, spec)
			for ally in U.menagerie_targets(engine, p, U.is_combat(engine)):
				U.local_buff(engine, ally, amount, amount, true)
		"sergeant_warband_health":
			var health = sergeant_health(target, spec)
			for ally in U.board(engine, p).duplicate():
				if int(ally.instance_id) != int(target.instance_id) and (not U.is_combat(engine) or int(ally.health) > 0):
					U.local_buff(engine, ally, 0, health)
		"adjacent_deathrattles":
			trigger_adjacent_deathrattles(engine, p, target, spec)
		"crew_ship":
			target["timewarp_nellie_crew"] = []
			var pool = engine.discovery_candidates(p, {"tribe": "海盗"}, target).filter(func(id):return not engine.content.get_def(id).get("golden", false))
			engine.resolve_discovery(p, pool, "timewarp_nellie_crew", int(spec.amount), target)
		"summon_and_get_pirates":
			var use_crew = bool(spec.get("use_crew", false))
			var pool: Array = target.get("timewarp_nellie_crew", []) if use_crew else engine.generation_candidates(p, {"tribe": "海盗"}, target)
			if pool.is_empty():
				return true
			var position = int(spec.get("summon_index", engine.find_index(U.board(engine, p), int(target.instance_id)) + 1))
			var amount = pool.size() if use_crew else int(spec.amount)
			for i in amount:
				var id = str(pool[i if use_crew else RNG.next(engine.state.streams, "effects", pool.size())])
				if not engine.Beasts.summon(engine, p, id, position).is_empty():
					position += 1
				engine.receive_card(p, engine.make_card(id, int(p.id)), target)
		"get_keyword_gem":
			var gems: Array = engine.Quilboar.KEYWORD_GEMS.keys()
			for unused in int(spec.amount):
				var id = str(gems[RNG.next(engine.state.streams, "effects", gems.size())])
				engine.receive_card(p, engine.make_card(id, int(p.id)), target)
	return true

static func resolve_crew(engine, p: Dictionary, choice: Dictionary, index: int) -> String:
	var ship = _board_card(engine, p, int(choice.source_instance))
	p.choices.pop_front()
	if ship.is_empty() or not ship.has("timewarp_nellie_crew"):
		return ""
	var selected: Dictionary = choice.options[index]
	ship.timewarp_nellie_crew.append(str(selected.def_id))
	engine.Pirates.discovered(engine, p)
	engine.emit("ChoiceResolved", int(p.id), {"kind": choice.kind, "id": selected.def_id})
	return ""

static func _adjacent_instances(engine, board: Array, source: Dictionary, spec: Dictionary) -> Array:
	if spec.has("adjacent_instances"):
		return spec.adjacent_instances
	return engine.Triggers.adjacent_instances(board, engine.find_index(board, int(source.instance_id)))

static func trigger_adjacent_deathrattles(engine, p: Dictionary, source: Dictionary, spec: Dictionary, feedback: Array = []) -> void:
	if source.get("triggering_adjacent_deathrattles", false):
		return
	var board = U.board(engine, p)
	var candidates = []
	for instance_id in _adjacent_instances(engine, board, source, spec):
		var index = engine.find_index(board, instance_id)
		if index < 0:
			continue
		var neighbor = board[index]
		if int(neighbor.get("health", 1)) > 0 and engine.content.get_def(neighbor.def_id).get("base_id", "") != "KW_TW_TIMEWARPED_WARGHOUL" and engine.Triggers.has_deathrattle(engine, neighbor):
			candidates.append(neighbor)
	if int(spec.amount) == 1 and candidates.size() == 2:
		var stream = "combat" if U.is_combat(engine) else "effects"
		candidates = [candidates[RNG.next(engine.state.streams, stream, 2)]]
	source["triggering_adjacent_deathrattles"] = true
	for neighbor in candidates:
		if int(neighbor.get("health", 1)) > 0 and neighbor in U.board(engine, p):
			engine.Beasts.trigger_deathrattle(engine, p, neighbor, feedback)
	source.erase("triggering_adjacent_deathrattles")

# Use the same amount in combat and on the card face.
static func protoss_power(card: Dictionary, spec: Dictionary) -> int:
	if spec.op == "carrier_interceptor":
		return int(spec.amount) * (1 + int(card.get("carrier_upgrades", 0)))
	return int(spec.amount) + int(spec.per_coin) * int(card.get("colossus_gold_spent", 0))

static func before_strike(engine, p: Dictionary, opponent: Dictionary, attacker: Dictionary, defender: Dictionary) -> void:
	for watcher in U.board(engine, p).duplicate():
		if int(watcher.health) <= 0:
			continue
		for spec in engine.content.get_def(watcher.def_id).effects:
			if spec.get("op", "") == "void_ray_grow":
				U.local_buff(engine, attacker, int(spec.attack), 0, true)
				U.local_buff(engine, watcher, int(spec.attack), 0, true)
	for spec in engine.content.get_def(attacker.def_id).effects:
		if spec.get("op", "") != "colossus_splash":
			continue
		var board = U.board(engine, opponent)
		var position = board.find(defender)
		var amount = protoss_power(attacker, spec)
		var group = engine.Combat.damage_group(engine)
		var source = {"instance_id":attacker.instance_id, "owner":attacker.owner}
		engine.emit("RallyTriggered", int(attacker.owner), {"instance_id":attacker.instance_id})
		for neighbor in [position - 1, position + 1]:
			if position < 0 or neighbor < 0 or neighbor >= board.size():
				continue
			var victim = board[neighbor]
			var before = int(victim.health)
			engine.Combat.hit(source, victim, amount, false, engine)
			engine.Combat.mark_fatal(source, victim, group)
			if int(victim.health) < before:
				engine.Pirates.damaged(engine, attacker, amount)
				engine.Demons.damage_fact(engine, attacker, amount)
				engine.Fish.damage_received(engine, opponent, victim, amount)

static func on_attack_kill(engine, p: Dictionary, attacker: Dictionary) -> void:
	var specs = _rows(engine, attacker, "pagle_triple_reward")
	if specs.is_empty():
		return
	var used: Dictionary = engine.combat_context.get_or_add("timewarp_pagle_used", {})
	if used.has(attacker.instance_id):
		return
	used[attacker.instance_id] = true
	for spec in specs:
		for unused in int(spec.amount):
			engine.grant_triple_reward_card(p, attacker)

static func on_enemy_deaths(engine, deaths: Array, boards: Array, players: Array) -> void:
	for side in 2:
		var p = players[side]
		var kills = deaths.filter(func(death): return int(death.side) == 1 - side and int(death.unit.get("killed_by_owner", -1)) == int(p.id))
		if kills.is_empty():
			continue
		# Damage groups keep chronological order. Simultaneous kills use board order.
		kills.sort_custom(func(a, b):
			var first = int(a.unit.get("fatal_damage_group", 2147483647))
			var second = int(b.unit.get("fatal_damage_group", 2147483647))
			return int(a.index) < int(b.index) if first == second else first < second)
		for watcher in boards[side].duplicate():
			var progress = int(watcher.get("timewarp_henchman_kills", 0))
			if progress >= 2:
				continue
			var specs = _rows(engine, watcher, "henchman_second_kill")
			if specs.is_empty():
				continue
			watcher["timewarp_henchman_kills"] = mini(2, progress + kills.size())
			var needed = 2 - progress
			if kills.size() < needed:
				continue
			var victim = kills[needed - 1].unit
			for spec in specs:
				for unused in int(spec.amount):
					engine.receive_card(p, engine.R132.original(engine, p, victim), watcher)

static func _damage_highest_health_enemy(engine, p: Dictionary, source: Dictionary, multiplier: int) -> void:
	var context: Dictionary = engine.combat_context
	if context.is_empty():
		return
	var enemies: Array = context.boards[1 - context.players.find(p)]
	var highest := 0
	var candidates: Array = []
	for enemy in enemies:
		var health = int(enemy.health)
		if health <= 0 or health < highest:
			continue
		if health > highest:
			highest = health
			candidates.clear()
		candidates.append(enemy)
	if candidates.is_empty():
		return
	var victim: Dictionary = candidates[0] if candidates.size() == 1 else candidates[RNG.next(engine.state.streams, "combat", candidates.size())]
	var victim_player: Dictionary = U.board_player(engine, int(victim.owner))
	var damage = int(source.attack) * multiplier
	engine.Combat.hit(source, victim, damage, false, engine)
	engine.Combat.mark_fatal(source, victim, engine.Combat.damage_group(engine))
	if int(victim.health) < highest:
		engine.Pirates.damaged(engine, source, damage)
		engine.Demons.damage_fact(engine, source, damage)
		engine.Fish.damage_received(engine, victim_player, victim, damage)

static func on_manual_refresh(engine, p: Dictionary) -> void:
	for watcher in p.board.duplicate():
		for spec in _rows(engine, watcher, "elise_promote"):
			watcher["timewarp_elise_refreshes"] = int(watcher.get("timewarp_elise_refreshes", 0)) + 1
			if int(watcher.timewarp_elise_refreshes) < int(spec.threshold):
				continue
			watcher.timewarp_elise_refreshes = 0
			var targets = RNG.shuffle(engine.Pirates.touch_targets(engine, p), engine.state.streams, "effects")
			targets.sort_custom(func(a, b): return int(engine.content.get_def(a.def_id).tier) > int(engine.content.get_def(b.def_id).tier))
			for target in targets.slice(0, int(spec.amount)):
				engine.Pirates.transform_gold(engine, target)

static func remember_combat_survivors(engine, p: Dictionary) -> void:
	if p.get("is_ghost", false):
		return
	for survivor in U.board(engine, p):
		if survivor.get("timewarp_chameleon_form", false) or _rows(engine, survivor, "winner_reward").is_empty():
			continue
		var original = engine.find_index(p.board, int(survivor.instance_id))
		if original >= 0:
			p.board[original]["timewarp_survived_round"] = int(engine.state.round)

static func _give_minor_cards(engine, p: Dictionary, source: Dictionary, amount: int) -> void:
	var own_id = engine.Timewarp.effective_base(engine, source)
	var candidates = engine.Timewarp.stock_minions(engine, "minor") + engine.Timewarp.stock_spells(engine, "minor")
	candidates = candidates.filter(func(id):
		var definition = engine.content.get_def(id)
		var types = definition.get("card_types", [])
		return id != own_id and engine.Timewarp.stored_cost(engine, id) == 1 \
			and engine.content.eligible(definition, engine.state.enabled_tribes) \
			and (types.is_empty() or "全部种族" in types or engine.content.intersects(types, engine.state.enabled_tribes))
	)
	if candidates.is_empty():
		return
	for unused in amount:
		var id = str(candidates[RNG.next(engine.state.streams, "effects", candidates.size())])
		engine.receive_card(p, engine.make_card(id, int(p.id)), source)

static func _gift_policy(p: Dictionary) -> Dictionary:
	return {"player": p, "tiers": range(2, 7), "special_free": true}

static func gift_discovery_options(engine, p: Dictionary, ids: Array) -> Array:
	var minions = ids.map(func(id): return engine.content.get_def(id))
	var policy := _gift_policy(p)
	policy.tiers = range(2, engine.max_tavern_tier(p) + 1)
	return engine.Selection.Choices.gift_options(minions, engine.TimewarpSpells._gift_definitions(engine), int(engine.state.round), engine.state.enabled_tribes, [], engine.state.streams, policy)

static func wallow_query(engine, p: Dictionary, source: Dictionary) -> Dictionary:
	var specs = _rows(engine, source, "wallow_discover")
	if specs.is_empty():
		return {}
	if int(source.get("activated_round", 0)) == int(engine.state.round):
		return {"available": false, "targets": [], "reason": "ALREADY_ACTIVATED"}
	var spec = specs[0]
	if int(p.coins) < int(spec.cost):
		return {"available": false, "targets": [], "reason": "NOT_ENOUGH_COINS"}
	var pools = _wallow_pools(engine, p, int(spec.min_tier))
	if pools.is_empty():
		return {"available": false, "targets": [], "reason": "NO_LEGAL_CANDIDATE"}
	return {"available": true, "targets": [-1], "reason": "", "wallow_pools": pools}

static func _wallow_pools(engine, p: Dictionary, min_tier: int) -> Dictionary:
	var counts = {}
	var highest = 0
	for ally in p.board:
		for tribe in engine.Naga.types(engine, ally):
			counts[tribe] = int(counts.get(tribe, 0)) + 1
			highest = maxi(highest, int(counts[tribe]))
	var pools = {}
	if counts.is_empty():
		return pools
	var minions = engine.content.pool("minion", engine.state.enabled_tribes).map(func(id): return engine.content.get_def(id))
	minions = minions.filter(func(definition): return int(definition.tier) >= min_tier)
	var gifts = engine.TimewarpSpells._gift_definitions(engine)
	var eligible = engine.Selection.Choices.gift_candidates(minions, gifts, int(engine.state.round), engine.state.enabled_tribes, [], _gift_policy(p))
	for tribe in counts:
		if int(counts[tribe]) != highest:
			continue
		var matching = eligible.filter(func(pair):
			var types = engine.content.get_def(pair.id).card_types
			return tribe in types or "全部种族" in types
		).map(func(pair): return pair.id)
		if matching.any(func(id): return int(engine.state.pool.get(id, 0)) > 0):
			pools[tribe] = matching
	return pools

static func activate_wallow(engine, p: Dictionary, source: Dictionary, pools: Dictionary, args: Dictionary) -> String:
	if int(args.get("target_id", -1)) != -1:
		return "NO_TARGET_REQUIRED"
	var spec = _rows(engine, source, "wallow_discover")[0]
	var tribes = pools.keys()
	var tribe = tribes[0] if tribes.size() == 1 else tribes[RNG.next(engine.state.streams, "effects", tribes.size())]
	var cost = int(spec.cost)
	p.coins -= cost
	source["activated_round"] = int(engine.state.round)
	engine.Elementals.spent(engine, p, cost)
	engine.resolve_discovery(p, pools[tribe], "r13_gift", int(spec.amount) * engine.Gifts.activate_times(engine, source), source, false, int(spec.min_tier), true)
	engine.drain_rewards(p)
	engine.check_triples(p)
	engine.emit("MinionActivated", int(p.id), {"instance_id": source.instance_id})
	return ""

static func _greenskeeper(engine, p: Dictionary, spec: Dictionary, source: Dictionary) -> void:
	var next = spec.duplicate()
	var trigger = str(spec.get("next_trigger", ""))
	if trigger == "battlecry":
		for card in U.reversed_board(engine, p):
			if int(card.get("health", 1)) > 0 and engine.Triggers.has_battlecry(engine, card):
				engine.repeat_battlecry(p, card, 1, false)
				break
		next["next_trigger"] = "deathrattle"
	elif trigger == "deathrattle":
		for card in U.reversed_board(engine, p):
			if int(card.get("health", 1)) > 0 and engine.Triggers.has_deathrattle(engine, card):
				engine.Beasts.trigger_deathrattle(engine, p, card)
				break
		if int(spec.amount) <= 1:
			return
		next["amount"] = int(spec.amount) - 1
		next["next_trigger"] = "battlecry"
	else:
		next["next_trigger"] = "battlecry"
	var phase = "combat" if U.is_combat(engine) else str(engine.resolution_phase)
	var job: Dictionary = engine.effect_job(p, source, next, {}, phase)
	job["resolve_children_first"] = true
	if trigger.is_empty():
		engine.state.effect_queue.push_front(job)
		engine.drain_effects()
	else:
		engine.state.effect_queue.append(job)

static func graverobber_query(engine, p: Dictionary, source: Dictionary) -> Dictionary:
	var rows = _rows(engine, source, "graverobber_activate")
	if rows.is_empty():
		return {}
	if int(source.get("activated_round", 0)) == int(engine.state.round):
		return {"available": false, "targets": [], "reason": "ALREADY_ACTIVATED"}
	var targets = p.board.filter(func(ally): return int(ally.instance_id) != int(source.instance_id) and int(ally.get("health", 1)) > 0)
	return {
		"available": not targets.is_empty(),
		"targets": targets.map(func(ally): return int(ally.instance_id)),
		"target_prompt": ExternalText.phrase("ui_tavern_screen.request_activate.883eefd7369c", "发动 · 请选择另一个己方场上随从"),
		"reason": "NO_LEGAL_TARGET" if targets.is_empty() else ""
	}

static func activate_graverobber(engine, p: Dictionary, source: Dictionary, query: Dictionary, args: Dictionary) -> String:
	if not query.available:
		return str(query.reason)
	var target_id = int(args.get("target_id", -1))
	if target_id not in query.targets:
		return "OTHER_BOARD_TARGET_REQUIRED"
	var victim = _board_card(engine, p, target_id)
	if engine.Continuation.request(engine, p, victim, "destroy", {"kind": "command", "command": "activate", "payload": args}):
		return ""
	var saved = victim.duplicate(true)
	saved["attached_pool"] = []
	if not U.recruit_destroy(engine, p, victim):
		return ""
	var spec = _rows(engine, source, "graverobber_activate")[0]
	source["activated_round"] = int(engine.state.round)
	var effects: Array = source.get_or_add("attached_effects", [])
	effects.append({"handler": "timewarp_minion", "op": "graverobber_summon", "trigger": "deathrattle", "amount": int(spec.amount), "saved": saved, "expires_round": int(engine.state.round) + 1})
	engine.emit("MinionActivated", int(p.id), {"instance_id": source.instance_id, "target_instance": target_id})
	return ""

static func _summon_graverobber_copies(engine, p: Dictionary, source: Dictionary, spec: Dictionary) -> void:
	var board = U.board(engine, p)
	var position = int(spec.get("summon_index", board.find(source) + 1))
	var saved: Dictionary = spec.saved
	if U.is_combat(engine):
		saved = engine.Combat.unit(engine, saved.duplicate(true))
	for unused in int(spec.amount):
		if not engine.Beasts.summon(engine, p, str(saved.def_id), position, false, saved).is_empty():
			position += 1

static func _copy_left_combat_form(engine, p: Dictionary, source: Dictionary, golden: bool) -> void:
	if not U.is_combat(engine):
		return
	var board = U.board(engine, p)
	var position = board.find(source)
	if position <= 0 or int(board[position - 1].health) <= 0:
		return
	var neighbor: Dictionary = board[position - 1]
	var form = neighbor.duplicate(true)
	form.instance_id = source.instance_id
	form["timewarp_chameleon_form"] = true
	form.pool_copies = 0
	form["attached_pool"] = []
	form.erase("last_rally_original")
	form.erase("r135_retain_form_eligible")
	if golden:
		engine.R135.combat_gold(engine, form)
	engine.exclude_gold_reward(form, "timewarp_chameleon")
	board[position] = form
	engine.emit("CardTransformed", int(p.id), {"instance_id": form.instance_id, "id": form.def_id, "source_instance": neighbor.instance_id})

static func _rows(engine, card: Dictionary, op: String = "") -> Array:
	return engine.Triggers.effects(engine, card).filter(func(spec):
		return spec.get("handler", "") == "timewarp_minion" and (op == "" or str(spec.get("op", "")) == op)
	)

static func _has_type(engine, card: Dictionary, tribe: String) -> bool:
	return U.tribe(engine, card, tribe)

static func _eot_per_type_buff(engine, p: Dictionary, spec: Dictionary) -> void:
	var multiplier = 1 + int(p.get("timewarp_nalaa_spells_this_turn", 0))
	for card in U.menagerie_targets(engine, p):
		engine.buff(card, int(spec.get("attack", 3)) * multiplier, int(spec.get("health", 3)) * multiplier)

static func _board_card(engine, p: Dictionary, instance: int) -> Dictionary:
	for card in U.board(engine, p):
		if int(card.get("instance_id", -2)) == instance:
			return card
	return {}

static func on_event(engine, kind: String, owner: int, payload: Dictionary) -> void:
	if owner < 0 or owner >= engine.state.players.size():
		return
	var p: Dictionary = U.board_player(engine, owner)
	match kind:
		"CardPlayedFromHand":
			if engine.combat_context.is_empty():
				_card_played(engine, p, payload)
		"MagneticAttached":
			var types: Array = payload.get("types", [])
			if "机械" in types or "全部种族" in types:
				_buff_mechs_on_use(engine, p)
				engine.Kwnum.on_magnetic_attached(engine, p, _board_card(engine, p, int(payload.target)))
		"BeastAttackTriggered":
			for watcher in U.board(engine, p).duplicate():
				if int(watcher.instance_id) == int(payload.instance_id) or int(watcher.get("health", 1)) <= 0:
					continue
				for spec in _rows(engine, watcher, "cast_spell"):
					if spec.get("trigger", "") == "friendly_beast_attack":
						engine.effect(p, spec, {}, watcher)
		"CardPlayFinished":
			var definition: Dictionary = engine.content.get_def(str(payload.get("id", "")))
			var tier = int(definition.get("tier", 0))
			var instance = int(payload.get("instance_id", -1))
			var played = _board_card(engine, p, instance)
			var types: Array = payload.get("types", engine.card_types(played) if not played.is_empty() else definition.get("card_types", []))
			var types_at_play: Array = payload.get("types_at_play", types)
			var played_untyped = instance >= 0 and definition.get("kind", "") == "minion" and types_at_play.is_empty()
			var played_quilboar = definition.get("kind", "") == "minion" and ("野猪人" in types or "全部种族" in types)
			var played_murloc = definition.get("kind", "") == "minion" and ("鱼人" in types or "全部种族" in types)
			if not played.is_empty() and ("元素" in types or "全部种族" in types):
				_play_elemental_invocations(engine, p, played)
			for watcher in p.board.duplicate():
				if int(watcher.instance_id) == instance:
					continue
				if played_untyped and not _rows(engine, watcher, "phalanx_menagerie").is_empty():
					engine.Beasts.increment(engine, p, watcher, "timewarp_phalanx_plays")
				for spec in _rows(engine, watcher, "high_tier_pirate_buff"):
					if tier >= int(spec.tier):
						_buff_pirates(engine, p, spec)
				if played_quilboar:
					for spec in _rows(engine, watcher, "play_quilboar_gems"):
						for unused in int(spec.amount):
							engine.receive_card(p, engine.make_card("BG20_GEM", int(p.id)), watcher)
						engine.Quilboar.auto_gems(engine, p, watcher, int(spec.amount), watcher)
				if played_murloc and not payload.get("magnetized", false):
					for spec in _rows(engine, watcher, "play_murloc_buff"):
						for target in p.board.duplicate() + engine.Fish.hand(engine, p):
							engine.buff(target, int(spec.attack), int(spec.health))
		"HandEntered":
			if payload.get("timewarp_redelivery", false):
				return
			engine.Kwnum.on_hand_entered(engine, p)
			for watcher in U.board(engine, p).duplicate():
				if U.is_combat(engine) and int(watcher.health) <= 0:
					continue
				for spec in _rows(engine, watcher, "hand_pirate_buff"):
					_buff_pirates(engine, p, spec, watcher)
		"ShopRefreshed":
			if engine.combat_context.is_empty():
				_extra_tavern_stock(engine, p, payload.get("kept_instances", []))
		"CoinsSpent":
			for watcher in p.board.duplicate():
				if engine.content.get_def(watcher.def_id).get("base_id", "") == PROTOSS_REWARDS[0]:
					watcher["colossus_gold_spent"] = int(watcher.get("colossus_gold_spent", 0)) + int(payload.amount)
				for spec in _rows(engine, watcher, "spend_shop_growth"):
					_spend_shop_growth(engine, p, watcher, spec, int(payload.get("amount", 0)))
				for spec in _rows(engine, watcher, "spend_quilboar_gems"):
					_spend_quilboar_gems(engine, p, watcher, spec, int(payload.get("amount", 0)))
		"CardBought":
			# The board is inactive during a Timewarped Tavern visit.
			if engine.combat_context.is_empty():
				_card_bought(engine, p, payload)
		"ShopMinionConsumed", "FriendlyMinionConsumed":
			for watcher in U.board(engine, p).duplicate():
				for spec in _rows(engine, watcher, "consumed_minion_stats"):
					var multiplier = int(spec.multiplier)
					engine.buff(watcher, int(payload.consumed_attack) * multiplier, int(payload.consumed_health) * multiplier)
		"SpellResolved":
			if payload.get("counts_player_cast", false):
				for watcher in U.board(engine, p).duplicate():
					if int(watcher.get("health", 1)) <= 0:
						continue
					for spec in _rows(engine, watcher, "summoned_beast_growth"):
						engine.Beasts.increment(engine, p, watcher, "timewarp_jungle_growth", int(spec.scale))
			if payload.get("is_tavern_spell", false) and payload.get("counts_player_cast", false):
				_copy_cast_tavern_spell(engine, p, str(payload.id))
			if payload.get("reflector_eligible", false) and engine.combat_context.is_empty():
				_reflect_tavern_spell(engine, p, payload)
			if engine.Quilboar.is_blood_gem(str(payload.get("id", ""))) and payload.get("played_from_hand", false) and payload.get("counts_player_cast", false) and int(payload.get("repeat_index", 0)) == 0:
				var target = engine.find_target(p, int(payload.get("target_instance", -1)))
				if not target.is_empty():
					on_blood_gem_played(engine, p, target)
		"StatsChanged":
			if engine.combat_context.is_empty():
				_stats_changed(engine, p, payload)
		"CombatStatsChanged":
			_stats_changed(engine, p, payload)
		"UndeadAttackChanged":
			if int(payload.amount) > 0:
				for card in U.board(engine, p):
					if _has_type(engine, card, "亡灵") and int(card.get("health", 1)) > 0:
						_attack_gained(engine, p, card)
		"SpellCast":
			if engine.combat_context.is_empty() and bool(payload.get("is_tavern_spell", false)) and bool(payload.get("counts_player_cast", false)):
				p["timewarp_nalaa_spells_this_turn"] = int(p.get("timewarp_nalaa_spells_this_turn", 0)) + 1
		"FriendlyDeathCounted":
			_friendly_death(engine, p, payload)

static func _play_elemental_invocations(engine, p: Dictionary, target: Dictionary) -> void:
	for watcher in p.board.duplicate():
		if int(watcher.instance_id) == int(target.instance_id):
			continue
		for spec in _rows(engine, watcher, "play_elemental_invocation"):
			for unused in int(spec.amount):
				var id = engine.Kwnum.INVOCATIONS[RNG.next(engine.state.streams, "effects", engine.Kwnum.INVOCATIONS.size())]
				var spell = engine.content.get_def(id).duplicate(true)
				spell["automatic"] = true
				engine.cast(p, spell, target, 0, 0, false, 1)

static func stat_spell_discount(engine, p: Dictionary) -> int:
	var discount := 0
	for card in p.board:
		for spec in _rows(engine, card, "stat_spell_cost"):
			discount += int(spec.amount)
	return discount

static func battlecry_minion_discount(engine, p: Dictionary) -> int:
	var discount := 0
	for card in p.board:
		for spec in _rows(engine, card, "battlecry_minion_cost"):
			discount += int(spec.amount)
	return discount

static func _extra_tavern_stock(engine, p: Dictionary, kept_instances: Array) -> void:
	var effects: Array = []
	for card in p.board:
		for spec in _rows(engine, card, "extra_tavern_stock"):
			if spec.has("stat_bonus"):
				spec["stat_bonus"] = kiljaeden_bonus(card, spec)
			effects.append(spec)
	if effects.is_empty():
		return
	# Varden resolves after these offers, so reserve the slot for the copy.
	var limit: int = engine.Demons.stock_capacity(engine, p)
	if engine.has_power(p, "BG22_HERO_004p") and p.shop.any(func(c): return engine.content.get_def(c.def_id).kind == "minion"):
		limit -= 1
	# Extra offers take newly rolled ordinary minion slots when the shop is full.
	var replaceable: Array = []
	for card in p.shop:
		if engine.content.get_def(card.def_id).kind != "minion" or int(card.instance_id) in kept_instances:
			continue
		if not (card.get("frozen_card", false) or card.get("bait", false) or card.get("mug", false) or card.get("toki_guarantee", false) or card.get("whistle_copy", false)):
			replaceable.append(card)
	for spec in effects:
		for unused in int(spec.amount):
			var full: bool = p.shop.size() >= limit
			if full and replaceable.is_empty():
				return
			var offer: Dictionary
			if spec.has("tribe"):
				offer = engine.Demons.draw_minion(engine, p, str(spec.tribe))
			else:
				offer = engine.Demons.draw_spell(engine, p)
			if offer.is_empty():
				break
			if spec.get("frozen", false):
				offer["frozen_card"] = true
			if full:
				var replaced: Dictionary = replaceable.pop_back()
				engine.return_pool(replaced)
				p.shop[p.shop.find(replaced)] = offer
			else:
				p.shop.append(offer)
			if spec.has("stat_bonus"):
				var bonus = int(spec.stat_bonus)
				engine.buff(offer, bonus, bonus, "permanent", "timewarp_kiljaeden")

static func _buff_pirates(engine, p: Dictionary, spec: Dictionary, source: Dictionary = {}) -> void:
	var candidates = U.board(engine, p).filter(func(card):
		return _has_type(engine, card, "海盗") and (not U.is_combat(engine) or int(card.health) > 0)
	)
	if spec.get("random_other", false):
		candidates = candidates.filter(func(card): return int(card.instance_id) != int(source.instance_id))
	for unused in int(spec.repeat):
		if candidates.is_empty(): break
		var targets = [candidates[RNG.next(engine.state.streams, "effects", candidates.size())]] if spec.get("random_other", false) else candidates
		for card in targets:
			engine.buff(card, int(spec.attack), int(spec.health))

static func _spend_shop_growth(engine, p: Dictionary, source: Dictionary, spec: Dictionary, amount: int) -> void:
	var spent = int(source.get("timewarp_gold_spent", 0)) + amount
	var threshold = int(spec.threshold)
	source["timewarp_gold_spent"] = spent % threshold
	for unused in floori(float(spent) / threshold):
		var bonus = int(spec.amount)
		p["demon_shop_attack"] = int(p.get("demon_shop_attack", 0)) + bonus
		p["demon_shop_health"] = int(p.get("demon_shop_health", 0)) + bonus
		engine.Demons.grow_shop(engine, p, bonus, bonus, "permanent", "demon_shop")

static func _spend_quilboar_gems(engine, p: Dictionary, source: Dictionary, spec: Dictionary, amount: int) -> void:
	var spent = int(source.get("timewarp_flat_tusk_spent", 0)) + amount
	var threshold = int(spec.threshold)
	source["timewarp_flat_tusk_spent"] = spent % threshold
	for unused in floori(float(spent) / threshold):
		for target in p.board.duplicate():
			if U.tribe(engine, target, "野猪人"):
				engine.Quilboar.auto_gems(engine, p, target, int(spec.amount), source)

static func on_divine_shield_lost(engine, p: Dictionary, former_shield: Dictionary) -> void:
	for watcher in U.board(engine, p).duplicate():
		if int(watcher.get("health", 1)) <= 0:
			continue
		if int(watcher.instance_id) != int(former_shield.instance_id) and not watcher.get("shield", false) and not _rows(engine, watcher, "restore_shield").is_empty():
			engine.add_keyword(watcher, "DIVINE_SHIELD")
		for spec in _rows(engine, watcher, "shield_gem_power"):
			engine.Quilboar.enhance(engine, p, int(spec.attack), 0)

static func on_shield_prevented_damage(engine, p: Dictionary, amount: int) -> void:
	for watcher in U.board(engine, p).duplicate():
		if int(watcher.health) <= 0:
			continue
		for spec in _rows(engine, watcher, "shield_prevented_attack"):
			U.local_buff(engine, watcher, amount * int(spec.multiplier), 0)

static func on_damage_taken(engine, target: Dictionary) -> void:
	var p: Dictionary = U.board_player(engine, int(target.owner))
	for spec in _rows(engine, target):
		match str(spec.op):
			"damaged_gem_power":
				var uses = int(target.get("timewarp_piper_hits", 0))
				if uses < int(spec.limit):
					target["timewarp_piper_hits"] = uses + 1
					engine.Quilboar.enhance(engine, p, int(spec.attack), 0)
			"damaged_menagerie_stats":
				for card in U.menagerie_targets(engine, p, true):
					for unused in int(spec.amount):
						U.local_buff(engine, card, int(spec.attack), int(spec.health), true)
			"damaged_undead_attack":
				U.add_global(engine, p, int(spec.attack))

static func jungle_bonus(card: Dictionary, spec: Dictionary) -> Vector2i:
	var scale = int(spec.scale) + int(card.get("timewarp_jungle_growth", 0))
	return Vector2i(int(spec.attack), int(spec.health)) * scale

static func kiljaeden_bonus(card: Dictionary, spec: Dictionary) -> int:
	return int(spec.stat_bonus) + int(card.get("timewarp_kiljaeden_bonus", 0))

static func on_beast_summoned(engine, p: Dictionary, card: Dictionary) -> void:
	if not U.tribe(engine, card, "野兽"):
		return
	for watcher in U.board(engine, p).duplicate():
		if int(watcher.instance_id) == int(card.instance_id) or int(watcher.get("health", 1)) <= 0:
			continue
		for spec in _rows(engine, watcher, "summoned_beast_growth"):
			var gain = jungle_bonus(watcher, spec)
			engine.buff(card, gain.x, gain.y)

static func on_combat_summoned(engine, p: Dictionary, card: Dictionary) -> void:
	for watcher in U.board(engine, p).duplicate():
		if int(watcher.instance_id) == int(card.instance_id) or int(watcher.health) <= 0:
			continue
		for spec in _rows(engine, watcher, "combat_summon_multiplier"):
			var extra = int(spec.multiplier) - 1
			U.local_buff(engine, card, int(card.attack) * extra, int(card.max_health) * extra)

static func on_blood_gem_played(engine, p: Dictionary, target: Dictionary) -> void:
	for watcher in p.board.duplicate():
		for spec in _rows(engine, watcher, "gem_target_resilient"):
			if engine.Fish.quota(engine, watcher, "timewarp_endurer", int(spec.limit)) <= 0:
				continue
			engine.Fish.use_quota(engine, watcher, "timewarp_endurer")
			if not target.modifiers.any(func(layer):return layer.get("keyword", "") == "RESILIENT" and layer.get("duration", "") == "next_turn"):
				engine.add_keyword(target, "RESILIENT", "next_turn")

static func _buff_mechs_on_use(engine, p: Dictionary, played_instance: int = -1) -> void:
	for watcher in U.board(engine, p).duplicate():
		if int(watcher.instance_id) == played_instance or int(watcher.get("health", 1)) <= 0:
			continue
		for spec in _rows(engine, watcher, "mech_play_buff"):
			for ally in engine.Mechs.board_mechs(engine, p):
				engine.buff(ally, int(spec.attack), int(spec.health))

static func _card_played(engine, p: Dictionary, payload: Dictionary) -> void:
	var id = str(payload.get("id", ""))
	var definition = engine.content.get_def(id)
	var card_types: Array = payload.get("types", definition.get("card_types", []))
	var played_instance = int(payload.get("instance_id", -1))
	if definition.get("kind", "") == "minion" and not payload.get("magnetized", false) and ("机械" in card_types or "全部种族" in card_types):
		_buff_mechs_on_use(engine, p, played_instance)
	for watcher in p.board.duplicate():
		if int(watcher.instance_id) == played_instance:
			continue
		for spec in _rows(engine, watcher):
			match str(spec.get("op", "")):
				"played_deathrattle_and_rally":
					var played = _board_card(engine, p, played_instance)
					if not played.is_empty():
						_trigger_played_keywords(engine, p, played, played, int(spec.amount))
				"undead_play_attack":
					if definition.get("kind", "") == "minion" and ("亡灵" in card_types or "全部种族" in card_types):
						U.add_global(engine, p, int(spec.get("attack", 3)))
				"elemental_play_growth":
					if definition.get("kind", "") == "minion" and ("元素" in card_types or "全部种族" in card_types):
						var attack = int(watcher.get("timewarp_molten_attack", spec.get("attack", 1)))
						var health = int(watcher.get("timewarp_molten_health", spec.get("health", 1)))
						engine.buff(watcher, attack, health)
						watcher["timewarp_molten_attack"] = attack + int(spec.get("step_attack", 1))
						watcher["timewarp_molten_health"] = health + int(spec.get("step_health", 1))
				"elemental_play_shop":
					if definition.get("kind", "") == "minion" and ("元素" in card_types or "全部种族" in card_types):
						var attack = int(spec.get("attack", 5))
						var health = int(spec.get("health", 5))
						p["shop_growth_attack"] = int(p.get("shop_growth_attack", 0)) + attack
						p["shop_growth_health"] = int(p.get("shop_growth_health", 0)) + health
						engine.Demons.grow_shop(engine, p, attack, health, "permanent", "timewarp_nomi")
				"eot_global_buff_improve_small_card":
					var tier = int(definition.get("tier", 0))
					if tier > 0 and tier <= int(spec.get("min_play_tier", 3)):
						watcher["timewarp_painter_attack"] = int(watcher.get("timewarp_painter_attack", spec.get("attack", 1))) + int(spec.get("step", 1))
						watcher["timewarp_painter_health"] = int(watcher.get("timewarp_painter_health", spec.get("health", 1))) + int(spec.get("step", 1))
				"play_tier_buff":
					var tier = int(definition.get("tier", 0))
					for target in p.board.duplicate():
						if int(engine.content.get_def(target.def_id).get("tier", 0)) >= tier:
							engine.buff(target, int(spec.attack), int(spec.health))

static func on_played_magnetic(engine, p: Dictionary, card: Dictionary, host: Dictionary) -> void:
	for watcher in p.board.duplicate():
		for spec in _rows(engine, watcher, "played_deathrattle_and_rally"):
			_trigger_played_keywords(engine, p, card, host, int(spec.amount))

static func _trigger_played_keywords(engine, p: Dictionary, card: Dictionary, anchor: Dictionary, amount: int) -> void:
	var has_deathrattle = engine.Triggers.has_deathrattle(engine, card)
	if not has_deathrattle and not engine.Triggers.can_trigger_rally(engine, card):
		return
	var previous_target: Dictionary = engine.effect_target
	engine.effect_target = {}
	for unused in amount:
		if has_deathrattle:
			engine.Beasts.trigger_deathrattle(engine, p, card, [], anchor)
		if engine.Triggers.can_trigger_rally(engine, card):
			engine.run_effects(p, card, "rally", {}, true, 1)
			engine.Gifts.rally(engine, p, card)
			engine.emit("RallyTriggered", int(p.id), {"instance_id": card.instance_id, "origin": "timewarp_huhuran"})
	engine.effect_target = previous_target

static func _card_bought(engine, p: Dictionary, payload: Dictionary) -> void:
	_buy_elemental_stats(engine, p, payload)
	for watcher in p.board.duplicate():
		for spec in _rows(engine, watcher, "buy_demon_board_buff"):
			for target in p.board.duplicate():
				if _has_type(engine, target, "恶魔"):
					engine.buff(target, int(spec.get("attack", 4)), int(spec.get("health", 4)))

static func _buy_elemental_stats(engine, p: Dictionary, payload: Dictionary) -> void:
	var types: Array = payload.get("types", [])
	if payload.get("kind", "") != "minion" or ("元素" not in types and "全部种族" not in types):
		return
	var value = Vector2i(int(payload.attack), int(payload.health))
	for watcher in p.board.duplicate():
		for spec in _rows(engine, watcher, "buy_elemental_stats"):
			var gain = engine.Elementals.Gain.from_source(engine, p, value * int(spec.multiplier), spec, watcher)
			engine.buff(watcher, gain.x, gain.y)

static func _copy_cast_tavern_spell(engine, p: Dictionary, id: String) -> void:
	var round = int(engine.state.round)
	for watcher in U.board(engine, p).duplicate():
		if U.is_combat(engine) and int(watcher.health) <= 0:
			continue
		for spec in _rows(engine, watcher, "copy_cast_tavern_spell"):
			var used = int(watcher.get("timewarp_tavern_copy_uses", 0)) if int(watcher.get("timewarp_tavern_copy_round", -1)) == round else 0
			if used >= int(spec.limit):
				continue
			watcher["timewarp_tavern_copy_round"] = round
			watcher["timewarp_tavern_copy_uses"] = used + 1
			for unused in int(spec.amount):
				engine.receive_card(p, engine.copy_tavern_spell(id, int(p.id)), watcher)

static func _reflect_tavern_spell(engine, p: Dictionary, payload: Dictionary) -> void:
	var index = engine.find_index(p.board, int(payload.target_instance))
	if index <= 0:
		return
	var target_id = int(p.board[index - 1].instance_id)
	for listener in p.board.duplicate():
		var watcher_id = int(listener.instance_id)
		var watcher = _board_card(engine, p, watcher_id)
		if watcher.is_empty():
			continue
		for spec in _rows(engine, watcher, "reflect_tavern_spell"):
			var job = {"target_id": target_id, "amount": int(spec.amount), "spell": payload}
			if not engine.state.has("pending_reflections"):
				engine.state["pending_reflections"] = {}
			# A spell created by a copy can trigger its engineer again after the copy resolves.
			if engine.state.pending_reflections.has(watcher_id):
				engine.state.pending_reflections[watcher_id].append(job)
				continue
			engine.state.pending_reflections[watcher_id] = []
			_cast_reflection(engine, p, watcher_id, job)
			while not engine.state.pending_reflections[watcher_id].is_empty():
				_cast_reflection(engine, p, watcher_id, engine.state.pending_reflections[watcher_id].pop_front())
			engine.state.pending_reflections.erase(watcher_id)
			if engine.state.pending_reflections.is_empty():
				engine.state.erase("pending_reflections")

static func _cast_reflection(engine, p: Dictionary, watcher_id: int, job: Dictionary) -> void:
	var payload: Dictionary = job.spell
	var spell: Dictionary = engine.content.get_def(str(payload.id)).duplicate(true)
	spell["is_tavern_spell"] = true
	spell["counts_player_cast"] = false
	for key in ["held_buff", "selected_choice_ids"]:
		if payload.has(key):
			spell[key] = payload[key]
	if spell.id == engine.Naga.MANUAL_TARGET_SPELL:
		spell["manual_cast_target"] = true
	for repeat in int(job.amount):
		var watcher = _board_card(engine, p, watcher_id)
		var target = _board_card(engine, p, int(job.target_id))
		if watcher.is_empty() or target.is_empty() or not engine.Naga.valid_target(engine, p, spell, target):
			return
		if not spell.get("selected_choice_ids", []).all(func(id):return engine.Naga.valid_target(engine, p, engine.content.get_def(id), target)):
			return
		if not engine.Yogg.cast_automatic(engine, p, spell, target, str(watcher.def_id), "reflector:%d" % repeat, "reflector", watcher_id):
			return

static func _stats_changed(engine, p: Dictionary, payload: Dictionary) -> void:
	var attack = int(payload.get("attack", 0))
	var health = int(payload.get("health", 0))
	if attack <= 0 and health <= 0:
		return
	var instance = int(payload.get("instance_id", -1))
	var target = _board_card(engine, p, instance)
	if target.is_empty():
		return
	if attack > 0:
		_attack_gained(engine, p, target)
	if U.tribe(engine, target, "鱼人"):
		var hand_source = int(target.get("hand_source_instance", -1))
		for watcher in engine.Fish.hand(engine, p):
			if int(watcher.instance_id) == hand_source:
				continue
			for spec in _rows(engine, watcher, "hand_murloc_stats"):
				engine.buff(watcher, int(spec.attack), int(spec.health))

static func phalanx_bonus(card: Dictionary, spec: Dictionary) -> int:
	return int(spec.amount) * (1 + int(card.get("timewarp_phalanx_plays", 0)))

static func sergeant_health(card: Dictionary, spec: Dictionary) -> int:
	return int(spec.health) + int(card.get("timewarp_sergeant_bonus", 0))

static func _attack_gained(engine, p: Dictionary, card: Dictionary) -> void:
	if U.is_combat(engine) and int(card.health) <= 0:
		return
	for spec in _rows(engine, card, "sergeant_warband_health"):
		engine.Beasts.increment(engine, p, card, "timewarp_sergeant_bonus", int(spec.step))
	for watcher in U.board(engine, p):
		if U.is_combat(engine) and int(watcher.health) <= 0:
			continue
		for spec in _rows(engine, watcher, "play_attack_health"):
			engine.buff(card, 0, int(spec.health))

static func can_rewind_damage(engine, p: Dictionary) -> bool:
	return p.board.any(func(card):
		return _rows(engine, card).any(func(spec): return spec.get("rewind", false))
	)

static func rewind_damage(engine, p: Dictionary) -> bool:
	var rewound = false
	for watcher in U.board(engine, p).duplicate():
		for spec in _rows(engine, watcher, "damaged_tribe_health"):
			rewound = true
			for target in U.board(engine, p).duplicate():
				if _has_type(engine, target, str(spec.get("tribe", "恶魔"))):
					engine.buff(target, 0, int(spec.get("health", 2)))
		for spec in _rows(engine, watcher, "damaged_tavern_spell_discount"):
			rewound = true
			p["timewarp_next_tavern_spell_discount"] = int(p.get("timewarp_next_tavern_spell_discount", 0)) + int(spec.amount)
	return rewound

static func on_deathrattle_resolved(engine, p: Dictionary) -> void:
	engine.count_trigger(p, "deathrattle", 1)
	var living = U.board(engine, p).filter(func(card): return int(card.get("health", 1)) > 0)
	for watcher in living:
		for spec in _rows(engine, watcher, "deathrattle_self_growth"):
			U.local_buff(engine, watcher, int(spec.attack), int(spec.health), true)
		for spec in _rows(engine, watcher, "deathrattle_warband_growth"):
			for ally in living:
				U.local_buff(engine, ally, int(spec.attack), int(spec.health), true)

static func _friendly_death(engine, p: Dictionary, payload: Dictionary) -> void:
	if payload.get("id", "") in [BOAR, BOAR + "_G"]:
		var dead = {"def_id": str(payload.id), "instance_id": int(payload.instance_id)}
		for spec in _rows(engine, dead, "boar_reward"):
			execute(engine, p, spec, dead)
	var types: Array = payload.get("types", [])
	var is_beast = "野兽" in types or "全部种族" in types
	var has_deathrattle = bool(payload.get("deathrattle", false))
	if not is_beast and not has_deathrattle:
		return
	for watcher in U.board(engine, p).duplicate():
		if is_beast:
			for spec in _rows(engine, watcher, "friendly_beast_death_grow"):
				U.local_buff(engine, watcher, int(spec.get("attack", 2)), int(spec.get("health", 3)), true)
		if has_deathrattle and int(watcher.get("health", 1)) > 0:
			for spec in _rows(engine, watcher, "deathrattle_spell_attack"):
				U.spell_bonus(engine, p, int(spec.attack), 0)

static func _boar_reward(engine, p: Dictionary, spec: Dictionary, source: Dictionary) -> void:
	if p.get("is_ghost", false):
		return
	var deaths = int(p.get("timewarp_boar_deaths", 0)) + 1
	p["timewarp_boar_deaths"] = deaths
	if deaths % int(spec.threshold) != 0:
		return
	var pool: Array = []
	for id in engine.generation_candidates(p, {"tribe": "野兽"}, source):
		var golden_id = str(engine.content.get_def(id).get("golden_id", ""))
		if not golden_id.is_empty() and engine.content.get_def(golden_id).get("implemented", false):
			pool.append(golden_id)
	if pool.is_empty():
		return
	for unused in int(spec.amount):
		var id = pool[RNG.next(engine.state.streams, "effects", pool.size())]
		engine.receive_card(p, engine.make_card(id, int(p.id)), source)
