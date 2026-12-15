extends RefCounted

const RNG = preload("res://domain/rules/deterministic_rng.gd")
const HANDLER = "s15_buddy"
const FRIEND = "BG22_404"
const LEI = "KW_TW_TIMEWARPED_LEI"
const FRIEND_CHOICE = "buddy_friend"
const DICE_CHOICE = "buddy_dice"
const ETC_CHOICE = "buddy_etc"
const CLOCKWORK_CHOICE = "buddy_clockwork"
const SCOUT_CHOICE = "buddy_scout_gold"
const LEAD_EXPLORER = "TB_BaconShop_HP_047"
const SpellAttributes = preload("res://domain/rules/spell_attributes.gd")
const OPS = {
	"kodo": "battlecry",
	"bounty": "battlecry",
	"bounty_death": "deathrattle",
	"bounty_rally": "rally",
	"dragon": "rally",
	"blessing": "deathrattle",
	"dice": "turn_start",
	"lead_explorer": "battlecry",
	"karl": "power_used",
	"arfus": "reborn",
	"friend": "sell",
	"lei": "turn_start",
	"maxwell": "sell",
	"bellhop_helpful": "turn_end",
	"zippers_helpful": "deathrattle",
	"broken_horn": "sell",
	"tychus_upgrade": "passive",
	"si7_buy": "passive",
	"frostwolf_left": "turn_end",
	"asher_hats": "passive",
	"icehowl_kill": "passive",
	"kilrek_demon": "deathrattle",
	"mogul_cap": "turn_end",
	"magnus_refresh": "turn_start",
	"chromie_helpful": "turn_start",
	"evergreen_tier": "turn_end",
	"clockwork_higher": "battlecry",
	"weebomination_health": "turn_end",
	"dranosh_stats": "passive",
	"veranus_transform": "turn_end",
	"whirlotron_copy": "combat_start",
	"aristocrat_quest": "sell",
	"stormpike_health": "turn_end",
	"reliquary_spell": "passive",
	"akali_copy": "turn_end",
	"monstrosity_attack": "passive",
	"medic_keywords": "passive",
	"golden_buff": "turn_end",
	"sea_mech": "passive",
	"sun_spell": "battlecry",
	"frozen_gold": "turn_end",
	"lamp_stats": "turn_end",
	"tuft_taunt": "passive",
	"shady_stats": "passive",
	"henchman_kill": "passive",
	"opponent_buddy": "turn_start",
	"flight_multiplier": "passive",
	"yogg_wheel": "turn_start",
	"zerick_transform": "battlecry",
	"deathrattle_gold": "battlecry",
	"rightmost_gold": "deathrattle",
	"taggawag_stats": "combat_start",
	"eggs_battlecry": "deathrattle",
	"squirrel_damage": "deathrattle",
	"illidari_immune": "passive",
	"lowest_board": "turn_start",
	"murloc_shop": "battlecry",
	"galakrond_shop": "battlecry",
	"dragon_entrance": "passive",
	"skrib_stock": "passive",
	"pirate_stock": "passive",
	"scout_gold": "battlecry",
	"monkey_bananas": "sell",
	"sinestra_health": "passive",
	"burth_discover": "passive",
	"malorne_spend": "passive",
	"watcher_health": "passive",
	"candle_shop": "battlecry",
	"elekk_play": "passive",
	"frogs_bought": "passive",
	"gem_copy": "passive",
	"gadrin_health": "combat_start",
	"nightmare_stock": "passive",
	"devour_targets": "passive",
	"conviction_upgrade": "turn_end",
	"ammo_copy": "passive",
	"whelp_stats": "passive",
	"frost_stats": "passive",
	"tamuzo_summon": "passive",
	"holmes_copy": "passive",
	"archive_spell": "passive",
	"probius_gold": "passive",
	"lucifron_end": "passive",
	"snack_stats": "turn_end",
	"better_secrets": "passive",
	"amalgam_stats": "passive",
	"arcane_higher": "passive",
	"verdant_stats": "passive",
	"hooktusk_coins": "passive",
	"mawsworn_summon": "deathrattle",
	"barov_coin": "passive",
	"snow_stock": "passive",
	"phyresz_discover": "sell",
	"yshaarj_summon": "passive",
	"extra_power_use": "passive",
	"remember_elements": "deathrattle",
	"imperial_copy": "passive",
	"nathanos_sell": "battlecry",
	"serenader_stats": "passive",
	"golden_triple_choice": "passive",
	"rat_refresh": "passive",
	"underling_rewind": "passive",
	"tentacle_stats": "passive",
	"warden_gold": "battlecry",
	"sharkbait_refresh": "sell",
	"jandice_repeat": "passive",
	"next_darkmoon_prize": "sell",
}

static func supports(definition: Dictionary, effect: Dictionary) -> bool:
	var op: String = str(effect.get("op", ""))
	return definition.kind == "minion" and effect.get("handler", "") == HANDLER and OPS.has(op) and effect.get("trigger", "") == OPS[op] and int(effect.get("amount", 0)) > 0

static func specs(engine, card: Dictionary, op: String) -> Array:
	var definition: Dictionary = engine.content.get_def(str(card.get("def_id", card.get("id", ""))))
	return definition.get("effects", []).filter(func(effect): return effect.get("handler", "") == HANDLER and effect.get("op", "") == op)

static func total(engine, cards: Array, op: String) -> int:
	var sum := 0
	for card in cards:
		for spec in specs(engine, card, op):
			sum += int(spec.amount)
	return sum

static func friend_pool(engine) -> Array:
	var result := []
	# Client Discover screens establish membership for the observed IDs.
	for id in engine.content.pack.get("s15_buddies", {}).get("observed_friend_options", []):
		var definition: Dictionary = engine.content.get_def(id)
		if definition.get("buddy", false) and not definition.get("golden", false) and definition.get("implemented", false):
			result.append(id)
	return result

static func etc_pool(engine, max_tier: int) -> Array:
	var result := []
	for id in engine.content.definitions.keys():
		var definition: Dictionary = engine.content.get_def(id)
		if definition.get("kind", "") == "minion" and definition.get("buddy", false) and not definition.get("golden", false) and definition.get("implemented", false) and int(definition.get("tier", 99)) <= max_tier:
			result.append(id)
	result.sort()
	return result

static func power_buddy(engine, power_id: String) -> Dictionary:
	var mapping: Dictionary = engine.content.pack.get("s15_buddies", {}).get("power_buddies", {})
	var root := str(engine.content.get_def(power_id).get("root_power_id", power_id))
	if not mapping.has(power_id) and not mapping.has(root):
		return {}
	return {"id": str(mapping.get(power_id, mapping.get(root, "")))}

static func implemented_power_buddy(engine, power: String) -> String:
	var id := str(power_buddy(engine, power).get("id", ""))
	var definition: Dictionary = engine.content.get_def(id)
	return id if definition.get("buddy", false) and definition.get("implemented", false) else ""

static func lei_reward(engine, p: Dictionary) -> String:
	# No client trace distinguishes between two different eligible slots yet.
	for power in engine.Powers.active(engine, p):
		var id := implemented_power_buddy(engine, str(power))
		if not id.is_empty(): return id
	return FRIEND

static func grant_power_buddy(engine, p: Dictionary, source: Dictionary, amount: int) -> void:
	var id := lei_reward(engine, p)
	for unused in amount:
		engine.receive_card(p, engine.make_card(id, int(p.id)), source)

static func resolve_start_power_buddies(engine, p: Dictionary) -> void:
	var pending: Array = p.get("buddy_waiting_for_power", [])
	p.erase("buddy_waiting_for_power")
	for entry in pending:
		grant_power_buddy(engine, p, entry.source, int(entry.amount))

static func helpful_pool(engine, p: Dictionary, source: Dictionary) -> Array:
	# Client traces have yet to reveal the helpful-card pool or its weights.
	var minions: Array = engine.generation_candidates(p, {}, source)
	var board: Array = engine.Undead.board(engine, p)
	if engine.Undead.is_combat(engine):
		board = board.filter(func(card): return int(card.health) > 0)
	var types: Array = []
	for ally in board:
		for type in engine.card_types(ally):
			if type not in types: types.append(type)
	var matching := minions.filter(func(id):
		var tribes: Array = engine.content.get_def(id).card_types
		return not tribes.is_empty() and ("全部种族" in types or "全部种族" in tribes or engine.content.intersects(tribes, types)))
	return (minions if matching.is_empty() else matching) + engine.Yogg.pool(engine, p) + ["BG32_MagicItem_205t"]

static func execute(engine, p: Dictionary, effect: Dictionary) -> bool:
	if effect.get("handler", "") != HANDLER:
		return false
	var source: Dictionary = engine.effect_source
	var amount := int(effect.get("amount", 0))
	match str(effect.get("op", "")):
		"kodo":
			engine.Shop132.refresh(engine, p, "buddy_kodo")
		"bounty", "bounty_death", "bounty_rally":
			var pool: Array = engine.Pirates.BOUNTIES.filter(func(id): return engine.content.get_def(id).get("implemented", false))
			if not pool.is_empty():
				for unused in amount:
					var id: String = pool[RNG.next(engine.state.streams, "effects", pool.size())]
					engine.receive_card(p, engine.make_card(id, int(p.id)), source)
		"dragon":
			var pool: Array = engine.generation_candidates(p, {"tribe": "龙"}, source)
			if not pool.is_empty():
				for unused in amount:
					var id: String = pool[RNG.next(engine.state.streams, "effects", pool.size())]
					engine.receive_card(p, engine.make_card(id, int(p.id)), source)
		"blessing":
			var allies: Array = engine.Undead.board(engine, p).filter(func(card): return int(card.get("health", 1)) > 0)
			for unused in mini(amount, allies.size()):
				var ally: Dictionary = allies.pop_at(RNG.next(engine.state.streams, "effects", allies.size()))
				for keyword in ["WINDFURY", "DIVINE_SHIELD", "TAUNT"]:
					engine.add_keyword(ally, keyword)
		"dice":
			var spells: Array = engine.content.pool("spell", engine.state.enabled_tribes).filter(func(id):
				return engine.content.get_def(id).get("is_tavern_spell", false))
			for unused in amount:
				var tier := 1 + RNG.next(engine.state.streams, "effects", 6)
				var pool := spells.filter(func(id): return int(engine.content.get_def(id).tier) == tier)
				engine.emit("BuddyDieRolled", int(p.id), {"tier": tier, "instance_id": source.instance_id})
				engine.resolve_discovery(p, pool, DICE_CHOICE, 1, source, false, tier)
		"lead_explorer":
			for slot in p.power_slots:
				if slot.active_power_id != LEAD_EXPLORER:
					continue
				var ledger: Dictionary = engine.R132.data(engine, p, slot)
				ledger["buddy_price_discount"] = int(ledger.get("buddy_price_discount", 0)) + amount
		"friend":
			engine.resolve_discovery(p, friend_pool(engine), FRIEND_CHOICE, amount, source)
		"lei", "maxwell":
			var start: Dictionary = engine.state.get("round_start_cursor", {})
			if effect.op == "lei" and int(start.get("player", -1)) == int(p.id) and p.power_slots.any(func(slot): return slot.persistent_power_id == "BG20_HERO_202p" or slot.active_power_id == "BG20_HERO_202p"):
				# The regular start effects run before Nguyen chooses his active power.
				var pending: Array = p.get("buddy_waiting_for_power", [])
				pending.append({"source": {"def_id": source.def_id, "instance_id": source.instance_id}, "amount": amount})
				p["buddy_waiting_for_power"] = pending
			else:
				grant_power_buddy(engine, p, source, amount)
		"bellhop_helpful", "zippers_helpful":
			var pool := helpful_pool(engine, p, source)
			for unused in amount:
				var id: Variant = engine.Naga.pick(engine, pool)
				if id != null: engine.receive_card(p, engine.make_card(id, int(p.id)), source)
		"broken_horn":
			engine.StarCraft.discover_fixed_zerg(engine, p, source, amount)
		"frostwolf_left":
			if not p.board.is_empty():
				engine.buff(p.board[0], amount, 0, "permanent", source.def_id)
		"kilrek_demon":
			var pool: Array = engine.generation_candidates(p, {"tribe": "恶魔"}, source)
			if not pool.is_empty():
				for unused in amount:
					var id: String = pool[RNG.next(engine.state.streams, "effects", pool.size())]
					engine.receive_card(p, engine.make_card(id, int(p.id)), source)
		"mogul_cap":
			engine.increase_coin_cap(p, amount)
		"magnus_refresh":
			if int(source.get("magnus_granted_round", -1)) != int(engine.state.round):
				source["magnus_granted_round"] = int(engine.state.round)
				p.free_refresh = int(p.free_refresh) + amount
				p["magnus_free_refreshes"] = int(p.get("magnus_free_refreshes", 0)) + amount
		"chromie_helpful":
			if int(source.get("chromie_granted_round", -1)) != int(engine.state.round):
				source["chromie_granted_round"] = int(engine.state.round)
				p["chromie_helpful_refreshes"] = int(p.get("chromie_helpful_refreshes", 0)) + amount
		"evergreen_tier":
			var pool: Array = engine.generation_candidates(p, {"tier": int(p.tier)}, source)
			if not pool.is_empty():
				for unused in amount:
					var id: String = pool[RNG.next(engine.state.streams, "effects", pool.size())]
					engine.receive_card(p, engine.make_card(id, int(p.id)), source)
		"clockwork_higher":
			var target_tier: int = mini(engine.max_tavern_tier(p), int(p.tier) + 1)
			var pool: Array = engine.discovery_candidates(p, {"tier": target_tier}, source)
			engine.resolve_discovery(p, pool, CLOCKWORK_CHOICE, amount, source, false, target_tier)
		"weebomination_health":
			var index: int = engine.find_index(p.board, int(source.instance_id))
			if index < 0:
				return true
			var max_health := int(engine.content.get_def(p.hero_id).health)
			var health_gain := 1 + maxi(0, max_health - int(p.health))
			if index > 0:
				engine.buff(p.board[index - 1], 0, health_gain, "permanent", source.def_id)
			if amount == 2 and index + 1 < p.board.size():
				engine.buff(p.board[index + 1], 0, health_gain, "permanent", source.def_id)
		"veranus_transform":
			var index: int = engine.find_index(p.board, int(source.instance_id))
			if index <= 0:
				return true
			var left: Dictionary = p.board[index - 1]
			var tier := int(engine.content.get_def(left.def_id).tier)
			if tier >= 7:
				return true
			var pool: Array = engine.generation_candidates(p, {"tier": mini(7, tier + amount)}, source)
			if pool.is_empty():
				return true
			var id: String = pool[RNG.next(engine.state.streams, "effects", pool.size())]
			var form: Dictionary = engine.prospective_card(id, int(p.id))
			form.instance_id = left.instance_id
			engine.return_pool(left)
			left.clear()
			left.merge(form)
			engine.Kwnum.assign_from_definition(engine, p, left)
			engine.emit("CardTransformed", int(p.id), {"instance_id": left.instance_id, "id": id, "source": source.def_id})
			engine.Naga.recruit_entered(engine, p, left)
		"whirlotron_copy":
			copy_opening_deathrattles(engine, p, source, amount)
		"aristocrat_quest":
			engine.R135.offer_coin_pouch(engine, p, amount)
		"stormpike_health":
			if not p.board.is_empty():
				engine.buff(p.board[-1], 0, amount, "permanent", source.def_id)
		"akali_copy":
			source["buddy_akali_turns"] = int(source.get("buddy_akali_turns", 0)) + 1
			if int(source.buddy_akali_turns) >= amount:
				source.buddy_akali_turns = 0
				if not p.hand.is_empty():
					engine.receive_card(p, engine.R132.original(engine, p, p.hand[0]), source)
		"golden_buff":
			var gold: Array = p.board.filter(func(c): return engine.content.get_def(c.def_id).golden)
			if not gold.is_empty():
				engine.buff(gold[RNG.next(engine.state.streams, "effects", gold.size())], amount, amount, "permanent", source.def_id)
		"sun_spell", "lamp_stats":
			var spells: Array = engine.content.pool("spell", engine.state.enabled_tribes).filter(func(id):
				var spell: Dictionary = engine.content.get_def(id)
				return spell.get("is_tavern_spell", false) and (int(spell.cost) >= 3 if effect.op == "sun_spell" else SpellAttributes.grants_minion_stats(engine, spell)))
			if effect.op == "sun_spell":
				engine.resolve_discovery(p, spells, "tavern_spell", amount, source)
			elif not spells.is_empty():
				for unused in amount:
					engine.receive_card(p, engine.make_card(spells[RNG.next(engine.state.streams, "effects", spells.size())], int(p.id)), source)
		"frozen_gold":
			var frozen: Array = engine.Pirates.touch_targets(engine, p).filter(func(c): return p.frozen or c.get("frozen_card", false))
			for unused in mini(amount, frozen.size()):
				engine.Pirates.transform_gold(engine, frozen.pop_at(RNG.next(engine.state.streams, "effects", frozen.size())))
		"opponent_buddy":
			var recent: Array = engine.Pairing.recent(engine, int(p.id))
			var opponent := int(p.get("next_opponent", -1))
			if effect.get("last", false):
				opponent = -1 if recent.is_empty() else int(recent[-1].opponent)
			elif opponent < 0:
				opponent = int(p.get("next_opponent_ghost", {}).get("id", -1))
			if opponent >= 0:
				var hero: Dictionary = engine.content.get_def(engine.state.players[opponent].hero_id)
				var mapped: Dictionary = power_buddy(engine, str(hero.get("initial_power_id", "")))
				var id: String = str(mapped.get("id", ""))
				if not mapped.is_empty() and id.is_empty():
					id = FRIEND
				if engine.content.get_def(id).get("implemented", false):
					for unused in amount:
						engine.receive_card(p, engine.make_card(id, int(p.id)), source)
		"yogg_wheel":
			engine.R134.wheel(engine, p, source, amount)
		"deathrattle_gold":
			if amount == 1:
				make_golden(engine, engine.effect_target)
			else:
				for card in engine.Undead.board(engine, p).duplicate():
					if engine.Triggers.has_deathrattle(engine, card):
						make_golden(engine, card)
		"rightmost_gold":
			var board: Array = engine.Undead.board(engine, p).filter(func(c): return int(c.get("health", 1)) > 0)
			for card in board.slice(-amount):
				make_golden(engine, card)
		"zerick_transform":
			var victim: Dictionary = engine.effect_target
			if p.shop.has(victim) and p.board.has(source):
				var instance: int = source.instance_id
				var form: Dictionary = engine.R132.full_copy(engine, p, victim)
				form.instance_id = instance
				form.erase("frozen_card")
				source.clear()
				source.merge(form)
				if amount == 2:
					make_golden(engine, source)
				engine.printed_stats(source)
				engine.emit("CardTransformed", int(p.id), {"instance_id": instance, "id": source.def_id})
		"taggawag_stats":
			var board: Array = engine.Undead.board(engine, p).filter(func(c): return int(c.health) > 0)
			var matched := {}
			var types := []
			for card in board:
				var tribes: Array = engine.card_types(card)
				types.append(engine.state.enabled_tribes if "全部种族" in tribes else tribes)
			for i in board.size():
				engine.Undead.assign_type(i, board, types, matched, {})
			if matched.size() >= 4:
				var attack: int = board.reduce(func(n, c): return maxi(n, int(c.attack)), 0)
				var health: int = board.reduce(func(n, c): return maxi(n, int(c.max_health)), 0)
				engine.Undead.local_buff(engine, source, attack * amount, health * amount)
		"eggs_battlecry":
			var pool: Array = engine.generation_candidates(p, {"battlecry": true}, source)
			if int(p.tier) == 7:
				pool.append_array(engine.R13Items.seven_pool(engine).filter(func(id):
					return engine.content.get_def(id).effects.any(func(spec): return spec.get("trigger", "") == "battlecry")))
			var index := int(effect.get("summon_index", -1))
			for unused in amount:
				if pool.is_empty():
					break
				var id: String = pool[RNG.next(engine.state.streams, "effects", pool.size())]
				var summon: Dictionary = engine.Beasts.summon(engine, p, id, index)
				if index >= 0 and not summon.is_empty():
					index += 1
				engine.receive_card(p, engine.make_card(id, int(p.id)), source)
		"squirrel_damage":
			if not engine.combat_context.is_empty():
				var mech_deaths: Array = p.get("mechanical_deaths", [])
				for unused in mech_deaths.size():
					var enemies: Array = engine.StarCraft.living_enemies(engine, p)
					if enemies.is_empty():
						break
					engine.StarCraft.combat_damage(engine, source, enemies[RNG.next(engine.state.streams, "combat", enemies.size())], amount)
		"lowest_board":
			var opponents: Array = engine.state.players.filter(func(player): return player.alive and player.id != p.id)
			if not opponents.is_empty():
				var lowest: int = opponents.reduce(func(value, player): return mini(value, int(player.health)), 1000000)
				var tied := opponents.filter(func(player): return int(player.health) == lowest)
				var opponent: Dictionary = tied[RNG.next(engine.state.streams, "effects", tied.size())]
				var snapshot: Array = opponent.get("buddy_last_warband", opponent.board)
				for card in RNG.shuffle(snapshot, engine.state.streams, "effects").slice(0, amount):
					engine.receive_card(p, engine.R132.original(engine, p, card), source)
		"murloc_shop", "galakrond_shop":
			transform_shop(engine, p, source, amount - 1 if effect.op == "murloc_shop" else amount, effect.op == "murloc_shop")
		"scout_gold":
			var remaining := amount
			if can_make_golden(engine, engine.effect_target):
				make_golden(engine, engine.effect_target)
				remaining -= 1
			var targets: Array = engine.battlecry_candidates(p, source, effect)
			if remaining > 0 and not targets.is_empty():
				if engine.Undead.is_combat(engine) or engine.resolution_phase == "turn_end":
					for unused in mini(remaining, targets.size()):
						make_golden(engine, targets.pop_at(RNG.next(engine.state.streams, "effects", targets.size())))
				else:
					engine.enqueue_choice(p, {"kind": SCOUT_CHOICE, "options": targets.duplicate(true), "remaining": remaining})
		"monkey_bananas":
			for unused in amount + int(source.get("buddy_monkey_spells", 0) / 2) * amount:
				if p.board.is_empty():
					break
				engine.buff(p.board[RNG.next(engine.state.streams, "effects", p.board.size())], 1, 1, "permanent", source.def_id)
		"candle_shop":
			engine.Shop132.refresh(engine, p, "buddy_candle")
		"gadrin_health":
			var board: Array = engine.Undead.board(engine, p)
			var at := board.find(source)
			if at > 0:
				engine.Undead.local_buff(engine, board[at - 1], 0, int(board[at - 1].attack))
			if amount == 2 and at >= 0 and at + 1 < board.size():
				engine.Undead.local_buff(engine, board[at + 1], 0, int(board[at + 1].attack))
		"conviction_upgrade":
			for slot in p.power_slots:
				if slot.active_power_id != "BG21_HERO_000p":
					continue
				var upgrades := ["targets", "attack", "health"]
				for unused in amount:
					engine.R132.upgrade_conviction(slot, upgrades[RNG.next(engine.state.streams, "effects", upgrades.size())])
		"snack_stats":
			var candidates: Array = p.board.filter(func(card): return int(engine.content.get_def(card.def_id).tier) == 3)
			var value: Vector2i = engine.stats(source)
			for unused in amount:
				if candidates.is_empty():
					break
				var target: Dictionary = candidates[RNG.next(engine.state.streams, "effects", candidates.size())]
				engine.buff(target, value.x, value.y, "permanent", source.def_id)
		"mawsworn_summon":
			var pool: Array = engine.content.pool("minion", engine.state.enabled_tribes).filter(func(id):
				var types: Array = engine.content.get_def(id).card_types
				return "亡灵" in types or "全部种族" in types)
			var index := int(effect.get("summon_index", -1))
			var stream := "combat" if engine.Undead.is_combat(engine) else "effects"
			for unused in amount:
				if pool.is_empty():
					break
				var id: String = pool[RNG.next(engine.state.streams, stream, pool.size())]
				var summon: Dictionary = engine.Beasts.summon(engine, p, id, index)
				if index >= 0 and not summon.is_empty():
					index += 1
		"remember_elements":
			for unused in amount:
				for id in source.get("buddy_elements", []):
					engine.Combat132.call_element(engine, p, id)
		"nathanos_sell":
			var target: Dictionary = engine.effect_target
			var at: int = engine.find_index(p.board, int(target.get("instance_id", -1)))
			if at < 0 or engine.Undead.is_combat(engine):
				return true
			var neighbors: Array = engine.Triggers.adjacent_instances(p.board, at)
			var value: Vector2i = engine.stats(target) * amount
			if not engine.sell_card(p, target):
				return true
			for i in neighbors.size():
				var index: int = engine.find_index(p.board, neighbors[i])
				if index >= 0:
					var gain := split_sale_stats(value, neighbors.size(), i)
					engine.buff(p.board[index], gain.x, gain.y, "permanent", source.def_id)
		"warden_gold":
			p["buddy_warden_uses"] = int(p.get("buddy_warden_uses", 0)) + amount
		"sharkbait_refresh":
			for slot in p.power_slots:
				var ledger: Dictionary = engine.Powers.ledger(engine, p, int(slot.slot_id))
				ledger.used = 0
				if engine.Powers.handler(engine, p, int(slot.slot_id)) == "kragg":
					ledger.game_used = 0
				if engine.Powers.handler(engine, p, int(slot.slot_id)) == "inge":
					p["inge_uses"] = 0
			p.power_used = engine.Powers.used(engine, p) > 0
			p.power_used_game = engine.Powers.used(engine, p, true) > 0
		"next_darkmoon_prize":
			var tier: int = mini(4, engine.R134.tier(int(engine.state.round)) + 1)
			var stages := []
			stages.resize(amount)
			stages.fill(tier)
			engine.R134.earn(engine, p, source.def_id, stages)
		"phyresz_discover":
			var copies := {}
			var counted := {}
			for card in p.board + p.hand:
				var d: Dictionary = engine.content.get_def(card.def_id)
				if d.kind != "minion":
					continue
				var base: String = d.get("base_id", d.id)
				counted[base] = int(counted.get(base, 0)) + 1
				copies[base] = card
			var pool := counted.keys().filter(func(id): return counted[id] == 1 and id != source.def_id.trim_suffix("_G"))
			for unused in amount:
				if pool.is_empty():
					break
				var ids := RNG.shuffle(pool, engine.state.streams, "choice").slice(0, 3)
				var options := ids.map(func(id): return engine.R132.original(engine, p, copies[id]))
				if engine.Undead.is_combat(engine) or engine.resolution_phase == "turn_end":
					engine.receive_card(p, options[RNG.next(engine.state.streams, "effects", options.size())], source, true)
				else:
					engine.enqueue_choice(p, {"kind":"buddy_phyresz", "options":options, "discover_minion":true,
						"source_instance":source.instance_id, "acquisition_source":engine.Acquisition.context(engine, source)})
		_:
			return false
	return true

static func split_sale_stats(value: Vector2i, count: int, index: int) -> Vector2i:
	var share := value / count
	var remainder := value - share * count
	return share + Vector2i(int(index < remainder.x), int(index < remainder.y))

static func remember_element(engine, p: Dictionary, id: String) -> void:
	for card in engine.Undead.board(engine, p):
		if int(card.get("health", 1)) <= 0 or specs(engine, card, "remember_elements").is_empty() or id in card.get("buddy_elements", []):
			continue
		var elements: Array = card.get("buddy_elements", []) + [id]
		card["buddy_elements"] = elements
		var index: int = engine.find_index(p.board, int(card.instance_id))
		if index >= 0 and not p.get("is_ghost", false) and not specs(engine, p.board[index], "remember_elements").is_empty():
			p.board[index]["buddy_elements"] = elements.duplicate()

static func rat_refresh(engine, p: Dictionary) -> bool:
	if total(engine, p.board, "rat_refresh") == 0:
		return false
	for slot in p.power_slots:
		var tribe: String = slot.progress.get("rat_tribe", "")
		if str(slot.active_power_id).begins_with("TB_BaconShop_HP_041") and not tribe.is_empty():
			if not p.shop.any(func(card): return engine.Undead.tribe(engine, card, tribe)):
				return true
	return false

static func rewind_hero_damage(engine, p: Dictionary, damage: int) -> bool:
	var rewound := false
	for card in p.board.duplicate():
		for spec in specs(engine, card, "underling_rewind"):
			var gain := damage * int(spec.amount)
			engine.buff(card, gain, gain, "permanent", card.def_id)
			rewound = true
	return rewound

static func use_golden_triple(engine, p: Dictionary) -> bool:
	for card in p.board:
		var limit := total(engine, [card], "golden_triple_choice")
		var used := int(card.get("buddy_triple_used", 0)) if int(card.get("buddy_triple_round", -1)) == int(engine.state.round) else 0
		if used < limit:
			card["buddy_triple_used"] = used + 1
			card["buddy_triple_round"] = int(engine.state.round)
			return true
	return false

static func can_make_golden(engine, card: Dictionary) -> bool:
	if card.is_empty():
		return false
	var definition: Dictionary = engine.content.get_def(card.def_id)
	var gold: Dictionary = engine.content.get_def(definition.get("golden_id", ""))
	return not definition.get("golden", false) and gold.get("golden", false) and gold.get("implemented", false)

static func make_golden(engine, card: Dictionary) -> void:
	if not can_make_golden(engine, card):
		return
	if engine.Undead.is_combat(engine):
		engine.R135.combat_gold(engine, card)
	else:
		engine.Pirates.transform_gold(engine, card)

static func scout_targets(engine, p: Dictionary, options: Array) -> Array:
	return options.filter(func(offer):
		var at: int = engine.find_index(p.board, int(offer.instance_id))
		return at >= 0 and can_make_golden(engine, p.board[at]) and engine.content.get_def(p.board[at].def_id).get("buddy", false))

static func resolve_scout_gold(engine, p: Dictionary, choice: Dictionary, index: int) -> String:
	var selected: Dictionary = choice.options[index]
	if scout_targets(engine, p, [selected]).is_empty():
		return "INVALID_TARGET"
	make_golden(engine, p.board[engine.find_index(p.board, int(selected.instance_id))])
	p.choices.pop_front()
	for queued in p.choices.duplicate():
		if queued.kind == SCOUT_CHOICE:
			queued.options = scout_targets(engine, p, queued.options)
			if queued.options.is_empty():
				p.choices.erase(queued)
	var remaining := int(choice.get("remaining", 1)) - 1
	var targets := scout_targets(engine, p, choice.options)
	if remaining > 0 and not targets.is_empty():
		engine.Choices.enqueue(engine, p, {"kind": SCOUT_CHOICE, "options": targets, "remaining": remaining}, choice)
	return ""

static func transform_shop(engine, p: Dictionary, source: Dictionary, increase: int, murlocs: bool) -> void:
	for index in p.shop.size():
		var old: Dictionary = p.shop[index]
		var d: Dictionary = engine.content.get_def(old.def_id)
		if (murlocs and d.kind != "minion") or (d.kind != "minion" and not d.get("is_tavern_spell", false)):
			continue
		var maximum: int = maxi(int(d.tier), engine.max_tavern_tier(p))
		var tier := mini(maximum, int(d.tier) + increase)
		var ids: Array
		if d.kind == "minion":
			var spec := {"tier": tier}
			if murlocs:
				spec["tribe"] = "鱼人"
			ids = engine.generation_candidates(p, spec)
		else:
			ids = engine.content.pool("spell", engine.state.enabled_tribes, true, maximum).filter(func(id): return int(engine.content.get_def(id).tier) == tier)
		var replacement: Dictionary = engine.Shop132.draw(engine, p, ids, d.kind == "minion")
		if replacement.is_empty():
			continue
		engine.return_pool(old)
		if old.get("frozen_card", false):
			replacement["frozen_card"] = true
		p.shop[index] = replacement
		engine.emit("CardTransformed", int(p.id), {"previous_instance": old.instance_id, "instance_id": replacement.instance_id, "id": replacement.def_id, "source": source.def_id})
	engine.R133.shop_sync(engine, p)
	dragon_shop_entrances(engine, p)

static func on_shop_refresh(engine, p: Dictionary) -> void:
	for card in p.board.duplicate():
		for spec in engine.Triggers.effects(engine, card):
			if spec.get("handler", "") != HANDLER or spec.get("op", "") not in ["skrib_stock", "pirate_stock", "snow_stock"]:
				continue
			var tier_bonus := int(spec.op == "skrib_stock")
			var ids: Array = engine.Shop132.minions(engine, p, int(p.tier) + tier_bonus, tier_bonus > 0)
			if tier_bonus == 0:
				var tribe := "海盗" if spec.op == "pirate_stock" else "元素"
				ids = ids.filter(func(id):
					var types: Array = engine.content.get_def(id).card_types
					return tribe in types or "全部种族" in types)
			var kept: Array = p.shop.filter(func(offer):
				return offer.get("buddy_extra_offer", "") == spec.op and int(offer.get("buddy_offer_source", -1)) == int(card.instance_id))
			if spec.op == "snow_stock":
				for offer in kept:offer["frozen_card"] = true
			for unused in maxi(0, int(spec.amount) - kept.size()):
				var offer: Dictionary = engine.Shop132.draw(engine, p, ids, true)
				if not offer.is_empty():
					offer["buddy_extra_offer"] = spec.op
					offer["buddy_offer_source"] = card.instance_id
					if spec.op == "snow_stock":
						offer["frozen_card"] = true
					p.shop.append(offer)
	dragon_shop_entrances(engine, p)

static func dragon_shop_entrances(engine, p: Dictionary) -> void:
	for card in p.shop:
		if not card.get("buddy_dragon_seen", false) and engine.Undead.tribe(engine, card, "龙"):
			card["buddy_dragon_seen"] = true
			on_dragon_entered(engine, p, card)

static func on_dragon_entered(engine, p: Dictionary, entrant: Dictionary) -> void:
	if not engine.Undead.tribe(engine, entrant, "龙"):
		return
	for card in engine.Undead.board(engine, p).duplicate():
		for spec in engine.Triggers.effects(engine, card):
			if spec.get("handler", "") == HANDLER and spec.get("op", "") == "dragon_entrance":
				engine.buff(card, int(spec.amount), int(spec.amount), "permanent", card.def_id)

static func on_spell_resolved(engine, p: Dictionary, info: Dictionary) -> void:
	if not info.get("counts_player_cast", true):
		return
	for card in p.board.duplicate():
		for effect in engine.content.get_def(card.def_id).effects:
			if effect.get("handler", "") != HANDLER:
				continue
			if effect.get("op", "") == "imperial_copy":
				copy_friendly_spell(engine, p, card, effect, info)
			if effect.get("op", "") == "barov_coin" and info.id == "BG28_810" and info.get("played_from_hand", false) and int(info.get("repeat_index", 0)) == 0:
				engine.gain_coins(p, int(effect.amount))
			if effect.get("op", "") == "monkey_bananas":
				card["buddy_monkey_spells"] = int(card.get("buddy_monkey_spells", 0)) + 1
				continue
			if not info.get("is_tavern_spell", false):
				continue
			if effect.get("op", "") != "reliquary_spell":
				continue
			var receipt := "%s:%s" % [engine.state.round, card.def_id]
			if card.get("buddy_reliquary_receipt", "") == receipt:
				continue
			card["buddy_reliquary_receipt"] = receipt
			for unused in int(effect.amount):
				engine.receive_card(p, engine.make_card(info.id, int(p.id)), card)
	if info.get("is_tavern_spell", false):
		tally_tychus_spell(engine, engine.Undead.board_player(engine, int(p.id)))

static func tally_tychus_spell(engine, p: Dictionary) -> void:
	if p.get("is_ghost", false):
		return
	var in_combat: bool = engine.Undead.is_combat(engine)
	for card in engine.Undead.board(engine, p).duplicate():
		if in_combat and int(card.health) <= 0:
			continue
		for effect in specs(engine, card, "tychus_upgrade"):
			var progress: int = (int(card.get("buddy_tychus_spells", 0)) + 1) % int(effect.threshold)
			card["buddy_tychus_spells"] = progress
			if in_combat:
				var original: int = engine.find_index(p.board, int(card.instance_id))
				if original >= 0 and p.board[original].def_id == card.def_id:
					p.board[original]["buddy_tychus_spells"] = progress
			if progress == 0:
				engine.StarCraft.grant_buddy_upgrades(engine, p, card, int(effect.amount))

static func copy_friendly_spell(engine, p: Dictionary, card: Dictionary, effect: Dictionary, info: Dictionary) -> void:
	if not info.get("friendly_target", false) or int(info.target_instance) == int(card.instance_id) or int(card.get("buddy_imperial_round", -1)) == int(engine.state.round):
		return
	var spell: Dictionary = engine.content.get_def(info.id).duplicate(true)
	spell["counts_player_cast"] = false
	spell["is_tavern_spell"] = info.is_tavern_spell
	for key in ["held_buff", "selected_choice_ids", "permanent_spellcraft", "manual_cast_target"]:
		if info.has(key):
			spell[key] = info[key]
	if not engine.Naga.valid_target(engine, p, spell, card):
		return
	card["buddy_imperial_round"] = int(engine.state.round)
	for unused in int(effect.amount):
		var index: int = engine.find_index(p.board, int(card.instance_id))
		if index < 0 or not engine.Naga.valid_target(engine, p, spell, p.board[index]):
			break
		if not engine.Yogg.cast_automatic(engine, p, spell, p.board[index], card.def_id, "imperial", "imperial", int(card.instance_id)):
			break

static func on_card_played(engine, p: Dictionary, subject: Dictionary, finished: bool) -> void:
	var repeated := false
	if finished and subject.has("instance_id"):
		if int(p.get("buddy_played_round", -1)) != int(engine.state.round):
			p["buddy_played_minions"] = []
			p["buddy_played_round"] = int(engine.state.round)
		var definition: Dictionary = engine.content.get_def(subject.id)
		var id: String = definition.get("base_id", definition.id)
		repeated = id in p.buddy_played_minions
		if not repeated:
			p.buddy_played_minions.append(id)
	var types: Array = subject.get("types", [])
	if types.is_empty() and not subject.has("instance_id"):
		return
	var index: int = engine.find_index(p.board, int(subject.get("instance_id", -1)))
	for card in p.board.duplicate():
		if repeated:
			for spec in specs(engine, card, "jandice_repeat"):
				var gain := int(p.tier) * int(spec.amount)
				for ally in p.board.duplicate():
					engine.buff(ally, gain, gain, "permanent", card.def_id)
		if card.instance_id == subject.get("instance_id", -1):
			continue
		for effect in engine.content.get_def(card.def_id).effects:
			if effect.get("handler", "") != HANDLER:
				continue
			if finished and effect.get("op", "") == "sea_mech" and ("机械" in types or "全部种族" in types):
				engine.buff(card, int(effect.amount), int(effect.amount), "permanent", card.def_id)
			if not finished and effect.get("op", "") == "elekk_play" and index >= 0 and engine.stats(p.board[index]).x < engine.stats(card).x:
				var count := int(card.get("buddy_elekk_count", 0))
				var gain := (count + 1) * int(effect.amount)
				engine.buff(p.board[index], gain, gain, "permanent", card.def_id)
				card["buddy_elekk_count"] = count + 1

static func on_stats_gained(engine, p: Dictionary, target: Dictionary, attack: int, health: int, duration: String, mirror: bool, tentacle: bool = true) -> void:
	if tentacle and (attack > 0 or health > 0):
		var board: Array = engine.Undead.board(engine, p)
		if engine.find_index(board, int(target.instance_id)) >= 0:
			for card in board.duplicate():
				if int(card.instance_id) == int(target.instance_id) or int(card.get("health", 1)) <= 0:
					continue
				for spec in specs(engine, card, "tentacle_stats"):
					var gain := int(spec.amount)
					if engine.Undead.is_combat(engine):
						engine.Undead.local_buff(engine, card, gain, gain, false, false)
					else:
						engine.buff(card, gain, gain, "next_turn", "buddy_tentacle")
	if engine.Undead.is_combat(engine):
		if attack <= 0:
			return
		for card in engine.Undead.board(engine, p).duplicate():
			if int(card.health) <= 0:
				continue
			for spec in engine.Triggers.effects(engine, card):
				if spec.get("handler", "") == HANDLER and spec.get("op", "") == "sinestra_health":
					engine.Undead.local_buff(engine, target, 0, int(spec.amount), true, tentacle)
		return
	if health <= 0 or not mirror or (target not in p.board and target not in p.hand):
		return
	for card in p.board:
		if card.instance_id == target.instance_id:
			continue
		for spec in engine.content.get_def(card.def_id).effects:
			if spec.get("handler", "") == HANDLER and spec.get("op", "") == "watcher_health":
				engine.buff(card, 0, health * int(spec.amount), duration, "buddy_watcher")

static func is_discovery(choice: Dictionary) -> bool:
	return choice.get("discover_minion", false) or choice.kind in [
		"r13_seven", "r13_globe", "r13_gift", "timewarp_reward", "timewarp_seven", "timewarp_golden_seven",
		"triple", "reef_explorer", "undead", "tagged_minion", "seedling", "medivh", "round8_discovery",
		"telescope", "hooktusk", "sylvanas", "r13_factory", "r13_hearth", "r132_start", "r132_cookie",
		"r132_naga", "r132_elise", "r133_ticket_discovery", "r133_flight_discovery", "timewarped_amalgam",
		"timewarp_minion", "timewarp_nellie_crew", "timewarp_activate_discovery", "buddy_friend", "buddy_etc", "buddy_clockwork", "buddy_phyresz"]

static func card_discovered(engine, p: Dictionary, card: Dictionary) -> void:
	if engine.content.get_def(card.def_id).kind != "minion":
		return
	for buddy in engine.Undead.board(engine, p).duplicate():
		if engine.Undead.is_combat(engine) and int(buddy.health) <= 0:
			continue
		for spec in engine.Triggers.effects(engine, buddy):
			if spec.get("handler", "") == HANDLER and spec.get("op", "") == "burth_discover":
				var count := int(buddy.get("buddy_burth_count", 0))
				var amount := int(spec.amount) * (count + 1)
				engine.buff(card, amount, amount, "permanent", buddy.def_id)
				buddy["buddy_burth_count"] = count + 1

static func on_friendly_death(engine, p: Dictionary, dead: Dictionary) -> void:
	for card in engine.Undead.board(engine, p).duplicate():
		for effect in engine.Triggers.effects(engine, card):
			if effect.get("handler", "") != HANDLER:
				continue
			match effect.get("op", ""):
				"monstrosity_attack":
					engine.Undead.local_buff(engine, card, int(dead.attack) * int(effect.amount), 0)
				"shady_stats":
					if engine.Undead.is_combat(engine) and int(card.get("buddy_shady_uses", 0)) < int(effect.amount):
						card["buddy_shady_uses"] = int(card.get("buddy_shady_uses", 0)) + 1
						engine.Undead.local_buff(engine, card, int(dead.attack), int(dead.max_health))

static func on_taunt_attacked(engine, p: Dictionary, target: Dictionary) -> void:
	if "TAUNT" not in target.keywords:
		return
	var board: Array = engine.Undead.board(engine, p).duplicate()
	for card in board:
		for effect in engine.Triggers.effects(engine, card):
			if effect.get("handler", "") == HANDLER and effect.get("op", "") == "tuft_taunt":
				for ally in board:
					engine.Undead.local_buff(engine, ally, int(effect.amount), int(effect.amount), true)

static func attack_immunity(engine, p: Dictionary, attacker: Dictionary) -> bool:
	var side: int = engine.combat_context.players.find(p)
	var key := "buddy_first_attack_" + str(side)
	if not engine.combat_context.has(key):
		engine.combat_context[key] = []
	var attacks: Array = engine.combat_context[key]
	if attacks.size() >= 2 or attacker.instance_id in attacks:
		return false
	attacks.append(attacker.instance_id)
	for card in engine.Undead.board(engine, p):
		for effect in engine.Triggers.effects(engine, card):
			if effect.get("handler", "") == HANDLER and effect.get("op", "") == "illidari_immune" and attacks.size() <= int(effect.amount):
				return true
	return false

static func on_fatal_minion(engine, p: Dictionary, dead: Dictionary) -> void:
	if int(dead.get("killed_by_owner", -1)) != int(p.id) or int(dead.get("killed_by", -1)) < 0:
		return
	var key := "buddy_combat_kills_" + str(engine.combat_context.players.find(p))
	engine.combat_context[key] = int(engine.combat_context.get(key, 0)) + 1
	if int(engine.combat_context[key]) != 2:
		return
	for card in engine.Undead.board(engine, p).duplicate():
		for effect in engine.Triggers.effects(engine, card):
			if effect.get("handler", "") == HANDLER and effect.get("op", "") == "henchman_kill":
				for unused in int(effect.amount):
					engine.receive_card(p, engine.R132.original(engine, p, dead), card)

static func flight_multiplier(engine, p: Dictionary) -> int:
	var total := 1
	for card in p.board:
		for effect in engine.Triggers.effects(engine, card):
			if effect.get("handler", "") == HANDLER and effect.get("op", "") == "flight_multiplier":
				total += int(effect.amount)
	return total

static func copy_opening_deathrattles(engine, p: Dictionary, source: Dictionary, amount: int) -> void:
	var copied: Array = []
	var donors := 0
	for card in engine.Undead.board(engine, p):
		var definition: Dictionary = engine.content.get_def(card.def_id)
		if definition.get("base_id", "") == "BG21_HERO_030_Buddy" or int(card.health) <= 0:
			continue
		var effects: Array = engine.Triggers.deathrattle_effects(engine, card)
		if effects.is_empty():
			continue
		for effect in effects:
			if effect.get("handler", "") == "gift_deathrattle" and not effect.has("copied_gifts"):
				effect["copied_gifts"] = engine.card_gifts(card).duplicate(true)
		copied.append_array(effects)
		donors += 1
		if donors == 2:
			break
	for unused in amount:
		if not copied.is_empty():
			if not source.has("attached_effects"):
				source["attached_effects"] = []
			source.attached_effects.append_array(copied.duplicate(true))

static func on_card_bought(engine, p: Dictionary, purchase: Dictionary) -> void:
	for card in p.board.duplicate():
		for effect in engine.content.get_def(card.def_id).get("effects", []):
			if effect.get("handler", "") != HANDLER:
				continue
			var amt := int(effect.get("amount", 0))
			match str(effect.get("op", "")):
				"nightmare_stock":
					var bonus := nightmare_bonus(engine, p) + amt
					p["buddy_nightmare"] = {"round": int(engine.state.round), "bonus": bonus}
					engine.Demons.grow_shop(engine, p, amt, amt, "next_turn", "buddy_nightmare")
				"archive_spell":
					if int(purchase.cost) == 0 and engine.content.get_def(purchase.id).get("is_tavern_spell", false):
						for unused in amt:
							engine.receive_card(p, engine.make_card(purchase.id, int(p.id)), card)
				"si7_buy":
					if amt > 0:
						engine.buff(card, amt, amt, "permanent", card.def_id)
				"dranosh_stats":
					if purchase.get("kind", "") == "minion":
						engine.buff(card, floori(float(purchase.attack) * amt / 2.0), floori(float(purchase.health) * amt / 2.0), "permanent", card.def_id)
				"medic_keywords":
					if purchase.get("kind", "") != "minion":
						continue
					var count: int = purchase.get("keywords", []).filter(func(word): return word in engine.R133.WORDS).size()
					if count > 0:
						engine.buff(card, count * amt, count * amt, "permanent", card.def_id)
				"frogs_bought":
					if purchase.get("kind", "") != "minion":
						continue
					var left := int(card.get("buddy_frogs_left", 9))
					if left <= 0:
						continue
					var tier := int(purchase.tier)
					var pool: Array = engine.content.pool("spell", engine.state.enabled_tribes, true, tier).filter(func(id): return int(engine.content.get_def(id).tier) == tier)
					if not pool.is_empty():
						var count := mini(amt, left)
						card["buddy_frogs_left"] = left - count
						for unused in count:
							engine.receive_card(p, engine.make_card(pool[RNG.next(engine.state.streams, "effects", pool.size())], int(p.id)), card)

static func nightmare_bonus(engine, p: Dictionary) -> int:
	var saved: Dictionary = p.get("buddy_nightmare", {})
	return int(saved.bonus) if int(saved.get("round", -1)) == int(engine.state.round) else 0

static func nightmare_stock(engine, p: Dictionary, card: Dictionary) -> void:
	var bonus := nightmare_bonus(engine, p)
	if bonus > 0:
		engine.buff(card, bonus, bonus, "next_turn", "buddy_nightmare")

static func after_card_received(engine, p: Dictionary, card: Dictionary) -> void:
	if not engine.Quilboar.is_blood_gem(card.def_id):
		return
	for buddy in engine.Undead.board(engine, p).duplicate():
		if engine.Undead.is_combat(engine) and int(buddy.health) <= 0:
			continue
		for spec in specs(engine, buddy, "gem_copy"):
			for unused in int(spec.amount):
				var copy: Dictionary = engine.make_card(card.def_id, int(p.id))
				if card.has("is_tavern_spell"):
					copy["is_tavern_spell"] = card.is_tavern_spell
				engine.receive_card(p, copy, buddy, false, true)

static func on_summoned(engine, p: Dictionary, card: Dictionary) -> void:
	var definition: Dictionary = engine.content.get_def(card.def_id)
	var combat: bool = engine.Undead.is_combat(engine)
	var board: Array = engine.Undead.board(engine, p).filter(func(v): return not combat or int(v.health) > 0)
	var listeners := board.filter(func(v): return int(v.instance_id) != int(card.instance_id))
	if combat:
		for buddy in listeners:
			for spec in specs(engine, buddy, "tamuzo_summon"):
				var multiplier := int(spec.amount)
				engine.Undead.local_buff(engine, card, int(card.attack) * multiplier, int(card.max_health) * multiplier)
	if definition.get("whelp", false):
		for buddy in listeners:
			for spec in specs(engine, buddy, "whelp_stats"):
				engine.Undead.local_buff(engine, buddy, int(spec.amount), int(spec.amount), true)
	if int(card.get("damage_star", definition.get("tier", 0))) == int(p.tier):
		var gain := total(engine, listeners, "yshaarj_summon")
		if gain > 0:
			for ally in board:
				engine.Undead.local_buff(engine, ally, gain, gain)

static func on_minion_sold(engine, p: Dictionary, sold_id: int) -> void:
	for card in p.board.duplicate():
		if int(card.instance_id) == sold_id:
			continue
		for effect in engine.content.get_def(card.def_id).get("effects", []):
			if effect.get("handler", "") == HANDLER and effect.get("op", "") == "asher_hats":
				var hats := int(effect.get("amount", 0))
				if hats > 0:
					card["deryl_hats"] = int(card.get("deryl_hats", 0)) + hats
					engine.buff(card, hats, hats, "permanent", card.def_id)

static func on_board_entered(engine, p: Dictionary, card: Dictionary) -> void:
	if card.is_empty() or not engine.combat_context.is_empty():
		return
	for effect in engine.content.get_def(card.def_id).get("effects", []):
		if effect.get("handler", "") != HANDLER:
			continue
		var op := str(effect.get("op", ""))
		var amt := int(effect.get("amount", 0))
		if amt <= 0:
			continue
		if op == "magnus_refresh" and int(card.get("magnus_granted_round", -1)) != int(engine.state.round):
			card["magnus_granted_round"] = int(engine.state.round)
			p.free_refresh = int(p.free_refresh) + amt
			p["magnus_free_refreshes"] = int(p.get("magnus_free_refreshes", 0)) + amt
		elif op == "chromie_helpful" and int(card.get("chromie_granted_round", -1)) != int(engine.state.round):
			card["chromie_granted_round"] = int(engine.state.round)
			p["chromie_helpful_refreshes"] = int(p.get("chromie_helpful_refreshes", 0)) + amt

static func on_turn_end(engine, p: Dictionary) -> void:
	var unused := mini(int(p.free_refresh), int(p.get("magnus_free_refreshes", 0)))
	if unused > 0:
		p.free_refresh = maxi(0, int(p.free_refresh) - unused)
	p.erase("magnus_free_refreshes")

static func on_enemy_killed(engine, killer: Dictionary, side: int) -> void:
	var ctx: Dictionary = engine.combat_context
	if ctx.is_empty():
		return
	for ally in ctx.boards[side]:
		if int(ally.health) <= 0:
			continue
		for effect in engine.content.get_def(ally.def_id).get("effects", []):
			if effect.get("handler", "") == HANDLER and effect.get("op", "") == "icehowl_kill":
				var amt := int(effect.get("amount", 0))
				if amt > 0:
					engine.Undead.local_buff(engine, ally, 0, amt, true)

static func on_power_used(engine, p: Dictionary, target: Dictionary, deferred_target: bool = false) -> void:
	if not deferred_target:
		apply_power_target(engine, p, target)
	for card in p.board.duplicate():
		for effect in engine.content.get_def(card.def_id).get("effects", []):
			if effect.get("handler", "") != HANDLER or effect.get("op", "") != "karl":
				continue
			for ally in p.board.duplicate():
				if "DIVINE_SHIELD" in engine.keywords(ally):
					engine.buff(ally, int(effect.amount), 0, "permanent", card.def_id)

static func apply_power_target(engine, p: Dictionary, target: Dictionary) -> void:
	var gild := int(p.get("buddy_warden_uses", 0)) > 0
	if gild:
		p["buddy_warden_uses"] = int(p.buddy_warden_uses) - 1
	if target.is_empty() or engine.content.get_def(target.def_id).get("kind", "") != "minion" or target not in p.board + p.shop + p.hand:
		return
	for card in p.board.duplicate():
		for spec in specs(engine, card, "serenader_stats"):
			var health := int(engine.state.round) % 2 == 0
			var value: Vector2i = engine.stats(card)
			var gain := (value.y if health else value.x) * int(spec.amount) / 2
			engine.buff(target, 0 if health else gain, gain if health else 0, "permanent", card.def_id)
	if gild:
		make_golden(engine, target)

static func on_reborn(engine, p: Dictionary, child: Dictionary, source: Dictionary) -> void:
	for effect in engine.content.get_def(source.def_id).get("effects", []):
		if effect.get("handler", "") != HANDLER or effect.get("op", "") != "arfus":
			continue
		var attack := int(source.attack) if engine.Undead.is_combat(engine) else int(engine.stats(source).x)
		for unused in int(effect.amount):
			engine.Undead.local_buff(engine, child, attack, 0)
