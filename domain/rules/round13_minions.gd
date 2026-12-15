extends RefCounted
const U=preload("res://domain/rules/undead_rules.gd")
const Gain=preload("res://domain/rules/elemental_gain.gd")
const SpellAttributes=preload("res://domain/rules/spell_attributes.gd")
const OPS=["reclaimer","reclaim_summon","stone","last","sargeras","rai","sanders","slinger","kodo","jail","future","sea_copy","sharing","hallowed","tableware"]
static func supports(_d: Dictionary,e: Dictionary) -> bool:
	return e.get("handler","")=="round13" and e.get("op","") in OPS
static func next_last_buff(c: Dictionary) -> int:
	return 10*(1+int(c.get("last_rally_count",0)))
static func specs(engine,c: Dictionary,op: String) -> Array:
	return engine.Triggers.effects(engine,c).filter(func(e):return e.get("handler","")=="round13" and e.get("op","")==op)
static func activate_query(engine,p: Dictionary,source: Dictionary) -> Dictionary:
	var stone_ops=specs(engine,source,"stone").filter(func(e):return e.get("trigger","")=="activate")
	if stone_ops.is_empty():return {}
	if int(source.get("activated_round",0))==int(engine.state.round):return {"available":false,"targets":[],"reason":"ALREADY_ACTIVATED"}
	var cost=int(stone_ops[0].get("cost",0))
	if int(p.coins)<cost:return {"available":false,"targets":[],"reason":"NOT_ENOUGH_COINS"}
	return {"available":true,"targets":[-1],"reason":""}
static func activate(engine,p: Dictionary,source: Dictionary,args: Dictionary={}) -> String:
	var query=activate_query(engine,p,source)
	if query.is_empty():return "NO_ACTIVATE_EFFECT"
	if not query.available:return str(query.reason)
	if int(args.get("target_id",-1))!=-1:return "NO_TARGET_REQUIRED"
	var stone_ops=specs(engine,source,"stone").filter(func(e):return e.get("trigger","")=="activate")
	var cost=int(stone_ops[0].get("cost",0))
	p.coins-=cost
	if cost>0:engine.Elementals.spent(engine,p,cost)
	source["activated_round"]=int(engine.state.round);source["stone_round"]=int(engine.state.round)
	var pending: Array=p.get("stone_slab_pending",[])
	for e in stone_ops:
		pending.append({"round":int(engine.state.round),"attack":int(e.get("attack",20)),"health":int(e.get("health",20)),"multiplier":int(e.get("multiplier",2)),"source_def":str(source.def_id)})
	p["stone_slab_pending"]=pending
	engine.drain_rewards(p);engine.check_triples(p);engine.emit("MinionActivated",int(p.id),{"instance_id":source.instance_id});return ""
static func on_turn_end(p: Dictionary) -> void:
	p.erase("stone_slab_pending")
static func bought(engine,p: Dictionary,c: Dictionary) -> void:
	if str(engine.content.get_def(c.def_id).get("kind",""))!="minion":return
	var pending: Array=p.get("stone_slab_pending",[])
	if pending.is_empty():return
	var active=pending.filter(func(entry):return int(entry.get("round",-1))==int(engine.state.round))
	p.erase("stone_slab_pending")
	for entry in active:
		var source_def=engine.content.get_def(str(entry.get("source_def","BG34_950")))
		var v=Gain.value(source_def,p,Vector2i(int(entry.get("attack",20)),int(entry.get("health",20))),{"op":"stone"})
		engine.buff(c,v.x,v.y)
		v=engine.stats(c)*(int(entry.get("multiplier",2))-1);engine.buff(c,v.x,v.y)
static func summoned(engine,p: Dictionary,c: Dictionary) -> void:
	if not U.is_combat(engine):return
	for source in U.board(engine,p).duplicate():
		if int(source.instance_id)==int(c.instance_id) or int(source.get("health",1))<=0:continue
		for e in specs(engine,source,"kodo"):
			if int(source.get("kodo_uses",0))>=3:continue
			source["kodo_uses"]=int(source.get("kodo_uses",0))+1
			U.local_buff(engine,c,int(source.attack)*int(e.multiplier),int(source.max_health)*int(e.multiplier))
static func valid_target(engine,p: Dictionary,d: Dictionary,target: Dictionary) -> bool:
	if d.effects.is_empty() or d.effects[0].get("op","")!="sea_copy":return true
	return not target.is_empty() and engine.find_index(p.shop,int(target.instance_id))>=0 and str(engine.content.get_def(target.def_id).get("kind",""))=="minion" and engine.content.get_def(target.def_id).get("base_id",target.def_id)!="BG27_514"
static func jail_summon(engine,p: Dictionary,c: Dictionary,multiplier: int) -> Dictionary:
	var board=U.board(engine,p)
	var id="PROJECT_R13_JAILBIRD_GOLEM"
	if not U.summon_space(engine,p,{"def_id":id}):return {}
	var token=engine.make_card(id,int(p.id));token["base_override"]={"attack":int(c.attack)*multiplier,"health":int(c.health)*multiplier}
	var child=engine.Combat.unit(engine,token);board.insert(board.find(c)+1,child);U.summoned(engine,p,child)
	engine.emit("JailGolemSummoned",int(p.id),{"instance_id":child.instance_id,"source":c.instance_id,"attack":child.attack,"health":child.max_health})
	return child
static func gold_target(engine,p: Dictionary,c: Dictionary,choice: Dictionary={}) -> bool:
	var d=engine.content.get_def(str(c.get("def_id","")))
	if d.get("kind","")!="minion" or d.get("golden",false) or d.get("golden_id","")=="":return false
	var in_combat=U.is_combat(engine)
	var on_board=c in U.board(engine,p) and (not in_combat or int(c.health)>0)
	if choice.has("murloc_source"):
		var golden=engine.content.get_def(d.golden_id)
		return int(c.instance_id)!=int(choice.murloc_source) and (on_board or (not in_combat and c in p.shop)) and U.tribe(engine,c,"鱼人") and golden.get("golden",false) and golden.get("implemented",false)
	return on_board and int(d.get("tier",7))<=6 and engine.content.get_def(d.golden_id).get("implemented",false)
static func resolve_target(engine,p: Dictionary,choice: Dictionary,index: int) -> String:
	if index<0 or index>=choice.options.size():return "INVALID_OPTION"
	var target=engine.find_target(p,int(choice.options[index].instance_id))
	if target.is_empty() or not gold_target(engine,p,target,choice):return "INVALID_TARGET"
	engine.Pirates.transform_gold(engine,target);p.choices.pop_front();return ""
static func execute(engine,p: Dictionary,e: Dictionary,c: Dictionary) -> bool:
	if not supports({},e):return false
	var source=engine.effect_source;var board=U.board(engine,p);var target=engine.effect_target
	match str(e.op):
		"sharing":
			p["sharing_pending"]=int(p.get("sharing_pending",0))+1
		"hallowed":
			engine.resolve_discovery(p,engine.R13Items.seven_pool(engine),"r13_seven",1,source,false,7)
		"tableware":
			var allies: Array=board.filter(func(card):return int(card.health)>0) if U.is_combat(engine) else board.duplicate()
			# Assign at most one distinct type to each minion, including dual types and All.
			var types: Array=allies.map(func(card):
				var tribes: Array=engine.card_types(card)
				return engine.state.get("global_tribes",engine.state.enabled_tribes) if "全部种族" in tribes else tribes)
			var matched={}
			for index in allies.size():U.assign_type(index,allies,types,matched,{})
			var gain=SpellAttributes.value(engine.current_spell,e,p)
			for unused in 1+matched.size():
				for ally in allies:engine.buff(ally,gain.x,gain.y,"permanent",str(e.id))
		"reclaimer":
			var i=board.find(c);var victims=[]
			for j in ([i-1,i+1] if e.golden else [i-1]):
				if j>=0 and j<board.size() and int(board[j].get("health",1))>0 and engine.content.get_def(board[j].def_id).get("base_id","")!="BG31_999":victims.append(board[j])
			if not victims.is_empty():
				var stored: Array=c.get("reclaimed",[])
				stored.append_array(victims.duplicate(true))
				c["reclaimed"]=stored
			for victim in victims:victim.health=0
		"reclaim_summon":
			var offset=0
			for saved in c.get("reclaimed",[]):
				var copy=saved.duplicate(true);copy["r13_keep_route"]=true
				engine.Beasts.summon(engine,p,copy.def_id,int(e.get("summon_index",-1))+offset,false,copy);offset+=1
		"last":
			var all_tribes: Array=engine.content.rules.get("tribes",engine.state.enabled_tribes)
			for unused in int(e.amount):
				var base=next_last_buff(c)
				var gain=Vector2i(base,base)+Gain.extra(p)
				var live=board.filter(func(v):return int(v.get("health",1))>0)
				var candidates=engine.RNG.shuffle(live,engine.state.streams,"effects")
				var types=[];var matched={}
				for v in candidates:
					var card_types=engine.card_types(v).duplicate()
					types.append(all_tribes.duplicate() if "全部种族" in card_types else card_types)
				for idx in candidates.size():U.assign_type(idx,candidates,types,matched,{})
				var picked_ids={}
				for idx in matched.values():
					var picked=candidates[int(idx)]
					if picked_ids.has(int(picked.instance_id)):continue
					picked_ids[int(picked.instance_id)]=true
					U.local_buff(engine,picked,gain.x,gain.y,true)
				c["last_rally_count"]=int(c.get("last_rally_count",0))+1
			if U.is_combat(engine) and not p.get("is_ghost",false) and c.get("last_rally_original",false):
				var original=engine.find_index(p.board,int(c.instance_id))
				if original>=0:p.board[original]["last_rally_count"]=c.last_rally_count
		"sargeras":
			if U.is_combat(engine) and p.get("is_ghost",false):return true
			p["shop_growth_attack"]=int(p.get("shop_growth_attack",0))+int(e.attack);p["shop_growth_health"]=int(p.get("shop_growth_health",0))+int(e.health)
			for v in p.shop:
				if str(engine.content.get_def(v.def_id).get("kind",""))=="minion":engine.buff(v,int(e.attack),int(e.health),"permanent","sargeras")
		"rai":U.random_cards(engine,p,{"tier":6,"amount":e.amount},source)
		"sanders":
			var candidates=engine.battlecry_candidates(p,source,e)
			var manual=bool(e.get("manual_gold_target",false)) and not U.is_combat(engine)
			if manual:
				if target not in candidates:return true
				engine.Pirates.transform_gold(engine,target)
				if int(e.amount)>1:
					var options=engine.battlecry_candidates(p,source,e)
					if not options.is_empty():engine.enqueue_choice(p,{"kind":"round13_gold_target","options":options.duplicate(true),"source_instance":source.instance_id})
			else:
				if candidates.is_empty():
					engine.emit("BattlecrySkippedNoTarget",int(p.id),{"source_instance":source.instance_id})
					return true
				for unused in int(e.amount):
					if candidates.is_empty():break
					var index=candidates.find(target)
					if index<0:index=0 if engine.legacy_auto_target() and int(p.id)==0 else engine.RNG.next(engine.state.streams,"effects",candidates.size())
					var picked=candidates[index]
					if U.is_combat(engine):engine.R135.combat_gold(engine,picked)
					else:engine.Pirates.transform_gold(engine,picked)
					target={}
					candidates=engine.battlecry_candidates(p,source,e)
		"slinger":
			var candidates=engine.battlecry_candidates(p,source,e)
			if candidates.is_empty():return true
			var in_combat=U.is_combat(engine)
			var manual=bool(e.get("manual_gold_target",false)) and not in_combat
			if target not in candidates:
				if manual:return true
				target=engine.Naga.pick(engine,candidates)
			if in_combat:engine.R135.combat_gold(engine,target)
			else:engine.Pirates.transform_gold(engine,target)
			candidates.erase(target)
			if int(e.amount)>1 and not candidates.is_empty():
				if manual:engine.enqueue_choice(p,{"kind":"round13_gold_target","options":candidates.duplicate(true),"source_instance":source.instance_id,"murloc_source":source.instance_id})
				else:
					var second=engine.Naga.pick(engine,candidates)
					if in_combat:engine.R135.combat_gold(engine,second)
					else:engine.Pirates.transform_gold(engine,second)
		"future":
			var held=p.hand.filter(func(v):return str(engine.content.get_def(v.def_id).get("kind",""))=="minion")
			if not held.is_empty():
				var v=engine.stats(c)*int(e.multiplier);engine.buff(held[0],v.x,v.y)
		"sea_copy":
			if not valid_target(engine,p,engine.current_spell,target):return true
			for unused in int(e.amount):engine.receive_card(p,engine.Fish.copy(engine,p,target),source)
		"stone","kodo","jail":pass
	return true

static func share_combat_stats(engine,allies: Array,enemies: Array,amount: int) -> void:
	allies=allies.filter(func(card):return int(card.health)>0)
	enemies=enemies.filter(func(card):return int(card.health)>0)
	if allies.is_empty() or enemies.is_empty():return
	# Slots are centered. Use the left enemy for ties until a client trace confirms the order.
	var nearest=clampi(floori((enemies.size()-allies.size())/2.0),0,enemies.size()-1)
	var enemy: Dictionary=enemies[nearest]
	for unused in amount:
		engine.buff(allies[0],int(enemy.attack),int(enemy.health))
