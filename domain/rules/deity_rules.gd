extends RefCounted
"""Deity (神祇) system for the Aberration tribe.

At match start, an Aberration lobby shares one random Deity (C'Thun, Y'Shaarj
or N'Zoth). Each player has their own Deity progress in state.deities[id].
Each friendly Aberration death counts one sacrifice in that combat. When the
threshold is reached the Deity awakens as a minion placed at the exact slot of the
most recently died Aberration:

  C'Thun   (4)   split its current stats (twice as much if Golden) among your
                 other minions on awaken.
  Y'Shaarj (4)   Deathrattle: summon your first 2 (Golden: 4) non-Deity Aberrations
                 that died this combat with their maximum stats.
  N'Zoth   (3)   Taunt; on death it sleeps and re-awakens every 3 more deaths.

The combat service records each death (def_id, owner, max stats) and the slot it
occupied so awaken() and the Y'Shaarj revival can place units exactly.
"""
const RNG=preload("res://domain/rules/deterministic_rng.gd")
const U=preload("res://domain/rules/undead_rules.gd")
const CTHUN="KW_DEITY_CTHUN"
const YSHAARJ="KW_DEITY_YSHAARJ"
const NZOTH="KW_DEITY_NZOTH"
const DEITIES=[CTHUN,YSHAARJ,NZOTH]
const TRIBE="畸变怪"
const AWAKEN={CTHUN:4,YSHAARJ:4,NZOTH:3}

static func supports(d: Dictionary,e: Dictionary) -> bool:
	if e.get("handler","")!="round_deity":return false
	return d.get("kind","")=="minion" and str(e.get("trigger","")) in ["passive","deathrattle","summoned","combat_start"]

static func is_deity(engine,c: Dictionary) -> bool:
	return engine.content.get_def(str(c.get("def_id",""))).get("deity",false)

# ------------------------------------------------------------------ match start
static func aberrations_active(engine) -> bool:
	return TRIBE in engine.state.get("enabled_tribes",[])

static func assign(engine) -> void:
	if not aberrations_active(engine):return
	engine.state["deities"]={}
	var choice=str(DEITIES[RNG.next(engine.state.streams,"tribes",DEITIES.size())])
	for p in engine.state.players:
		engine.state.deities[int(p.id)]={"id":choice,"sacrifices":0,"awakened":0,"sleeping":false}

static func record(engine,p: Dictionary) -> Dictionary:
	return engine.state.get("deities",{}).get(int(p.id),{})

static func family(id: String) -> String:
	match id:
		CTHUN,"BGFYM_000","BGFYM_000_G":return CTHUN
		YSHAARJ,"BGFYM_011","BGFYM_011_G":return YSHAARJ
		NZOTH,"BGFYM_009","BGFYM_009_G","BG_NZOTH_132510","BG_NZOTH_132510_G":return NZOTH
	return id

static func threshold(id: String) -> int:
	return int(AWAKEN.get(family(id),4))

# The Deity card the player would summon (HUD/inspector reads it).
static func card_id(engine,p: Dictionary) -> String:
	var rec=record(engine,p)
	var id=str(rec.get("id",""))
	return str(engine.content.get_def(id).get("golden_id",id)) if rec.get("golden",false) else id

static func can_make_golden(engine,p: Dictionary) -> bool:
	var id=card_id(engine,p)
	var d=engine.content.get_def(id)
	return aberrations_active(engine) and d.get("deity",false) and not d.get("golden",false) and d.get("golden_id",id)!=id

static func make_golden(engine,p: Dictionary) -> void:
	if not can_make_golden(engine,p):return
	var rec=record(engine,p)
	rec["golden"]=true
	engine.emit("DeityMadeGolden",int(p.id),{"id":card_id(engine,p)})

static func stats(engine,p: Dictionary) -> Vector2i:
	var id=card_id(engine,p)
	if id.is_empty():return Vector2i.ZERO
	for unit in U.board(engine,p):
		if str(unit.def_id)==id and int(unit.health)>0:
			return Vector2i(int(unit.attack),int(unit.get("max_health",unit.health)))
	var definition=engine.content.get_def(id)
	var bonus=p.get("deity_bonus",{})
	return Vector2i(int(definition.get("attack",0))+int(bonus.get("attack",0)),int(definition.get("health",0))+int(bonus.get("health",0)))

# Progress shown on the HUD / inspector.
static func progress(engine,p: Dictionary) -> Dictionary:
	var rec=record(engine,p)
	if rec.is_empty():return {}
	var id=card_id(engine,p);var need=threshold(id)
	var alive=has_deity_on_board(engine,p,id)
	var current=int(rec.get("sacrifices",0))
	return {"id":id,"golden":bool(engine.content.get_def(id).get("golden",false)),"need":need,"current":need if alive else clampi(current,0,need),"sacrifices":current,"awakened":int(rec.get("awakened",0)),"alive":alive,"sleeping":bool(rec.get("sleeping",false))}

# ------------------------------------------------------------------ death / awaken
static func on_friendly_death(engine,p: Dictionary,dead: Dictionary,slot: int) -> void:
	var rec=record(engine,p)
	if rec.is_empty() or is_deity(engine,dead):return
	var id=card_id(engine,p)
	if slot<0 or not U.tribe(engine,dead,TRIBE) or bool(rec.get("awake_this_combat",false)):return
	if family(id)==NZOTH and has_deity_on_board(engine,p,id):return
	var need=threshold(id)
	rec["sacrifices"]=int(rec.get("sacrifices",0))+1
	engine.emit("DeityProgress",int(p.id),{"id":id,"sacrifices":int(rec.sacrifices),"threshold":need})
	if int(rec.sacrifices)>=need and not has_deity_on_board(engine,p,id):awaken(engine,p,id,slot)

static func has_deity_on_board(engine,p: Dictionary,id: String) -> bool:
	for c in U.board(engine,p):
		if str(c.get("def_id",""))==id and int(c.get("health",1))>0:return true
	return false

static func awaken(engine,p: Dictionary,id: String,slot: int) -> void:
	var ctx=engine.combat_context
	if ctx.is_empty():return
	var side=ctx.players.find(p);var board=ctx.boards[side]
	if not U.summon_space(engine,p,{"def_id":id}):return
	var card=engine.make_card(id,int(p.id))
	if mult(engine,card)>1:engine.exclude_gold_reward(card,"deity")
	var unit=engine.Combat.unit(engine,card)
	# Stats banked on the player (battlecries/rallies/tavern spells aimed at the
	# Deity) are applied the moment it arrives, before C'Thun splits.
	var banked=p.get("deity_bonus",{})
	if int(banked.get("attack",0))!=0 or int(banked.get("health",0))!=0:U.local_buff(engine,unit,int(banked.attack),int(banked.health))
	unit["deity_awakened"]=true
	unit["deity_stats_banked"]={"attack":int(unit.get("attack",0)),"health":int(unit.get("health",0))}
	var at=clampi(slot,0,board.size())
	board.insert(at,unit)
	var rec=record(engine,p);rec["awakened"]=int(rec.get("awakened",0))+1;rec["sleeping"]=false;rec["sacrifices"]=0
	rec["awake_this_combat"]=true
	U.summoned(engine,p,unit)
	engine.emit("DeityAwakened",int(p.id),{"id":id,"slot":at,"instance_id":unit.instance_id})
	if family(id)==CTHUN:split_stats(engine,p,unit)

static func split_stats(engine,p: Dictionary,unit: Dictionary) -> void:
	var others=U.board(engine,p).filter(func(c):return int(c.instance_id)!=int(unit.instance_id) and int(c.get("health",1))>0)
	if others.is_empty():return
	var multiplier=mult(engine,unit)
	var total_a=int(unit.get("attack",0))*multiplier;var total_h=int(unit.get("max_health",unit.get("health",0)))*multiplier
	var each_a=total_a/others.size();var each_h=total_h/others.size()
	var rem_a=total_a-each_a*others.size();var rem_h=total_h-each_h*others.size()
	for i in others.size():
		var a=each_a+(1 if i<rem_a else 0);var h=each_h+(1 if i<rem_h else 0)
		U.local_buff(engine,others[i],a,h)
	engine.emit("DeitySplitStats",int(p.id),{"instance_id":unit.instance_id,"targets":others.size()})

# ------------------------------------------------------------------ Y'Shaarj revival
# Resolve the deathrattle by re-summoning the first 2 or 4 non-Deity Aberrations that
# died this combat with their maximum stats, at the dead Deity's slot.
static func revive_deaths(engine,p: Dictionary,dead: Dictionary,e: Dictionary,index: int) -> Array:
	var ctx=engine.combat_context
	if ctx.is_empty():return []
	var side=ctx.players.find(p);var board=ctx.boards[side]
	var amount=2*mult(engine,dead)
	var offset=0;var revived=[]
	for record_death in ctx.get("deaths",[]):
		if offset>=amount:break
		if int(record_death.get("owner",-1))!=int(p.id):continue
		var probe={"def_id":str(record_death.get("def_id",""))}
		if record_death.has("creation_parts"):
			probe["creation_parts"]=record_death.creation_parts
			probe["type_override"]=record_death.type_override
		if is_deity(engine,probe) or not U.tribe(engine,probe,TRIBE):continue
		if not U.summon_space(engine,p,probe):
			offset+=1
			continue
		var token=engine.Combat.unit(engine,engine.Creation.fresh(engine,probe,int(p.id)))
		token.attack=int(record_death.get("max_attack",token.get("attack",1)))
		token.health=int(record_death.get("max_health",token.health));token.max_health=token.health
		token["instance_id"]=int(engine.state.next_instance);engine.state.next_instance+=1
		board.insert(mini(index+offset,board.size()),token)
		offset+=1;revived.append(token)
		U.summoned(engine,p,token)
		engine.emit("MinionSummoned",int(p.id),{"instance_id":token.instance_id,"origin":"deity_revive"})
		engine.emit("DeityRevived",int(p.id),{"instance_id":token.instance_id})
	return revived

static func mult(engine,c: Dictionary) -> int:
	return 2 if engine.content.get_def(str(c.get("def_id",""))).get("golden",false) else 1

static func reset_combat_progress(engine,p: Dictionary) -> void:
	var rec=record(engine,p)
	if rec.is_empty():return
	rec["sacrifices"]=0
	rec["sleeping"]=false
	rec.erase("awake_this_combat")
	rec.erase("last_slot")

static func on_bought(engine,p: Dictionary,card: Dictionary) -> void:
	pass

static func execute(engine,p: Dictionary,e: Dictionary,target: Dictionary) -> bool:
	if e.get("handler","")!="round_deity":return false
	if e.get("op","")=="sleep" and U.is_combat(engine) and target.get("deity_awakened",false) and target.get("def_id","")==card_id(engine,p):
		var rec=record(engine,p)
		if not rec.get("sleeping",false):
			var board=U.board(engine,p)
			var index=engine.find_index(board,int(target.instance_id))
			if index>=0 and int(target.health)>0:board.remove_at(index)
			rec["sleeping"]=true;rec["sacrifices"]=0;rec.erase("awake_this_combat")
			engine.emit("DeitySlept",int(p.id),{"id":str(target.def_id)})
	return true
