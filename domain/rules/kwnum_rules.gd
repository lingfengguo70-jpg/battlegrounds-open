extends RefCounted
"""Patch 37.2 keywords behind one neutral handler: "kwnum".

  op "invocation"  Elemental Invocation tavern spells: give stats; if the target is
                   an Elemental also grant an until-next-turn keyword (Taunt, Reborn,
                   Windfury or Divine Shield).
  op "mission"     MISSION -- a per-minion goal tracked across recruit and combat.
                   Fields: goal (see GOALS), threshold, reward (recruit-time rewards:
                   give / coins / keyword / buff). Progress lives on the card as
                   card["mission"]={progress,complete,round,...}; it survives combat.
  op "command_elements"  get all four Invocation tavern spells.
  op "deity_stat"  give your Deity +A/+H (minion battlecry/deathrattle/rally).
  op "spread_mission"  give a random friendly minion a Mission.

The catalog keeps every row neutral (ids/names stay placeholders); the rules only
read the effect dictionary.
"""
const RNG=preload("res://domain/rules/deterministic_rng.gd")
# Local shims keep this module out of the undead_rules preload cycle (m->u->m).

# Elemental Invocation tavern-spell ids (tiers 2-5). Keep in sync with catalog.json.
const EARTH="KW_INVOKE_EARTH"
const FIRE="KW_INVOKE_FIRE"
const AIR="KW_INVOKE_AIR"
const WATER="KW_INVOKE_WATER"
const COMMAND="KW_COMMAND_ELEMENTS"
const INVOCATIONS=[EARTH,FIRE,AIR,WATER]

const GOALS=["take_damage","deal_damage","times_attacked","buy_cards","friendly_deaths","divine_shield_lost","spells_on_self","bonus_keywords_gained","fill_board","eot_attack_gte","hand_entries","magnetic_self","combat_survived"]
const GOAL_NAMES={"take_damage":"受到伤害","deal_damage":"造成伤害","times_attacked":"被攻击","buy_cards":"购买卡牌","friendly_deaths":"友方阵亡","divine_shield_lost":"失去圣盾","spells_on_self":"施法于自身","bonus_keywords_gained":"获得额外关键词","fill_board":"满场","eot_attack_gte":"回合结束攻击力","hand_entries":"置入手牌","magnetic_self":"被磁力吸附机械","combat_survived":"战斗中存活"}

static func supports(d: Dictionary,e: Dictionary) -> bool:
	if e.get("handler","")!="kwnum":return false
	var kind=str(d.get("kind",""))
	var op=str(e.get("op",""))
	var trigger=str(e.get("trigger",""))
	if op=="invocation":return kind=="spell" and trigger in ["","spell_cast"]
	if op=="command_elements":return (kind=="spell" or kind=="minion") and trigger in ["","battlecry","sell","deathrattle","turn_end"]
	if op=="deity_stat":return kind=="minion" and trigger in ["battlecry","deathrattle","rally","turn_end","turn_start","activate","summoned"]
	if op=="deity_from_source":return kind=="minion" and trigger=="deathrattle"
	if op=="deity_copy_to_self":return kind=="minion" and trigger=="combat_start"
	if op=="spread_mission":return kind=="minion" and trigger in ["battlecry","deathrattle","rally","turn_end"]
	if op=="mission":return kind=="minion" and trigger in ["passive",""] and str(e.get("goal","")) in GOALS
	return false

static func legit(engine,c: Dictionary) -> bool:
	return not c.has("health") or int(c.health)>0
static func in_combat(engine) -> bool:
	return not engine.combat_context.is_empty()
static func player_board(engine,p: Dictionary) -> Array:
	if not engine.combat_context.is_empty() and p in engine.combat_context.players:
		return engine.combat_context.boards[int(engine.combat_context.players.find(p))]
	return p.board
static func local_buff(engine,c: Dictionary,a: int,h: int) -> void:
	if in_combat(engine) and c.has("attack"):
		c.attack+=a;c.health+=h;c.max_health=int(c.get("max_health",c.health-h))+h
		engine.R135.stat_gain(engine,c,a,h)
		engine.emit("CombatStatsChanged",int(c.get("owner",0)),{"instance_id":c.instance_id,"attack":a,"health":h})
	else:engine.buff(c,a,h)
static func is_invocation(id: String) -> bool:
	return id in INVOCATIONS

# A definition with a "mission" effect gets its mission on entry (make/summon/recruit).
# Idempotent: a card that already carries a mission is left untouched.
static func assign_from_definition(engine,p: Dictionary,c: Dictionary) -> void:
	if c.is_empty() or c.has("mission") or not c.has("def_id"):return
	for e in engine.content.get_def(c.def_id).effects:
		if e.get("handler","")=="kwnum" and e.get("op","")=="mission":
			assign(engine,p,c,str(e.get("goal","")),int(e.get("threshold",1)),e.get("reward",{}))
			return

static func migrate_mission(engine,c: Dictionary,old_id: String) -> void:
	var mission=c.mission
	var current_goal=str(mission.get("goal",""))
	if old_id in ["BG_SQUIRKY","BG_SQUIRKY_G"] and current_goal=="fill_board":
		c.erase("mission")
		return
	if old_id in ["KW_S15_B06816A7","KW_S15_B06816A7_G"] and current_goal=="deal_damage":
		mission["goal"]="take_damage"
	refresh_mission_reward(engine,c)

static func refresh_mission_reward(engine,c: Dictionary) -> void:
	var mission=c.get("mission",{})
	if mission.is_empty() or mission.get("complete",false):return
	for effect in engine.content.get_def(c.def_id).get("effects",[]):
		if effect.get("op","")=="mission" and effect.get("goal","")==mission.get("goal",""):
			mission["reward"]=normalize_numbers(effect.reward)
			return

static func inherit_triple_mission(engine,p: Dictionary,merged: Dictionary,materials: Array) -> void:
	assign_from_definition(engine,p,merged)
	if not merged.has("mission"):return
	var mission=merged.mission
	# Keep partial progress. Pending a client test with several unfinished copies,
	# keep the highest observed progress without synthesizing a completed mission.
	for material in materials:
		var previous=material.get("mission",{})
		if previous.get("goal","")!=mission.goal or previous.get("complete",false):continue
		var retained=clampi(int(previous.get("progress",0)),0,int(mission.threshold)-1)
		mission["progress"]=maxi(int(mission.progress),retained)

# ------------------------------------------------------------------ execution
static func execute(engine,p: Dictionary,e: Dictionary,target: Dictionary) -> bool:
	if e.get("handler","")!="kwnum":return false
	var source=engine.effect_source
	match str(e.get("op","")):
		"invocation":cast_invocation(engine,p,e,target)
		"command_elements":
			for id in INVOCATIONS:engine.receive_card(p,engine.make_card(id,int(p.id)),source)
		"deity_stat":
			var extra=int(e.get("per_discard",0))*engine.Aberrations.discards(engine,p)
			deity_stat(engine,p,{"attack":int(e.get("attack",0))+extra,"health":int(e.get("health",0))+extra})
		"deity_from_source":
			var printed: Vector2i=engine.stats(source)
			var gain=Vector2i(int(source.get("attack",printed.x)),int(source.get("max_health",printed.y)))*int(e.multiplier)
			deity_stat(engine,p,{"attack":gain.x,"health":gain.y})
		"deity_copy_to_self":
			var gain: Vector2i=engine.Deities.stats(engine,p)*int(e.multiplier)
			engine.buff(target,gain.x,gain.y)
		"spread_mission":spread_mission(engine,p,e)
		"mission":pass
		_:return false
	return true

static func is_elemental(engine,c: Dictionary) -> bool:
	return "元素" in engine.card_types(c) or "全部种族" in engine.card_types(c)

static func cast_invocation(engine,p: Dictionary,e: Dictionary,target: Dictionary) -> void:
	if target.is_empty() or not target.has("def_id"):return
	var gain=preload("res://domain/rules/spell_attributes.gd").value(engine.current_spell,e,p)
	engine.buff(target,gain.x,gain.y)
	var keyword=str(e.get("keyword",""))
	if not keyword.is_empty() and is_elemental(engine,target):
		engine.add_keyword(target,keyword,"next_turn")

static func deity_stat(engine,p: Dictionary,e: Dictionary) -> void:
	var amount=Vector2i(int(e.get("attack",0)),int(e.get("health",0)))
	# Awakened combat units disappear after combat. Keep their permanent bonus on the player.
	if not (p.board+p.hand).any(func(c):return is_deity(engine,c)):
		var bonus=p.get("deity_bonus",{})
		p["deity_bonus"]={"attack":int(bonus.get("attack",0))+amount.x,"health":int(bonus.get("health",0))+amount.y}
	for c in player_board(engine,p).duplicate():
		if is_deity(engine,c):local_buff(engine,c,amount.x,amount.y)
	for c in p.get("hand",[]).duplicate():
		if is_deity(engine,c):engine.buff(c,amount.x,amount.y)

static func spread_mission(engine,p: Dictionary,e: Dictionary) -> void:
	var options=player_board(engine,p).filter(func(c):return not c.has("mission") and int(c.get("health",1))>0)
	if options.is_empty():return
	var picked=options[RNG.next(engine.state.streams,"effects",options.size())]
	assign(engine,p,picked,"friendly_deaths",3,{"keyword":"DIVINE_SHIELD"})

static func assign(engine,p: Dictionary,c: Dictionary,goal_name: String,threshold: int,reward: Dictionary) -> void:
	c["mission"]={"goal":goal_name,"threshold":maxi(1,threshold),"reward":normalize_numbers(reward.duplicate(true)),"progress":0,"complete":false,"round":int(engine.state.round)}

# JSON loads whole numbers as float; keep reward ints as ints so a save roundtrip
# compares equal (the engine's restore normalize covers the other direction).
static func normalize_numbers(value):
	if value is float and value==floor(value):return int(value)
	if value is Array:
		var result=[]
		for x in value:result.append(normalize_numbers(x))
		return result
	if value is Dictionary:
		var result={}
		for key in value:result[key]=normalize_numbers(value[key])
		return result
	return value

static func is_deity(engine,c: Dictionary) -> bool:
	return engine.content.get_def(str(c.get("def_id",""))).get("deity",false)

# ------------------------------------------------------------------ mission tracking
static func mission_cards(engine,p: Dictionary) -> Array:
	return player_board(engine,p).filter(func(c):return c.has("mission") and not c.mission.get("complete",false) and int(c.get("health",1))>0)

static func goal(engine,c: Dictionary) -> String:
	return str(c.get("mission",{}).get("goal",""))

static func advance(engine,p: Dictionary,goal_name: String,amount: int) -> void:
	for c in mission_cards(engine,p):
		if goal(engine,c)==goal_name:advance_self(engine,p,c,amount)

static func advance_self(engine,p: Dictionary,c: Dictionary,amount: int) -> bool:
	if c.is_empty() or not c.has("mission") or c.mission.get("complete",false):return false
	var m=c.mission
	var threshold=int(m.get("threshold",1))
	m["progress"]=mini(int(m.get("progress",0))+amount,threshold)
	var complete=int(m.progress)>=threshold
	if complete:m["complete"]=true;m["round"]=int(engine.state.round)
	if in_combat(engine) and not p.get("is_ghost",false):
		var index=engine.find_index(p.board,int(c.instance_id))
		if index>=0:
			var original=p.board[index].get("mission",{})
			if original.get("goal","")==m.goal:
				original["progress"]=m.progress
				original["complete"]=complete
				original["round"]=int(m.get("round",engine.state.round))
	if not complete:return false
	engine.emit("MissionCompleted",int(p.id),{"instance_id":c.instance_id,"goal":str(m.get("goal",""))})
	if in_combat(engine):resolve_in_combat(engine,p,c)
	else:resolve_recruit(engine,p,c)
	return true

static func resolve_recruit(engine,p: Dictionary,c: Dictionary) -> void:
	var reward=c.mission.get("reward",{})
	grant_cards_and_coins(engine,p,c,reward)
	if reward.has("keyword"):engine.add_keyword(c,str(reward.keyword))
	if reward.has("attack") or reward.has("health"):engine.buff(c,int(reward.get("attack",0)),int(reward.get("health",0)))
	if reward.has("stat_multiplier"):
		var gain=engine.stats(c)*(int(reward.stat_multiplier)-1)
		engine.buff(c,gain.x,gain.y)
	if reward.get("grant_mission",false):spread_mission(engine,p,reward)
	if reward.has("warband_attack"):
		for minion in p.board.duplicate():engine.buff(minion,int(reward.warband_attack),int(reward.warband_health))
	if reward.has("coin_cap"):engine.increase_coin_cap(p,int(reward.coin_cap))
	apply_persistent_bonuses(engine,p,reward)
	if reward.has("discover_tier"):
		var tier=int(reward.discover_tier)
		var pool=engine.discovery_candidates(p,{"tier":tier},c)
		engine.resolve_discovery(p,pool,"round16_mission",int(reward.get("amount",1)),c,false,tier,true)
	grant_random_minions(engine,p,c,reward)

static func grant_cards_and_coins(engine,p: Dictionary,c: Dictionary,reward: Dictionary) -> void:
	if reward.has("give"):
		for unused in int(reward.get("amount",1)):engine.receive_card(p,engine.make_card(str(reward.give),int(p.id)),c)
	if reward.has("coins"):engine.gain_coins(p,int(reward.coins))
	if reward.get("triple_rewards",false):
		for unused in int(reward.amount):engine.grant_triple_reward_card(p,c)

static func grant_random_minions(engine,p: Dictionary,c: Dictionary,reward: Dictionary) -> void:
	var amount=int(reward.get("amount",1))
	if reward.has("random_minion_tier"):
		engine.Undead.random_cards(engine,p,{"tier":int(reward.random_minion_tier),"amount":amount},c)
	if reward.get("random_golden_demon",false):
		engine.Pirates.gold_cards(engine,p,{"tribe":"恶魔","amount":amount},c)
	if reward.get("random_magnetic",false):
		engine.Mechs.random_cards(engine,p,{"tribe":"机械","magnetic":true,"amount":amount},c)

static func apply_persistent_bonuses(engine,p: Dictionary,reward: Dictionary) -> void:
	if reward.has("undead_attack"):preload("res://domain/rules/undead_rules.gd").add_global(engine,p,int(reward.undead_attack))
	if reward.has("gem_attack") or reward.has("gem_health"):engine.Quilboar.enhance(engine,p,int(reward.get("gem_attack",0)),int(reward.get("gem_health",0)))
	var bonus: Dictionary=reward.get("tavern_spell_bonus",{})
	if not bonus.is_empty():
		engine.R16.add_spell_bonus(p,Vector2i(int(bonus.attack),int(bonus.health)))

static func resolve_in_combat(engine,p: Dictionary,c: Dictionary) -> void:
	var reward=c.mission.get("reward",{})
	if not p.get("is_ghost",false):
		grant_cards_and_coins(engine,p,c,reward)
		grant_random_minions(engine,p,c,reward)
	if reward.has("keyword"):engine.add_keyword(c,str(reward.keyword))
	if reward.has("attack") or reward.has("health"):local_buff(engine,c,int(reward.get("attack",0)),int(reward.get("health",0)))
	if reward.has("stat_multiplier"):
		var gain=Vector2i(int(c.attack),int(c.max_health))*(int(reward.stat_multiplier)-1)
		preload("res://domain/rules/undead_rules.gd").local_buff(engine,c,gain.x,gain.y,true)
	if reward.has("warband_attack") and not p.get("is_ghost",false):
		for minion in player_board(engine,p).duplicate():
			if int(minion.get("health",0))>0:
				preload("res://domain/rules/undead_rules.gd").local_buff(engine,minion,int(reward.warband_attack),int(reward.warband_health),true)
	apply_persistent_bonuses(engine,p,reward)

static func settle_after_combat(engine,p: Dictionary) -> void:
	if not p.get("is_ghost",false):
		for survivor in mission_cards(engine,p):
			if goal(engine,survivor)!="combat_survived":continue
			var index=engine.find_index(p.board,int(survivor.instance_id))
			if index>=0 and goal(engine,p.board[index])=="combat_survived":
				p.board[index].mission["survived_round"]=int(engine.state.round)
	var queued=p.get("mission_pending_rewards",[])
	p["mission_pending_rewards"]=[]
	for entry in queued:
		var source=entry.get("source",{})
		var reward=entry.get("reward",entry)
		grant_cards_and_coins(engine,p,source,reward)
		grant_random_minions(engine,p,source,reward)

# A surviving unit earns its reward on returning to regular recruitment.
static func pay_combat_survivors(engine,p: Dictionary) -> void:
	var last_round=int(engine.state.round)-1
	for card in p.board.duplicate():
		if goal(engine,card)!="combat_survived" or int(card.mission.get("survived_round",-1))!=last_round:continue
		card.mission.erase("survived_round")
		advance_self(engine,p,card,1)

# Progress display for the card detail panel and the keyword marker.
static func progress(engine,c: Dictionary) -> Dictionary:
	var m=c.get("mission",{})
	if m.is_empty():return {"complete":false,"lines":[]}
	var goal_name=goal(engine,c)
	var threshold=maxi(1,int(m.get("threshold",1)))
	var current=mini(threshold,int(m.get("progress",0)))
	var label=str(GOAL_NAMES.get(goal_name,goal_name))
	var complete=bool(m.get("complete",false))
	var lines=["使命 · %s %d/%d" % [label,current,threshold]]
	if complete:lines.append("已达成")
	return {"goal":goal_name,"progress":current,"threshold":threshold,"complete":complete,"lines":lines}

# ------------------------------------------------------------------ event hooks
# MatchEngine.commands call these; each is a no-op without a watching mission.
static func on_sell(engine,p: Dictionary,card: Dictionary) -> void:
	pass
static func on_minion_played(engine,p: Dictionary,card: Dictionary) -> void:
	assign_from_definition(engine,p,card)
static func on_bought(engine,p: Dictionary,card: Dictionary) -> void:
	if in_combat(engine) or not card.has("def_id"):return
	advance(engine,p,"buy_cards",1)

static func on_hand_entered(engine,p: Dictionary) -> void:
	if p.get("is_ghost",false):return
	for card in mission_cards(engine,p):
		if goal(engine,card)!="hand_entries":continue
		advance_self(engine,p,card,1)

static func on_magnetic_attached(engine,p: Dictionary,card: Dictionary) -> void:
	if goal(engine,card)!="magnetic_self" or not legit(engine,card) or card.mission.get("complete",false):return
	advance_self(engine,p,card,1)

static func on_board_full(engine,p: Dictionary) -> void:
	var board=player_board(engine,p)
	var cap=int(engine.combat_context.capacities[engine.combat_context.players.find(p)]) if in_combat(engine) else engine.capacity(board)
	if board.filter(func(card):return int(card.get("health",1))>0).size()>=cap:advance(engine,p,"fill_board",1)

static func on_attacked(engine,p: Dictionary,target: Dictionary) -> void:
	if goal(engine,target)=="times_attacked":advance_self(engine,p,target,1)

static func on_damage_taken(engine,target: Dictionary,amount: int) -> void:
	if goal(engine,target)=="take_damage":
		advance_self(engine,engine.Undead.board_player(engine,int(target.owner)),target,amount)

static func on_damage_dealt(engine,source: Dictionary,amount: int) -> void:
	if source.has("def_id") and goal(engine,source)!="deal_damage":return
	var owner=int(source.get("owner",-1))
	var instance=int(source.get("instance_id",-1))
	if owner<0 or instance<0:return
	var p=engine.Undead.board_player(engine,owner)
	var board=player_board(engine,p)
	var index=engine.find_index(board,instance)
	if index>=0 and goal(engine,board[index])=="deal_damage":advance_self(engine,p,board[index],amount)

static func on_friendly_death(engine,p: Dictionary,dead: Dictionary) -> void:
	if is_deity(engine,dead):return
	advance(engine,p,"friendly_deaths",1)

static func on_divine_shield_lost(engine,p: Dictionary,c: Dictionary) -> void:
	for card in mission_cards(engine,p):
		if goal(engine,card)=="divine_shield_lost":advance_self(engine,p,card,1)

static func on_bonus_keywords_gained(engine,p: Dictionary,c: Dictionary,keyword: String) -> void:
	if keyword not in engine.R133.WORDS and keyword not in ["STEALTH","POISONOUS","SUPER_WINDFURY"]:return
	for card in mission_cards(engine,p):
		if goal(engine,card)=="bonus_keywords_gained":advance_self(engine,p,card,1)

static func on_spell_on_self(engine,p: Dictionary,target: Dictionary) -> void:
	if target.is_empty():return
	for card in mission_cards(engine,p):
		if goal(engine,card)=="spells_on_self" and int(card.get("instance_id",-1))==int(target.get("instance_id",-2)):advance_self(engine,p,card,1)

static func on_turn_end(engine,p: Dictionary) -> void:
	if in_combat(engine):return
	for c in mission_cards(engine,p):
		if goal(engine,c)!="eot_attack_gte":continue
		var attack=engine.stats(c).x
		if attack>=int(c.mission.get("threshold",1)):advance_self(engine,p,c,int(c.mission.get("threshold",1)))
