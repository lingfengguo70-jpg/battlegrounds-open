extends RefCounted
"""Mech (机械) tribe: shop, recruit and combat hooks behind the generic effect vocabulary.

Catalog handler names for this tribe:
  magnetic (passive)          - vanilla magnetic minion; MatchEngine owns the drag/attach flow.
  round14 with trigger:
    passive / magnetic        - persistent hooks read by attach() / on_magnetic().
    minion_played             - another Mech was played while this body is on the board.
    summoned                  - this body entered the battlefield.
    tavern_spell_cast         - the controller cast a tavern spell.
    deathrattle / battlecry / turn_end / combat_start / avenge
Trinkets reuse the handler with trigger in obtain / turn_start / turn_end / tavern_spell_cast /
tavern_buy / refresh / combat_start / avenge.
"""
const RNG=preload("res://domain/rules/deterministic_rng.gd")
const U=preload("res://domain/rules/undead_rules.gd")
const ExternalText=preload("res://domain/resources/external_content.gd")
# Generated parts. These stay neutral placeholder tokens in the catalog.
const SATELLITE="BG31_171t"
const REPAIR="BG36_854t"
const VOLUMIZERS=["BG34_170t","BG34_170t2","BG34_170t3"]
const ADDED_DEFINITIONS=["BG34_170","BG34_170_G","BG34_170t","BG34_170t_G","BG34_170t2","BG34_170t2_G","BG34_170t3","BG34_170t3_G"]

static func previous_profile(engine,definitions: Dictionary={}) -> String:
	if definitions.is_empty():definitions=engine.content.definitions
	var excluded={}
	for id in ADDED_DEFINITIONS:
		var fields=ExternalText.schema().definitions[id].fields
		for field in fields:
			if field not in ["name","text"] and int(definitions[id][field])!=int(fields[field].default):return ""
		excluded[id]=true
	return ExternalText.numeric_hash(definitions,excluded)

static func supports(d: Dictionary,e: Dictionary) -> bool:
	if e.get("handler","")=="magnetic":return e.get("trigger","")=="passive" and d.get("kind","") in ["minion","dependency"]
	if e.get("handler","")!="round14":return false
	if d.get("kind","") not in ["minion","trinket","spell","dependency"]:return false
	if e.get("op","")=="prototype_spawn":return d.kind=="minion" and e.get("trigger","")=="combat_space" and e.get("id","") in ["BG_TTN_401","BG_TTN_401_G"]
	return str(e.get("trigger","")) in ["passive","magnetic","minion_played","summoned","spell_cast","tavern_spell_cast","deathrattle","battlecry","turn_end","turn_start","combat_start","avenge","friendly_death","obtain","tavern_buy","minion_bought","refresh"]

static func prototype_one(engine) -> Dictionary:
	var ctx=engine.combat_context
	if ctx.get("opening_in_progress",false):return {}
	for side in 2:
		var p=ctx.players[side];var board=ctx.boards[side]
		if board.size()>=int(ctx.capacities[side]):continue
		for source in board:
			var rows=specs(engine,source,"prototype_spawn")
			if rows.is_empty() or source.get("prototype_spawned",false) or int(source.health)<=0:continue
			source["prototype_spawned"]=true
			var id=str(rows[0].id)
			var child=engine.Combat.unit(engine,engine.make_card(id,int(p.id)))
			board.insert(board.find(source)+1,child)
			for keyword in engine.R133.WORDS:
				if keyword not in source.keywords:continue
				if keyword=="DIVINE_SHIELD" and not source.shield:continue
				if keyword=="VENOMOUS" and not source.venom:continue
				engine.add_keyword(child,keyword)
			U.summoned(engine,p,child)
			engine.emit("MinionSummoned",int(p.id),{"id":id,"instance_id":child.instance_id,"source":source.instance_id,"origin":"prototype_builder"})
			return {"kind":"summon","instance_id":child.instance_id,"def_id":id,"source":source.instance_id,"origin":"prototype_builder"}
		var used: Dictionary=ctx.get_or_add("automaton_portraits_used",{})
		for slot in p.trinkets.size():
			var key=str(side)+":"+str(slot)
			if used.has(key) or specs(engine,p.trinkets[slot],"automaton_portrait").is_empty():continue
			used[key]=true
			var child=engine.Combat.unit(engine,engine.make_card("BG_TTN_401",int(p.id)))
			board.append(child)
			U.summoned(engine,p,child)
			engine.emit("MinionSummoned",int(p.id),{"id":child.def_id,"instance_id":child.instance_id,"origin":"automaton_portrait"})
			return {"kind":"summon","instance_id":child.instance_id,"def_id":child.def_id,"origin":"automaton_portrait"}
	return {}

static func mech(engine,c: Dictionary) -> bool:
	return U.tribe(engine,c,"机械")
static func board_mechs(engine,p: Dictionary) -> Array:
	return U.board(engine,p).filter(func(c):return mech(engine,c) and int(c.get("health",1))>0)
static func specs(engine,c: Dictionary,op: String) -> Array:
	var d=engine.content.get_def(str(c.get("def_id",c.get("id",""))))
	return d.get("effects",[]).filter(func(e):return e.get("handler","")=="round14" and e.get("op","")==op)
static func magnetic(engine,id: String) -> bool:
	return engine.content.get_def(id).effects.any(func(e):return e.get("handler","")=="magnetic")
static func is_golden(engine,c: Dictionary) -> bool:
	return bool(engine.content.get_def(str(c.get("def_id",""))).get("golden",false))
# Satellite summons contributed by this body's own combat-start effect.
static func satellites(engine,c: Dictionary) -> int:
	var n=0
	for e in specs(engine,c,"satellites"):n+=int(e.get("amount",1))
	return n

# ------------------------------------------------------------------ magnetic
# MatchEngine calls this instead of attach_magnetic so Mech modifiers apply.
static func attach(engine,p: Dictionary,target: Dictionary,card: Dictionary) -> void:
	if int(target.get("magnetic_multiply_round",-1))==int(engine.state.round):
		var value=engine.stats(card);var extra=int(target.get("magnetic_multiply_factor",2))-1
		engine.buff(target,value.x*extra,value.y*extra)
		target.erase("magnetic_multiply_round")
	for e in specs(engine,target,"attach_buff"):engine.buff(target,int(e.attack),int(e.health))
	for e in specs(engine,target,"next_magnetic_multiply"):
		target["magnetic_multiply_round"]=int(engine.state.round);target["magnetic_multiply_factor"]=int(e.get("factor",2))
	engine.attach_magnetic(p,target,card)
	engine.emit("MechMagneticApplied",int(p.id),{"target":target.instance_id,"source":card.def_id})
static func multiply_attached_target(engine,target: Dictionary,card: Dictionary) -> void:
	for e in specs(engine,card,"multiply_magnetic_target"):
		var current = Vector2i(int(target.attack),int(target.max_health)) if U.is_combat(engine) and target.has("max_health") else engine.stats(target)
		var gain = current * (int(e.factor) - 1)
		engine.buff(target,gain.x,gain.y)
# This runs at the attachment itself, including effects that attach without a hand play.
static func on_board_magnetized(engine,p: Dictionary) -> void:
	var board=U.board(engine,p).duplicate()
	for source in board:
		if int(source.get("health",1))<=0:continue
		for e in specs(engine,source,"magnetic_board_buff"):
			for ally in board:
				if int(ally.get("health",1))>0:
					engine.buff(ally,int(e.attack),int(e.health),"permanent",str(source.def_id))
# The part receives these bonuses before the attachment applies its effect.
static func magnetic_bonus(engine,p: Dictionary) -> Vector2i:
	var bonus=Vector2i.ZERO
	for interpreter in U.board(engine,p):
		if int(interpreter.get("health",1))<=0:continue
		for e in specs(engine,interpreter,"magnetic_buff"):
			bonus+=Vector2i(int(e.attack),int(e.health))
	return bonus

static func on_magnetic(engine,p: Dictionary,unit: Dictionary) -> void:
	if U.is_combat(engine) or engine.state.phase!="recruit":return
	for item in p.trinkets:
		for e in specs(engine,item,"attach_buff"):
			if int(item.get("attach_round",-1))!=int(engine.state.round):
				item["attach_round"]=int(engine.state.round);item["attach_growth"]=int(item.get("attach_growth",0))+int(e.get("growth",1))
			engine.buff(unit,int(item.attach_growth),int(item.attach_growth))
static func copy_for_beatboxers(engine,p: Dictionary,target: Dictionary,card: Dictionary) -> void:
	for leader in board_mechs(engine,p).duplicate():
		if int(leader.instance_id)==int(target.instance_id):continue
		for spec in specs(engine,leader,"attach_leader"):
			for unused in int(spec.amount):
				engine.attach_magnetic(p,leader,card.duplicate(true),true)
				leader["magnetic_leader_attached"]=int(leader.get("magnetic_leader_attached",0))+1

static func volumizer_used(engine,p: Dictionary,card: Dictionary) -> void:
	var effects=specs(engine,card,"volumizer")
	if effects.is_empty() or card.get("volumizer_used",false):return
	card["volumizer_used"]=true
	for effect in effects:
		p["volumizer_attack"]=int(p.get("volumizer_attack",0))+int(effect.attack)
		p["volumizer_health"]=int(p.get("volumizer_health",0))+int(effect.health)
	engine.reprint_stats(p)
	engine.emit("VolumizerGrowth",int(p.id),{"instance_id":card.instance_id,"attack":int(p.get("volumizer_attack",0)),"health":int(p.get("volumizer_health",0))})

# ------------------------------------------------------------------ combat opening
static func opening(engine,p: Dictionary,side: int) -> Array:
	var queue=[]
	for c in engine.combat_context.boards[side]:
		var effects=engine.Triggers.effects(engine,c)
		for order in effects.size():
			var e=effects[order]
			if e.get("handler")!="round14" or e.get("trigger","")!="combat_start":continue
			queue.append({"category":3,"side":side,"slot":int(engine.combat_context.boards[side].find(c)),"order":order,"op":"mech","effect":e,"source":c})
	for item in p.trinkets:
		var effects=engine.content.get_def(item.id).effects
		for order in effects.size():
			var e=effects[order]
			if e.get("handler")!="round14" or e.get("trigger","")!="combat_start":continue
			queue.append({"category":1,"side":side,"slot":int(p.trinkets.find(item)),"order":order,"op":"mech","effect":e,"source":item})
	return queue
# The shared dispatcher re-sorts the combined queue by category/side/slot/order and then calls
# a single entry's op; the entry itself is the source of truth for which hook to run.
static func dispatch_entry(engine,entry: Dictionary) -> Array:
	var p=engine.combat_context.players[int(entry.get("side",0))]
	var side=int(entry.get("side",0))
	var result=opening_entry(engine,p,entry)
	var board=engine.combat_context.boards[side]
	if entry.get("source") not in board and not engine.combat_context.players[side].trinkets.has(entry.get("source")):result=[]
	return result
static func opening_entry(engine,p: Dictionary,entry: Dictionary) -> Array:
	var e=entry.effect;var c=entry.source;var side=int(entry.side)
	var board=engine.combat_context.boards[side]
	var golden=2 if is_golden(engine,c) else 1
	var feedback=[]
	match str(e.get("op","")):
		"value_double":
			var pool=board.filter(func(x):return not x.get("value_doubled",false) and int(x.get("health",1))>0)
			if not pool.is_empty():
				var chosen=pool[0]
				for x in pool:
					if int(x.get("attack",0))<int(chosen.get("attack",0)):chosen=x
				U.local_buff(engine,chosen,int(chosen.attack),int(chosen.max_health));chosen["value_doubled"]=true
		"death_gift":
			for t in board.filter(func(x):return mech(engine,x) and int(x.get("health",1))>0):
				t["kept_death_gift"]=int(t.get("kept_death_gift",0))+1
		"magnetic_mechs":
			for target in board.filter(func(x):return mech(engine,x) and int(x.get("health",1))>0):
				for unused in int(e.get("amount",1))*golden:engine.attach_magnetic(p,target,engine.make_card("BG32_172",int(p.id)))
		"satellites":
			summon_satellites(engine,p,c,satellites(engine,c)*golden)
		"absorb_adjacent_stats","shield_adjacent":
			engine.effect(p,e,c,c)
	return feedback

# ------------------------------------------------------------------ in-combat triggers
static func on_summoned(engine,p: Dictionary,c: Dictionary) -> void:
	if not mech(engine,c):return
	for ally in U.board(engine,p):
		if int(ally.instance_id)==int(c.instance_id) or int(ally.health)<=0:continue
		for e in specs(engine,ally,"summon_shield"):
			U.local_buff(engine,ally,4 if is_golden(engine,ally) else 2,0)
			engine.add_keyword(ally,"DIVINE_SHIELD")
static func on_death(engine,p: Dictionary,dead: Dictionary) -> void:
	if int(dead.get("kept_death_gift",0))<=0:return
	for ally in U.board(engine,p):
		if int(ally.instance_id)==int(dead.instance_id) or int(ally.get("health",1))<=0:continue
		U.local_buff(engine,ally,int(dead.kept_death_gift),int(dead.kept_death_gift),true)

# ------------------------------------------------------------------ shop / recruit hooks
static func summon_satellites(engine,p: Dictionary,source: Dictionary,amount: int) -> void:
	var part="BG31_171t"
	for unused in amount:
		var board=U.board(engine,p)
		if not U.summon_space(engine,p,{"def_id":part}):continue
		var token=engine.make_card(part,int(p.id))
		if U.is_combat(engine):
			var unit=engine.Combat.unit(engine,token);board.append(unit)
			U.summoned(engine,p,unit)
		else:
			board.append(token);U.summon_stats(engine,p,token);engine.Naga.recruit_entered(engine,p,token)
		engine.emit("MinionSummoned",int(p.id),{"instance_id":token.instance_id,"id":part,"origin":"mech_satellite"})
static func repair(engine,p: Dictionary,target: Dictionary,times: int=1) -> void:
	for unused in times:engine.cast(p,engine.content.get_def(REPAIR),target)
static func random_spell(engine,p: Dictionary,amount: int,source: Dictionary,min_cost: int=0) -> void:
	var pool=engine.Naga.spell_pool(engine,p).filter(func(id):return int(engine.content.get_def(id).get("cost",0))>=min_cost)
	for unused in amount:
		if pool.is_empty():break
		engine.receive_card(p,engine.make_card(pool[RNG.next(engine.state.streams,"effects",pool.size())],int(p.id)),source)
static func random_cards(engine,p: Dictionary,e: Dictionary,source: Dictionary={}) -> void:
	var selector={"tribe":str(e.tribe)} if e.has("tribe") else {}
	var pool=engine.generation_candidates(p,selector,source).filter(func(id):return not e.get("magnetic",false) or magnetic(engine,id))
	for unused in int(e.get("amount",1)):
		if pool.is_empty():break
		engine.receive_card(p,engine.make_card(pool[RNG.next(engine.state.streams,"effects",pool.size())],int(p.id)),source)
static func on_turn_end(engine,p: Dictionary) -> void:
	if U.is_combat(engine):return
	for item in p.trinkets:
		for e in specs(engine,item,"accordion_attach"):
			var mechs=board_mechs(engine,p)
			if mechs.is_empty():continue
			for unused in int(e.get("amount",1)):
				for target in [mechs[0],mechs[mechs.size()-1]]:
					engine.attach_magnetic(p,target,engine.make_card("BG26_147",int(p.id)))
static func on_spell_cast(engine,p: Dictionary,target: Dictionary) -> void:
	if target.is_empty() or engine.find_index(U.board(engine,p),int(target.get("instance_id",-1)))<0 or not mech(engine,target):return
	for c in U.board(engine,p).duplicate():
		if int(c.get("health",1))<=0:continue
		for e in specs(engine,c,"spell_attach"):
			for unused in int(e.get("repeat",1)):
				var part=engine.make_card("BG31_171t",int(p.id))
				part["base_override"]={"attack":5,"health":5}
				engine.printed_stats(part)
				engine.attach_magnetic(p,target,part)
static func on_minion_played(engine,p: Dictionary,card: Dictionary,host: Dictionary={}) -> void:
	if not mech(engine,card):return
	var target=card if host.is_empty() else host
	if host.is_empty():volumizer_used(engine,p,card)
	for c in U.board(engine,p).duplicate():
		if int(c.get("instance_id",-1))==int(card.get("instance_id",-2)):continue
		if host.is_empty():
			for e in specs(engine,c,"magnetic_buff"):
				engine.buff(card,int(e.get("attack",0)),int(e.get("health",0)))
		for e in specs(engine,c,"satellites"):
			if not e.get("repeat",false):continue
			c["satellite_growth_count"]=int(c.get("satellite_growth_count",0))+1
			var size=(1+int(c.get("satellite_growth_count",0)))*(2 if is_golden(engine,c) else 1)
			for unused in int(e.get("amount",1)):
				var part=engine.make_card("BG31_171t",int(p.id))
				part["base_override"]={"attack":size,"health":size}
				engine.printed_stats(part)
				engine.attach_magnetic(p,target,part)

# ------------------------------------------------------------------ avenge
static func avenge_mech(engine,p: Dictionary) -> void:
	if not U.is_combat(engine):return
	for c in U.board(engine,p).duplicate():
		for e in specs(engine,c,"avenge_mech"):
			c["avenge_round14"]=int(c.get("avenge_round14",0))+1
			if int(c.avenge_round14)>=int(e.get("threshold",3)):
				c.avenge_round14=0
				engine.emit("AvengeTriggered",int(p.id),{"source":c.instance_id,"handler":"avenge_mech"})
				random_cards(engine,p,{"magnetic":true,"amount":int(e.get("amount",1))},c)
	for item in p.trinkets:
		for e in specs(engine,item,"avenge_mech"):
			item["avenge_round14"]=int(item.get("avenge_round14",0))+1
			if int(item.avenge_round14)>=int(e.get("threshold",3)):
				item.avenge_round14=0
				engine.emit("AvengeTriggered",int(p.id),{"source":item.id,"handler":"avenge_mech"})
				random_cards(engine,p,{"magnetic":true,"amount":int(e.get("amount",1))},item)

# ------------------------------------------------------------------ generic effects
static func execute(engine,p: Dictionary,e: Dictionary,target: Dictionary) -> bool:
	if e.get("handler","")!="round14":return false
	var source=engine.effect_source
	match str(e.get("op","")):
		"random_volumizer":
			for unused in int(e.get("amount",1)):
				var id=VOLUMIZERS[RNG.next(engine.state.streams,"effects",VOLUMIZERS.size())]
				engine.receive_card(p,engine.make_card(id,int(p.id)),source)
		"random_magnetic":random_cards(engine,p,{"magnetic":true,"amount":int(e.get("amount",1))},source)
		"give":
			for unused in int(e.get("amount",1)):engine.receive_card(p,engine.make_card(str(e.get("id","")),int(p.id)),source)
		"discover_magnetic":
			var host=engine.effect_target
			if host.is_empty():return true
			var origin=source.duplicate(true)
			origin["magnetic_discovery_target"]=int(host.instance_id)
			var pool=engine.discovery_candidates(p,{"tribe":"机械"},source)
			engine.resolve_discovery(p,pool,"mech_magnetic",int(e.get("amount",1)),origin,false,-1,true)
		"repair_mech":
			var mechs=board_mechs(engine,p)
			if not mechs.is_empty():repair(engine,p,mechs[0],int(e.get("amount",1)))
		"cast_adjacent_mechs":
			var spell=engine.content.get_def(str(e.id)).duplicate(true)
			spell["automatic"]=true
			for ally in engine.Quilboar.neighbors(engine,p,source):
				if not mech(engine,ally):continue
				for unused in int(e.amount):engine.cast(p,spell,ally)
		"absorb_adjacent_stats":
			var gain=Vector2i.ZERO
			for ally in engine.Quilboar.neighbors(engine,p,source):
				gain+=Vector2i(int(ally.attack),int(ally.max_health))
			gain*=int(e.amount)
			if gain!=Vector2i.ZERO:U.local_buff(engine,source,gain.x,gain.y)
		"shield_adjacent":
			for ally in engine.Quilboar.neighbors(engine,p,source):
				if ally.shield:
					ally["shield_budget"]=maxi(1,int(ally.get("shield_budget",1)))+int(e.amount)
				else:engine.add_keyword(ally,"DIVINE_SHIELD")
		"random_spell":
			if e.get("trigger","")!="minion_bought" or mech(engine,target):
				random_spell(engine,p,int(e.get("amount",1)),source,int(e.get("min_cost",0)))
		"mech_death_reward":
			var count=int(source.get("death_progress",source.get("avenge_round14",0)))+1
			source["death_progress"]=count%int(e.threshold)
			if count>=int(e.threshold):random_cards(engine,p,{"tribe":"机械","amount":int(e.amount)},source)
		"satellite_card":
			var card=engine.make_card(SATELLITE,int(p.id))
			var size=int(e.get("base_stats",6))*(1+engine.tavern_spells_this_round(p))
			card["base_override"]={"attack":size,"health":size}
			engine.printed_stats(card)
			engine.receive_card(p,card,source)
		"magnetic_shop":
			if p.shop.any(func(c):return c.get("magnetic_shop_offer",false)):return true
			var offer=engine.Demons.draw_minion(engine,p,"机械",true)
			if not offer.is_empty():
				offer["magnetic_shop_offer"]=true
				p.shop.append(offer)
				engine.emit("MagneticShopGuaranteed",int(p.id),{"instance_id":offer.instance_id})
	return true
# Persistent (derived) stats: magnetic attachments fuel the Dr. Boom monster; deathrattles fuel the sky golem.
static func derived(d: Dictionary,p: Dictionary) -> Vector2i:
	var value=Vector2i.ZERO
	for e in d.effects:
		if e.get("handler","")!="round14":continue
		if e.get("op","")=="volumizer":value+=Vector2i(int(p.get("volumizer_attack",0)),int(p.get("volumizer_health",0)))
		if e.get("op","")=="global_counter":value+=Vector2i(int(e.attack),int(e.health))*int(p.get("mech_magnetized",0))
		if e.get("op","")=="death_counter":value+=Vector2i(int(e.attack),int(e.health))*int(p.get("deathrattle_count",0))
	return value
