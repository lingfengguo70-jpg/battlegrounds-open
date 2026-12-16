extends RefCounted

const AURAS={"battlecry":"BG_LOE_077","deathrattle":"BG25_354","turn_end":"BG26_ICC_901"}
static func times(engine,p: Dictionary,trigger_name: String) -> int:
	var result=1
	var cards=p.board
	# Indexed access only: iterating combat players yields untyped Dictionaries.
	var players: Array = engine.combat_context.get("players",[])
	for index in players.size():
		if int(players[index].get("id",-1))==int(p.id):
			cards=engine.combat_context.boards[index]; break
	for c in cards:
		if c.has("health") and int(c.health)<=0: continue
		var d=engine.content.get_def(c.def_id)
		if str(d.get("base_id",d.id))!=str(AURAS.get(trigger_name,"")): continue
		var extra=2 if d.get("golden",false) else 1
		if trigger_name=="deathrattle": result+=extra
		else: result=maxi(result,1+extra)
	if trigger_name=="turn_end":
		result*=1+engine.Buddies.total(engine,cards,"lucifron_end")
		result+=p.trinkets.filter(func(v):return v.id=="BG32_MagicItem_367").size()
	if trigger_name=="battlecry":result+=int(p.get("r134",{}).get("battlecry",0))
	for pair in [["battlecry","BG27_Reward_802"],["deathrattle","BG27_Reward_803"],["turn_end","BG24_Reward_130"]]:
		if trigger_name==pair[0]:result+=engine.R135.active(engine,p,pair[1]).size()
	return result
static func battlecry_times(engine,p: Dictionary,card: Dictionary,activations: int=1,consume: bool=false) -> int:
	return activations*times(engine,p,"battlecry")+engine.Dragons.extra_battlecry(engine,p,card,activations,consume)
static func effects(engine,card: Dictionary) -> Array:
	var definition=engine.play_definition(card)
	
	if card.has("learned_spell") and engine.Quilboar.choice(definition):definition=engine.content.get_def(card.def_id)
	var result=definition.effects.duplicate(true)
	for attached in card.get("attached_effects",[]):
		if not attached.has("expires_round") or int(attached.expires_round)>int(engine.state.round):
			result.append(attached.duplicate(true))
	return result
static func deathrattle_effects(engine,card: Dictionary) -> Array:
	var selected=effects(engine,card).filter(func(e):return e.get("trigger","")=="deathrattle")
	# BG31_809 stores the two steps of its single Deathrattle in adjacent rows.
	for index in range(selected.size()-1,0,-1):
		var growth=selected[index-1]
		var summon=selected[index]
		if growth.get("op","")=="beetle_growth" and summon.get("op","")=="summon" and summon.get("id","")=="BG28_603t":
			growth["beetle_summon"]=summon
			selected.remove_at(index)
	# Gifts stay on the instance; derive one batch so copied/attached effects do
	# not duplicate them. The normal trigger expansion owns all repetitions.
	if engine.Gifts.has_deathrattle(engine,card):selected.append({"handler":"gift_deathrattle","trigger":"deathrattle"})
	return selected
static func has_deathrattle(engine,card: Dictionary) -> bool:
	return not deathrattle_effects(engine,card).is_empty()
static func has_battlecry(engine,card: Dictionary) -> bool:
	return effects(engine,card).any(func(e):return e.get("trigger","")=="battlecry")
static func has_rally(engine,card: Dictionary,with_attack_target: bool=true) -> bool:
	# Both legacy Rally effects require a defender selected by a real attack.
	return effects(engine,card).any(func(e):return e.get("trigger","")=="rally" or with_attack_target and e.get("op","") in ["remove_keywords","steal_attack"]) or engine.card_gifts(card).any(func(g):return int(g.id) in [8,22,31])
static func can_trigger_rally(engine,card: Dictionary) -> bool:
	return not engine.content.get_def(card.def_id).get("rally_requires_attack",false) and has_rally(engine,card,false)
static func adjacent_instances(board: Array,position: int) -> Array:
	if position<0 or position>=board.size():return []
	var result=[]
	for index in [position-1,position+1]:
		if index>=0 and index<board.size():result.append(int(board[index].instance_id))
	return result
static func expanded(engine,p: Dictionary,card: Dictionary,trigger_name: String) -> Array:
	var result=[]
	var selected=deathrattle_effects(engine,card) if trigger_name=="deathrattle" else effects(engine,card).filter(func(e):return e.get("trigger","")==trigger_name)
	for unused in times(engine,p,trigger_name): result.append_array(selected.duplicate(true))
	if trigger_name=="deathrattle" and not selected.is_empty() and not engine.combat_context.is_empty():
		for item in p.trinkets:
			if not item.get("combat_used",false) and engine.content.get_def(item.id).effects.any(func(e):return e.handler=="first_deathrattle"):
				item["combat_used"]=true;result.append_array(selected.duplicate(true))
	return result
