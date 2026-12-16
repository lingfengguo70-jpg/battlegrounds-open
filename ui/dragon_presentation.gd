extends RefCounted
"""Neutral, computed card text for Dragon (龙) minions, tavern spells, trinkets and Alexstrasza."""
const ExternalText = preload("res://domain/resources/external_content.gd")

static func number(value: int) -> String:
	return "+"+str(value) if value>=0 else str(value)
static func body(d: Dictionary,c: Dictionary,p: Dictionary,rich: bool=false) -> String:
	if d.get("_external_text",false):return str(d.text)
	var lines=[str(d.get("text",""))]
	for e in d.get("effects",[]):
		if e.get("handler","")!="round15":continue
		match str(e.get("op","")):
			"value_double":lines.append("开场加成 · 攻击最低的两名友军各自攻血 ×2")
			"keep_combat":lines.append(ExternalText.phrase("ui_dragon_presentation.body.1a2b3c4d5e01", "本随从保留战斗所得的攻血与关键词"))
			"keeper":lines.append(ExternalText.phrase("ui_dragon_presentation.body.2b3c4d5e6f12", "相邻的龙保留战斗所得的攻血与关键词")+("（双倍）" if e.get("double",false) else ""))
			"mech_dragons":lines.append(ExternalText.phrase("ui_dragon_presentation.body.3c4d5e6f7a23", "战斗开始时：使 %d 条其他友方龙获得 %s/%s 与圣盾") % [int(e.get("amount",1)),number(int(e.get("attack",0))),number(int(e.get("health",0)))])
			"left_dragon":lines.append(ExternalText.phrase("ui_dragon_presentation.body.4d5e6f7a8b34", "开场 · 左起 %d 条龙 %s/%s，附加风怒") % [int(e.get("amount",1)),number(int(e.get("attack",0))),number(int(e.get("health",0)))])
			"rally_all":
				var amount=int(e.get("amount",1))
				lines.append(("战吼：" if e.trigger=="battlecry" else "战斗开始时：")+"使你的其他龙获得 %s/%s" % [number(int(e.attack)*amount),number(int(e.health)*amount)])
			"rally_buff":lines.append(ExternalText.phrase("ui_dragon_presentation.body.6f7a8b9cad56", "每当另一条友方龙攻击，使其获得 %s/%s") % [number(int(e.get("attack",0))),number(int(e.get("health",0)))])
			"attack_threshold_shield":lines.append(ExternalText.phrase("ui_dragon_presentation.body.7a8b9cadbe67", "一旦本随从攻击力达到 %d，获得圣盾") % int(e.get("amount",6)))
			"spell_health":lines.append(ExternalText.phrase("ui_dragon_presentation.body.8b9cadbecf78", "进击 · 本局酒馆法术生命加成 %s") % number(int(e.get("amount",1))))
			"whelps":
				var timing=""
				if e.trigger=="turn_start":timing="每回合开始时，"
				if e.trigger=="minion_played":timing="每打出 %d 张战吼随从牌，" % int(e.threshold)
				lines.append(timing+"随机获取 %d 张多彩幼龙" % int(e.get("amount",1)))
			"breath":lines.append(ExternalText.phrase("ui_dragon_presentation.body.adbecfd0e19a", "施放龙息"))
			"deal_damage":lines.append(ExternalText.phrase("ui_dragon_presentation.body.becfd0e1f2ab", "进击 · 按攻击力打击目标和 1 个邻位"))
			"breath_buff":lines.append(ExternalText.phrase("ui_dragon_presentation.body.cfd0e1f2a3bc", "使你的随从获得 %s/%s，龙与圣盾随从重复一次") % [number(int(e.get("attack",0))),number(int(e.get("health",0)))])
			"left_attack":lines.append(ExternalText.phrase("ui_dragon_presentation.body.d0e1f2a3b4cd", "开场 · 左一攻击 ×2"))
			"cast_spell":lines.append("战斗开始时：施放 %d 次闪亮的戒指" % int(e.amount))
			"scaling_rally_all":
				var total=number(int(c.get("scaling_total",e.amount)))
				lines.append(ExternalText.phrase("ui_dragon_presentation.body.e1f2a3b4c5de", "开场 · 己方龙 %s/%s；酒馆施法可提高加成") % [total,total])
			"battlecry_dragons":lines.append(ExternalText.phrase("ui_dragon_presentation.body.f2a3b4c5d6ef", "每当你触发战吼，使你的龙获得 %s/%s") % [number(int(e.get("attack",0))),number(int(e.get("health",0)))])
			"random_spells":lines.append(ExternalText.phrase("ui_dragon_presentation.body.03b4c5d6e7f0", "回合结束时：随机获取 %d 张酒馆法术") % int(e.get("amount",2)))
			"obtain_whelps":lines.append(ExternalText.phrase("ui_dragon_presentation.body.14c5d6e7f801", "发动（%d）：随机获取 %d 张低级龙") % [int(e.get("cost",1)),int(e.get("amount",1))])
			"rally_trigger":lines.append(ExternalText.phrase("ui_dragon_presentation.body.25d6e7f80912", "发动（%d）：一名友军执行进击 ×%d") % [int(e.get("cost",1)),int(e.get("amount",1))])
			"give":lines.append(ExternalText.phrase("ui_dragon_presentation.body.36e7f8091a23", "获取 %d 张卡牌") % int(e.get("amount",1)))
			"edges_buff":lines.append(ExternalText.phrase("ui_dragon_presentation.body.47f8091a2b34", "每当你触发战吼，你两端随从获得 %s/%s") % [number(int(e.get("attack",0))),number(int(e.get("health",0)))])
			"dragon_extra_battlecry":lines.append(ExternalText.phrase("ui_dragon_presentation.body.58091a2b3c45", "己方龙 · 战吼次数 +1"))
			"dragons_buff":lines.append(ExternalText.phrase("ui_dragon_presentation.body.691a2b3c4d56", "每当你使用一张牌，随机使一条友方龙获得 %s/%s") % [number(int(e.get("attack",0))),number(int(e.get("health",0)))])
			"edges_shield":lines.append(ExternalText.phrase("ui_dragon_presentation.body.7a2b3c4d5e67", "战斗开始时：你两端随从获得圣盾"))
			"attack_shield":lines.append(ExternalText.phrase("ui_dragon_presentation.body.8b3c4d5e6f78", "每当友方龙攻击，使其获得圣盾（每场 %d 次）") % int(e.get("limit",3)))
			"battlecry_extra":lines.append(ExternalText.phrase("ui_dragon_presentation.body.9c4d5e6f7a89", "每回合一次，一个战吼额外触发 %d 次") % int(e.get("amount",2)))
			"buff_dragons":pass
			_:pass
	if rich:return "[color=#ffd6a3]"+lines[0]+"[/color]\n"+"\n".join(lines.slice(1,lines.size()))
	return "\n".join(lines)
static func item(d: Dictionary,item: Dictionary,p: Dictionary={},round_number: int=1) -> String:
	var text=body(d,item,p,false)
	for e in d.get("effects",[]):
		if e.get("handler")=="round15" and e.get("op","")=="whelps" and int(e.get("threshold",0))>0:
			text=text.trim_suffix("（还剩%d张！）" % int(e.threshold))
			text+="\n"+ExternalText.phrase("ui_dragon_presentation.item.6f7a8b9cad01", "剩余 %d") % maxi(0,int(e.threshold)-int(item.get("battlecry_progress",0)))
		if e.get("handler")=="round15" and e.get("op","")=="battlecry_extra":
			var remaining=preload("res://domain/rules/dragon_rules.gd").drum_charges(item,e,round_number)
			text=text.trim_suffix("（还剩%d个！）" % int(e.threshold))
			text+="\n"+ExternalText.phrase("ui_dragon_presentation.item.7a8b9cadbe12", "本回合剩余次数 %d") % remaining
	return text
static func hero(engine,p: Dictionary) -> String:
	for handler in ["TB_BaconShop_HP_064", "TB_BaconShop_HP_041f"]:
		if engine.has_power(p,handler):return ExternalText.phrase("ui_dragon_presentation.hero.8b9cadbecf23", "发现一条龙。")
	return ""
