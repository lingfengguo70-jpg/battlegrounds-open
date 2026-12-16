extends RefCounted
const ExternalText = preload("res://domain/resources/external_content.gd")
const TimewarpMinions = preload("res://domain/rules/timewarp_minion_effects.gd")

static func remaining(limit: int,progress: int) -> int:
	return maxi(0,limit-progress)
static func replace_remaining(text: String,n: int) -> String:
	return text+"\n"+ExternalText.named("status.remaining",{"remaining":n},str(n))
static func minion_body(d: Dictionary,c: Dictionary,registry = null,round_number: int = 1) -> String:
	var text=str(d.get("text",""))
	if c.get("zerg_fixed",false):
		text=text.trim_suffix(" (Morphs each turn!)").trim_suffix("（每回合变异！）")
	for e in d.get("effects",[]):
		if e.get("op","")=="scaling_rally_all" and d.get("_external_text",false):
			var base=int(e.amount)
			var current=int(c.get("scaling_total",base))
			text=text.replace("+%d/+%d" % [base,base],"+%d/+%d" % [current,current])
		if not d.get("_guide_text",false):
			if e.get("op","")=="spend_wind":text=replace_remaining(text,remaining(7,int(c.get("spend_progress",0))))
			if e.get("op","")=="thunder":text=text.trim_suffix("（还剩3张！）")
			if e.get("op","")=="spend_quilboar_gems":text=replace_remaining(text,remaining(int(e.threshold),int(c.get("timewarp_flat_tusk_spent",0))))
		if e.get("op","")=="damaged_gem_power" and not d.get("_external_text",false):
			text=replace_remaining(text,remaining(int(e.limit),int(c.get("timewarp_piper_hits",0))))
		if e.get("op", "") == "summoned_beast_growth":
			text = effect_stats(text, TimewarpMinions.jungle_bonus({}, e), TimewarpMinions.jungle_bonus(c, e))
		if e.get("op", "") == "extra_tavern_stock" and e.has("stat_bonus"):
			text = effect_stats(text, Vector2i.ONE * int(e.stat_bonus), Vector2i.ONE * TimewarpMinions.kiljaeden_bonus(c, e))
		if e.get("op", "") == "phalanx_menagerie":
			text = effect_stats(text, Vector2i.ONE * int(e.amount), Vector2i.ONE * TimewarpMinions.phalanx_bonus(c, e))
		if e.get("op", "") == "sergeant_warband_health":
			var health = TimewarpMinions.sergeant_health(c, e)
			if text.is_empty():
				text = "+%d 生命值" % health
			elif health != int(e.health):
				text += "\n当前亡语 +%d 生命值" % health
	if registry != null:
		for attached in c.get("attached_effects", []):
			if attached.has("copied_deathrattle_id") and int(attached.expires_round) > round_number:
				var origin = registry.get_def(str(attached.copied_deathrattle_id))
				text += "\n本回合复制的亡语：%s" % origin.name
			if attached.get("op", "") != "graverobber_summon" or int(attached.expires_round) <= round_number:
				continue
			var victim = registry.get_def(str(attached.saved.def_id)).get("name", attached.saved.def_id)
			var remaining_text = "亡语：召唤一个%s的复制。" % victim if int(attached.amount) == 1 else "亡语：召唤%d个%s的复制。" % [int(attached.amount), victim]
			text += ("\n" if not text.is_empty() else "") + remaining_text + "（直到下回合）"
	if c.has("cruiser_upgrades"):
		var upgrades := cruiser_upgrades(c)
		if not upgrades.is_empty():
			text += "\n" + upgrades
	return text

static func minion_progress_parameters(d: Dictionary,c: Dictionary={},round_number: int=1) -> Dictionary:
	if not d.get("_external_text",false):return {}
	for e in d.get("effects",[]):
		var op=str(e.get("op",""))
		if c.is_empty() and op not in ["cast_summon_skeleton","mission"]:continue
		match op:
			"conjurer":
				if d.get("_guide_text",false):return {"display_text":str(d.text)}
			"upgrade_effect":
				if d.get("_guide_text",false):
					var tier=int(c.get(e.field,e.initial))
					return {"display_text":str(d.text)+"\n当前奖励：%d星" % tier}
			"spend_quilboar_gems":
				if d.get("_guide_text",false):
					var spent=int(c.get("timewarp_flat_tusk_spent",0))
					return {"threshold":int(e.threshold),"progress":spent,"remaining":remaining(int(e.threshold),spent)}
			"copy_cast_tavern_spell":
				if not d.get("_guide_text",false):continue
				var used=int(c.get("timewarp_tavern_copy_uses",0)) if int(c.get("timewarp_tavern_copy_round",-1))==round_number else 0
				return {"display_text":str(d.text)+"\n"+ExternalText.phrase("guide.round_remaining", "本轮剩余%d次") % remaining(int(e.limit),used)}
			"mission":
				var text=str(d.text)
				var progress=c.get("mission",{})
				var suffix=text.rfind("（还剩")
				if suffix>=0 and text.ends_with("！）"):text=text.left(suffix)
				if not progress.is_empty():
					var left=maxi(0,int(progress.threshold)-int(progress.progress))
					text+="\n已达成" if progress.get("complete",false) else "\n还剩%d次" % left
				return {"display_text":text}
			"cast_summon_skeleton":
				var limit=int(e.get("limit",3))
				var amount="两个" if d.get("golden",false) else "一个"
				var text="自身成为施法目标 → 召唤%s 1/1 骷髅。" % amount
				if c.is_empty():return {"display_text":text+"\n每回合限%d次。" % limit}
				var used=int(c.get("sk_count",0)) if int(c.get("sk_round",-1))==round_number else 0
				return {"display_text":text+"\n本回合还剩%d次。" % maxi(0,limit-used)}
			"damaged_gem_power":
				var limit=int(e.limit)
				var text=str(d.text).trim_suffix("（每场战斗限%d次。）" % limit)
				var left=remaining(limit,int(c.get("timewarp_piper_hits",0)))
				return {"display_text":text+"\n本场战斗还剩%d次。" % left}
			"spell_on_self_get_ooze","gem_target_resilient","discard_copy_card":
				var limit=int(e.limit)
				var text=str(d.text).trim_suffix("（每回合限%d次。）" % limit)
				var counter="ooze_cast"
				if op=="gem_target_resilient":counter="timewarp_endurer"
				if op=="discard_copy_card":counter="discard_copy"
				var used=0
				if int(c.get(counter+"_round",-1))==round_number:
					used=int(c.get(counter+("_count" if counter=="ooze_cast" else "_used"),0))
				return {"display_text":text+"\n本回合还剩%d次。" % remaining(limit,used)}
			"minion_play_spell3":
				var left=int(e.threshold)-int(c.get("play3_count",0))
				return {"display_text":str(d.text).replace("还剩%d张" % int(e.threshold),"还剩%d张" % left)}
	return {}

static func cruiser_upgrades(c: Dictionary) -> String:
	var lines: Array[String] = []
	for effect in c.get("attached_effects", []):
		var amount := int(effect.get("amount", 0))
		match effect.get("op", ""):
			"cruiser_opening":
				var shots := 2 if "i" in c.cruiser_upgrades else 1
				lines.append(ExternalText.ui("ui.starcraft.yamato", "开场 · 敌方生命最高者受到 %d 点伤害，重复 %d 次。") % [amount, shots])
			"cruiser_rally":
				lines.append(ExternalText.ui("ui.starcraft.ballistics", "进击 · 其余友军攻击 +%d") % amount)
			"cruiser_death":
				lines.append(ExternalText.ui("ui.starcraft.reactor", "亡语 · 左一 +%d/+%d") % [amount, amount])
			"cruiser_magnetic":
				lines.append(ExternalText.ui("ui.starcraft.bunker", "回合末 · 随机磁力机械入手 ×1"))
	if "f" in c.cruiser_upgrades:
		lines.append(ExternalText.ui("ui.starcraft.construction", "本回合首次舰船升级免付费用"))
	if "j" in c.cruiser_upgrades and c.get("enhanced_reborn_available", false):
		lines.append(ExternalText.ui("ui.starcraft.reborn", "复生 · 满生命并保留附加效果"))
	return "\n".join(lines)

static func effect_stats(text: String, base: Vector2i, current: Vector2i) -> String:
	var shown = "+%d/+%d" % [current.x, current.y]
	if text.is_empty():
		return shown
	if current == base:
		return text
	return text + "\n当前加成 " + shown

static func buddy_parameters(d: Dictionary,c: Dictionary,round_number: int = 1) -> Dictionary:
	if not d.get("buddy", false):return {}
	var text := str(d.text)
	var guide := bool(d.get("_guide_text", false))
	for effect in d.effects:
		var amount := int(effect.get("amount", 0))
		match effect.get("op", ""):
			"akali_copy":
				if amount == 2:
					if guide:
						text += "\n下轮结束时复制" if int(c.get("buddy_akali_turns", 0)) == 0 else "\n这回合结束时复制"
						continue
					var countdown := ExternalText.ui("ui.buddy.akali_next_turn", "(2 turns left!)") if int(c.get("buddy_akali_turns", 0)) == 0 else ExternalText.ui("ui.buddy.akali_this_turn", "(End of this turn!)")
					text += " " + countdown
			"serenader_stats":
				if guide:
					text += "\n本轮加生命值" if round_number % 2 == 0 else "\n本轮加攻击力"
				elif round_number % 2 == 0:
					var share := "本单位的一半" if amount == 1 else "本单位的全部"
					text = ExternalText.ui("ui.buddy.serenader_health." + str(amount), "技能目标增加生命值（%s），下轮改为攻击。" % share)
			"golden_triple_choice":
				var used := int(c.get("buddy_triple_used", 0)) if int(c.get("buddy_triple_round", -1)) == round_number else 0
				var left := maxi(0, amount - used)
				if guide:text += "\n" + ExternalText.phrase("guide.round_remaining", "本轮剩余%d次") % left
				text = text.replace("（还剩%d张！）" % amount, "（还剩%d张！）" % left).replace("(%d left!)" % amount, "(%d left!)" % left)
			"tychus_upgrade":
				var left := int(effect.threshold) - int(c.get("buddy_tychus_spells", 0))
				if guide:text += "\n再施放%d个酒馆法术即可领取" % left
				text = text.replace("还剩2个", "还剩%d个" % left).replace("(2 left!)", "(%d left!)" % left)
			"monkey_bananas":
				var cast_count := int(c.get("buddy_monkey_spells", 0))
				var bananas := amount * (1 + cast_count / 2)
				if guide:text += "\n当前可分配%d次，再施法%d次提高" % [bananas, 2 - cast_count % 2]
				text = text.replace("喂给你的随从%d根" % amount, "喂给你的随从%d根" % bananas)
				text = text.replace("feed %d Banana" % amount, "feed %d Banana" % bananas)
				text = text.replace("还剩2个", "还剩%d个" % (2 - cast_count % 2)).replace("(2 left!)", "(%d left!)" % (2 - cast_count % 2))
			"elekk_play", "burth_discover":
				var key := "buddy_elekk_count" if effect.op == "elekk_play" else "buddy_burth_count"
				var gain := amount * (1 + int(c.get(key, 0)))
				text = text.replace("+%d/+%d" % [amount, amount], "+%d/+%d" % [gain, gain])
			"frogs_bought":
				var left := int(c.get("buddy_frogs_left", 9))
				if guide:text += "\n剩余%d张" % left
				text = text.replace("还剩9张", "还剩%d张" % left).replace("(9 left!)", "(%d left!)" % left)
	return {"display_text": text} if text != str(d.text) else {}

static func protoss_parameters(d: Dictionary,c: Dictionary={}) -> Dictionary:
	for e in d.get("effects",[]):
		if e.get("op", "") in ["carrier_interceptor", "colossus_splash"]:
			var amount = TimewarpMinions.protoss_power(c, e)
			var text = str(d.get("text", ""))
			if d.get("_external_text", false):
				return {"display_text": text.replace("{1}", str(amount))}
			var value = "%d/%d" % [amount, amount] if e.op == "carrier_interceptor" else str(amount)
			return {"display_text": text + " · " + value}
	return {}

static func timewarp_parameters(d: Dictionary,p: Dictionary,c: Dictionary={}) -> Dictionary:
	for e in d.get("effects",[]):
		if e.get("op", "") == "senior_scout_discover":
			var initial = int(e.initial)
			var tier = int(c.get("discovery_tier", initial))
			var text = str(d.get("text", ""))
			if text.is_empty() or text.begins_with("说明待补充 · "):
				var amount = "两张" if int(e.amount) == 2 else "一张"
				text = "出售 · 发现%s带赐福的 %d 星随从，星级逐回合提高。" % [amount, tier]
			elif tier != initial:
				var updated = text.replace("等级%d" % initial, "等级%d" % tier).replace("Tier %d" % initial, "Tier %d" % tier)
				text = updated if updated != text else text + "\n当前发现等级%d" % tier
			return {"display_text": text}
		if e.get("op", "") == "wallow_discover":
			var text = str(d.get("text", ""))
			if text.is_empty() or text.begins_with("说明待补充 · "):
				var amount = "两张" if int(e.amount) == 2 else "一张"
				text = "发动（%d）：按己方主种族发现%s带赐福的随从，最低 %d 星。" % [int(e.cost), amount, int(e.min_tier)]
			return {"display_text": text}
		if e.get("op", "") == "boar_reward":
			var threshold=int(e.threshold)
			var progress=int(p.get("timewarp_boar_deaths",0))%threshold
			var left=threshold-progress
			var text=str(d.get("text",""))
			return {"threshold":threshold,"progress":progress,"remaining":left,"display_text":text.replace("还剩0只", "还剩%d只" % left).replace("(0 left!)", "(%d left!)" % left)}
	return {}

static func _computed_trinket_body(d: Dictionary,item: Dictionary,p: Dictionary,round_number: int) -> String:

	if d.effects.any(func(e):return e.get("handler","")=="round13_item"):return preload("res://ui/round13_presentation.gd").item(d,item,p,round_number)
	if d.effects.any(func(e):return e.get("handler","")=="round12"):return preload("res://ui/beast_presentation.gd").item(d,item,p)
	if d.effects.any(func(e):return e.get("handler","")=="round10"):return preload("res://ui/demon_presentation.gd").body(d,item,p,round_number)
	if d.effects.any(func(e):return e.get("handler","")=="round7"):return preload("res://ui/naga_presentation.gd").item(d,item,p,round_number)
	var text=str(d.get("text",""))
	var states=[]
	for e in d.get("effects",[]):
		match str(e.get("op",e.get("handler",""))):
			"progress":
				if not d.get("_guide_text",false):text=replace_remaining(text,remaining(int(e.threshold),int(item.get("progress",0))))
			"bound_gold":states.append(ExternalText.phrase("ui_dynamic_state_presentation.trinket_body.694c087be978", "说明待补充") if item.get("gold_used",false) else ExternalText.phrase("ui_dynamic_state_presentation.trinket_body.b19c1277a132", "说明待补充"))
			"heart":
				if not d.get("_guide_text",false):text=replace_remaining(text,remaining(int(e.threshold),int(item.get("death_progress",0))))
			"mech_death_reward":
				var left=maxi(0,int(e.threshold)-int(item.get("death_progress",item.get("avenge_round14",0))))
				text=text.replace("还剩%d个" % int(e.threshold),"还剩%d个" % left)
			"satellite_card":
				var base=int(e.get("base_stats",6))
				var count=int(p.get("timewarp_nalaa_spells_this_turn",0))
				var size=base*(1+count)
				text=text.replace("%d/%d" % [base,base],"%d/%d" % [size,size])
			"summon_shield","reborn_copy":states.append(ExternalText.phrase("ui_dynamic_state_presentation.trinket_body.c0b219a46ae9", "说明待补充 · %d") % remaining(int(e.limit),int(item.get("combat_uses",0))))
			"avenge_spell":states.append(ExternalText.phrase("dynamic_state_presentation.85fa06a7451b", "说明待补充 · %d") % remaining(4,int(item.get("avenge_avenge_spell",0))))
	if str(item.get("bound_tribe",""))!="":states.append(ExternalText.phrase("ui_dynamic_state_presentation.trinket_body.edc179c9b3d7", "说明待补充")+str(item.bound_tribe))
	return text+("\n"+" · ".join(states) if not states.is_empty() else "")
static func trinket_summary(d: Dictionary,item: Dictionary,round_number: int) -> String:
	if d.id=="BG30_MagicItem_707":return ExternalText.phrase("ui_dynamic_state_presentation.trinket_summary.af029d73541b", "距奖励还有%d轮") % maxi(0,int(item.get("r134_due",round_number))-round_number)
	if d.id=="BG35_MagicItem_812":return ExternalText.phrase("ui_dynamic_state_presentation.trinket_summary.251068b91e21", "三级奖励")
	if d.id=="BG30_MagicItem_994":return ExternalText.phrase("dynamic_state_presentation.265c626d0c3d", "每轮转盘")
	if d.effects.any(func(e):return e.get("handler","")=="round13_item"):return preload("res://ui/round13_presentation.gd").summary(d,item,round_number)
	if d.effects.any(func(e):return e.get("handler","")=="round10"):return preload("res://ui/demon_presentation.gd").progress(d,item,{},round_number)
	for e in d.get("effects",[]):
		match str(e.get("op",e.get("handler",""))):
			"progress":return ExternalText.phrase("ui_dynamic_state_presentation.trinket_summary.a5edb8ead6b5", "还差%d次%s") % [remaining(int(e.threshold),int(item.get("progress",0))),ExternalText.phrase("ui_dynamic_state_presentation.trinket_summary.fd1aea69e3fd", "打出") if e.trigger=="minion_played" else ExternalText.phrase("ui_dynamic_state_presentation.trinket_summary.a2ca9cddb0b2", "卖出")]
			"waterwheel":return ExternalText.phrase("ui_dynamic_state_presentation.trinket_summary.43b8a3892fff", "本轮还能领取%d次") % remaining(2,int(item.get("water_uses",0)) if int(item.get("water_round",0))==round_number else 0)
			"bound_gold":
				var tribe=str(item.get("bound_tribe",""))
				if not item.has("bound_tribe") or (d.get("_guide_text",false) and tribe.is_empty()):tribe=ExternalText.phrase("ui_dynamic_state_presentation.trinket_summary.3b3599bd2e58", "种族未定")
				return tribe+" · "+(ExternalText.phrase("ui_dynamic_state_presentation.trinket_summary.694c087be978", "已变金") if item.get("gold_used",false) else ExternalText.phrase("ui_dynamic_state_presentation.trinket_summary.b19c1277a132", "可变金"))
			"heart":return ExternalText.phrase("ui_dynamic_state_presentation.trinket_summary.e34ebe8b9b81", "还差%d次阵亡") % remaining(int(e.threshold),int(item.get("death_progress",0)))
	return ""
static func displayed_gifts(engine,c: Dictionary) -> Array:
	var result=engine.card_gifts(c).duplicate()
	
	
	var offered=int(c.get("r13_gift_id",0))
	if offered>0 and not result.any(func(g):return int(g.id)==offered):
		var gift={"id":offered,"progress":0,"acquired_round":int(engine.state.round)}
		if offered==2:
			gift["attack"]=3 if int(engine.state.round)>=5 else 2
			gift["health"]=4 if int(engine.state.round)>=5 else 3 if int(engine.state.round)==4 else 2
		result.append(gift)
	return result
static func gifts(engine,c: Dictionary,compact: bool=false,player: Dictionary={}) -> String:
	var lines=[];var counts={}
	for gift in displayed_gifts(engine,c):
		var id=int(gift.id);var definition={}
		for d in engine.content.definitions.values():
			if d.get("kind","")=="dark_gift" and int(d.get("numeric_id",-1))==id:definition=d;break
		var text=str(definition.get("text",""));var name=str(definition.get("name",ExternalText.phrase("ui_dynamic_state_presentation.gifts.7abe8d60fb3e", "说明待补充")+str(id)))
		if id==2:text=ExternalText.phrase("dynamic_state_presentation.f47dfe722a69", "说明待补充 · %d / %d") % [int(gift.get("attack",2)),int(gift.get("health",2))]
		if id in [9,11]:text+=ExternalText.phrase("dynamic_state_presentation.c70f46fae73e", "说明待补充 · %d") % (2-int(gift.get("progress",0)))
		if id==27:text+=ExternalText.phrase("ui_dynamic_state_presentation.gifts.52d27ebf0238", "说明待补充") if gift.get("doubled",false) else ExternalText.phrase("ui_dynamic_state_presentation.gifts.2aa5e4e4ae91", "说明待补充 · %d") % maxi(0,2-int(gift.get("progress",0)))
		text=ExternalText.describe(definition,gift,{},text,"body",{"threshold":2 if id in [9,11,27] else 0,"progress":int(gift.get("progress",0)),"remaining":maxi(0,2-int(gift.get("progress",0)))})
		if id in [12,13,14,29,30,32]:
			var owner=engine.state.players[int(c.owner)] if player.is_empty() else player
			if id in [14,32]:
				text=text.replace("已施放0个","已施放%d个" % int(owner.get("tavern_spell_count",0)))
			else:
				var counter="deathrattle_count" if id in [13,30] else "battlecry_count"
				text=text.replace("已触发0次","已触发%d次" % int(owner.get(counter,0)))
		var key=name+"："+text;counts[key]=int(counts.get(key,0))+1
	for key in counts:lines.append(str(key)+(" ×"+str(counts[key]) if int(counts[key])>1 else ""))
	if compact and not lines.is_empty():
		var attack=0;var health=0;var other=0
		for gift in displayed_gifts(engine,c):
			if int(gift.id)==6:attack+=3
			elif int(gift.id)==7:health+=3
			else:other+=1
		return ExternalText.phrase("ui_dynamic_state_presentation.gifts.0ed13f74bb0c", "说明待补充 · %d") % displayed_gifts(engine,c).size()+(ExternalText.phrase("ui_dynamic_state_presentation.gifts.af1598374e71", "说明待补充 · %d / %d") % [attack,health] if attack+health>0 else "")+(ExternalText.phrase("ui_dynamic_state_presentation.gifts.232c28c3737a", "说明待补充 · %d") % other if other>0 else "")
	return "\n".join(lines)

static func trinket_body(d: Dictionary,item: Dictionary,p: Dictionary,round_number: int) -> String:
	var body=_computed_trinket_body(d,item,p,round_number)
	var detail=trinket_summary(d,item,round_number)
	if d.get("_guide_text",false) and detail in body:detail=""
	var parameters={"round":round_number,"detail":detail}
	if d.get("_guide_text",false):parameters["threshold"]=0
	if d.get("_external_text",false) and d.effects.any(func(e):return e.get("op","") in ["mech_death_reward","satellite_card"]):
		parameters["display_text"]=body
	return ExternalText.describe(d,item,p,body,"body",parameters)
