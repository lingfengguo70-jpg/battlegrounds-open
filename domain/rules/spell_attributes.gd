extends RefCounted

static func base(effect: Dictionary) -> Vector2i:
	if effect.get("handler","")=="slaughter": return Vector2i(int(effect.get("amount",5)),0)
	return Vector2i(int(effect.get("attack",0)),int(effect.get("health",0)))
static func eligible(spell: Dictionary,effect: Dictionary) -> bool:
	var handler=str(effect.get("handler",""))
	if handler=="kwnum":return spell.get("is_tavern_spell",false) and effect.get("op","")=="invocation"
	if handler=="round11" and spell.get("id","")=="BG35_149":return spell.get("is_tavern_spell",false) and effect.get("op","")=="deep"
	if handler=="round10":return spell.get("is_tavern_spell",false) and effect.get("op","")=="perfect"
	if handler=="round6" and spell.get("id","")=="BG34_444":return effect.get("op","")=="refresh_growth"
	if handler=="round9":return spell.get("is_tavern_spell",false) and effect.get("op","") in ["pants","shop_growth","seafood","bounty_buff","left_buff","golden_buff","favor"]
	if handler=="round8":return spell.get("is_tavern_spell",false) and effect.get("op","") in ["target_buff","board_buff","random_buff","bread","time_delay","barrage"]
	if handler=="round7":return spell.get("is_tavern_spell",false) and effect.get("op","") in ["target_buff","board_spell","queen","tide","nature"]
	if handler=="slaughter": return true
	if handler=="shop_buff": return true
	if handler=="round16":return spell.get("is_tavern_spell",false) and effect.get("op","")=="blessed_attack"
	if handler=="round15" and effect.get("op","") in ["buff_dragons","breath_buff"]:return spell.get("is_tavern_spell",false)
	if handler=="round13" and effect.get("op","")=="tableware":return spell.get("is_tavern_spell",false)
	if handler in ["buff","grow_self","menagerie"]:
		return spell.get("is_tavern_spell",false) and (handler=="menagerie" or base(effect)!=Vector2i.ZERO)
	return false
static func grants_minion_stats(engine,spell: Dictionary) -> bool:
	if not spell.get("is_tavern_spell",false):return false
	for effect in spell.get("effects",[]):
		var op=str(effect.get("op",""))
		if eligible(spell,effect) or op in ["invoke","avalanche","eat_spell","transfer","left_attack","eot_self_grow_apply","beast_game_aura","dragons_eot_grow","blessed_attack"]:
			return true
		if op=="choice":
			for id in effect.get("ids",[]):
				var branch=engine.content.get_def(str(id)).duplicate()
				branch["is_tavern_spell"]=true
				if grants_minion_stats(engine,branch):return true
	return false
static func bonus(spell: Dictionary,effect: Dictionary,player: Dictionary) -> Vector2i:
	var global=player.get("spell_bonus_initial",Vector2i.ZERO) if spell.get("is_tavern_spell",false) else Vector2i.ZERO
	var applies=eligible(spell,effect)
	if not applies and global==Vector2i.ZERO: return Vector2i.ZERO
	var held: Vector2i=spell.get("held_buff",Vector2i.ZERO) if applies else Vector2i.ZERO
	return held+Vector2i(int(player.get("spell_bonus_attack",0))+int(spell.get("aura_attack",0))+int(global.x),int(player.get("spell_bonus_health",0))+int(spell.get("aura_health",0))+int(global.y))
static func value(spell: Dictionary,effect: Dictionary,player: Dictionary) -> Vector2i:
	return base(effect)+bonus(spell,effect,player)
