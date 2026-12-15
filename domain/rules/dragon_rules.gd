extends RefCounted
"""Dragon (龙) tribe: shop, recruit and combat hooks behind the generic effect vocabulary.

Catalog handler names for this tribe:
  round15 with trigger:
    passive        - keep_combat, keeper, attack_threshold_shield, dragon_extra_battlecry.
    rally          - whelps, breath, spell_health, ravager_splash.
    battlecry / deathrattle / turn_end / combat_start / friendly_attack / tavern_spell_cast /
    battlecry_triggered / activate
  discover_dragon_power (hero power) - Alexstrasza's discover-a-Dragon power.
Trinkets reuse the same handler with trigger in obtain / turn_start / turn_end / card_used /
friendly_attack / battlecry_triggered / combat_start / passive.
"""
const RNG=preload("res://domain/rules/deterministic_rng.gd")
const U=preload("res://domain/rules/undead_rules.gd")
# Generated parts. They stay neutral placeholder tokens in the catalog.
const BREATH="BG36_241t"
const CHROMADRAKES=["BG_CHROMADRAKE_BLUE","BG_CHROMADRAKE_BLACK","BG_CHROMADRAKE_GREEN","BG_CHROMADRAKE_BRONZE","BG_CHROMADRAKE_RED"]
const SPELL_HEALTH_BONUS="spell_health_bonus"

static func supports(d: Dictionary,e: Dictionary) -> bool:
	if e.get("handler","") in ["discover_dragon_power","discover_tribe_dragon"]:return d.get("kind","")=="hero_power" and e.get("trigger","") in ["","passive"]
	if e.get("handler","")!="round15":return false
	if d.get("kind","") not in ["minion","trinket","spell"]:return false
	return str(e.get("trigger","")) in ["passive","rally","battlecry","deathrattle","turn_end","turn_start","combat_start","friendly_attack","tavern_spell_cast","battlecry_triggered","activate","obtain","card_used",""]

static func dragon(engine,c: Dictionary) -> bool:
	return U.tribe(engine,c,"龙")
static func board_dragons(engine,p: Dictionary) -> Array:
	return U.board(engine,p).filter(func(c):return dragon(engine,c) and int(c.get("health",1))>0)
static func specs(engine,c: Dictionary,op: String) -> Array:
	var d=engine.content.get_def(str(c.get("def_id",c.get("id",""))))
	return d.get("effects",[]).filter(func(e):return e.get("handler","")=="round15" and e.get("op","")==op)
static func golden_mult(engine,c: Dictionary) -> int:
	return 2 if engine.content.get_def(str(c.get("def_id",""))).get("golden",false) else 1

# ------------------------------------------------------------------ keepers
static func timewarped_keeper_multiplier(engine,p: Dictionary) -> int:
	var multiplier=0
	for keeper in U.board(engine,p):
		if int(keeper.get("health",1))<=0:continue
		for spec in specs(engine,keeper,"timewarp_keeper"):
			multiplier=maxi(multiplier,int(spec.multiplier))
	return multiplier
# Combat stats of this Dragon are retained after the battle (it or another keeper keeps them).
static func retention_multiplier(engine,p: Dictionary,c: Dictionary) -> int:
	var factor=timewarped_keeper_multiplier(engine,p)
	if not specs(engine,c,"keep_combat").is_empty():factor=maxi(factor,golden_mult(engine,c))
	var board=U.board(engine,p);var index=board.find(c)
	if index<0:return factor
	for slot in [index-1,index+1]:
		if slot<0 or slot>=board.size() or int(board[slot].health)<=0:continue
		for keeper in specs(engine,board[slot],"keeper"):
			factor=maxi(factor,2 if keeper.get("double",false) else 1)
	return factor
# Round end: the open-fire counter fires its breath spells.
static func on_death_round_end(engine,p: Dictionary) -> void:
	if U.is_combat(engine):return
	for c in U.board(engine,p):
		var n=int(c.get("open_fire_count",0))
		if n<=0:continue
		c.erase("open_fire_count")
		for unused in n:engine.cast(p,engine.content.get_def(BREATH),{})
# Undead.local_buff calls this for every combat stat change.
static func combat_buff(engine,p: Dictionary,c: Dictionary,a: int,h: int,permanent: bool=false) -> void:
	if not U.is_combat(engine) or p.get("is_ghost",false) or not dragon(engine,c) or c.get("timewarp_chameleon_form",false):return
	if a<=0 and h<=0:return
	var original=engine.find_index(p.board,int(c.instance_id))
	if original<0:return
	var original_card=p.board[original]
	var factor=retention_multiplier(engine,p,c)
	if permanent:factor=maxi(0,factor-1)
	if factor==0:return
	var kept=original_card.get("kept_combat",{})
	kept["attack"]=int(kept.get("attack",0))+maxi(0,a)*factor
	kept["health"]=int(kept.get("health",0))+maxi(0,h)*factor
	original_card["kept_combat"]=kept

static func retain_combat_keyword(engine,p: Dictionary,c: Dictionary,keyword: String) -> void:
	if p.get("is_ghost",false) or not dragon(engine,c) or c.get("timewarp_chameleon_form",false):return
	if keyword not in engine.R133.WORDS and keyword not in ["STEALTH","POISONOUS","SUPER_WINDFURY"]:return
	if retention_multiplier(engine,p,c)==0:return
	var original=engine.find_index(p.board,int(c.instance_id))
	if original<0:return
	var original_card=p.board[original]
	if keyword in engine.keywords(original_card):return
	var kept=original_card.get("kept_combat",{})
	var words: Array=kept.get("keywords",[])
	if keyword not in words:words.append(keyword)
	kept["keywords"]=words
	original_card["kept_combat"]=kept
# Applied by the combat service after the battle settles.
static func settle_after_combat(engine,p: Dictionary) -> void:
	for c in p.get("board",[]):
		var kept=c.get("kept_combat",{})
		c.erase("kept_combat")
		if kept.is_empty():continue
		if int(kept.get("attack",0))!=0 or int(kept.get("health",0))!=0:
			engine.buff(c,int(kept.get("attack",0)),int(kept.get("health",0)),"permanent","dragon_keeper")
		for keyword in kept.get("keywords",[]):
			if keyword not in engine.keywords(c):engine.add_keyword(c,keyword)

# ------------------------------------------------------------------ combat opening
static func opening(engine,p: Dictionary,side: int) -> Array:
	var queue=[]
	for c in engine.combat_context.boards[side]:
		for order in engine.Triggers.effects(engine,c).size():
			var e=engine.Triggers.effects(engine,c)[order]
			if e.get("handler","")!= "round15" or e.get("trigger","")!="combat_start":continue
			queue.append({"category":3,"side":side,"slot":int(engine.combat_context.boards[side].find(c)),"order":order,"op":"dragon","effect":e,"source":c})
	for item in p.trinkets:
		for order in engine.content.get_def(item.id).effects.size():
			var e=engine.content.get_def(item.id).effects[order]
			if e.get("handler","")!="round15" or e.get("trigger","")!="combat_start":continue
			queue.append({"category":1,"side":side,"slot":int(p.trinkets.find(item)),"order":order,"op":"dragon","effect":e,"source":item})
	return queue
static func dispatch_entry(engine,entry: Dictionary) -> Array:
	var result=opening_entry(engine,entry)
	return result
static func opening_entry(engine,entry: Dictionary) -> Array:
	var e=entry.effect;var c=entry.source;var side=int(entry.side)
	var p=engine.combat_context.players[side];var board=engine.combat_context.boards[side]
	var feedback=[]
	match str(e.get("op","")):
		"value_double":
			var living=board.filter(func(ally):return int(ally.health)>0)
			var candidates=RNG.shuffle(living,engine.state.streams,"combat")
			candidates.sort_custom(func(left,right):return int(left.attack)<int(right.attack))
			for ally in candidates.slice(0,2):
				U.local_buff(engine,ally,int(ally.attack),int(ally.health))
		"rally_all":
			buff_other_dragons(engine,p,c,e)
		"mech_dragons":
			var dragons=board_dragons(engine,p).filter(func(x):return int(x.instance_id)!=int(c.instance_id))
			for unused in int(e.get("amount",1)):
				if dragons.is_empty():break
				var target=dragons.pop_at(RNG.next(engine.state.streams,"combat",dragons.size()))
				U.local_buff(engine,target,int(e.get("attack",0)),int(e.get("health",0)));engine.add_keyword(target,"DIVINE_SHIELD")
			feedback.append({"kind":"combat_start","source":c.instance_id,"op":"mech_dragons"})
		"left_dragon":
			for left in board_dragons(engine,p).slice(0,int(e.get("amount",1))):
				U.local_buff(engine,left,int(e.get("attack",0)),int(e.get("health",0)));engine.add_keyword(left,"WINDFURY")
			feedback.append({"kind":"combat_start","source":c.instance_id,"op":"left_dragon"})
		"cast_spell":
			execute(engine,p,e,c)
		"scaling_rally_all":
			var total=int(c.get("scaling_total",int(e.get("amount",0))))
			for t in board.duplicate():
				if dragon(engine,t) and int(t.get("health",1))>0:U.local_buff(engine,t,total,total)
		"edges_shield":
			if not board.is_empty():
				engine.add_keyword(board[0],"DIVINE_SHIELD")
				var right=board[board.size()-1]
				if int(right.instance_id)!=int(board[0].instance_id):engine.add_keyword(right,"DIVINE_SHIELD")
	return feedback

# ------------------------------------------------------------------ in-combat triggers
static func on_friendly_attack(engine,p: Dictionary,attacker: Dictionary) -> void:
	if not dragon(engine,attacker):return
	for item in p.trinkets:
		for e in engine.content.get_def(item.id).effects:
			if e.get("handler")!="round15" or e.get("trigger","")!="friendly_attack":continue
			if e.get("op","")=="attack_shield" and int(item.get("combat_uses",0))<int(e.limit):
				item["combat_uses"]=int(item.get("combat_uses",0))+1
				engine.add_keyword(attacker,"DIVINE_SHIELD")
	for c in U.board(engine,p).duplicate():
		for e in specs(engine,c,"rally_buff"):
			if int(c.instance_id)!=int(attacker.instance_id):U.local_buff(engine,attacker,int(e.get("attack",0)),int(e.get("health",0)))

# ------------------------------------------------------------------ shop / recruit hooks
static func on_tavern_spell(engine,p: Dictionary) -> void:
	if U.is_combat(engine):return
	for c in U.board(engine,p).duplicate():
		if int(c.get("health",1))<=0:continue
		for e in specs(engine,c,"scaling_rally_all"):
			c["scaling_total"]=int(c.get("scaling_total",e.amount))+int(e.amount)
		for e in specs(engine,c,"shields_attack"):
			for t in U.board(engine,p).duplicate():
				if "DIVINE_SHIELD" in engine.keywords(t):engine.buff(t,int(e.get("attack",0)),int(e.get("health",0)))
static func on_card_used(engine,p: Dictionary,card: Dictionary) -> void:
	if U.is_combat(engine):return
	for item in p.trinkets:
		for e in specs(engine,item,"dragons_buff"):
			var dragons=board_dragons(engine,p)
			if not dragons.is_empty():engine.buff(dragons[RNG.next(engine.state.streams,"effects",dragons.size())],int(e.get("attack",0)),int(e.get("health",0)))
static func on_obtain(engine,p: Dictionary,card: Dictionary) -> void:
	if not dragon(engine,card):return
	for item in p.trinkets:
		if not specs(engine,item,"whelps").is_empty() and int(specs(engine,item,"whelps")[0].get("threshold",0))<=0:
			item["dragon_obtain_progress"]=int(item.get("dragon_obtain_progress",0))+1
			if int(item.dragon_obtain_progress)>=5:
				item.dragon_obtain_progress=0;obtain_whelps(engine,p,2,item)
static func on_battlecry(engine,p: Dictionary) -> void:
	for c in U.board(engine,p):
		if int(c.get("health",1))<=0:continue
		for e in specs(engine,c,"battlecry_dragons"):
			for t in board_dragons(engine,p):U.local_buff(engine,t,int(e.get("attack",0)),int(e.get("health",0)))
	if U.is_combat(engine):return
	for item in p.trinkets.duplicate():
		for e in specs(engine,item,"edges_buff"):
			var board=U.board(engine,p)
			if board.is_empty():continue
			engine.buff(board[0],int(e.get("attack",0)),int(e.get("health",0)))
			if board.size()>1:engine.buff(board[board.size()-1],int(e.get("attack",0)),int(e.get("health",0)))
		for e in specs(engine,item,"whelps"):
			if int(e.get("threshold",0))<=0:continue
			item["battlecry_progress"]=int(item.get("battlecry_progress",0))+1
			if int(item.battlecry_progress)>=int(e.threshold):
				item.battlecry_progress-=int(e.threshold);obtain_whelps(engine,p,int(e.get("amount",1)),item)
# Extra battlecry activations: dragon book (passive) plus the drum trinket's once-per-turn charges.
static func extra_battlecry(engine,p: Dictionary,card: Dictionary) -> int:
	if not dragon(engine,card):return 0
	var extra=0
	for item in p.trinkets:
		if not specs(engine,item,"dragon_extra_battlecry").is_empty():extra+=1
		for e in specs(engine,item,"battlecry_extra"):
			if int(item.get("battlecry_used_round",-1))!=int(engine.state.round):
				item["battlecry_used_round"]=int(engine.state.round);item["battlecry_charges"]=int(e.get("threshold",1))
			if int(item.get("battlecry_charges",0))>0:
				item["battlecry_charges"]=int(item.battlecry_charges)-1
				extra+=int(e.get("amount",1))
	return extra
static func obtain_whelps(engine,p: Dictionary,amount: int,source: Dictionary) -> void:
	for unused in amount:
		var id=CHROMADRAKES[RNG.next(engine.state.streams,"effects",CHROMADRAKES.size())]
		engine.receive_card(p,engine.make_card(id,int(p.id)),source)

static func buff_other_dragons(engine,p: Dictionary,source: Dictionary,e: Dictionary) -> void:
	var amount=int(e.get("amount",1))
	for target in board_dragons(engine,p):
		if int(target.instance_id)!=int(source.instance_id):
			U.local_buff(engine,target,int(e.get("attack",0))*amount,int(e.get("health",0))*amount)

# ------------------------------------------------------------------ hero power (Alexstrasza)
static func hero_availability(engine,p: Dictionary) -> Dictionary:
	var d=engine.power_definition(p)
	if d.is_empty() or not d.get("effects",[]).any(func(e):return e.get("handler","") in ["discover_dragon_power","discover_tribe_dragon"]):return {}
	var cost=int(engine.power_cost(p))
	if engine.power_used(p):return {"available":false,"reason":"POWER_ALREADY_USED","targets":[],"cost":cost,"handler":"alexstrasza"}
	if int(p.tier)<int(d.get("unlock_tier",4)):return {"available":false,"reason":"POWER_LOCKED","targets":[],"cost":cost,"handler":"alexstrasza"}
	if int(p.coins)<cost:return {"available":false,"reason":"NOT_ENOUGH_COINS","targets":[],"cost":cost,"handler":"alexstrasza"}
	if dragon_pool(engine,p,true).is_empty():return {"available":false,"reason":"NO_LEGAL_CANDIDATE","targets":[],"cost":cost,"handler":"alexstrasza"}
	return {"available":true,"reason":"","targets":[],"cost":cost,"handler":"alexstrasza"}
# Any Dragon at or below the player's tier, independent of the match's five enabled tribes.
static func dragon_pool(engine,p: Dictionary,stocked: bool) -> Array:
	var result=[]
	for id in engine.content.definitions:
		var d=engine.content.definitions[id]
		if d.get("kind","")!="minion" or not d.get("implemented",false) or d.get("golden",false):continue
		if not U.tribe(engine,{"def_id":id},"龙") or int(d.get("tier",7))>int(p.tier):continue
		if stocked and int(engine.state.pool.get(id,0))<=0:continue
		result.append(id)
	return result
static func hero_use(engine,p: Dictionary) -> String:
	var q=hero_availability(engine,p)
	if q.is_empty():return "POWER_NOT_IMPLEMENTED"
	if not q.available:return q.reason
	p.coins-=int(q.cost);engine.consume_power(p);engine.Elementals.spent(engine,p,int(q.cost))
	engine.resolve_discovery(p,dragon_pool(engine,p,true),"dragon_power",1,engine.power_definition(p))
	engine.emit("HeroPowerUsed",int(p.id),{"hero":p.hero_id,"power_id":engine.power_definition(p).id});return ""
static func hero_description(engine,p: Dictionary) -> String:
	if hero_availability(engine,p).is_empty():return ""
	return str(engine.power_definition(p).get("text",""))

# ------------------------------------------------------------------ generic effects
static func execute(engine,p: Dictionary,e: Dictionary,target: Dictionary) -> bool:
	if e.get("handler","")!="round15":return false
	var source=engine.effect_source
	match str(e.get("op","")):
		"whelps":obtain_whelps(engine,p,int(e.get("amount",1)),source)
		"rally_all":buff_other_dragons(engine,p,source,e)
		"breath":
			for unused in int(e.get("amount",1)):engine.cast(p,engine.content.get_def(BREATH),{})
		"give":
			for unused in int(e.get("amount",1)):engine.receive_card(p,engine.make_card(str(e.get("id","")),int(p.id)),source)
		"cast_spell":
			var spell=engine.content.get_def(str(e.id)).duplicate(true)
			spell["automatic"]=true
			for unused in int(e.amount):engine.cast(p,spell,{})
		"spell_health":
			var key=str(e.get("key",SPELL_HEALTH_BONUS))
			p[key]=int(p.get(key,0))+int(e.get("amount",1))
			engine.emit("DragonSpellHealthChanged",int(p.id),{"key":key,"total":p[key]})
		"random_spells":
			for unused in int(e.get("amount",1)):
				var pool=engine.Naga.spell_pool(engine,p)
				if pool.is_empty():break
				engine.receive_card(p,engine.make_card(pool[RNG.next(engine.state.streams,"effects",pool.size())],int(p.id)),source)
		"rally_trigger":
			var victim=U.board(engine,p).filter(func(c):return int(c.instance_id)!=int(target.get("instance_id",-1)) and engine.Triggers.can_trigger_rally(engine,c))
			if not victim.is_empty():
				for unused in int(e.get("amount",1)):engine.run_effects(p,victim[0],"rally",{},true,1)
				engine.emit("RallyTriggered",int(p.id),{"instance_id":victim[0].instance_id,"origin":"rally_trigger"})
		"buff_dragons":
			var gain=preload("res://domain/rules/spell_attributes.gd").value(engine.current_spell,{"handler":"round15","op":"buff_dragons","attack":int(e.get("attack",0)),"health":int(e.get("health",0))},p)
			for c in board_dragons(engine,p):engine.buff(c,gain.x,gain.y)
		"breath_buff":
			var gain=preload("res://domain/rules/spell_attributes.gd").value(engine.current_spell,e,p)
			for c in U.board(engine,p).duplicate():
				if int(c.get("health",1))<=0:continue
				var shielded=c.shield if U.is_combat(engine) else "DIVINE_SHIELD" in engine.keywords(c)
				var repeats=1+int(dragon(engine,c))+int(shielded)
				for unused in repeats:
					U.local_buff(engine,c,gain.x,gain.y)
		"left_attack":
			p["left_attack_pending"]=int(p.get("left_attack_pending",0))+1
	return true
static func ravager_splash(engine,p: Dictionary,enemy: Dictionary,attacker: Dictionary,target: Dictionary) -> void:
	for e in specs(engine,attacker,"ravager_splash"):
		var board=U.board(engine,enemy)
		var position=board.find(target)
		if position<0:return
		var neighbors=[]
		for index in [position-1,position+1]:
			if index>=0 and index<board.size() and int(board[index].health)>0:neighbors.append(board[index])
		if int(e.amount)==1 and neighbors.size()==2:
			neighbors=[neighbors[RNG.next(engine.state.streams,"combat",2)]]
		var damage=int(attacker.attack)
		var group=engine.Combat.damage_group(engine)
		engine.emit("RallyTriggered",int(p.id),{"instance_id":attacker.instance_id})
		for victim in [target]+neighbors:
			if int(victim.health)<=0:continue
			var before=int(victim.health)
			engine.Combat.hit(attacker,victim,damage,false,engine)
			engine.Combat.mark_fatal(attacker,victim,group)
			if int(victim.health)<before:
				engine.Pirates.damaged(engine,attacker,damage)
				engine.Demons.damage_fact(engine,attacker,damage)
				engine.Fish.damage_received(engine,enemy,victim,damage)

static func check_attack_threshold_shield(engine,p: Dictionary) -> void:
	if p.is_empty():return
	for c in U.board(engine,p):
		if c.get("attack_shield_done",false) or int(c.get("health",1))<=0:continue
		for e in specs(engine,c,"attack_threshold_shield"):
			var atk: int=int(c.attack) if U.is_combat(engine) and c.has("attack") else engine.stats(c).x
			if atk>=int(e.get("amount",6)):
				c["attack_shield_done"]=true
				engine.add_keyword(c,"DIVINE_SHIELD","permanent")
				if U.is_combat(engine) and not p.get("is_ghost",false):
					var real_p: Dictionary=engine.state.players[int(p.id)]
					var ridx: int=engine.find_index(real_p.board,int(c.instance_id))
					if ridx>=0:
						real_p.board[ridx]["attack_shield_done"]=true
						engine.add_keyword(real_p.board[ridx],"DIVINE_SHIELD","permanent")
				break
