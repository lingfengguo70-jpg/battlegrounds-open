extends RefCounted
"""Neutral, computed card text for Mech (机械) minions, tavern spells and trinkets.

Every string here is a local placeholder describing the rule the engine applies; resource
packs replace it through their own templates/phrases.
"""
const ExternalText = preload("res://domain/resources/external_content.gd")

static func number(value: int) -> String:
	return "+"+str(value) if value>=0 else str(value)
static func body(d: Dictionary,c: Dictionary,p: Dictionary,rich: bool=false) -> String:
	var lines=[str(d.get("text",""))]
	for e in d.get("effects",[]):
		if d.get("_external_text",false):
			if d.get("_guide_text",false) and e.get("op","")=="mech_death_reward":lines.append("再阵亡%d个友军即可领取" % maxi(0,int(e.threshold)-int(c.get("death_progress",c.get("avenge_round14",0)))))
			if e.get("op","")=="volumizer":lines.append("本局扩音机加成 %s / %s" % [number(int(p.get("volumizer_attack",0))),number(int(p.get("volumizer_health",0)))])
			continue
		if e.get("handler","")=="magnetic":lines.append(ExternalText.phrase("ui_mech_presentation.body.5c0f0e9a12a1", "磁力"))
		if e.get("handler","")!="round14":continue
		match str(e.get("op","")):
			"random_volumizer":lines.append(("战吼" if e.get("trigger","")=="battlecry" else "亡语")+"：随机获取 %d 张磁力扩音机" % int(e.get("amount",1)))
			"volumizer":
				lines.append("首次出牌或磁力合体 · 本局扩音机 %s / %s" % [number(int(e.attack)),number(int(e.health))])
				lines.append("本局扩音机加成 %s / %s" % [number(int(p.get("volumizer_attack",0))),number(int(p.get("volumizer_health",0)))])
			"magnetic_buff":lines.append(ExternalText.phrase("ui_mech_presentation.body.0d0a4b3f7c11", "磁力吸附后，目标获得 %s / %s") % [number(int(e.get("attack",0))),number(int(e.get("health",0)))])
			"next_magnetic_multiply":lines.append(ExternalText.phrase("ui_mech_presentation.body.c1f4a90b6e23", "发动（1）：本回合对自身的下一次磁力吸附变为 %d 倍") % int(e.get("factor",2)))
			"satellites":
				if e.get("trigger","")=="combat_start":lines.append(ExternalText.phrase("ui_mech_presentation.body.44b8d1c09f34", "战斗开始时：召唤 %d 个卫星") % int(e.get("amount",1)))
				else:lines.append(ExternalText.phrase("ui_mech_presentation.body.7e2f6a1c8b45", "每当你使用一个机械，对其吸附一个卫星（每次使用后提升）"))
			"shields_attack":lines.append(ExternalText.phrase("ui_mech_presentation.body.3c9d5e2a7f56", "每当你施放酒馆法术，具有圣盾的随从获得 %s") % number(int(e.get("attack",0))))
			"random_magnetic":lines.append(ExternalText.phrase("ui_mech_presentation.body.bf1a8c3d2e67", "亡语：随机获取 %d 张磁力随从") % int(e.get("amount",1)))
			"discover_magnetic":lines.append(ExternalText.phrase("ui_mech_presentation.body.12ab7c9d3f78", "战吼：发现 %d 张磁力随从") % int(e.get("amount",1)))
			"global_counter":lines.append(ExternalText.phrase("ui_mech_presentation.body.5d6e0f8a1b89", "无论本随从在哪：本局每磁力吸附一次，拥有 %s / %s") % [number(int(e.get("attack",0))),number(int(e.get("health",0)))])
			"death_counter":lines.append(ExternalText.phrase("ui_mech_presentation.body.7f8a1b2c3d9a", "无论本随从在哪：本局每触发一次亡语，拥有 %s / %s") % [number(int(e.get("attack",0))),number(int(e.get("health",0)))])
			"magnetized_growth":lines.append(ExternalText.phrase("ui_mech_presentation.body.9b0c1d2e3fab", "回合结束时：你的随从每有一个磁力吸附效果，获得 %s / %s") % [number(int(e.get("attack",0))),number(int(e.get("health",0)))])
			"spell_attach":lines.append("机械成为施法目标 → 磁力附加 5/5 卫星 ×%d" % int(e.get("repeat",1)))
			"give":lines.append(ExternalText.phrase("ui_mech_presentation.body.2d3e4f5a6bcd", "获取 %d 张卡牌") % int(e.get("amount",1)))
			"summon_shield":lines.append(ExternalText.phrase("ui_mech_presentation.body.4f5a6b7c8def", "战斗阶段每召唤一个机械，获得攻击力与圣盾"))
			"value_double":lines.append(ExternalText.phrase("ui_mech_presentation.body.5f6a7b8c9e01", "战斗开始时：使攻击力最低的随从属性值翻倍"))
			"death_gift":lines.append(ExternalText.phrase("ui_mech_presentation.body.6a7b8c9d0f12", "开场 · 己方全员附加亡语（全队永久 +2/+2）"))
			"magnetic_mechs":lines.append("战斗开始时：为你的每个机械吸附一个自动装配机")
			"repair_mech":lines.append(ExternalText.phrase("ui_mech_presentation.body.8c9d0e1f2b34", "修复你最左侧的机械 %d 次") % int(e.get("amount",1)))
			"random_spell":lines.append(ExternalText.phrase("ui_mech_presentation.body.9d0e1f2a3c45", "随机获取 %d 张酒馆法术") % int(e.get("amount",1)))
			"satellite_card":lines.append(ExternalText.phrase("ui_mech_presentation.body.0e1f2a3b4d56", "回合结束时：获取一张 %d/%d 的磁力卫星") % [1+int(p.get("satellite_card_bonus",0)),1+int(p.get("satellite_card_bonus",0))])
			"avenge_mech":lines.append(ExternalText.phrase("ui_mech_presentation.body.1f2a3b4c5e67", "复仇（%d）：随机磁力随从入手 ×1") % int(e.get("threshold",3)))
			"attach_buff":lines.append(ExternalText.phrase("ui_mech_presentation.body.2a3b4c5d6f78", "每当你磁力吸附时，该随从获得 +%d 并提升此效果") % int(e.get("attack",0)))
			"magnetic_shop":lines.append(ExternalText.phrase("ui_mech_presentation.body.3b4c5d6e7a89", "刷新 · 磁力机械栏位 +1"))
			_:pass
	if int(c.get("satellite_growth_count",0))>0:lines.append(ExternalText.phrase("ui_mech_presentation.body.6b7c8d9e0fa1", "已提升：%d") % int(c.get("satellite_growth_count",0)))
	if rich:return "[color=#cfe8ff]"+lines[0]+"[/color]\n"+"\n".join(lines.slice(1,lines.size()))
	return "\n".join(lines)
static func item(d: Dictionary,item: Dictionary,p: Dictionary={},round_number: int=1) -> String:
	return body(d,item,p,false)
static func hero(engine,p: Dictionary) -> String:
	for handler in ["TB_BaconShop_HP_015", "BG22_HERO_200p"]:
		if engine.has_power(p,handler):return ExternalText.phrase("ui_mech_presentation.hero.7c8d9e0f1ab2", "发现一个机械。")
	return ""
