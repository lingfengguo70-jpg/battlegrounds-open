extends RefCounted
"""Aberration (畸变怪) tribe: discard engine plus Deity-facing stat hooks.

Catalog handler name "round_abn" with trigger:
  in_hand     - this body in hand reacts after you discard a card.
  discard     - board body reacts each time you discard a card.
  stationary  - board bodies grow whenever any card is added to your hand.
  selling     - when you sell this body.
  counter     - passive counters (e.g. spell casts) that grow this body.
  summoned    - reacts when another Aberration is played/summoned.
  rally       - reacts when this body attacks.
  deathrattle / passive with deity_stat / tentacles / ooze / spell fields.
Hero powers (hero_power kind):
  abn_incubate - Drest'agath: 1 coin, once per turn, discard a selected card for a
                 random Aberration.
  abn_ritual   - Kith'ix: 2 coins, once per turn, get 2 random minions; when you
                 play one, discard the other.

Discard keeps a per-player ledger (p["abn_discard_count"]) that grows every time a
card leaves the hand without being played; paying payoffs read it.
"""
const RNG=preload("res://domain/rules/deterministic_rng.gd")
const U=preload("res://domain/rules/undead_rules.gd")
const Kwnum=preload("res://domain/rules/kwnum_rules.gd")
const TRIBE="畸变怪"
const ENC="abn_discard_count"
const TOKEN="KW_ABN_TENTACLE"
const OOZE="BG_GROWING_OOZE"
const RITUAL_OP="abn_ritual"
const INCUBATE_OP="abn_incubate"

static func previous_definitions(engine) -> Array:
	var ids=[TOKEN,TOKEN+"_G","BGFYM_002t","BGFYM_002t_G"]
	for id in ids:
		var size=2 if id.ends_with("_G") else 1
		var d=engine.content.definitions[id]
		if int(d.attack)!=size or int(d.health)!=size:return []
	var profiles=[]
	for chinese in [false,true]:
		var definitions=engine.content.definitions.duplicate(true)
		for id in ids:
			if chinese and id in [TOKEN,TOKEN+"_G"]:continue
			definitions[id].attack=0
			definitions[id].health=4 if id.ends_with("_G") else 2
		profiles.append(definitions)
	return profiles

const TRIGGERS=["in_hand","discard","stationary","selling","counter","summoned","rally","deathrattle","battlecry","activate","turn_end","combat_start","passive","avenge"]
static func supports(d: Dictionary,e: Dictionary) -> bool:
	if e.get("handler","")=="round_abn":
		if d.get("kind","") not in ["minion","trinket"]:return false
		if str(e.get("trigger",""))=="derived":return d.get("kind","")=="minion" and e.get("op","")=="discard_counter_stats"
		if str(e.get("trigger",""))=="stats_changed":return d.get("kind","")=="minion" and e.get("op","")=="share_stats_with_deity"
		if e.get("trigger","")=="before_tavern_spell":return d.kind=="minion" and e.get("op","")=="warband_deity_buff"
		return str(e.get("trigger","")) in TRIGGERS
	if e.get("handler","") in [INCUBATE_OP,RITUAL_OP]:
		return d.get("kind","") in ["hero","hero_power"] and str(e.get("trigger","")) in ["","passive"]
	return false
static func aberration(engine,c: Dictionary) -> bool:
	return U.tribe(engine,c,TRIBE)
static func board_aberrations(engine,p: Dictionary) -> Array:
	return U.board(engine,p).filter(func(c):return aberration(engine,c) and int(c.get("health",1))>0)
static func specs(engine,c: Dictionary,op: String) -> Array:
	var d=engine.content.get_def(str(c.get("def_id",c.get("id",""))))
	return d.get("effects",[]).filter(func(e):return e.get("handler","")=="round_abn" and e.get("op","")==op)
# Select round_abn effects by trigger instead of op: avenge rows name their payoff
# as the op (deity_stat, avenge_flamecannon), so an op filter would never match them.
static func trigger_specs(engine,c: Dictionary,trigger: String) -> Array:
	var d=engine.content.get_def(str(c.get("def_id",c.get("id",""))))
	return d.get("effects",[]).filter(func(e):return e.get("handler","")=="round_abn" and e.get("trigger","")==trigger)
static func has(engine,c: Dictionary,op: String) -> bool:
	return not specs(engine,c,op).is_empty()
static func mult(engine,c: Dictionary) -> int:
	return 2 if engine.content.get_def(str(c.get("def_id",""))).get("golden",false) else 1
static func deity_stat(engine,p: Dictionary,e: Dictionary,multiplier: int=1) -> void:
	# The Deity lives outside the board (awakened by the Deity system), so accept
	# either an attack/health pair (payoff rows) or the deity_stat flag alone.
	Kwnum.deity_stat(engine,p,{"attack":int(e.get("attack",0))*multiplier,"health":int(e.get("health",0))*multiplier})

static func on_stats_changed(engine,p: Dictionary,fact: Dictionary) -> void:
	var gain=Vector2i(maxi(0,int(fact.get("attack",0))),maxi(0,int(fact.get("health",0))))
	if gain==Vector2i.ZERO:return
	var board=U.board(engine,p)
	var index=engine.find_index(board,int(fact.get("instance_id",-1)))
	if index<0:return
	for e in specs(engine,board[index],"share_stats_with_deity"):
		deity_stat(engine,p,{"attack":gain.x*int(e.multiplier),"health":gain.y*int(e.multiplier)})

# ------------------------------------------------------------------ discard core
static func discards(engine,p: Dictionary) -> int:
	return int(p.get(ENC,0))
static func discard_stats(definition: Dictionary) -> Vector2i:
	var gain=Vector2i.ZERO
	for e in definition.get("effects",[]):
		if e.get("handler","")=="round_abn" and e.get("trigger","")=="derived" and e.get("op","")=="discard_counter_stats":
			gain+=Vector2i(int(e.attack),int(e.health))
	return gain
static func discard(engine,p: Dictionary,card: Dictionary,source: Dictionary={}) -> void:
	if card.is_empty():return
	if not p.get("is_ghost",false):engine.return_pool(card)
	p[ENC]=int(p.get(ENC,0))+1
	if U.is_combat(engine):
		for unit in U.board(engine,p):
			if int(unit.health)<=0:continue
			var gain=discard_stats(engine.content.get_def(unit.def_id))
			unit.attack+=gain.x;unit.health+=gain.y;unit.max_health+=gain.y
			unit.derived_attack+=gain.x;unit.derived_health+=gain.y
	var def=engine.content.get_def(str(card.get("def_id","")))
	var fact={"instance_id":card.get("instance_id",-1),"def_id":str(card.get("def_id","")),"kind":str(def.get("kind","")),"count":int(p.get(ENC,0))}
	engine.emit("CardDiscarded",int(p.id),fact)
	discarded(engine,p,card,fact)
static func discarded(engine,p: Dictionary,card: Dictionary,fact: Dictionary) -> void:
	for e in engine.Triggers.effects(engine,card):
		if e.get("trigger","")=="discard" and e.get("handler","")=="coin_cap":engine.effect(p,e,card)
	preload("res://domain/rules/round16_effects.gd").on_discard(engine,p,card)
	# Payoffs only apply to live awards. Recruit-time discards (hero power, tavern
	# spell) must use the real board: Undead.board() also exposes combat copies.
	var combat=U.is_combat(engine)
	for c in p.get("hand",[]).duplicate():
		for e in specs(engine,c,"discard_hand"):
			# Hand cards carry no derived stats, so record a plain stat layer.
			if not c.has("modifiers"):c["modifiers"]=[]
			c.modifiers.append({"attack":int(e.get("attack",0)),"health":int(e.get("health",0)),"duration":"permanent","source":"abn_discard"})
			if e.get("tribe_stat",false):
				for a in (board_aberrations(engine,p) if combat else p.board.duplicate()):
					U.local_buff(engine,a,int(e.get("attack",0)),int(e.get("health",0)))
			if e.get("deity_stat",false):deity_stat(engine,p,e)
	var board=U.board(engine,p) if combat else p.board
	var discarded_minion=str(fact.get("kind",""))=="minion"
	for c in board.duplicate():
		if int(c.get("health",1))<=0:continue
		for e in specs(engine,c,"discard_other"):
			var m=mult(engine,c)
			for a in board.duplicate():
				if int(a.instance_id)!=int(c.instance_id) and int(a.get("health",1))>0:U.local_buff(engine,a,int(e.get("attack",0))*m,int(e.get("health",0))*m)
		for e in specs(engine,c,"discard_others"):
			# Catalog spelling of discard_other (Ghur'sha); stats live in others_*.
			var om=mult(engine,c);var oa=int(e.get("others_attack",e.get("attack",0)));var oh=int(e.get("others_health",e.get("health",0)))
			for a in board.duplicate():
				if int(a.instance_id)!=int(c.instance_id) and int(a.get("health",1))>0:U.local_buff(engine,a,oa*om,oh*om)
			if e.get("deity_stat",false):deity_stat(engine,p,e)
		for e in specs(engine,c,"discard_stat"):
			U.local_buff(engine,c,int(e.get("attack",0))*mult(engine,c),int(e.get("health",0))*mult(engine,c))
			if e.get("deity_stat",false):deity_stat(engine,p,e,mult(engine,c))
		for e in specs(engine,c,"discard_grow"):
			var growth=int(c.get("abn_deity_growth",0))
			deity_stat(engine,p,{"attack":int(e.attack)+growth,"health":int(e.health)+growth},mult(engine,c))
			c["abn_deity_growth"]=growth+1
		if discarded_minion:
			for e in specs(engine,c,"discard_copy_stats"):
				var gain: Vector2i=engine.stats(card)*int(e.multiplier)
				U.local_buff(engine,c,gain.x,gain.y)
				var current=engine.keywords(c)
				for keyword in engine.keywords(card):
					if keyword in engine.R133.WORDS and keyword not in current:engine.add_keyword(c,keyword)
		for e in specs(engine,c,"discard_copy_card"):
			if engine.Fish.quota(engine,c,"discard_copy",int(e.limit))<=0:continue
			engine.Fish.use_quota(engine,c,"discard_copy")
			engine.receive_card(p,engine.R132.full_copy(engine,p,card),c)
	# Festering Disciple: this body's own discard gives your leftmost Aberration Reborn.
	for e in specs(engine,card,"discard_reborn"):
		var left=board_aberrations(engine,p)
		if not left.is_empty():engine.add_keyword(left[0],"REBORN","next_turn")
	# Dark Ritual's held branch is discarded the moment any minion is played; the
	# source card itself is handled by on_minion_played().
static func discard_random(engine,p: Dictionary,amount: int) -> void:
	for unused in amount:
		if p.hand.is_empty():return
		var index=RNG.next(engine.state.streams,"effects",p.hand.size())
		discard(engine,p,p.hand.pop_at(index))

# ------------------------------------------------------------------ recruit / combat hooks
static func on_bought(engine,p: Dictionary,card: Dictionary) -> void:
	pass
static func on_obtain(engine,p: Dictionary,card: Dictionary) -> void:
	for c in U.board(engine,p).duplicate():
		if int(c.get("health",1))<=0:continue
		for e in specs(engine,c,"stationary_deity"):
			deity_stat(engine,p,e,mult(engine,c))
static func on_minion_played(engine,p: Dictionary,instance: int) -> void:
	resolve_linked(engine,p,"abn_linked_minions",instance)
	var picks=p.get("abn_ritual_picks",[])
	if instance in picks:
		p["abn_ritual_picks"]=[]
		picks.erase(instance)
		discard_linked(engine,p,picks)
static func on_summoned(engine,p: Dictionary,card: Dictionary) -> void:
	if not aberration(engine,card):return
	for c in U.board(engine,p).duplicate():
		if int(c.get("health",1))<=0:continue
		for e in specs(engine,c,"summoned_stat"):
			var m=mult(engine,c)
			if e.get("deity_stat",false):
				U.local_buff(engine,c,int(e.attack)*m,int(e.health)*m)
				deity_stat(engine,p,e,m)
			else:
				U.local_buff(engine,card,(int(e.attack)+discards(engine,p))*m,int(e.health)*m)
# End of turn (engine turn_end barrier, before gifts): the leftmost minion grows.
static func on_turn_end(engine,p: Dictionary,selected: Dictionary={}) -> void:
	if U.is_combat(engine):return
	var repeats=engine.Triggers.times(engine,p,"turn_end")
	var sources=U.board(engine,p).duplicate() if selected.is_empty() else [selected]
	for c in sources:
		if int(c.get("health",1))<=0:continue
		for e in specs(engine,c,"eot_grow_left"):
			for unused in repeats:
				var board=U.board(engine,p)
				if not board.is_empty():
					var m=mult(engine,c)
					U.local_buff(engine,board[0],(int(e.get("attack",0))+discards(engine,p))*m,(int(e.get("health",0))+discards(engine,p))*m)
				if e.get("deity_stat",false):deity_stat(engine,p,e)
static func before_tavern_spell(engine,p: Dictionary) -> void:
	if U.is_combat(engine):return
	var board=p.board.duplicate()
	for source in board:
		for e in specs(engine,source,"warband_deity_buff"):
			for ally in board:
				if not Kwnum.is_deity(engine,ally):
					engine.buff(ally,int(e.attack),int(e.health),"permanent",str(source.def_id))
			deity_stat(engine,p,e)

static func on_tavern_spell(engine,p: Dictionary) -> void:
	if U.is_combat(engine):return
	counter(engine,p)
static func on_hand_spell_resolved(engine,p: Dictionary,instance: int) -> void:
	resolve_linked(engine,p,"willbreaker_spells",instance)
static func resolve_linked(engine,p: Dictionary,key: String,instance: int) -> void:
	var groups: Array=p.get(key,[])
	for group in groups.duplicate():
		if instance not in group.instances:continue
		group.instances.erase(instance)
		group["remaining"]=int(group.remaining)-1
		if int(group.remaining)>0:continue
		groups.erase(group)
		discard_linked(engine,p,group.instances)
static func discard_linked(engine,p: Dictionary,instances: Array) -> void:
	var discarded: Array=[]
	for zone in [p.hand,p.pending_rewards]:
		for held in zone.duplicate():
			if int(held.instance_id) in instances:
				zone.erase(held);discarded.append(held)
	for held in discarded:discard(engine,p,held)
static func linked_cards(engine,p: Dictionary,pool: Array,amount: int,keep: int,key: String,source: Dictionary) -> void:
	if pool.is_empty():return
	if not p.has(key):p[key]=[]
	var group={"instances":[],"remaining":keep}
	# Register before delivery, since obtaining a minion can immediately triple it.
	p[key].append(group)
	for unused in amount:
		var card=engine.make_card(str(pool[RNG.next(engine.state.streams,"effects",pool.size())]),int(p.id))
		group.instances.append(int(card.instance_id))
		if engine.receive_card(p,card,source)=="burned":group.instances.erase(int(card.instance_id))
	if group.instances.is_empty():p[key].erase(group)
static func willbreaker_pool(engine,p: Dictionary) -> Array:
	return engine.Naga.spell_pool(engine,p).filter(func(id):return engine.content.get_def(id).get("is_tavern_spell",false))
# A "counter" event (one tick per tavern spell cast). Rows name it with
# trigger:"counter" and a payoff op; select by trigger and dispatch by op.
static func counter(engine,p: Dictionary) -> void:
	for c in U.board(engine,p).duplicate():
		if int(c.get("health",1))<=0:continue
		for e in trigger_specs(engine,c,"counter"):
			engine.emit("CounterTriggered",int(p.id),{"source":c.instance_id,"handler":"round_abn","op":str(e.get("op",""))})
			counter_payoff(engine,p,c,e)
static func counter_payoff(engine,p: Dictionary,c: Dictionary,e: Dictionary) -> void:
	var op=str(e.get("op",""))
	if op=="counter_stat":
		U.local_buff(engine,c,int(e.get("attack",0))*mult(engine,c),int(e.get("health",0))*mult(engine,c))
		if e.get("deity_stat",false):deity_stat(engine,p,e,mult(engine,c))
static func on_sell(engine,p: Dictionary,card: Dictionary) -> void:
	if U.is_combat(engine):return
	for e in specs(engine,card,"summon_token"):
		for unused in int(e.get("amount",1))*mult(engine,card):engine.receive_card(p,engine.make_card(TOKEN,int(p.id)),card)
	for e in specs(engine,card,"sell_aberrations"):
		linked_cards(engine,p,aberration_pool(engine,p),int(e.get("amount",2))*mult(engine,card),mult(engine,card),"abn_linked_minions",card)
	for e in specs(engine,card,"sell_spells"):
		linked_cards(engine,p,willbreaker_pool(engine,p),int(e.get("amount",2))*mult(engine,card),mult(engine,card),"willbreaker_spells",card)
static func on_friendly_attack(engine,p: Dictionary,attacker: Dictionary) -> void:
	for e in specs(engine,attacker,"rally"):
		summon_token(engine,p,OOZE,int(e.get("amount",1))*mult(engine,attacker))
# Avenge (X): X friendly minions die -> Preacher buffs the Deity, Warden fires.
# Rows name their payoff as the op (deity_stat / avenge_flamecannon), so select by
# trigger and dispatch by op instead of filtering on an "avenge" op name.
static func avenge(engine,p: Dictionary) -> void:
	if not U.is_combat(engine):return
	for c in U.board(engine,p).duplicate():
		if int(c.get("health",1))<=0:continue
		var effects=engine.Triggers.effects(engine,c).filter(func(e):return e.get("handler","")=="round_abn" and e.get("trigger","")=="avenge")
		if effects.is_empty():continue
		c["avenge_round_abn"]=int(c.get("avenge_round_abn",0))+1
		for e in effects:
			if int(c.avenge_round_abn)>=int(e.get("threshold",3)):
				c.avenge_round_abn=0
				engine.emit("AvengeTriggered",int(p.id),{"source":c.instance_id,"handler":"round_abn","op":str(e.get("op",""))})
				avenge_payoff(engine,p,c,e)
static func avenge_payoff(engine,p: Dictionary,c: Dictionary,e: Dictionary) -> void:
	var op=str(e.get("op",""))
	if op in ["flamecannon","avenge_flamecannon"] or e.get("flamecannon",false):avenge_flamecannon(engine,p,c)
	if op=="deity_stat" or e.get("deity_stat",false):deity_stat(engine,p,e,mult(engine,c))
	if e.get("spell_health",false):p["deity_spell_health"]=int(p.get("deity_spell_health",0))+int(e.get("amount",4))
static func avenge_flamecannon(engine,p: Dictionary,source: Dictionary) -> void:
	var side=engine.combat_context.players.find(p)
	for unused in mult(engine,source):
		var enemies=engine.combat_context.boards[1-side].filter(func(t):return int(t.get("health",1))>0)
		if enemies.is_empty():return
		var target=enemies.reduce(func(a,b):return a if int(a.get("health",0))>=int(b.get("health",0)) else b)
		var damage_source={"instance_id":int(source.instance_id),"owner":int(p.id)}
		var damage=engine.Combat.hit(damage_source,target,int(source.attack),false,engine)
		engine.Combat.mark_fatal(damage_source,target,engine.Combat.damage_group(engine))
		if damage>0:engine.emit("AvengeDamageDealt",int(p.id),{"source":source.instance_id,"target":target.instance_id,"damage":damage})

# ------------------------------------------------------------------ combat opening
static func opening(engine,p: Dictionary,side: int) -> Array:
	var queue=[]
	for c in engine.combat_context.boards[side]:
		var effects=engine.Triggers.effects(engine,c)
		for order in effects.size():
			var e=effects[order]
			if e.get("handler","")!="round_abn" or e.get("trigger","")!="combat_start":continue
			queue.append({"category":3,"side":side,"slot":int(engine.combat_context.boards[side].find(c)),"order":order,"op":"aberration","effect":e,"source":c})
	return queue
static func dispatch_entry(engine,entry: Dictionary) -> Array:
	return opening_entry(engine,entry)
static func opening_entry(engine,entry: Dictionary) -> Array:
	var e=entry.effect;var c=entry.source;var side=int(entry.side)
	var p=engine.combat_context.players[side];var board=engine.combat_context.boards[side]
	var feedback=[]
	if c not in board:return feedback
	if e.get("deity_stat",false):deity_stat(engine,p,e)
	feedback.append({"kind":"combat_start","source":c.instance_id,"op":"abn_"+str(e.get("op",""))})
	return feedback

# ------------------------------------------------------------------ hero powers
static func hero_op(engine,p: Dictionary) -> String:
	for e in engine.power_definition(p).get("effects",[]):
		if e.get("handler","") in [INCUBATE_OP,RITUAL_OP]:return str(e.get("handler",""))
	return ""
static func hero_availability(engine,p: Dictionary) -> Dictionary:
	var op=hero_op(engine,p)
	if op=="":return {}
	var cost=int(engine.power_cost(p))
	if engine.power_used(p):return {"available":false,"reason":"POWER_ALREADY_USED","targets":[],"cost":cost,"handler":op}
	if int(p.coins)<cost:return {"available":false,"reason":"NOT_ENOUGH_COINS","targets":[],"cost":cost,"handler":op}
	if op==INCUBATE_OP:
		if p.hand.is_empty():return {"available":false,"reason":"HAND_EMPTY","targets":[],"cost":cost,"handler":op}
		if aberration_pool(engine,p).is_empty():return {"available":false,"reason":"NO_LEGAL_CANDIDATE","targets":[],"cost":cost,"handler":op}
		return {"available":true,"reason":"","targets":p.hand.map(func(c):return int(c.instance_id)),"target_zone":"hand","cost":cost,"handler":op}
	return {"available":true,"reason":"","targets":[],"cost":cost,"handler":op}
static func hero_use(engine,p: Dictionary,args: Dictionary) -> String:
	var q=hero_availability(engine,p)
	if q.is_empty():return "POWER_NOT_IMPLEMENTED"
	if not q.available:return str(q.reason)
	var power=engine.power_definition(p)
	if str(q.handler)==INCUBATE_OP:
		var index=engine.find_index(p.hand,int(args.get("instance_id",args.get("target_id",-1))))
		if index<0:return "INVALID_TARGET"
		p.coins-=int(q.cost);engine.consume_power(p);engine.Elementals.spent(engine,p,int(q.cost))
		var card=p.hand[index];p.hand.remove_at(index)
		discard(engine,p,card,power)
		random_aberrations(engine,p,1,power)
	else:
		p.coins-=int(q.cost);engine.consume_power(p);engine.Elementals.spent(engine,p,int(q.cost))
		linked_cards(engine,p,engine.generation_candidates(p,{}),2,1,"abn_linked_minions",power)
	engine.emit("HeroPowerUsed",int(p.id),{"hero":p.hero_id,"power_id":power.id})
	engine.check_triples(p)
	return ""
static func hero_description(engine,p: Dictionary) -> String:
	if hero_availability(engine,p).is_empty():return ""
	return str(engine.power_definition(p).get("text",""))

# ------------------------------------------------------------------ generic effects
# Obtaining a Deity card (rare) banks its printed stats too, so an awaken picks them up.
static func on_obtain_deity_bonus(engine,p: Dictionary,card: Dictionary) -> void:
	if not Kwnum.is_deity(engine,card):return
	var st=engine.stats(card);var bank=p.get("deity_bonus",{})
	p["deity_bonus"]={"attack":int(bank.get("attack",0))+st.x,"health":int(bank.get("health",0))+st.y}

static func execute(engine,p: Dictionary,e: Dictionary,target: Dictionary) -> bool:
	if e.get("handler","") not in ["round_abn",INCUBATE_OP,RITUAL_OP]:return false
	var source=engine.effect_source
	match str(e.get("op","")):
		"discard_random":discard_random(engine,p,int(e.get("amount",1)))
		"aberrations":random_aberrations(engine,p,int(e.get("amount",1)),source)
		"deity_stat":deity_stat(engine,p,e,mult(engine,source))
		"pending_spell":
			for unused in mult(engine,source):pending_spell(engine,p,int(e.get("cost",1)),source)
		"awaken_spell_health":
			p["spell_bonus_health"]=int(p.get("spell_bonus_health",0))+int(e.get("amount",4))*mult(engine,source)
		"tentacles":
			var m=mult(engine,source)
			var index=int(e.get("summon_index",U.board(engine,p).size()))
			for offset in int(e.get("amount",1))*m:engine.Beasts.summon(engine,p,TOKEN,index+offset)
			for ally in U.board(engine,p).duplicate():
				if int(ally.get("health",1))>0:U.local_buff(engine,ally,int(e.get("attack_bonus",0))*m,0)
		"ooze":
			for unused in mult(engine,source):engine.receive_card(p,engine.make_card(OOZE,int(p.id)),source)
		"discard_to_summon":
			var board=U.board(engine,p)
			var amount=int(e.amount)
			if p.hand.size()<amount or not U.summon_space(engine,p,{"def_id":e.id}):return true
			var rightmost: Array=p.hand.slice(p.hand.size()-amount)
			p.hand.resize(p.hand.size()-amount)
			rightmost.reverse()
			for held in rightmost:discard(engine,p,held,source)
			engine.Beasts.summon(engine,p,str(e.id),int(e.get("summon_index",board.size())))
		_:
			if e.get("handler","")=="round_abn":return true
			return false
	return true
# Activate: remove the selected hand cards before applying discard payoffs.
static func activate(engine,p: Dictionary,c: Dictionary,e: Dictionary,target_id: int=-1) -> String:
	var op=str(e.get("op",""))
	if op=="activate_prizes":
		var stages: Array=[]
		for unused in int(e.amount):stages.append(int(e.tier))
		engine.R134.earn(engine,p,str(c.def_id),stages)
		return ""
	if op=="activate_discard_linked_spells":
		var options=willbreaker_pool(engine,p)
		if options.is_empty():return "NO_LEGAL_CANDIDATE"
		linked_cards(engine,p,options,int(e.amount),int(e.keep),"willbreaker_spells",c)
		return ""
	if p.hand.is_empty():return "HAND_EMPTY"
	if op=="activate_discard_all":
		var discarded: Array=p.hand.duplicate()
		p.hand.clear()
		for held in discarded:discard(engine,p,held,c)
		for minion in p.board.duplicate():engine.buff(minion,int(e.attack)*discarded.size(),int(e.health)*discarded.size())
		return ""
	var index=engine.find_index(p.hand,target_id)
	if index<0 or engine.CardLock.locked(engine,p,p.hand[index]):return "INVALID_TARGET"
	var selected=[p.hand[index]]
	if e.get("discard_adjacent",false):selected=p.hand.slice(maxi(0,index-1),mini(p.hand.size(),index+2)).filter(func(held):return not engine.CardLock.locked(engine,p,held))
	for held in selected:p.hand.erase(held)
	for held in selected:discard(engine,p,held,c)
	if e.get("discard_adjacent",false):engine.gain_coins(p,selected.size()*mult(engine,c))
	if op=="activate_spell":random_spells(engine,p,mult(engine,c),c)
	if e.get("deity_stat",false):deity_stat(engine,p,e,mult(engine,c))
	if e.get("tentacle",false):summon_token(engine,p,TOKEN,int(e.get("amount",1)))
	# activate_aberrations: the discard pays for a random Aberration card.
	if op=="activate_aberrations":random_aberrations(engine,p,int(e.get("amount",1))*mult(engine,c),c)
	return ""

# ------------------------------------------------------------------ pools / summons
static func aberration_pool(engine,p: Dictionary) -> Array:
	return engine.generation_candidates(p,{"tribe":TRIBE})
static func random_aberrations(engine,p: Dictionary,amount: int,source: Dictionary) -> void:
	for unused in amount:
		var pool=aberration_pool(engine,p)
		if pool.is_empty():break
		engine.receive_card(p,engine.make_card(pool[RNG.next(engine.state.streams,"effects",pool.size())],int(p.id)),source)
static func random_spells(engine,p: Dictionary,amount: int,source: Dictionary={}) -> void:
	for unused in amount:
		var pool=willbreaker_pool(engine,p)
		if pool.is_empty():break
		engine.receive_card(p,engine.make_card(pool[RNG.next(engine.state.streams,"effects",pool.size())],int(p.id)),source)
static func pending_spell(engine,p: Dictionary,cost: int,source: Dictionary) -> void:
	var pool=willbreaker_pool(engine,p).filter(func(id):return int(engine.content.get_def(id).get("cost",0))==cost)
	if pool.is_empty():return
	engine.receive_card(p,engine.make_card(pool[RNG.next(engine.state.streams,"effects",pool.size())],int(p.id)),source)
static func summon_token(engine,p: Dictionary,id: String,amount: int,attack: int=-1) -> void:
	if not U.is_combat(engine):return
	var ctx=engine.combat_context;var side=ctx.players.find(p);var board=ctx.boards[side]
	for unused in amount:
		if not U.summon_space(engine,p,{"def_id":id}):continue
		var token=engine.Combat.unit(engine,engine.make_card(id,int(p.id)))
		if attack>=0:token.attack=attack;token["derived_attack"]=attack
		board.append(token)
		U.summoned(engine,p,token)
		engine.emit("MinionSummoned",int(p.id),{"instance_id":token.instance_id,"origin":"aberration"})
