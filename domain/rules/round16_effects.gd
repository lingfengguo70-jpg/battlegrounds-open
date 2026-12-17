extends RefCounted
"""S15 remaining-card ops that fit no tribe module (handler "round16").

Each op names one mechanic; its catalog row carries it and this file implements it.
Other modules are reached through the engine (never preloaded here) like kwnum_rules.
Tracker ops (per-card counters, turn-end, "whenever" reactions) read rows through
engine.Triggers.effects so a plain catalog definition works in production, while
tests may inject rows through card["attached_effects"].
"""
const Round16=preload("res://domain/rules/round16_effects.gd")
const RNG=preload("res://domain/rules/deterministic_rng.gd")
const Quilboar=preload("res://domain/rules/quilboar_rules.gd")
const U=preload("res://domain/rules/undead_rules.gd")
const Attributes=preload("res://domain/rules/spell_attributes.gd")
const TimewarpHolmes=preload("res://domain/rules/timewarp_holmes.gd")

# M1 config / tokens, M2 keywords+gems+casts, M3 discard+aberration,
# M4 missions+avenge+magnetic+shield, M5 activates+discover+transform.
const OPS=["kw_config","shop_exact",
	"gem_barrage_spread","spell_echo","spell_on_self_school","eot_next_keyword","eot_on_board",
	"discard_discount","last_keyword_game","lost_shield_global",
	"fill_board","per_type_grow","copy_keywords","avenge_cast","spell_bonus_global","cocktail",
	"dragonstorm_spawn","learn_deathrattle","eot_self_grow","end_keywords_grow","eot_keywords_bonus",
	"heal_pact","surplus_grow","keep_divine_shield","buy_discount","golden_demon_reward",
	"event_shield","event_any_keyword","event_buy_spell","event_spend","event_survivor",
	"eot_heal","eot_next_battlecry_discount","shop_tribe_growth","global_keyword","hero_damage_stat",
	"buy_pirate_buff","minion_play_gems","shock_bonus","protect_shield","cast_ally_gems",
	"activate_curse","activate_shop_cost","activate_global_buff","activate_spell_twice","activate_copy_deathrattle",
	"activate_repeat_on_play","activate_curse_hand","activate_hand_buff","activate_ritual","activate_discard_reborn","activate_random_keywords","activate_cast_rearm","activate_buff_spell","activate_discover_dr","discover_tribe",
	"discard_reborn","pick_reborn","undead_ritual","ritual_give","blood_gem_rarity",
	"eot_tribe_keyword_grow","eot_per_type_grow","lost_shield_aggro","cast_summon_skeleton","per_ally_keyword","dragons_eot_grow","blessed_attack","eot_self_grow_apply","tentacles_with_attack","get_token","ooze_discard","activate_discard_reborn","activate_random_keywords","activate_cast_rearm","activate_buff_spell",
	"get_invocation","deathrattle_sell_spell","eot_left_spell_copy","rally_get_token","minion_play_spell3",
	"eot_get_dragon_token","buy_cheap_pirate","undead_attack_on_deathrattle","buy_spend_keyword","shop_discount2_start",
	"spell_on_self_sanctify","warcry_hand_buff","elemental_death_aura","damage_taken_guard",
	"spell_on_self_get_ooze",
	"mech_attacked_shield","attacked_random_spell","minion_sell_bounty","spell_on_self_beast","chameleon_discover_dr",
	"global_beast_attack","cast_ally_gems_self","eot_random_spell","avenge_spell_bonus","discover_tier_minion",
	"beast_spell_aura","cast_banana_self","battlecry_gems","summon_monkey_scaled",
	"random_tavern_spell","tribe_buff_others","tavern_spell_tribe_bonus","activate_random_chromadrake",
	"eot_random_multic_dragon","activate_coin_cap","activate_lowest_attack_stats","activate_plain_copy",
	"other_board_gems","activate_other_board_gems","activate_tavern_gems","activate_discard_board_gems","activate_discard_gems","activate_teach_spell",
	"activate_give_stats","activate_discover_same_type","activate_discover_timewarp","activate_discover_magnetic","activate_echoing_roar","activate_friendly_turn_end","activate_holmes","tumultuous_growth","nether_drake_growth"]
# Ops the Activate command drives: their row carries cost, never a data trigger.
const ACTIVATE=["activate_curse","activate_shop_cost","activate_global_buff","activate_spell_twice",
	"activate_copy_deathrattle","activate_repeat_on_play","activate_curse_hand","activate_hand_buff","activate_ritual","activate_discard_reborn","activate_random_keywords","activate_cast_rearm","activate_buff_spell","activate_discover_dr","activate_random_chromadrake",
	"activate_coin_cap","activate_lowest_attack_stats","activate_plain_copy","activate_give_stats","activate_discover_same_type","activate_discover_timewarp","activate_discover_magnetic","activate_other_board_gems","activate_tavern_gems","activate_discard_board_gems","activate_discard_gems","activate_teach_spell","activate_echoing_roar","activate_friendly_turn_end","activate_holmes"]
# Ledger keys: how many times each bonus-granting event has happened this game.
const LEDGER={"fill_board":"filled","copy_keywords":"magnetized"}
const DRAGONSTORM_ID="KW_DRAGONSTORM_BODY"
const DRAGONSTORM_SPELL="BG_DRAGONSTORM"
const RITUAL_SPELL="BG_UNHOLY_RITUAL"
const TUMULTUOUS_GROWTH="BG_TUMULTUOUS_GROWTH"
const SKELETON="BG_SKELETON"
const KEYWORDS=["TAUNT","REBORN","WINDFURY","DIVINE_SHIELD","RALLY","AVENGE"]

static func supports(d: Dictionary,e: Dictionary) -> bool:
	return e.get("handler","")=="round16" and str(e.get("op","")) in OPS
# Definition rows plus attached rows (null-safe for a missing id).
static func effects(engine,c: Dictionary) -> Array:
	var result=[]
	var def=engine.content.get_def(str(c.get("def_id",c.get("id",""))))
	if not def.is_empty():result.append_array(def.get("effects",[]))
	result.append_array(c.get("attached_effects",[]))
	return result
# Tracker rows: the engine's own view (definition + attached, learned overrides).
static func tracked(engine,c: Dictionary,op: String) -> Array:
	if c.is_empty():return []
	return engine.Triggers.effects(engine,c).filter(func(e):return e.get("handler","")=="round16" and e.get("op","")==op)
static func has(engine,c: Dictionary,op: String) -> bool:
	return not tracked(engine,c,op).is_empty()
# 廉价船员 (kw_config): a minion whose printed buy price is fixed, else -1 (default rules).
static func power_override(d: Dictionary) -> int:
	for e in d.get("effects",[]):
		if e.get("handler","")=="round16" and e.get("op","")=="kw_config" and e.get("config","")=="cheap":return int(e.get("power_cost",2))
	return -1

# ------------------------------------------------------------------ helpers
# A spell definition tagged Multic (多彩幼龙): any string field carries the tag.
static func _has_multic_tag(d: Dictionary) -> bool:
	for k in d:
		if typeof(d[k])==TYPE_STRING and str(d[k]).find("多彩幼龙")>=0:return true
	return false
# Stats on a body: live in combat, a buff layer on a recruit card.
static func bump(engine,c: Dictionary,a: int,h: int) -> void:
	if c.is_empty():return
	U.local_buff(engine,c,a,h)
# Player-wide books: created only once a row that reads them is on the board.
static func flag_row(engine,p: Dictionary,match: Callable) -> bool:
	for x in U.board(engine,p):
		if engine.Triggers.effects(engine,x).any(match):return true
	return false
static func ledger(engine,p: Dictionary) -> Dictionary:
	if not flag_row(engine,p,func(e):return e.get("handler","")=="round16" and LEDGER.has(str(e.get("op","")))):return {}
	if not p.has("round16_ledger"):p["round16_ledger"]={}
	return p["round16_ledger"]
static func add(p: Dictionary,key: String,amount: int=1) -> void:
	if not p.has("round16_ledger"):p["round16_ledger"]={}
	p["round16_ledger"][key]=int(p["round16_ledger"].get(key,0))+amount
static func add_spell_bonus(p: Dictionary,v: Vector2i) -> void:
	var cur=p.get("spell_bonus_initial",Vector2i.ZERO)
	p["spell_bonus_initial"]=Vector2i(int(cur.x)+v.x,int(cur.y)+v.y)
static func keywords_of(engine,c: Dictionary) -> Array:
	return engine.keywords(c).filter(func(k):return k not in ["BATTLECRY","DEATHRATTLE"])
static func summon_token(engine,p: Dictionary,id: String,amount: int,source: Dictionary={}) -> void:
	if not engine.content.definitions.has(id):return
	for unused in amount:
		if not U.summon_space(engine,p,{"def_id":id}):continue
		var unit=engine.make_card(id,int(p.id))
		if U.is_combat(engine):
			var token=engine.Combat.unit(engine,unit)
			U.board(engine,p).append(token);U.summoned(engine,p,token)
		else:
			p.board.append(unit);U.summon_stats(engine,p,unit);engine.Naga.recruit_entered(engine,p,unit)
# Underrot Infestor adds its Attack to each Tentacle's printed Attack.
static func summon_with_attack(engine,p: Dictionary,id: String,amount: int,attack: int,index: int) -> void:
	var definition=engine.content.get_def(id)
	if definition.is_empty():return
	var board=U.board(engine,p)
	for offset in amount:
		if not U.summon_space(engine,p,{"def_id":id}):continue
		var unit=engine.make_card(id,int(p.id))
		unit["base_override"]={"attack":int(definition.attack)+attack,"health":int(definition.health)}
		if U.is_combat(engine):
			var token=engine.Combat.unit(engine,unit)
			board.insert(clampi(index+offset,0,board.size()) if index>=0 else board.size(),token)
			U.summoned(engine,p,token)
		else:
			engine.printed_stats(unit)
			p.board.insert(clampi(index+offset,0,p.board.size()) if index>=0 else p.board.size(),unit)
			U.summon_stats(engine,p,unit);engine.Naga.recruit_entered(engine,p,unit)
			engine.Kwnum.on_board_full(engine,p)
static func _get_named(engine,p: Dictionary,id: String,amount: int,source: Dictionary={}) -> void:
	if not engine.content.definitions.has(id):return
	for unused in amount:engine.receive_card(p,engine.make_card(id,int(p.id)),source)
static func record(p: Dictionary,key: String,amount: int=1) -> void:
	p[key]=int(p.get(key,0))+amount
# Each slot holds the total reduction for that upcoming Battlecry purchase.
static func add_fighter_discount(discounts: Array,purchases: int) -> void:
	for index in purchases:
		if index==discounts.size():discounts.append(0)
		discounts[index]+=1

static func restore_fighter_discounts(engine,p: Dictionary) -> void:
	var remaining=int(p.get("battlecry_discount_purchases",0))
	if remaining<=0:return
	# Old saves stored only the total. Recover the split when the last board accounts for it.
	var discounts=[]
	var total=0
	for id in p.get("last_combat_minion_ids",[]):
		for spec in engine.content.get_def(id).get("effects",[]):
			if spec.get("op","")=="eot_next_battlecry_discount":
				add_fighter_discount(discounts,int(spec.amount))
				total+=int(spec.amount)
	if remaining!=total:
		discounts.resize(remaining)
		discounts.fill(1)
	p["battlecry_discounts"]=discounts
	p.erase("battlecry_discount_purchases")

static func _add_ritual(engine,target: Dictionary) -> void:
	if not target.has("attached_effects"):target["attached_effects"]=[]
	target.attached_effects.append({"handler":"summon","trigger":"deathrattle","id":SKELETON,"amount":2})

# ------------------------------------------------------------------ stats from counters
# A row with op "hero_damage_stat" has +A/+H for every Hero Health point lost this game.
static func derived(engine,c: Dictionary) -> Vector2i:
	if c.is_empty():return Vector2i.ZERO
	var v=Vector2i.ZERO
	for row in tracked(engine,c,"spell_bonus_global"):
		v+=Vector2i(int(row.get("attack",0)),int(row.get("health",0)))
	if not has(engine,c,"hero_damage_stat"):return v
	var p=U.board_player(engine,int(c.get("owner",0)))
	var e=tracked(engine,c,"hero_damage_stat")[0]
	return v+Vector2i(int(e.get("attack",0)),int(e.get("health",0)))*int(p.get("hero_damage_total",0))

# ------------------------------------------------------------------ execute (recruit dispatch)
static func execute(engine,p: Dictionary,e: Dictionary,target: Dictionary) -> bool:
	var op=str(e.get("op",""))
	if op in ACTIVATE:return activate(engine,p,target,e,engine.effect_source)==""
	var source=engine.effect_source
	match op:
		"kw_config":target["config"]={"key":str(e.get("config","cheap"))}
		"shop_exact":shop_exact(engine,p,e)
		"gem_barrage_spread":gem_barrage_spread(engine,p,source,int(e.get("amount",1)))
		"spell_echo":pass  # turn-end only (a copy of the leftmost tavern spell)
		"fill_board":fill_board(engine,p,source,int(e.get("attack",0)),int(e.get("health",0)))
		"per_type_grow":per_type_grow(engine,p,source,e)
		"copy_keywords":copy_keywords(engine,p,source,target)
		"spell_bonus_global":add_spell_bonus(p,Vector2i(int(e.get("attack",0)),int(e.get("health",0))))
		"eot_next_battlecry_discount":
			add_fighter_discount(p.get_or_add("battlecry_discounts",[]),int(e.amount))
		"cocktail":cocktail(engine,target)
		"discover_tribe":discover_tribe(engine,p,e,source)
		"undead_ritual":
			# (Pseudo-op kept for any direct dispatch) same payoff as ritual_give.
			if target.is_empty() or not U.tribe(engine,target,"亡灵"):return true
			_add_ritual(engine,target)
		"dragons_eot_grow":
			# Dragonstorm: your Dragons gain "At end of turn, +A/+H".
			for t in U.board(engine,p).duplicate():
				if U.tribe(engine,t,"龙"):t["attached_effects"]=t.get("attached_effects",[])+[{"handler":"round16","op":"eot_self_grow","trigger":"passive","attack":int(e.get("attack",2)),"health":int(e.get("health",2))}]
		"blessed_attack":
			var gain=Attributes.value(engine.current_spell,e,p)
			for t in U.board(engine,p).duplicate():
				if int(t.get("health",1))>0 and "DIVINE_SHIELD" in engine.R133.bonus_words(engine,t):bump(engine,t,gain.x,gain.y)
		"eot_self_grow_apply":
			# Echoing Roar: the targeted minion gains "At end of turn, +A/+H".
			if not target.is_empty():target["attached_effects"]=target.get("attached_effects",[])+[{"handler":"round16","op":"eot_self_grow","trigger":"passive","attack":int(e.get("attack",3)),"health":int(e.get("health",3))}]
		"nether_drake_growth":
			var amount = int(target.get("nether_drake_growth", 0)) + int(e.amount)
			for ally in U.board(engine,p).duplicate():
				if U.tribe(engine,ally,"龙"): bump(engine,ally,amount,amount)
			target["nether_drake_growth"] = amount
		"tumultuous_growth":tumultuous_growth(engine,p,target,int(e.amount))
		"random_tavern_spell":
			# Blue Chromadrake: get a random N-Cost Tavern spell.
			if e.has("cost"):
				var pool=engine.Naga.spell_pool(engine,p).filter(func(id):return int(engine.content.get_def(id).get("cost",-1))==int(e.get("cost")))
				if not pool.is_empty():
					var sp=pool[RNG.next(engine.state.streams,"effects",pool.size())]
					engine.receive_card(p,engine.make_card(str(sp),int(p.id)),source)
		"tribe_buff_others":
			# Bronze/Green Chromadrake: your other <tribe> gain +A/+H.
			for t in U.board(engine,p).duplicate():
				if source and int(t.get("instance_id",-1))==int(source.get("instance_id",-2)):continue
				if U.tribe(engine,t,str(e.get("tribe","龙"))):bump(engine,t,int(e.get("attack",0)),int(e.get("health",0)))
		"tavern_spell_tribe_bonus":
			# Black/Red Chromadrake: your Tavern spells give an extra +A/+H to the tribe this game.
			for t in U.board(engine,p).duplicate():
				if not U.tribe(engine,t,str(e.get("tribe","龙"))):continue
				t["attached_effects"]=t.get("attached_effects",[])+[{"handler":"round16","op":"spell_bonus_global","trigger":"passive","attack":int(e.get("attack",0)),"health":int(e.get("health",0))}]
		"tentacles_with_attack":
			# Underrot Infestor: Deathrattle; summon X 1/1 Tentacles with this body's Attack.
			var host=engine.effect_source if not engine.effect_source.is_empty() else target
			var atk=int(host.attack) if U.is_combat(engine) else engine.stats(host).x
			summon_with_attack(engine,p,str(e.get("id","BG_TENTACLE_1_1")),int(e.get("amount",2)),atk,int(e.get("summon_index",-1)))
		"get_token":
			# Sickly/Ominous Ooze: get N copies of the named token.
			var id=str(e.get("id","BG_GROWING_OOZE"))
			if engine.content.definitions.has(id):
				for unused in int(e.get("amount",1)):engine.receive_card(p,engine.make_card(id,int(p.id)),source)
		"ritual_give":
			# Unholy Ritual: give the targeted Undead a Deathrattle summoning two 1/1 Skeletons.
			if target.is_empty() or not U.tribe(engine,target,"亡灵"):return true
			_add_ritual(engine,target)
		"get_invocation":
			# Random Elemental Invocation spell.
			var inv=["KW_INVOKE_EARTH","KW_INVOKE_FIRE","KW_INVOKE_AIR","KW_INVOKE_WATER"]
			for unused in int(e.get("amount",1)):engine.receive_card(p,engine.make_card(inv[RNG.next(engine.state.streams,"effects",inv.size())],int(p.id)),source)
		"rally_get_token","eot_get_dragon_token":
			# Rally / end-of-turn: get N copies of the named token.
			_get_named(engine,p,str(e.get("id","")),int(e.get("amount",1)),source)
		"discover_tier_minion":
			discover_tribe(engine,p,{"tribe":"","tier":int(e.get("tier",4)),"amount":int(e.get("amount",1))},source)
		"summon_monkey_scaled":
			# Yogg-Saron's Gift: summon a 2/2 Monkey, +1/+1 per tavern spell cast this game.
			var mk=str(e.get("id","BG_MONKEY"))
			if engine.content.definitions.has(mk):
				var g=0
				if bool(e.get("amount_tavern",false)):g=int(p.get("tavern_spell_count",0))
				elif bool(e.get("scale_spells",true)):g=int(p.get("spell_count",0))
				var ba=int(e.get("attack",0));var bh=int(e.get("health",0))  # golden base bump (e.g. 4/4 monkey)
				for unused in int(e.get("amount",1)):
					if not U.summon_space(engine,p,{"def_id":mk}):continue
					var mu=engine.make_card(mk,int(p.id));engine.buff(mu,g+ba,g+bh)
					if U.is_combat(engine):var tu=engine.Combat.unit(engine,mu);U.board(engine,p).append(tu);U.summoned(engine,p,tu)
					else:
						p.board.append(mu)
						U.summon_stats(engine,p,mu)
						engine.Naga.recruit_entered(engine,p,mu)
		"battlecry_gems":
			# Fearless Adventurer: cast N blood gems on a friendly Boar, +1 per distinct keyword.
			var boars=U.board(engine,p).filter(func(x):return U.tribe(engine,x,"野猪人"))
			var tgt=target if (not target.is_empty() and U.tribe(engine,target,"野猪人")) else (boars[0] if not boars.is_empty() else {})
			if tgt.is_empty():return true
			var step=2 if (not source.is_empty() and engine.content.get_def(str(source.get("def_id",""))).get("golden",false)) else 1
			var reps=int(e.get("amount",2))+engine.R133.distinct_bonus_keywords(engine,U.board(engine,p))*step
			preload("res://domain/rules/quilboar_rules.gd").auto_gems(engine,p,tgt,reps,source)
		"other_board_gems":
			other_board_gems(engine,p,source,int(e.amount))
		"warcry_hand_buff":
			# Sturdy Recruit: give a random hand minion +A/+H (scaling by tavern spells this turn).
			var hs=p.hand.filter(func(x):return str(engine.content.get_def(x.def_id).get("kind",""))=="minion")
			if not hs.is_empty():
				var pickh=hs[RNG.next(engine.state.streams,"effects",hs.size())]
				var mult=1+(engine.tavern_spells_this_round(p) if e.get("scale_tavern",false) else 0)
				engine.buff(pickh,int(e.get("attack",6))*mult,int(e.get("health",6))*mult)
		"elemental_death_aura":
			# Earthquake Elemental: Deathrattle; your Elementals +A/+H, grows per Elemental played.
			var bonus=int(p.get("elementals_played",0))
			for unused in int(e.get("repeat",1)):
				for t in U.board(engine,p).duplicate():
					if U.tribe(engine,t,"元素"):bump(engine,t,int(e.get("attack",2))+bonus,int(e.get("health",2))+bonus)
		"minion_sell_bounty":
			# Ruthless Stalker: on sell, refresh shop; add 2 Bounty spells at cost 1.
			var bounties=["BG33_811","BG33_812","BG33_813","BG33_814","BG33_815"]
			for unused in int(e.get("amount",2)):
				var bcard=engine.make_card(bounties[RNG.next(engine.state.streams,"effects",bounties.size())],int(p.id));bcard["shop_price"]=int(e.get("cost",1));p.shop.append(bcard)
		"damage_taken_guard":
			var others=U.board(engine,p).filter(func(x):return int(x.instance_id)!=int(target.instance_id) and int(x.get("health",1))>0)
			for unused in mini(int(e.get("amount",1)),others.size()):
				var ally=others.pop_at(RNG.next(engine.state.streams,"effects",others.size()))
				engine.add_keyword(ally,"DIVINE_SHIELD")
		"keep_divine_shield":
			if target.is_empty():return true
			for d in U.board(engine,p):
				if int(d.get("instance_id",-1))==int(target.get("instance_id",-2)) or not U.tribe(engine,d,"亡灵"):continue
				for kw in keywords_of(engine,d):engine.add_keyword(target,str(kw),"permanent")
		_:
			if op in OPS:return true
			return false
	return true

# ------------------------------------------------------------------ generic ops
static func tumultuous_growth(engine,p: Dictionary,target: Dictionary,amount: int) -> void:
	var target_instance:=int(target.get("instance_id",-1))
	for unused in amount:
		var candidates: Array=[]
		for id in engine.content.pool("spell",engine.state.enabled_tribes):
			if id in [TUMULTUOUS_GROWTH,engine.Naga.MANUAL_TARGET_SPELL]:continue
			var definition: Dictionary=engine.content.get_def(id)
			if not definition.get("is_tavern_spell",false) or engine.Yogg.destructive(definition,engine.content.definitions):continue
			if not engine.content.eligible(definition,engine.state.enabled_tribes):continue
			var legal: Array=engine.Yogg.targets(engine,p,definition)
			if not legal.is_empty():candidates.append({"definition":definition,"targets":legal})
		if candidates.is_empty():return
		var selected: Dictionary=candidates[RNG.next(engine.state.streams,"effects",candidates.size())]
		var legal: Array=selected.targets
		var preferred:=legal.find_custom(func(minion):return int(minion.get("instance_id",-1))==target_instance)
		var aim: Dictionary=legal[preferred if preferred>=0 else RNG.next(engine.state.streams,"effects",legal.size())]
		engine.Yogg.cast_automatic(engine,p,selected.definition,aim,TUMULTUOUS_GROWTH,"tumultuous_growth","tumultuous_growth")

# shop_exact: the tavern holds copies of the named card at the named cost.
static func shop_exact(engine,p: Dictionary,e: Dictionary) -> void:
	var id=str(e.get("id",""))
	if not engine.content.definitions.has(id):return
	for unused in int(e.get("amount",1)):
		var card=engine.make_card(id,int(p.id))
		if e.has("cost"):card["shop_price"]=int(e.get("cost"))
		p.shop.append(card)
# gem_barrage_spread: X blood gems, dealt round-robin to your other minions.
static func other_board_gems(engine,p: Dictionary,source: Dictionary,amount: int) -> void:
	for card in U.board(engine,p).duplicate():
		if int(card.instance_id)!=int(source.instance_id):Quilboar.auto_gems(engine,p,card,amount,source)

static func gem_barrage_spread(engine,p: Dictionary,source: Dictionary,amount: int) -> void:
	var others=U.board(engine,p).filter(func(c):return int(c.instance_id)!=int(source.get("instance_id",-1)) and int(c.get("health",1))>0)
	if others.is_empty():return
	var order=RNG.shuffle(others,engine.state.streams,"effects")
	for i in amount:Quilboar.auto_gems(engine,p,order[i % order.size()],1,source)
# spell_echo: cast a copy of your leftmost tavern spell (at this body if it targets).
static func spell_echo(engine,p: Dictionary,source: Dictionary,amount: int) -> void:
	for held in p.hand:
		var d=engine.play_definition(held)
		if d.kind!="spell" or not d.get("is_tavern_spell",false) or bool(d.get("permanent_spell",false)):continue
		var aimed={} if d.get("effects",[{}])[0].get("target","none")=="none" else source
		for unused in amount:
			var copy=d.duplicate(true);copy["automatic"]=true;copy["counts_player_cast"]=false
			engine.cast(p,copy,aimed)
		return
# fill_board: fill empty slots with X/Y copies of the row's token (every avenge).
static func fill_board(engine,p: Dictionary,source: Dictionary,attack: int,health: int) -> void:
	var token=str(source.get("token",""))
	if token=="" or not engine.content.definitions.has(token):return
	if not p.has("round16_ledger"):p["round16_ledger"]={}
	# Recruit summon; during avenge a token that no longer fits becomes +A/+H (ledger).
	if not U.is_combat(engine) and not source.has("avenge_filled"):
		while p.board.size()<engine.capacity(p.board):
			var unit=engine.make_card(token,int(p.id));engine.buff(unit,attack,health)
			p.board.append(unit);engine.Naga.recruit_entered(engine,p,unit)
# eot_per_type_grow: +A/+H to one of each distinct type; "并提升此效果" ramps per round.
static func per_type_grow(engine,p: Dictionary,source: Dictionary,e: Dictionary) -> void:
	# "并提升此效果": each turn end adds ramp_increment on top of the printed +A/+H.
	var ramp=int(source.get("r16_ramp",0));var step=int(e.get("ramp_increment",0))
	var a=int(e.get("attack",0))+ramp*step;var h=int(e.get("health",0))+ramp*step
	var seen={}
	for c in U.board(engine,p).filter(func(x):return int(x.instance_id)!=int(source.get("instance_id",-1)) and int(x.get("health",1))>0):
		for t in engine.card_types(c):
			if seen.has(t):continue
			seen[t]=true
			bump(engine,c,a,h)
	if step>0:source["r16_ramp"]=ramp+1
# copy_keywords: the target keeps the source's keywords (one magnetic attach).
static func copy_keywords(engine,p: Dictionary,source: Dictionary,target: Dictionary) -> void:
	if target.is_empty() or source.is_empty():return
	for kw in engine.keywords(source):engine.add_keyword(target,str(kw),"permanent")
	if not p.has("round16_ledger"):p["round16_ledger"]={}
	add(p,"magnetized",1)
# cocktail: two bananas' worth of stats on the target.
static func cocktail(engine,target: Dictionary) -> void:
	if target.is_empty():return
	engine.buff(target,2,2);engine.buff(target,2,2)
# discover_tribe: Discover one minion of the row's tribe.
static func discover_tribe(engine,p: Dictionary,e: Dictionary,source: Dictionary) -> void:
	var spec={"tribe":str(e.get("tribe",""))}
	if e.has("tier"):spec["tier"]=int(e.get("tier"))
	var pool=engine.discovery_candidates(p,spec,source)
	if pool.is_empty():return
	engine.resolve_discovery(p,pool,"round16_tribe",int(e.get("amount",1)),source)

# ------------------------------------------------------------------ M2: combat
# Volley: every N of this body's attacks summons X Skeletons.
static func on_attack_resolved(engine,p: Dictionary,attacker: Dictionary,target: Dictionary,damage: int) -> void:
	if not U.is_combat(engine):return
	for c in U.board(engine,p):
		if int(c.get("instance_id",-1))!=int(attacker.get("instance_id",-2)) or int(c.get("health",1))<=0:continue
		for e in tracked(engine,c,"event_any_keyword"):
			if str(e.get("kind",""))!="attacks":continue
			c["attack_count"]=int(c.get("attack_count",0))+1
			if int(c["attack_count"])%maxi(1,int(e.get("threshold",1)))==0:summon_token(engine,p,SKELETON,int(e.get("amount",2)),c)
static func on_attacked(engine,p: Dictionary,card: Dictionary) -> void:
	for guard in tracked(engine,card,"damage_taken_guard"):
		engine.effect(p,guard,card,card)
	var effects:=tracked(engine,card,"attacked_random_spell")
	if effects.is_empty():return
	var pool: Array=engine.content.pool("spell",engine.state.enabled_tribes).filter(func(id):
		var definition: Dictionary=engine.content.get_def(id)
		return definition.get("is_tavern_spell",false) and engine.content.eligible(definition,engine.state.enabled_tribes))
	if pool.is_empty():return
	for e in effects:
		for unused in int(e.amount):
			var id: String=pool[RNG.next(engine.state.streams,"effects",pool.size())]
			engine.receive_card(p,engine.make_card(id,int(p.id)),card)
# Headless Horseman: whenever the enemy attacks this body, summon a 1/1 Skeleton.
# A spell cast on your body: Gritty Headhunter's Army-of-the-Dead payoff.
# the spell's school == its tribe tag (亡灵). Bumper: each cast on this body may pay.
static func on_spell_on_self(engine,p: Dictionary,target: Dictionary,spell: Dictionary) -> void:
	if target.is_empty():return
	var types=spell.get("card_types",engine.content.get_def(str(spell.get("id",""))).get("card_types",[]))
	for c in U.board(engine,p).duplicate():
		if int(c.get("instance_id",-1))!=int(target.get("instance_id",-2)):continue
		for e in tracked(engine,c,"cast_summon_skeleton"):
			# Bone Collector: each cast on this body summons a 1/1 Skeleton (3 per round).
			if int(c.get("sk_round",-1))!=int(engine.state.round):c["sk_round"]=int(engine.state.round);c["sk_count"]=0
			if int(c.get("sk_count",0))>=int(e.get("limit",3)):continue
			c["sk_count"]=int(c.get("sk_count",0))+1
			summon_token(engine,p,SKELETON,2 if engine.content.get_def(c.def_id).get("golden",false) else 1,c)
		for e in tracked(engine,c,"spell_on_self_beast"):
			engine.Beasts.global_growth(engine,p,int(e.get("attack",2)),int(e.get("health",2)),false,true)
		for e in tracked(engine,c,"spell_on_self_get_ooze"):
			if int(c.get("ooze_cast_round",-1))!=int(engine.state.round):
				c["ooze_cast_round"]=int(engine.state.round);c["ooze_cast_count"]=0
			if int(c.ooze_cast_count)>=int(e.limit):continue
			c.ooze_cast_count+=1
			for unused in int(e.amount):engine.receive_card(p,engine.make_card(str(e.id),int(p.id)),c)
		for e in tracked(engine,c,"spell_on_self_sanctify"):
			for unused in int(e.get("amount",1)):
				engine.cast(p,engine.content.get_def("BG33_817"),{})
		for e in tracked(engine,c,"event_buy_spell"):
			# Gritty Headhunter: after each Army-of-the-Dead cast, all your Undead gain +3/+2.
			if str(e.get("watch_tribe",""))!="" and not (str(e.get("watch_tribe","")) in types):continue
			for a in U.board(engine,p).duplicate():
				if U.tribe(engine,a,str(e.get("tribe","亡灵"))):bump(engine,a,int(e.get("attack",3)),int(e.get("health",2)))

# ------------------------------------------------------------------ M2: recruit events
static func watches_keywords(engine,p: Dictionary) -> bool:
	if U.is_combat(engine):return false
	for x in p.get("board",[]):if not tracked(engine,x,"last_keyword_game").is_empty():return true
	return false
# Each new distinct bonus keyword this game bumps the counter the event ops read.
static func add_keyword_game(p: Dictionary,keyword: String) -> void:
	if keyword in ["BATTLECRY","DEATHRATTLE"]:return
	if not p.has("keywords_game"):p["keywords_game"]=[]
	if keyword not in p.keywords_game:
		p.keywords_game.append(keyword)
		p["bonus_keyword_events"]=int(p.get("bonus_keyword_events",0))+1
static func on_bonus_keyword(engine,p: Dictionary,c: Dictionary,keyword: String) -> void:
	var allies=U.board(engine,p).filter(func(ally):return int(ally.get("health",1))>0)
	for watcher in allies:
		for effect in tracked(engine,watcher,"cast_ally_gems"):
			for ally in allies:Quilboar.auto_gems(engine,p,ally,int(effect.amount),watcher)
		for effect in tracked(engine,watcher,"per_ally_keyword"):
			if not U.tribe(engine,c,str(effect.get("tribe","元素"))):continue
			var targets=allies if effect.get("board",false) else [watcher]
			for unused in int(effect.get("repeat",1)):
				for target in targets:bump(engine,target,int(effect.attack),int(effect.health))
# Bone Collector: each cast on this body (limit per round) summons a Skeleton; its key drains.
# (uses on_spell_on_self above)
static func on_divine_shield_lost(engine,p: Dictionary,c: Dictionary) -> void:
	add(p,"shields_lost",1)
	preload("res://domain/rules/timewarp_minion_effects.gd").on_divine_shield_lost(engine,p,c)
	var allies=U.board(engine,p).filter(func(ally):return int(ally.get("health",1))>0)
	for body in allies:
		for e in tracked(engine,body,"lost_shield_aggro"):
			var ramp=int(body.get("r16_ramp",0))
			for ally in allies:bump(engine,ally,int(e.attack)+ramp,int(e.health)+ramp)
		for e in tracked(engine,body,"lost_shield_global"):
			# Brightside: your Tavern spells give minions +A/+H extra this game, per lost shield.
			add_spell_bonus(p,Vector2i(int(e.get("attack",0)),int(e.get("health",0))))
# Each attachment improves future shield losses on this copy.
static func on_magnetic_attached(engine,p: Dictionary) -> void:
	for body in U.board(engine,p):
		if int(body.get("health",1))<=0:continue
		for e in tracked(engine,body,"lost_shield_aggro"):
			body["r16_ramp"]=int(body.get("r16_ramp",0))+int(e.attack)
static func on_discard(engine,p: Dictionary,card: Dictionary) -> void:
	if not U.is_combat(engine):
		for watcher in U.board(engine,p):
			for e in tracked(engine,watcher,"discard_discount"):
				p["next_spell_discount"]=int(p.get("next_spell_discount",0))+int(e.get("amount",1))
		record(p,"r16_discards")
	# Growing Ooze: discarded -> your minions and Deity gain +A/+H, and future oozes grow more.
	for e in tracked(engine,card,"ooze_discard"):
		var a=int(e.get("attack",2))+int(p.get("ooze_growth",0));var h=int(e.get("health",1))+int(p.get("ooze_growth",0))
		for t in U.board(engine,p).duplicate():
			if not engine.Kwnum.is_deity(engine,t):U.local_buff(engine,t,a,h,true)
		preload("res://domain/rules/kwnum_rules.gd").deity_stat(engine,p,{"attack":a,"health":h})
		p["ooze_growth"]=int(p.get("ooze_growth",0))+1
# A card was bought (cost, id). Free Fighter / Endless Banquet react by cost.
static func on_bought(engine,p: Dictionary,cost: int,id: String) -> void:
	if U.is_combat(engine):return
	for w in U.board(engine,p):
		for e in tracked(engine,w,"buy_cheap_pirate"):
			if cost<=int(e.get("max_cost",2)):
				for unused in int(e.get("repeat",1)):
					for t in U.board(engine,p).duplicate():
						if U.tribe(engine,t,"海盗"):bump(engine,t,int(e.get("attack",4)),int(e.get("health",4)))
static func grant_temporary_keywords(engine,target: Dictionary,amount: int) -> void:
	var words=engine.R133.legal_words(engine,target)
	for keyword in RNG.shuffle(words,engine.state.streams,"effects").slice(0,amount):
		engine.add_keyword(target,keyword,"next_turn")

static func on_spend(engine,p: Dictionary,amount: int) -> void:
	if U.is_combat(engine) or amount<=0:return
	for w in U.board(engine,p):
		for e in tracked(engine,w,"buy_spend_keyword"):
			w["spend_coins"]=int(w.get("spend_coins",0))+amount
			var step=maxi(1,int(e.get("threshold",5)))
			while int(w.spend_coins)>=step:
				w.spend_coins=int(w.spend_coins)-step
				grant_temporary_keywords(engine,w,2 if engine.content.get_def(w.def_id).golden else 1)
# Store the reduction on the offer. A player's next-purchase bonus can change before buying it.
static func discount_offer(card: Dictionary,amount: int) -> void:
	card["banker_discount"]=int(card.get("banker_discount",0))+amount
static func on_turn_start(engine,p: Dictionary) -> void:
	if U.is_combat(engine):return
	for w in U.board(engine,p):
		for e in tracked(engine,w,"shop_discount2_start"):
			var order=RNG.shuffle(p.shop,engine.state.streams,"effects")
			for card in order.slice(0,int(e.amount)):
				discount_offer(card,int(e.discount))
static func on_hero_damage(engine,p: Dictionary,amount: int) -> void:
	if U.is_combat(engine):return
	p["hero_damage_total"]=int(p.get("hero_damage_total",0))+maxi(0,amount)
static func on_sell(engine,p: Dictionary,card: Dictionary) -> void:
	on_withdraw(engine,p,card)
	# Ruthless Stalker: selling this refreshes the shop and adds 2 Bounty spells at cost 1.
	for e in tracked(engine,card,"minion_sell_bounty"):
		if U.is_combat(engine):continue
		if bool(e.get("refresh",true)) and engine.has_method("refill_shop"):engine.refill_shop(p,false,true)
		var bounties=["BG33_811","BG33_812","BG33_813","BG33_814","BG33_815"]
		for unused in int(e.get("amount",2)):
			var bc=engine.make_card(bounties[RNG.next(engine.state.streams,"effects",bounties.size())],int(p.id));bc["shop_price"]=int(e.get("cost",1));p.shop.append(bc)
static func on_friendly_death(engine,p: Dictionary,dead: Dictionary) -> void:
	# Buried Shadowfiend: a friendly Deathrattle minion dies -> your Undead gain +A Attack this game.
	if engine.Triggers.has_deathrattle(engine,dead):
		for w in U.board(engine,p):
			for e in tracked(engine,w,"undead_attack_on_deathrattle"):U.add_global(engine,p,int(e.get("attack",2)))
	for e in tracked(engine,dead,"event_any_keyword"):
		if str(e.get("kind",""))!="friendly_death_minion":continue
		if engine.content.get_def(str(dead.get("def_id",""))).get("kind","")=="minion":record(p,"r16_friendly_minion_deaths")
		if e.get("start",false) and int(p.get("r16_friendly_minion_deaths",0))>=int(e.get("threshold",18)):pass
static func on_withdraw(engine,p: Dictionary,card: Dictionary) -> void:
	if U.is_combat(engine):return
	for e in tracked(engine,card,"buy_discount"):
		p["next_battlecry_discount"]=maxi(int(p.get("next_battlecry_discount",0)),int(e.get("amount",1)))
# Saronite Colossus: a summon that does not fit gives your highest-Health minion +A/+H.
static func on_summon_excess(engine,p: Dictionary,card: Dictionary) -> void:
	var combat=U.is_combat(engine)
	for c in U.board(engine,p):
		if combat and int(c.health)<=0:continue
		for e in tracked(engine,c,"surplus_grow"):
			var best=U.board(engine,p).filter(func(x):return not combat or int(x.health)>0)
			if best.is_empty():continue
			var target=best.reduce(func(a,b):return a if (int(a.health)>=int(b.health) if combat else engine.stats(a).y>=engine.stats(b).y) else b)
			bump(engine,target,int(e.get("attack",10)),int(e.get("health",10)))
static func on_turn_end(engine,p: Dictionary) -> void:
	if U.is_combat(engine):return
	# Scientific Refill (once per game): pay a spell bonus equal to minions bought earlier.
	if not bool(p.get("r16_scientific_done",false)) and flag_row(engine,p,func(e):return e.get("op","")=="scientific_refill"):
		p["r16_scientific_done"]=true
		add_spell_bonus(p,Vector2i(int(p.get("r16_minions_played",0)),0))
	# Dragon Lord: play the queued dragonstorm twice now, then it stays for the next round.
	if p.has("r16_beats") and not p["r16_beats"].is_empty():
		for id in p["r16_beats"].duplicate():
			if engine.content.definitions.has(id):engine.cast(p,engine.content.get_def(id).duplicate(true),{})
		p["r16_beats"]=[]
	on_minion_turn_end(engine,p)
static func on_minion_turn_end(engine,p: Dictionary,selected: Dictionary={}) -> void:
	var repeats=engine.Triggers.times(engine,p,"turn_end")
	var sources=U.board(engine,p).duplicate() if selected.is_empty() else [selected]
	for c in sources:
		for e in tracked(engine,c,"spell_echo"):
			# Loco: cast a copy of your leftmost tavern spell (aimed at this body).
			for unused in repeats:spell_echo_other(engine,p,c,int(e.get("amount",1)))
		for e in tracked(engine,c,"eot_on_board"):
			for unused in repeats:
				for a in U.board(engine,p).duplicate():bump(engine,a,int(e.get("attack",0)),int(e.get("health",0)))
		for e in tracked(engine,c,"eot_self_grow"):
			# Echoing Roar / Dragonstorm: this body grows +A/+H at each of your turn ends.
			for unused in repeats:bump(engine,c,int(e.get("attack",0)),int(e.get("health",0)))
		for e in tracked(engine,c,"eot_get_dragon_token"):
			if e.get("trigger","")!="turn_end":_get_named(engine,p,str(e.get("id","")),int(e.get("amount",1))*repeats,c)
		for e in tracked(engine,c,"eot_left_spell_copy"):
			for unused in repeats:spell_echo_other(engine,p,c,int(e.get("amount",1)))
		for e in tracked(engine,c,"eot_random_multic_dragon"):
			# Twilight Traverser: end of turn, get a random Multic (多彩幼龙) dragon token.
			var pool=[]
			for id in engine.content.definitions:
				if str(id).begins_with("BG_CHROMADRAKE_"):pool.append(id)
			if not pool.is_empty():
				for unused in int(e.get("amount",1))*repeats:_get_named(engine,p,pool[RNG.next(engine.state.streams,"effects",pool.size())],1,c)
		for e in tracked(engine,c,"eot_tribe_keyword_grow"):
			var tribe=str(e.get("tribe",""))
			if tribe=="":continue
			for unused in repeats*int(e.get("repeat",1)):
				var n=1+engine.R133.distinct_bonus_keywords(engine,U.board(engine,p))
				for t in U.board(engine,p).duplicate():
					if int(t.get("health",1))>0 and U.tribe(engine,t,tribe):
						for repetition in n:bump(engine,t,int(e.get("attack",0)),int(e.get("health",0)))
		for e in tracked(engine,c,"eot_per_type_grow"):
			for unused in repeats:per_type_grow(engine,p,c,e)
		for e in tracked(engine,c,"event_any_keyword"):
			var kind=str(e.get("kind",""))
			if kind=="keywords":
				# Lava Lurker: paid once at turn end from ticks banked during play.
				var banked=int(c.get("kw_banked",0))
				if banked>0:bump(engine,c,int(e.get("attack",0))*banked,int(e.get("health",0))*banked);c["kw_banked"]=0
			elif kind=="friendly_death_minion":
				# Boneguard: +A/+H for every friendly minion that died this game.
				bump(engine,c,int(e.get("attack",0))*int(p.get("r16_friendly_minion_deaths",0)),int(e.get("health",0))*int(p.get("r16_friendly_minion_deaths",0)))
		for e in tracked(engine,c,"event_shield"):
			# Hardened Hero: +A/+H for every lost Divine Shield (also a magnetic counter).
			bump(engine,c,int(e.get("attack",0))*int(c.get("shields_lost_count",0)),int(e.get("health",0))*int(c.get("shields_lost_count",0)))
			c["shields_lost_count"]=0
		for e in tracked(engine,c,"heal_pact"):
			# Stitched Warlock: end of turn, pay 1 Hero Health for +A/+H.
			if int(p.get("health",0))>1:p["health"]=int(p.get("health",1))-1;bump(engine,c,int(e.get("attack",0)),int(e.get("health",0)))
		for e in tracked(engine,c,"eot_heal"):
			p["health"]=mini(int(p.get("health_max",p.get("health",1))),int(p.get("health",1))+int(e.get("amount",3)))
		if not tracked(engine,c,"pick_reborn").is_empty():
			var left=U.board(engine,p).filter(func(x):return U.tribe(engine,x,"畸变怪"))
			if not left.is_empty():engine.add_keyword(left[0],"REBORN","next_turn")
# (turn-end continues below)
# Echo: a copy of the leftmost tavern spell from hand, aimed at the given body.
static func spell_echo_other(engine,p: Dictionary,aim: Dictionary,amount: int) -> void:
	for held in p.hand:
		var d=engine.play_definition(held)
		if d.kind!="spell" or not d.get("is_tavern_spell",false) or bool(d.get("permanent_spell",false)):continue
		var aimed={} if d.get("effects",[{}])[0].get("target","none")=="none" else aim
		for unused in amount:engine.cast(p,d.duplicate(true),aimed)
		return

# ------------------------------------------------------------------ hooks: refresh
static func on_refresh(engine,p: Dictionary) -> void:
	if U.is_combat(engine):return
	# Recursive: a rarer Blood Gem value lands in the first shop slot.
	var gem=Vector2i.ZERO
	for c in U.board(engine,p):
		for e in tracked(engine,c,"blood_gem_rarity"):gem+=Vector2i(int(e.get("attack",1)),int(e.get("health",1)))
	if gem!=Vector2i.ZERO and not p.shop.is_empty():engine.buff(p.shop[0],gem.x,gem.y,"permanent","blood_gem")
	# Tempered Hero: one body of the row's id sits in the shop after each refresh.
	for c in U.board(engine,p):
		var rows=tracked(engine,c,"dragonstorm_spawn")
		if rows.is_empty():continue
		var id=str(rows[0].get("id",DRAGONSTORM_ID))
		if engine.content.definitions.has(id) and int(p.get("dragonstorm_round",0))!=int(engine.state.round):
			p["dragonstorm_round"]=int(engine.state.round);p.shop.append(engine.make_card(id,int(p.id)))
		# A friendly dragonstorm also injects the spell the row names.
		var sp=str(rows[0].get("spell",""))
		if engine.content.definitions.has(sp) and int(p.get("dragonstorm_spell_round",0))!=int(engine.state.round):
			p["dragonstorm_spell_round"]=int(engine.state.round);p.shop.append(engine.make_card(sp,int(p.id)))

# ------------------------------------------------------------------ avenge (combat)
static func avenge_rows(engine,p: Dictionary) -> Array:
	var result=[]
	for c in U.board(engine,p):
		for e in effects(engine,c):
			if e.get("handler","")=="round16" and str(e.get("trigger",""))=="avenge":result.append({"source":c,"effect":e})
	# Hollowed: a player keeps avenge casts pending instead (paid from the board list).
	return result
static func avenge(engine,p: Dictionary) -> void:
	if not U.is_combat(engine):return
	for row in avenge_rows(engine,p):
		var c=row.source;var e=row.effect
		if int(c.get("health",1))<=0:continue
		c["avenge_round16"]=int(c.get("avenge_round16",0))+1
		if int(c.avenge_round16)>=int(e.get("threshold",3)):
			c.avenge_round16=0
			engine.emit("AvengeTriggered",int(p.id),{"source":c.instance_id,"handler":"round16","op":str(e.get("op",""))})
			avenge_payoff(engine,p,c,e)
static func avenge_payoff(engine,p: Dictionary,source: Dictionary,e: Dictionary) -> void:
	match str(e.get("op","")):
		"avenge_cast":
			var sp=str(e.get("spell",DRAGONSTORM_SPELL))
			if engine.content.definitions.has(sp):engine.cast(p,engine.content.get_def(sp).duplicate(true),source)
		"fill_board":fill_board(engine,p,source,int(e.get("attack",0)),int(e.get("health",0)))
		"avenge_spell_bonus":
			add_spell_bonus(p,Vector2i(int(e.attack),int(e.health)))
			engine.emit("TavernSpellBonusChanged",int(p.id),{"attack":e.attack,"health":e.health})
		"minion_play_gems":pass

# ------------------------------------------------------------------ played minion
# Truecopy Changeling: next minion played lends the watcher its deathrattle; Synth spreads keys.
static func on_minion_played(engine,p: Dictionary,card: Dictionary) -> void:
	if U.is_combat(engine) or card.is_empty():return
	# Crocodile Gardener: after every 3 minions, get a tier-3 tavern spell.
	for w in U.board(engine,p):
		for e in tracked(engine,w,"minion_play_spell3"):
			w["play3_count"]=int(w.get("play3_count",0))+1
			if int(w.play3_count)>=int(e.get("threshold",3)):
				w["play3_count"]=0
				var pool=engine.Naga.spell_pool(engine,p).filter(func(id):return int(engine.content.get_def(id).get("tier",0))==int(e.get("tier",3)))
				if pool.is_empty():continue
				for unused in 2 if engine.content.get_def(w.def_id).get("golden",false) else 1:
					engine.receive_card(p,engine.make_card(pool[RNG.next(engine.state.streams,"effects",pool.size())],int(p.id)),w)
	record(p,"r16_minions_played")
	for c in U.board(engine,p).duplicate():
		if int(c.get("instance_id",-1))==int(card.get("instance_id",-2)):continue
		if bool(c.get("rearm_dragon",false)) and U.tribe(engine,card,"龙"):c["activated_round"]=-1
		if bool(c.get("copy_deathrattle",false)):
			for e in engine.Triggers.deathrattle_effects(engine,card):
				if e.get("handler","")=="gift_deathrattle" and not e.has("copied_gifts"):
					e["copied_gifts"]=engine.card_gifts(card).duplicate(true)
				if not c.has("attached_effects"):c["attached_effects"]=[]
				c.attached_effects.append(e.duplicate(true))
			engine.emit("DeathrattleCopied",int(p.id),{"watcher":c.instance_id,"from":card.instance_id})


# ------------------------------------------------------------------ activate
static func plain_copy_candidates(engine,p: Dictionary) -> Array:
	return p.board.filter(func(c):return not engine.Timewarp.is_timewarped(engine,c))

static func same_type_discover_pool(engine,p: Dictionary,target: Dictionary,source: Dictionary) -> Array:
	var types = engine.card_types(target)
	return engine.discovery_candidates(p,{},source).filter(func(id):
		var definition = engine.content.get_def(id)
		var candidate_types = definition.card_types
		return not definition.get("golden",false) and int(engine.state.pool.get(id,0))>0 and not candidate_types.is_empty() \
			and ("全部种族" in types or "全部种族" in candidate_types or engine.content.intersects(types,candidate_types))
	)

static func activation_discover_pool(engine,p: Dictionary,source: Dictionary,spec: Dictionary) -> Array:
	if spec.op=="activate_discover_dr":
		return engine.discovery_candidates(p,{"deathrattle":true},source).filter(func(id):
			return not engine.content.get_def(id).get("golden",false) and int(engine.state.pool.get(id,0))>0
		)
	if spec.op=="activate_discover_magnetic":
		return engine.discovery_candidates(p,{"tribe":"机械"},source).filter(func(id):
			var definition=engine.content.get_def(id)
			return not definition.get("golden",false) and "机械" in definition.card_types \
				and engine.Mechs.magnetic(engine,id) and int(engine.state.pool.get(id,0))>0
		)
	var size:=str(spec.timewarp_pool)
	# Morchie can discover a lobby tribe even without a matching minion in play or hand.
	var offer_kind: String="" if size=="minor" and spec.minions_only else size
	var ids: Array=engine.Timewarp.stock_minions(engine,size).filter(func(id):return engine.Timewarp.eligible_minion(engine,p,id,offer_kind))
	if not spec.minions_only:ids.append_array(engine.Timewarp.stock_spells(engine,size))
	return ids.filter(func(id):return engine.Timewarp.stored_cost(engine,id)==int(spec.chronum))

static func copy_discovered_deathrattle(engine,p: Dictionary,source_id: int,card: Dictionary) -> void:
	var index=engine.find_index(p.board,source_id)
	if index<0:return
	var source=p.board[index]
	var copied=engine.Triggers.deathrattle_effects(engine,card)
	if copied.is_empty():return
	# A single Deathrattle can have multiple rows. Show its origin once per pick.
	copied[0]["copied_deathrattle_id"]=card.def_id
	for effect in copied:
		effect["expires_round"]=int(engine.state.round)+1
	source.get_or_add("attached_effects",[]).append_array(copied)
	engine.emit("DeathrattleCopied",int(p.id),{"watcher":source_id,"from":card.instance_id})

static func discardable_hand(engine,p: Dictionary) -> Array:
	return p.hand.filter(func(card):return str(card.def_id)!="BG36_520t" and not engine.CardLock.locked(engine,p,card))

static func has_minion_turn_end(engine,card: Dictionary) -> bool:
	if engine.Gifts.has_turn_end(engine,card):return true
	for e in engine.Triggers.effects(engine,card):
		if e.get("trigger","")=="turn_end":return true
		if e.get("handler","")=="round16" and e.get("op","")=="eot_self_grow":return true
	return false

static func activate_query(engine,p: Dictionary,source: Dictionary) -> Dictionary:
	if source.is_empty():return {}
	var fx=engine.Triggers.effects(engine,source).filter(func(e):return e.get("handler","")=="round16" and str(e.get("op","")) in ACTIVATE)
	if fx.is_empty():return {}
	var self_id=int(source.get("instance_id",-2))
	if int(source.get("activated_round",0))==int(engine.state.round) and not bool(fx[0].get("repeat_on_play",false)):return {"available":false,"targets":[],"reason":"ALREADY_ACTIVATED"}
	if int(p.coins)<int(fx[0].get("cost",0)):return {"available":false,"targets":[],"reason":"NOT_ENOUGH_COINS"}
	var op=str(fx[0].get("op",""))
	if op=="activate_holmes":
		var legal=TimewarpHolmes.available(engine,p)
		return {"available":legal,"targets":[-1] if legal else [],"reason":"" if legal else "NO_LEGAL_CANDIDATE"}
	if op=="activate_friendly_turn_end" and fx[0].get("target","")=="other_friendly":
		var targets=[]
		for card in p.board:
			if int(card.instance_id)!=self_id and int(card.get("health",1))>0 and has_minion_turn_end(engine,card):
				targets.append(int(card.instance_id))
		return {"available":not targets.is_empty(),"targets":targets,"reason":"NO_LEGAL_TARGET" if targets.is_empty() else ""}
	if op in ["activate_coin_cap","activate_lowest_attack_stats","activate_other_board_gems","activate_tavern_gems","activate_friendly_turn_end"]:
		return {"available":true,"targets":[-1],"reason":""}
	if op=="activate_discard_board_gems":
		var legal=not discardable_hand(engine,p).is_empty()
		return {"available":legal,"targets":[-1] if legal else [],"reason":"" if legal else "NO_LEGAL_TARGET"}
	if op=="activate_discard_gems":
		var targets=discardable_hand(engine,p).map(func(card):return int(card.instance_id))
		var reason="HAND_EMPTY" if p.hand.is_empty() else "NO_LEGAL_TARGET" if targets.is_empty() else ""
		return {"available":reason=="","targets":targets,"target_zone":"hand","target_prompt":"选择一张牌并弃掉。","reason":reason}
	if op=="activate_buff_spell":
		var targets=[]
		for held in discardable_hand(engine,p):
			var spell=engine.play_definition(held)
			if Attributes.grants_minion_stats(engine,spell):targets.append(int(held.instance_id))
		return {"available":not targets.is_empty(),"targets":targets,"target_zone":"hand","reason":"NO_LEGAL_TARGET" if targets.is_empty() else ""}
	if op=="activate_teach_spell":
		var legal=not engine.R135.spells(engine,p).is_empty()
		return {"available":legal,"targets":[-1] if legal else [],"reason":"" if legal else "NO_LEGAL_CANDIDATE"}
	if op in ["activate_discover_dr","activate_discover_timewarp","activate_discover_magnetic"]:
		var legal=not activation_discover_pool(engine,p,source,fx[0]).is_empty()
		return {"available":legal,"targets":[-1] if legal else [],"reason":"" if legal else "NO_LEGAL_CANDIDATE"}
	if op=="activate_plain_copy":
		var legal=not plain_copy_candidates(engine,p).is_empty()
		return {"available":legal,"targets":[-1] if legal else [],"reason":"" if legal else "NO_LEGAL_TARGET"}
	if op in ["activate_give_stats","activate_discover_same_type","activate_echoing_roar"]:
		var others=p.board.filter(func(c):return int(c.instance_id)!=self_id)
		if op=="activate_discover_same_type":
			others=others.filter(func(c):return not engine.card_types(c).is_empty() and not same_type_discover_pool(engine,p,c,source).is_empty())
		return {"available":not others.is_empty(),"targets":others.map(func(c):return int(c.instance_id)),"reason":"" if not others.is_empty() else "NO_LEGAL_TARGET"}
	if op=="activate_curse":
		var victims=p.board.filter(func(c):return int(c.instance_id)!=self_id and U.tribe(engine,c,"亡灵") and int(c.get("health",1))>0)
		return {"available":not victims.is_empty(),"targets":victims.map(func(c):return int(c.instance_id)),"reason":"" if not victims.is_empty() else "NO_LEGAL_TARGET"}
	if op=="activate_curse_hand" and p.hand.is_empty():return {"available":false,"targets":[],"reason":"HAND_EMPTY"}
	if op=="activate_discard_reborn":
		var legal=not p.hand.is_empty() and not engine.Aberrations.board_aberrations(engine,p).is_empty()
		return {"available":legal,"targets":[-1] if legal else [],"reason":"" if legal else "NO_LEGAL_TARGET"}
	if op=="activate_random_keywords":
		var mins=p.board.filter(func(c):return int(c.instance_id)!=self_id and int(c.get("health",1))>0)
		return {"available":not mins.is_empty(),"targets":mins.map(func(c):return int(c.instance_id)),"reason":"" if not mins.is_empty() else "NO_LEGAL_TARGET"}
	if op=="activate_ritual":
		var undead=p.board.filter(func(c):return int(c.instance_id)!=self_id and U.tribe(engine,c,"亡灵") and int(c.get("health",1))>0)
		return {"available":not undead.is_empty(),"targets":undead.map(func(c):return int(c.instance_id)),"reason":"" if not undead.is_empty() else "NO_LEGAL_TARGET"}
	return {"available":true,"targets":[-1],"reason":""}
static func activate(engine,p: Dictionary,target: Dictionary,e: Dictionary,source: Dictionary={}) -> String:
	if source.is_empty():source=engine.effect_source
	match str(e.get("op","")):
		"activate_holmes":
			return TimewarpHolmes.open(engine,p,source,int(e.amount))
		"activate_other_board_gems":
			other_board_gems(engine,p,source,int(e.amount))
		"activate_tavern_gems":
			for unused in int(e.amount):
				engine.receive_card(p,engine.copy_tavern_spell("BG20_GEM",int(p.id)),source)
		"activate_teach_spell":
			var pool=engine.R135.spells(engine,p)
			for unused in int(e.amount):
				var options=[]
				for id in RNG.shuffle(pool,engine.state.streams,"choice").slice(0,3):
					options.append(engine.make_card(id,int(p.id)))
				if not options.is_empty():
					engine.enqueue_choice(p,{"kind":"timewarp_teach_spell","source_instance":source.instance_id,"source_id":source.def_id,"options":options})
		"activate_discard_gems":
			if target not in discardable_hand(engine,p):return "TARGET_REQUIRED"
			p.hand.erase(target)
			engine.Aberrations.discard(engine,p,target,source)
			for unused in int(e.amount):
				engine.receive_card(p,engine.make_card("BG20_GEM",int(p.id)),source)
		"activate_discard_board_gems":
			var candidates=discardable_hand(engine,p)
			if candidates.is_empty():return "NO_LEGAL_TARGET"
			var discarded=candidates[RNG.next(engine.state.streams,"effects",candidates.size())]
			p.hand.erase(discarded)
			engine.Aberrations.discard(engine,p,discarded,source)
			for card in p.board.duplicate():Quilboar.auto_gems(engine,p,card,int(e.amount),source)
		"activate_coin_cap":
			engine.increase_coin_cap(p,int(e.amount))
		"activate_lowest_attack_stats":
			var ordered=RNG.shuffle(p.board,engine.state.streams,"effects")
			ordered.sort_custom(func(a,b):return engine.stats(a).x<engine.stats(b).x)
			var lowest=ordered.slice(0,2)
			var gains=lowest.map(func(c):return engine.stats(c)*(int(e.multiplier)-1))
			for i in lowest.size():engine.buff(lowest[i],gains[i].x,gains[i].y)
		"activate_plain_copy":
			var candidates=plain_copy_candidates(engine,p)
			if candidates.is_empty():return "NO_LEGAL_TARGET"
			var picked=candidates[RNG.next(engine.state.streams,"effects",candidates.size())]
			for unused in int(e.amount):engine.receive_card(p,engine.R132.original(engine,p,picked),source)
		"activate_friendly_turn_end":
			var single=e.get("target","")=="other_friendly"
			if single and target.is_empty():return "TARGET_REQUIRED"
			var selected=target if single else {}
			var previous_target=engine.effect_target
			engine.effect_target={}
			for unused in int(e.amount):
				if single:
					if engine.find_index(p.board,int(selected.instance_id))<0:break
					engine.run_effects(p,selected,"turn_end")
				else:
					engine.trigger(p,"turn_end",{})
				engine.Aberrations.on_turn_end(engine,p,selected)
				on_minion_turn_end(engine,p,selected)
				engine.Gifts.minion_turn_end(engine,p,selected)
			engine.effect_target=previous_target
		"activate_echoing_roar":
			if target.is_empty():return "TARGET_REQUIRED"
			var roar=engine.content.get_def(str(e.id)).duplicate(true)
			roar["automatic"]=true
			for unused in int(e.amount):
				engine.cast(p,roar,source)
				engine.cast(p,roar,target)
		"activate_give_stats":
			var gain=engine.stats(source)*int(e.multiplier)
			engine.buff(target,gain.x,gain.y)
		"activate_discover_same_type":
			var pool=same_type_discover_pool(engine,p,target,source)
			engine.resolve_discovery(p,pool,"timewarped_amalgam",int(e.amount),source,false,-1,true)
		"activate_discover_dr","activate_discover_timewarp","activate_discover_magnetic":
			var pool=activation_discover_pool(engine,p,source,e)
			if pool.is_empty():return "NO_LEGAL_CANDIDATE"
			var kind="chameleon_discovery" if e.op=="activate_discover_dr" else "timewarp_activate_discovery"
			var stock: bool=e.op!="activate_discover_timewarp"
			engine.resolve_discovery(p,pool,kind,int(e.amount),source,false,-1,stock)
		"activate_curse":
			if target.is_empty():return "TARGET_REQUIRED"
			U.recruit_destroy(engine,p,target);engine.gain_coins(p,int(e.get("coins",2)))
		"activate_shop_cost":
			for card in p.shop:
				discount_offer(card,int(e.amount))
		"activate_global_buff":add_spell_bonus(p,Vector2i(int(e.get("attack",1)),int(e.get("health",2))))
		"activate_spell_twice":
			# Dragon Lord: queue two copies of the named spell for the next turn end.
			var s=str(e.get("spell",DRAGONSTORM_SPELL))
			if not p.has("r16_beats"):p["r16_beats"]=[]
			for unused in 2:p["r16_beats"].append(s)
			source["activated_round"]=-1
		"activate_hand_buff":
			# Slippy: every hand buff spell gains +A/+H (stored as an extra layer on the card).
			for held in p.hand:
				var hd=engine.content.get_def(held.def_id)
				if hd.kind!="spell" or not bool(held.get("is_tavern_spell",hd.get("is_tavern_spell",false))):continue
				if not held.has("modifiers"):held["modifiers"]=[]
				held.modifiers.append({"attack":int(e.get("attack",3)),"health":int(e.get("health",3)),"duration":"permanent","source":"slippy"})
			p["hand_buff_bonus"]=Vector2i(int(e.get("attack",3)),int(e.get("health",3)))
		"activate_copy_deathrattle":source["copy_deathrattle"]=true
		"activate_repeat_on_play":source["repeat_on_play"]=true
		"activate_curse_hand":p["curse_hand"]=int(e.get("spell",1))
		"activate_random_chromadrake":
			# Twilight Interceptor: get a random Chromadrake from the catalog.
			var chroma=engine.content.definitions.keys().filter(func(id):return str(id).begins_with("BG_CHROMADRAKE_"))
			if chroma.is_empty():return "NO_LEGAL_TARGET"
			var pick=str(chroma[RNG.next(engine.state.streams,"effects",chroma.size())])
			source["activated_round"]=int(engine.state.round)
			engine.receive_card(p,engine.make_card(pick,int(p.id)),source)
		"activate_discard_reborn":
			if p.hand.is_empty():return "HAND_EMPTY"
			engine.Aberrations.discard_random(engine,p,1)
			for minion in engine.Aberrations.board_aberrations(engine,p).slice(0,int(e.get("amount",1))):
				engine.add_keyword(minion,"REBORN",str(e.get("duration","next_turn")))
		"activate_random_keywords":
			# Temple Keeper: another minion gains N random bonus keywords until next turn.
			if target.is_empty():return "TARGET_REQUIRED"
			grant_temporary_keywords(engine,target,int(e.amount))
		"activate_cast_rearm":
			var spell: Dictionary = engine.content.get_def(str(e.get("spell", DRAGONSTORM_SPELL)))
			if not spell.is_empty():
				for unused in int(e.get("amount", 1)) * engine.Gifts.activate_times(engine, source):
					engine.cast(p, spell, {})
			source["activated_round"]=int(engine.state.round);source["rearm_dragon"]=true
		"activate_buff_spell":
			if target.is_empty() or target not in p.hand:return "NO_LEGAL_TARGET"
			var bonus: Vector2i=target.get("held_buff",Vector2i.ZERO)
			target["held_buff"]=bonus+Vector2i(int(e.attack),int(e.health))
		"activate_ritual":
			# Grim Manager: cast Unholy Ritual on the chosen other friendly Undead.
			if target.is_empty() or not U.tribe(engine,target,"亡灵"):return "TARGET_REQUIRED"
			var spell=engine.content.get_def(RITUAL_SPELL)
			var golden=engine.content.get_def(source.get("def_id","")).get("golden",false)
			engine.cast(p,spell,target)
			if golden and target in p.board:
				engine.cast(p,spell,target)
	return ""
