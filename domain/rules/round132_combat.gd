extends RefCounted

const MECHGYVER = "BG22_HERO_200p"
const MECHGYVER_DEATHS = 9
static func opening_entries(engine,p: Dictionary,side: int) -> Array:
	var result=[];var board=engine.combat_context.boards[side]
	for s in p.power_slots:
		var id=str(s.active_power_id);s.progress["combat_used"]=false
		if id in ["TB_BaconShop_HP_069","TB_BaconShop_HP_061","TB_BaconShop_HP_037a","BG20_HERO_282p","BG22_HERO_001p"] or (id=="TB_BaconShop_HP_103" and s.progress.get("yshaarj_ready",false)):
			result.append({"category":0,"side":side,"slot":s.slot_id,"order":0,"op":"hero132","power_id":id,"epoch":s.epoch,"endpoints":([board[0].instance_id,board[-1].instance_id] if not board.is_empty() else [])})
	return result
static func opening(engine,p: Dictionary,entry: Dictionary) -> void:
	var ctx=engine.combat_context;var side=int(entry.side);var board=ctx.boards[side];var s=engine.Powers.selected(engine,p,int(entry.slot))
	if s.is_empty() or int(s.epoch)!=int(entry.epoch):return
	match str(entry.power_id):
		"TB_BaconShop_HP_069":
			var seen=[]
			for id in entry.endpoints:
				if id in seen:continue
				seen.append(id);var i=engine.find_index(board,int(id))
				if i<0:continue
				engine.buff(board[i],2,1);ctx.immediate_attacks.append({"side":side,"instance_id":id,"attack_count":1,"origin":"illidan"})
		"TB_BaconShop_HP_061":
			for team_side in 2:
				for unit in ctx.boards[team_side]:
					engine.Undead.local_buff(engine,unit,2,0,true)
		"TB_BaconShop_HP_037a":
			if board.is_empty():return
			var wag_entry=engine.R132.data(engine,p,s)
			var wag_n=1+int(wag_entry.get("wax_upgrades",0))
			var used_ids: Array=[]
			for tribe in engine.content.rules.validation_tribes:
				var exact_pool=board.filter(func(c):return c.instance_id not in used_ids and engine.Undead.tribe(engine,c,tribe) and "全部种族" not in engine.card_types(c))
				var cands=exact_pool if not exact_pool.is_empty() else board.filter(func(c):return c.instance_id not in used_ids and engine.Undead.tribe(engine,c,tribe))
				if cands.is_empty():continue
				var picked=cands[engine.RNG.next(engine.state.streams,"combat",cands.size())]
				used_ids.append(picked.instance_id);engine.buff(picked,wag_n,wag_n)
		"TB_BaconShop_HP_103":
			if not s.progress.get("yshaarj_ready",false):return
			s.progress["yshaarj_ready"]=false
			var real_p=engine.state.players[int(p.id)] if not p.get("is_ghost",false) else p
			var ypool=engine.generation_candidates(real_p,{"tier":int(real_p.tier)})
			if ypool.is_empty():ypool=engine.generation_candidates(real_p,{})
			if ypool.is_empty():return
			var yid=str(ypool[engine.RNG.next(engine.state.streams,"combat",ypool.size())])
			var yunit=engine.Combat.unit(engine,engine.make_card(yid,int(p.id),0))
			yunit["r13_keep_route"]=true
			engine.Beasts.summon(engine,p,yid,-1,false,yunit)
			if not p.get("is_ghost",false):
				engine.receive_card(real_p,engine.make_card(yid,int(real_p.id)),{"def_id":"TB_BaconShop_HP_103"})
		"BG20_HERO_282p":
			if board.is_empty():return
			var low=board.reduce(func(v,c):return mini(v,int(c.attack)),2147483647)
			var pool=board.filter(func(c):return int(c.attack)==low);var target=pool[engine.RNG.next(engine.state.streams,"combat",pool.size())]
			if not target.has("attached_effects"):target["attached_effects"]=[]
			target.attached_effects.append({"handler":"round132_combat","op":"phylactery","trigger":"deathrattle"})
		"BG22_HERO_001p":
			call_element(engine,p,str(s.progress.get("element_id","")))
static func call_element(engine,p: Dictionary,id: String) -> void:
	var ctx=engine.combat_context
	var board=engine.Undead.board(engine,p).filter(func(c):return int(c.get("health",1))>0)
	match id:
		"BG22_HERO_001p_t1":
			var pool=board.duplicate()
			var stream="effects" if ctx.is_empty() else "combat"
			for unused in mini(4,pool.size()):
				var c=pool.pop_at(engine.RNG.next(engine.state.streams,stream,pool.size()))
				if not c.has("attached_effects"):c["attached_effects"]=[]
				c.attached_effects.append({"handler":"summon","trigger":"deathrattle","id":"BG22_HERO_001p_t1et","amount":1})
		"BG22_HERO_001p_t2":
			if not board.is_empty():engine.buff(board[0],int(board[0].attack) if not ctx.is_empty() else engine.stats(board[0]).x,0)
		"BG22_HERO_001p_t3":
			if not board.is_empty():engine.add_keyword(board[-1],"DIVINE_SHIELD");engine.add_keyword(board[-1],"TAUNT")
		"BG22_HERO_001p_t4":
			if ctx.is_empty():return
			var pool=ctx.boards[1-ctx.players.find(p)].filter(func(c):return int(c.health)>0)
			for unused in mini(5,pool.size()):
				var c=pool.pop_at(engine.RNG.next(engine.state.streams,"combat",pool.size()));engine.Combat.hit({"instance_id":-1,"owner":p.id,"venom":false},c,1,false,engine)
		_:return
	engine.Buddies.remember_element(engine,p,id)
static func stable_one(engine) -> Dictionary:
	var ctx=engine.combat_context
	if ctx.is_empty() or int(ctx.get("cleanup_depth",0))>0:return {}
	for side in 2:
		var p=ctx.players[side];var board=ctx.boards[side]
		for s in p.power_slots:
			if board.size()>=int(ctx.capacities[side]):break
			var id=str(s.active_power_id);var child={}
			if id=="BG22_HERO_000p_Alt":
				var ammo=s.progress.get("ammo",{})
				if ammo.is_empty() or ammo.get("consumed",false) or int(ammo.epoch)!=int(s.epoch) or ctx.boards[1-side].is_empty():continue
				var targets=ctx.boards[1-side].filter(func(c):return int(c.health)>0 and "STEALTH" not in c.keywords)
				if targets.is_empty():continue
				var target=targets[engine.RNG.next(engine.state.streams,"combat",targets.size())]
				var saved=engine.Combat.unit(engine,ammo.card);saved["r13_keep_route"]=true
				ammo.consumed=true;child=engine.Beasts.summon(engine,p,ammo.card.def_id,-1,false,saved)
				if child.is_empty():ammo.consumed=false;continue
				child.pool_copies=0;child["attached_pool"]=[]
				ctx.immediate_attacks.append({"side":side,"instance_id":child.instance_id,"target_id":target.instance_id,"attack_count":1,"origin":"tavish","epoch":s.epoch})
				engine.emit("TavishFired",int(p.id),{"instance_id":child.instance_id,"target_id":target.instance_id,"slot_id":s.slot_id,"epoch":s.epoch})
			elif id in ["BG22_HERO_002p","BG22_HERO_003p"] and int(engine.state.round)>=7 and not s.progress.get("combat_used",false) and not board.is_empty():
				var key="attack" if id=="BG22_HERO_002p" else "health";var top=board.reduce(func(v,c):return maxi(v,int(c[key])),-2147483648)
				var pool=board.filter(func(c):return int(c[key])==top);var target=pool[engine.RNG.next(engine.state.streams,"combat",pool.size())]
				var saved=target.duplicate(true);saved["r13_keep_route"]=true;child=engine.Beasts.summon(engine,p,target.def_id,-1,false,saved)
				if child.is_empty():continue
				child.pool_copies=0;child["attached_pool"]=[];s.progress.combat_used=true
				engine.emit("HighestStatHeroCopied",int(p.id),{"power_id":id,"source_instance":target.instance_id,"instance_id":child.instance_id,"slot_id":s.slot_id,"value":top})
			elif id=="BG23_HERO_201p" and not s.progress.get("combat_used",false):
				var oz_entry=engine.R132.data(engine,p,s)
				var sz=int(oz_entry.get("tentacle_size",2))
				var tbase=engine.make_card("BG23_HERO_201pt",int(p.id),0)
				tbase["base_override"]={"attack":sz,"health":sz};engine.printed_stats(tbase)
				var tunit=engine.Combat.unit(engine,tbase);tunit["r13_keep_route"]=true
				child=engine.Beasts.summon(engine,p,"BG23_HERO_201pt",-1,false,tunit)
				if child.is_empty():continue
				s.progress.combat_used=true
			if not child.is_empty():return {"kind":"summon","instance_id":child.instance_id,"def_id":child.def_id,"origin":id}
	return {}
static func reserve_deaths(engine,deaths: Array) -> void:
	
	
	var players=engine.combat_context.players
	for side in 2:
		var killer=players[1-side]
		var candidates=deaths.filter(func(d):return int(d.side)==side and int(d.unit.get("killed_by_owner",-1))==int(killer.id))
		if candidates.is_empty():continue
		candidates.sort_custom(func(a,b):
			var first=int(a.unit.get("fatal_damage_group",2147483647));var second=int(b.unit.get("fatal_damage_group",2147483647))
			return first<second if first!=second else int(a.index)<int(b.index))
		for s in killer.power_slots:
			if s.active_power_id!="TB_BaconShop_HP_053" or not s.progress.get("rafaam_ready",false):continue
			s.progress.rafaam_ready=false
			var c=candidates[0].unit
			if not c.has("rafaam_reserved_slots"):c["rafaam_reserved_slots"]=[]
			c.rafaam_reserved_slots.append(int(s.slot_id))
static func mechgyver_death(engine,p: Dictionary) -> void:
	if p.get("is_ghost",false):return
	for s in p.power_slots:
		if s.active_power_id != MECHGYVER:continue
		var count = int(s.progress.get("mechgyver_deaths", 0)) + 1
		s.progress["mechgyver_deaths"] = count % MECHGYVER_DEATHS
		if count == MECHGYVER_DEATHS:
			engine.Mechs.random_cards(engine, p, {"tribe":"机械"}, {"def_id":MECHGYVER})
static func death(engine,p: Dictionary,c: Dictionary) -> void:
	var ctx=engine.combat_context;var side=ctx.players.find(p)
	if side<0:return
	var dead_drs: Array=engine.Triggers.effects(engine,c).filter(func(e):return e.get("trigger","")=="deathrattle")
	if not dead_drs.is_empty():
		for ally in ctx.boards[side]:
			if ally.def_id in ["TB_BaconShop_HP_105t","TB_BaconShop_HP_105t_G"] and int(ally.instance_id)!=int(c.instance_id) and int(ally.health)>0:
				if not ally.has("attached_effects"):ally["attached_effects"]=[]
				var copies=2 if ally.def_id=="TB_BaconShop_HP_105t_G" else 1
				for unused in copies:
					for dr in dead_drs:
						ally.attached_effects.append(dr.duplicate(true))
	var killer=ctx.players[1-side]
	if int(c.get("killed_by_owner",-1))!=int(killer.id):return
	var kid=int(c.get("killed_by",-1))
	if kid>=0:
		if engine.has_power(killer,"BG20_HERO_100p"):
			var kidx=engine.find_index(ctx.boards[1-side],kid)
			if kidx>=0 and int(ctx.boards[1-side][kidx].health)>0:
				engine.Undead.local_buff(engine,ctx.boards[1-side][kidx],1,0,true)
		engine.Buddies.on_enemy_killed(engine,killer,1-side)
	for s in killer.power_slots:
		if s.active_power_id=="TB_BaconShop_HP_053" and int(s.slot_id) in c.get("rafaam_reserved_slots",[]):
			c.rafaam_reserved_slots.erase(int(s.slot_id))
			engine.receive_card(killer,engine.R132.original(engine,killer,c),{"def_id":s.active_power_id})
static func after_attack(engine,p: Dictionary) -> void:
	if p.get("is_ghost",false):return
	var real_p: Dictionary=engine.state.players[int(p.id)]
	for s in real_p.power_slots:
		var id=str(s.active_power_id)
		if id=="TB_BaconShop_HP_065":
			var entry=engine.R132.data(engine,real_p,s)
			var cnt=int(entry.get("aranna_attacks",0))+1
			entry["aranna_attacks"]=cnt
			if cnt>=14:
				s.active_power_id="TB_BaconShop_HP_065t2"
				for cs in p.power_slots:
					if int(cs.slot_id)==int(s.slot_id):cs.active_power_id="TB_BaconShop_HP_065t2"
				engine.emit("HeroPowerTransformed",int(real_p.id),{"power_id":"TB_BaconShop_HP_065t2","slot_id":s.slot_id,"epoch":s.epoch})
		elif id=="BG33_HERO_001p_ALT":
			var entry=engine.R132.data(engine,real_p,s)
			var cnt=int(entry.get("loh_attacks",0))+1
			if cnt>=15:
				entry["loh_attacks"]=0
				engine.grant_triple_reward_card(real_p,{"def_id":"BG33_HERO_001p_ALT","instance_id":-1,"owner":real_p.id})
			else:entry["loh_attacks"]=cnt
static func after_battle(engine,p: Dictionary) -> void:
	for s in p.power_slots:
		s.progress.erase("rafaam_ready")
		s.progress.erase("yshaarj_ready")
		engine.Powers.release_ammo(engine,s.progress)
