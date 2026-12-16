extends RefCounted
const RNG=preload("res://domain/rules/deterministic_rng.gd")
const Attributes=preload("res://domain/rules/spell_attributes.gd")

const HANDLERS={
	"knight_counter":["derived"],"combat_buff":["deathrattle"],"combat_reborn":["deathrattle"],
	"magnetic":["passive"],"destroy_copy":["battlecry"],"destroy_discover":["battlecry"],
	"plague_attack":["deathrattle"],"activate_destroy":["activate"],"banshee":["reborn"],
	"avenge_generate":["avenge"],"summon_tracked":["deathrattle"],"phantom":["reborn"],
	"spell_bonus":["deathrattle"],"avenge_give":["avenge"],"menagerie":["","deathrattle","rally"],
	"cast_tea":["targeted_spell"],"slaughter":[""],"discover_marked":[""],"destroy_generate":[""],
	"knight_reborn":["combat_start"],"heart":["friendly_death"],"discover_filtered":["obtain"],
	"first_deathrattle":["combat_start"],"summon_shield":["summoned"],"destroy_coins":["recruit_destroy"],
	"avenge_spell":["avenge"],"soul_jar":["combat_start"],"plague_copy":["recruit_destroy"],
	"knight_portrait":["friendly_death"],"reborn_copy":["reborn"],
	"summon_undead_stats":["summoned"],"summon_overflow_stats":["summoned"]}
static func supports(d: Dictionary,e: Dictionary) -> bool:
	return d.kind in ["minion","spell","trinket"] and HANDLERS.has(e.get("handler","")) and e.get("trigger","") in HANDLERS[e.handler]
static func tribe(engine,c: Dictionary,t: String) -> bool:
	var types=engine.card_types(c)
	return t in types or "全部种族" in types
static func board(engine,p: Dictionary) -> Array:
	return engine.combat_context.boards[int(engine.combat_context.players.find(p))] if not engine.combat_context.is_empty() and p in engine.combat_context.players else p.board
static func board_player(engine,pid: int) -> Dictionary:
	# Indexed access only: iterating combat players yields untyped Dictionaries
	# whose get/has must not be relied on.
	var players: Array = engine.combat_context.get("players",[])
	for index in players.size():
		if int(players[index].get("id",-1))==pid: return players[index]
	return engine.state.players[pid]
static func is_combat(engine) -> bool:
	return not engine.combat_context.is_empty()
static func add_global(engine,p: Dictionary,amount: int,health: int=0) -> void:
	p.undead_attack+=amount
	p["undead_health"]=int(p.get("undead_health",0))+health
	if is_combat(engine):
		for c in board(engine,p):
			if tribe(engine,c,"亡灵"):
				c.attack+=amount; c.health+=health; c.max_health+=health
				c["derived_attack"]=int(c.get("derived_attack",c.attack-amount))+amount
				c["derived_health"]=int(c.get("derived_health",c.max_health-health))+health
				engine.R135.stat_gain(engine,c,amount,health)
				if int(c.health)>0:engine.Buddies.on_stats_gained(engine,p,c,amount,health,"permanent",false)
	engine.emit("UndeadAttackChanged",int(p.id),{"amount":amount,"health":health,"total":p.undead_attack,"total_health":p.undead_health})
static func local_buff(engine,c: Dictionary,a: int,h: int,permanent: bool=false,tentacle: bool=true) -> void:
	if engine.Beasts.immune(engine,c):return
	if is_combat(engine) and c.has("max_health"):
		var retained=engine.Gifts.count(engine,c,28)
		if retained>0:
			a*=1+retained;h*=1+retained;permanent=true
		c.attack+=a; c.health+=h; c.max_health+=h
		engine.Dragons.combat_buff(engine,board_player(engine,int(c.owner)),c,a,h,permanent)
		if permanent and not c.get("timewarp_chameleon_form",false):
			var p=engine.state.players[int(c.owner)]
			var index=engine.find_index(p.board,int(c.instance_id))
			if index>=0 and not board_player(engine,int(c.owner)).get("is_ghost",false): engine.buff(p.board[index],a,h,"permanent","effect",false)
		engine.R135.stat_gain(engine,c,a,h)
		engine.R13Items.amalgam_gain(engine,c,a,h,true)
		engine.emit("CombatStatsChanged",int(c.owner),{"instance_id":c.instance_id,"attack":a,"health":h})
		engine.Buddies.on_stats_gained(engine,board_player(engine,int(c.owner)),c,a,h,"permanent",false,tentacle)
	else: engine.buff(c,a,h)
static func copy_base(engine,p: Dictionary,c: Dictionary,source: Dictionary={}) -> void:
	engine.receive_card(p,engine.R132.original(engine,p,c),source)
static func discover(engine,p: Dictionary,e: Dictionary,marked: bool=false,source: Dictionary={}) -> void:
	var pool=engine.discovery_candidates(p,e,source)
	if e.get("deathrattle",false): pool=pool.filter(func(id):return engine.content.get_def(id).effects.any(func(x):return x.get("trigger","")=="deathrattle"))
	engine.resolve_discovery(p,pool,"undead",int(e.get("amount",1)),source,marked)
static func random_cards(engine,p: Dictionary,e: Dictionary,source: Dictionary={}) -> void:
	var pool=engine.generation_candidates(p,e,source if not source.is_empty() else engine.effect_source)
	for unused in int(e.get("amount",1)):
		if pool.is_empty(): break
		var c=engine.make_card(pool[RNG.next(engine.state.streams,"effects",pool.size())],int(p.id))
		var result=engine.receive_card(p,c,source)
		if result!="burned" and not source.is_empty() and e.get("handler","")=="avenge_generate":
			if not source.has("tracked_rewards"): source["tracked_rewards"]=[]
			source.tracked_rewards.append(int(c.instance_id))
static func different_family(engine,source: Dictionary,target: Dictionary) -> bool:
	if source.is_empty() or target.is_empty(): return false
	var a=engine.content.get_def(source.def_id); var b=engine.content.get_def(target.def_id)
	return str(a.get("base_id",source.def_id))!=str(b.get("base_id",target.def_id))
static func valid_different_victim(engine,p: Dictionary,victim: Dictionary,source: Dictionary) -> bool:
	return valid_victim(engine,p,victim,source) and different_family(engine,source,victim)
static func valid_victim(engine,p: Dictionary,victim: Dictionary,source: Dictionary={}) -> bool:
	return not victim.is_empty() and int(victim.get("health",1))>0 and engine.find_index(board(engine,p),int(victim.instance_id))>=0 and tribe(engine,victim,"亡灵") and int(victim.instance_id)!=int(source.get("instance_id",-1))
static func recruit_destroy(engine,p: Dictionary,victim: Dictionary) -> bool:
	var index=engine.find_index(p.board,int(victim.get("instance_id",-1)))
	if index<0: return false
	if engine.Continuation.request(engine,p,victim,"destroy",{"kind":"recruit_destroy","instance_id":victim.instance_id}):return false
	var adjacent=engine.Triggers.adjacent_instances(p.board,index)
	var dead=p.board.pop_at(index)
	engine.emit("MinionDestroyed",int(p.id),{"instance_id":dead.instance_id,"id":dead.def_id,"phase":"recruit"})
	engine.Creation.after_death(engine,[p],dead)
	engine.Kwnum.on_friendly_death(engine,p,dead)
	death(engine,p,dead)
	var death_specs=engine.Triggers.expanded(engine,p,dead,"deathrattle")
	var creation_offset=0
	for e in death_specs:
		if e.get("trigger","")!="deathrattle": continue
		engine.emit("DeathrattleTriggered",int(p.id),{"instance_id":dead.instance_id,"phase":"recruit"})
		if e.handler=="summon":
			for unused in int(e.amount):
				if not summon_space(engine,p,{"def_id":e.id}):continue
				var child=engine.make_card(e.id,int(p.id));p.board.insert(mini(index,p.board.size()),child)
				summon_stats(engine,p,child)
				engine.automaton_summoned(p,child)
				engine.Naga.recruit_entered(engine,p,child)
		elif e.get("handler","")=="gift_deathrattle" or e.get("op","") in ["beetle_growth","tentacles","tentacles_with_attack","discard_to_summon","summon_skeletons_with_overflow","summon_and_get_pirates","random_deathrattle_summon","summon_and_get_creations","summon_tokens","graverobber_summon","eggs_battlecry"]:
			var spec=e.duplicate(true);spec["summon_index"]=index
			var creation_summon=e.handler==engine.Creation.HANDLER
			var before=p.board.size()
			if creation_summon:spec.summon_index+=creation_offset
			engine.effect(p,spec,dead)
			if creation_summon:creation_offset+=maxi(0,p.board.size()-before)
		elif e.get("op","")=="adjacent_deathrattles":
			var spec=e.duplicate(true);spec["adjacent_instances"]=adjacent
			engine.effect(p,spec,dead)
		else: engine.effect(p,e,dead)
		if e.get("handler","")!="gift_deathrattle":preload("res://domain/rules/timewarp_minion_effects.gd").on_deathrattle_resolved(engine,p)
	if "REBORN" in engine.keywords(dead) and summon_space(engine,p,dead):
		var child=engine.recruit_reborn(dead)
		p.board.insert(mini(index+creation_offset,p.board.size()),child)
		summon_stats(engine,p,child)
		engine.automaton_summoned(p,child)
		engine.Naga.recruit_entered(engine,p,child)
		engine.emit("RebornResolved",int(p.id),{"instance_id":child.instance_id,"phase":"recruit"})
		reborn_event(engine,p,child)
	engine.return_pool(dead)
	for item in p.trinkets:
		for e in engine.content.get_def(item.id).effects:
			if e.get("trigger","")=="recruit_destroy":
				if e.handler=="destroy_coins": engine.gain_coins(p,int(e.amount))
				elif e.handler=="plague_copy" and engine.content.get_def(dead.def_id).get("base_id","")=="BG34_690": copy_base(engine,p,dead,item)
	return true
static func death(engine,p: Dictionary,dead: Dictionary) -> void:
	engine.Combat132.mechgyver_death(engine,p)
	engine.Beasts.death(engine,p,dead)
	engine.Quilboar.dead(engine,p,dead)
	engine.Buddies.on_friendly_death(engine,p,dead)
	engine.emit("FriendlyDeathCounted",int(p.id),{"instance_id":dead.instance_id,"id":dead.def_id,"types":engine.card_types(dead),"deathrattle":engine.Triggers.has_deathrattle(engine,dead),"phase":"combat" if is_combat(engine) else "recruit"})
	if engine.content.get_def(dead.def_id).get("base_id","")=="BG25_008":
		p["knight_deaths"]=int(p.get("knight_deaths",0))+1
		update_knights(engine,p,4,2,true)
	for item in p.trinkets:
		for e in engine.content.get_def(item.id).effects:
			if e.get("handler","")=="round14" and e.get("op","")=="mech_death_reward":engine.effect(p,e,{},item)
			if e.handler=="heart":
				item["death_progress"]=int(item.get("death_progress",0))+1
				if int(item.death_progress)>=int(e.threshold):
					item.death_progress=0; random_cards(engine,p,e,item)
				engine.emit("TrinketProgress",int(p.id),{"id":item.id,"remaining":int(e.threshold)-int(item.death_progress)})
			if e.handler=="knight_portrait" and tribe(engine,dead,"亡灵"):
				p["knight_extra_attack"]=int(p.get("knight_extra_attack",0))+int(e.attack)
				p["knight_extra_health"]=int(p.get("knight_extra_health",0))+int(e.health)
				update_knights(engine,p,int(e.attack),int(e.health),false)
	if not is_combat(engine): return
	for c in board(engine,p).duplicate():
		for e in engine.Triggers.effects(engine,c):
			if e.get("trigger","")=="avenge": avenge(engine,p,c,e)
	engine.Mechs.on_death(engine,p,dead)
	engine.Mechs.avenge_mech(engine,p)
	for item in p.trinkets:
		for e in engine.content.get_def(item.id).effects:
			if e.get("trigger","")=="avenge": avenge(engine,p,item,e)
static func update_knights(engine,p: Dictionary,a: int,h: int,scaled: bool) -> void:
	if not is_combat(engine): return
	for c in board(engine,p):
		var d=engine.content.get_def(c.def_id)
		if d.get("base_id","")=="BG25_008":
			var multiplier=2 if scaled and d.golden else 1
			local_buff(engine,c,a*multiplier,h*multiplier)
			c["derived_attack"]=int(c.get("derived_attack",c.attack-a*multiplier))+a*multiplier
			c["derived_health"]=int(c.get("derived_health",c.max_health-h*multiplier))+h*multiplier
static func avenge(engine,p: Dictionary,source: Dictionary,e: Dictionary) -> void:
	if e.handler==engine.Creation.HANDLER:
		engine.Creation.avenge(engine,p,source,e)
		return
	# These handlers own their counters and run from the combat death hook.
	if e.handler in ["round_abn","round14","round16"]:return
	var key="avenge_"+str(e.handler)
	source[key]=int(source.get(key,0))+1
	if int(source[key])>=int(e.threshold):
		source[key]=0
		engine.emit("AvengeTriggered",int(p.id),{"source":source.get("instance_id",source.get("id","")),"handler":e.handler})
		if e.handler=="avenge_generate": random_cards(engine,p,e,source)
		elif e.handler=="avenge_give":
			for unused in int(e.amount): engine.receive_card(p,engine.make_card(e.id,int(p.id)),source)
		elif e.handler=="avenge_spell": spell_bonus(engine,p,int(e.attack),int(e.health))
		elif e.handler in ["round7","round8","round9","round12","coin_cap","timewarp_minion","s15_starcraft"]:engine.effect(p,e,source,source)
static func spell_bonus(engine,p: Dictionary,a: int,h: int) -> void:
	p["spell_bonus_attack"]=int(p.get("spell_bonus_attack",0))+a
	p["spell_bonus_health"]=int(p.get("spell_bonus_health",0))+h
	engine.emit("TavernSpellBonusChanged",int(p.id),{"attack":a,"health":h})
static func reborn_event(engine,p: Dictionary,child: Dictionary) -> void:
	for c in board(engine,p).duplicate():
		engine.Buddies.on_reborn(engine,p,child,c)
		for e in engine.Triggers.effects(engine,c):
			if e.get("trigger", "")=="reborn" and e.handler==engine.Creation.HANDLER:engine.effect(p,e,c)
			if e.handler=="banshee":
				local_buff(engine,c,int(e.attack),int(e.health))
				engine.add_keyword(c,"DIVINE_SHIELD")
			elif e.handler=="phantom":
				var a=int(child.get("attack",engine.stats(child).x))*int(e.amount)
				for target in reversed_board(engine,p):
					if tribe(engine,target,"亡灵"): local_buff(engine,target,a,a); break
	if not is_combat(engine): return
	for item in p.trinkets:
		for e in engine.content.get_def(item.id).effects:
			if e.handler=="reborn_copy" and int(item.get("combat_uses",0))<int(e.limit):
				item["combat_uses"]=int(item.get("combat_uses",0))+1; copy_base(engine,p,child,item)
static func reversed_board(engine,p: Dictionary) -> Array:
	var result=board(engine,p).duplicate(); result.reverse(); return result
# Capacity gates call this for each actual summon attempt, including blocked tokens.
static func summon_space(engine,p: Dictionary,card: Dictionary) -> bool:
	var live=board(engine,p)
	var capacity=int(engine.combat_context.capacities[engine.combat_context.players.find(p)]) if is_combat(engine) else engine.capacity(live)
	if live.size()<capacity:return true
	engine.R16.on_summon_excess(engine,p,card)
	summon_stats(engine,p,card,true)
	engine.emit("SummonUnavailable",int(p.id),{"id":card.def_id,"reason":"BOARD_FULL"})
	if is_combat(engine):
		var counts=engine.combat_context.get_or_add("overflow_counts",{})
		var owner=str(p.id)
		counts[owner]=int(counts.get(owner,0))+1
	return false

static func summon_stats(engine,p: Dictionary,card: Dictionary,overflow: bool=false) -> void:
	if not overflow:
		engine.Aberrations.on_summoned(engine,p,card)
		engine.Creation.after_summon(engine,p,card)
		preload("res://domain/rules/timewarp_minion_effects.gd").on_beast_summoned(engine,p,card)
		engine.Buddies.on_summoned(engine,p,card)
		# Recruit summons and Reborn do not all pass through Beasts.summoned.
		if not is_combat(engine) and engine.Beasts.beast(engine,card):
			engine.Beasts.anklet_growth(engine,p)
	var undead_summon=tribe(engine,card,"亡灵")
	if not overflow and not undead_summon:return
	var combat=is_combat(engine)
	var live=board(engine,p).filter(func(unit):return not combat or int(unit.health)>0)
	for listener in live:
		for effect in engine.content.get_def(listener.def_id).effects:
			if effect.handler=="summon_undead_stats" and undead_summon and int(listener.instance_id)!=int(card.get("instance_id",-1)):
				var gain=int(effect.overflow if overflow else effect.amount)
				local_buff(engine,listener,gain,gain,true)
			if effect.handler=="summon_overflow_stats" and overflow:
				var gain=int(effect.amount)
				for unit in live:
					local_buff(engine,unit,gain,gain,true)

static func summoned(engine,p: Dictionary,c: Dictionary) -> void:
	engine.Creation.refresh_board_auras(engine,p)
	summon_stats(engine,p,c)
	if not p.get("is_ghost",false):p["summoned_in_last_combat"]=true
	engine.automaton_summoned(p,c)
	engine.R13.summoned(engine,p,c)
	engine.Mechs.on_summoned(engine,p,c)
	engine.Beasts.summoned(engine,p,c)
	engine.Kwnum.assign_from_definition(engine,p,c)
	engine.Kwnum.on_board_full(engine,p)
	preload("res://domain/rules/timewarp_minion_effects.gd").on_combat_summoned(engine,p,c)
	for item in p.trinkets:
		for e in engine.content.get_def(item.id).effects:
			if e.handler=="summon_shield" and int(item.get("combat_uses",0))<int(e.limit):
				item["combat_uses"]=int(item.get("combat_uses",0))+1
				engine.add_keyword(c,"DIVINE_SHIELD")
static func assign_type(index: int,candidates: Array,types: Array,matched: Dictionary,seen: Dictionary) -> bool:
	for t in types[index]:
		if seen.has(t): continue
		seen[t]=true
		if not matched.has(t) or assign_type(int(matched[t]),candidates,types,matched,seen):
			matched[t]=index; return true
	return false
static func menagerie_targets(engine,p: Dictionary,living_only: bool=false,stream: String="effects",excluded_base: String="") -> Array:
	var cards=board(engine,p)
	if living_only:cards=cards.filter(func(card):return int(card.health)>0)
	if not excluded_base.is_empty():cards=cards.filter(func(card):return engine.content.get_def(card.def_id).get("base_id",card.def_id)!=excluded_base)
	var candidates=RNG.shuffle(cards,engine.state.streams,stream)
	var types=[]; var matched={}; var result=[]
	for c in candidates:
		var card_types=engine.card_types(c).duplicate()
		types.append(engine.state.enabled_tribes.duplicate() if "全部种族" in card_types else card_types)
	for i in candidates.size(): assign_type(i,candidates,types,matched,{})
	for i in matched.values():
		if candidates[int(i)] not in result: result.append(candidates[int(i)])
	return result
static func execute(engine,p: Dictionary,e: Dictionary,target: Dictionary) -> bool:
	if not HANDLERS.has(e.get("handler","")): return false
	match str(e.handler):
		"plague_attack": add_global(engine,p,int(e.amount)*(1 if is_combat(engine) else 2))
		"spell_bonus": spell_bonus(engine,p,int(e.attack),int(e.health))
		"combat_buff","combat_reborn":
			var candidates=board(engine,p).filter(func(c):return tribe(engine,c,e.tribe) and int(c.instance_id)!=int(target.get("instance_id",-1)) and (e.handler!="combat_reborn" or (different_family(engine,target,c) and "REBORN" not in c.get("keywords",engine.keywords(c)))))
			candidates=RNG.shuffle(candidates,engine.state.streams,"effects")
			for c in candidates.slice(0,int(e.amount)):
				if e.handler=="combat_buff": local_buff(engine,c,int(e.attack),int(e.health))
				else: engine.add_keyword(c,"REBORN")
		"discover_marked","discover_filtered": discover(engine,p,e,e.handler=="discover_marked",engine.effect_source)
		"destroy_copy","destroy_discover":
			var victim=engine.effect_target
			if not valid_victim(engine,p,victim,target):return true
			if is_combat(engine):victim.health=0
			elif not recruit_destroy(engine,p,victim):return true
			if e.handler=="destroy_copy":
				for unused in int(e.amount): copy_base(engine,p,victim,target)
			else: discover(engine,p,e,false,target)
		"slaughter","destroy_generate":
			
			if e.handler=="slaughter":
				
				var value=Attributes.value(engine.current_spell,e,p)
				if valid_victim(engine,p,target) and recruit_destroy(engine,p,target): add_global(engine,p,value.x,value.y)
			else:
				if valid_victim(engine,p,target): recruit_destroy(engine,p,target)
				if engine.cast_destroy_succeeded: random_cards(engine,p,e)
		"menagerie":
			for unused in int(e.get("amount",1)):
				for c in menagerie_targets(engine,p):
					var value=Attributes.value(engine.current_spell,e,p)
					local_buff(engine,c,value.x,value.y,bool(e.get("permanent",false)))
		"cast_tea":
			var tea=engine.content.get_def("BG28_888").duplicate(true)
			tea["automatic"]=true
			tea["counts_player_cast"]=false
			for unused in int(e.amount):engine.cast(p,tea,{})
		"summon_tracked": pass 
		_: pass 
	return true
