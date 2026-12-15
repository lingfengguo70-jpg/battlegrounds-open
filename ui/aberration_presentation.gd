extends RefCounted
"""Neutral, computed card text for Aberration (畸变怪) minions, Deities, hero powers
and the Deity HUD/inspector. Resource packs replace these placeholder strings."""
const ExternalText = preload("res://domain/resources/external_content.gd")
const U = preload("res://domain/rules/undead_rules.gd")
const Kwnum = preload("res://domain/rules/kwnum_rules.gd")
const Deities = preload("res://domain/rules/deity_rules.gd")

static func number(value: int) -> String:
	return "+"+str(value) if value>=0 else str(value)
static func stat(e: Dictionary) -> String:
	return "%s/%s" % [number(int(e.get("attack",0))),number(int(e.get("health",0)))]

static func body(d: Dictionary,c: Dictionary,p: Dictionary,rich: bool=false) -> String:
	var lines=[str(d.get("text",""))]
	if d.get("deity",false) and not d.get("_external_text",false):
		var st=_base_stats(c)
		lines=[_deity_text(str(d.get("id","")),bool(d.get("golden",false)),st.x,st.y)]
	for e in d.get("effects",[]):
		var m=2 if d.get("golden",false) else 1
		if not d.get("_external_text",false):
			var shown=e.duplicate(true)
			if e.get("handler","")=="round_abn" and str(d.get("base_id",d.id)).begins_with("KW_ABN_"):
				for key in ["attack","health","amount","attack_bonus"]:
					if shown.has(key):shown[key]=int(shown[key])*m
			var line=_effect_line(shown,p,c)
			if line!="":lines.append(line)
		if e.get("handler","")!="round_abn":continue
		match str(e.get("op","")):
			"discard_grow":
				var growth=int(c.get("abn_deity_growth",0))
				lines.append("下次使神明获得 +%d/+%d" % [(int(e.attack)+growth)*m,(int(e.health)+growth)*m])
			"eot_grow_left":
				var count=int(p.get("abn_discard_count",0))
				lines.append("当前回合结束加成 +%d/+%d" % [(int(e.attack)+count)*m,(int(e.health)+count)*m])
			"summoned_stat":
				if not e.get("deity_stat",false):lines.append("当前召唤加成 +%d 攻击力" % [(int(e.attack)+int(p.get("abn_discard_count",0)))*m])
	if c.has("mission"):lines.append_array(Kwnum.progress(null,c).get("lines",[]).map(func(v):return str(v)))
	if rich and not lines.is_empty():return "[color=#d8b6ff]"+lines[0]+"[/color]\n"+"\n".join(lines.slice(1,lines.size()))
	return "\n".join(lines)

static func _base_stats(c: Dictionary) -> Vector2i:
	var base=c.get("base_override",{})
	return Vector2i(int(base.get("attack",c.get("attack",1))),int(base.get("health",c.get("max_health",c.get("health",1)))))

static func _deity_text(id: String,golden: bool,attack: int,health: int) -> String:
	match Deities.family(id):
		Deities.CTHUN:
			if golden:return "神明（4）。觉醒后，将本随从的双倍属性值（%d/%d）分给其他随从。" % [attack*2,health*2]
			return ExternalText.phrase("ui_aberration_presentation.deity.cthun", "神明（4）。觉醒后，将本随从的属性值（%d/%d）分给其他随从。") % [attack,health]
		Deities.YSHAARJ:
			if golden:return "神明 4 · 阵亡后按死亡顺序召回前 4 个非神明畸变怪，沿用最高攻血。"
			return ExternalText.phrase("ui_aberration_presentation.deity.yshaarj", "神明 4 · 阵亡后按死亡顺序召回前 2 个非神明畸变怪，沿用最高攻血。")
		Deities.NZOTH:return ExternalText.phrase("ui_aberration_presentation.deity.nzoth", "神明 3 · 嘲讽；阵亡后休眠，己方非神明畸变怪再阵亡 3 个即唤醒。")
	return ExternalText.phrase("ui_aberration_presentation.deity.generic", "神明。")

static func _effect_line(e: Dictionary,p: Dictionary,c: Dictionary) -> String:
	var h=str(e.get("handler",""))
	if h=="round_abn":
		match str(e.get("op","")):
			"deity_stat":
				var when=_trigger_text(str(e.get("trigger","")))
				return ExternalText.phrase("ui_aberration_presentation.body.deity_stat", "%s：使你的神祇获得 %s") % [when,stat(e)]
			"activate_discard":
				if e.get("discard_adjacent",false):return "发动（%d）：弃掉选中的手牌及相邻手牌，每张获得 %d 枚铸币" % [int(e.get("cost",0)),2 if str(c.get("def_id","")).ends_with("_G") else 1]
				return ExternalText.phrase("ui_aberration_presentation.body.activate_discard", "发动（%d）：弃一张牌%s") % [int(e.get("cost",0)),("，使你的神祇获得 "+stat(e)) if e.get("deity_stat",false) else ""]
			"activate_spell":
				return "发动（%d）：弃一张牌，随机获取酒馆法术" % int(e.get("cost",0))
			"activate_aberrations":
				return ExternalText.phrase("ui_aberration_presentation.body.activate_aberrations", "发动（%d）：弃一张牌，随机获取 %d 个畸变怪") % [int(e.get("cost",0)),int(e.get("amount",1))]
			"tentacles":
				return "亡语：召唤 %d 个 1/1 触手，使你的随从获得 +%d 攻击力" % [int(e.get("amount",1)),int(e.get("attack_bonus",0))]
			"summoned_stat":
				return "畸变怪登场 → 自身及神明 %s" % stat(e) if e.get("deity_stat",false) else "新登场的畸变怪 %s" % stat(e)
			"discard_stat":
				return ExternalText.phrase("ui_aberration_presentation.body.discard_stat", "每当你弃一张牌，使自身与神祇获得 %s") % stat(e)
			"discard_grow":
				return "每弃 1 张 → 神明 %s，后续增益提高" % stat(e)
			"discard_others":
				return ExternalText.phrase("ui_aberration_presentation.body.discard_others", "每弃 1 张 → 其他友军 %s") % stat(e)
			"stationary_deity":
				return ExternalText.phrase("ui_aberration_presentation.body.stationary_deity", "每入手 1 张 → 神明 %s") % stat(e)
			"eot_grow_left":
				return ExternalText.phrase("ui_aberration_presentation.body.eot_grow_left", "回合末 → 左一 %s") % stat(e)
			"ooze":
				return ExternalText.phrase("ui_aberration_presentation.body.ooze", "开场召唤 · 软泥 ×1")
			"counter_stat":
				return ExternalText.phrase("ui_aberration_presentation.body.counter_stat", "每当你施放酒馆法术，使自身与神祇获得 %s") % stat(e)
			"avenge_flamecannon":
				return "复仇（%d）：按自身攻击力打击敌方生命最高者" % int(e.get("threshold",4))
			"awaken_spell_health":
				return "亡语 · 本局酒馆法术生命加成 +%d" % int(e.get("amount",4))
			"pending_spell":
				return "亡语：随机获取消耗 1 枚铸币的酒馆法术"
			"summon_token":
				return "出售时：获取 %d 张 1/1 的触手" % int(e.get("amount",1))
			"aberrations":
				return ExternalText.phrase("ui_aberration_presentation.body.aberrations", "出售时：随机获取 %d 个畸变怪") % int(e.get("amount",2))
			"spells":
				return ExternalText.phrase("ui_aberration_presentation.body.spells", "出售时：随机获取 %d 张酒馆法术") % int(e.get("amount",2))
			"discard_self":
				return ExternalText.phrase("ui_aberration_presentation.body.discard_self", "发动（%d）：弃掉自身及相邻随从，每弃一张获得 1 枚金币") % int(e.get("cost",0))
	if h in ["abn_incubate"]:return ExternalText.phrase("ui_aberration_presentation.body.incubate", "孵化：弃一张牌，随机获取一个畸变怪。")
	if h in ["abn_ritual"]:return ExternalText.phrase("ui_aberration_presentation.body.ritual", "黑暗仪式：随机获取 2 个随从；每当你打出其中一个，弃掉另一个。")
	return ""

static func _trigger_text(trigger: String) -> String:
	match trigger:
		"battlecry":return ExternalText.ui("ui_aberration_presentation.trigger.battlecry", "战吼")
		"deathrattle":return ExternalText.ui("ui_aberration_presentation.trigger.deathrattle", "亡语")
		"rally":return ExternalText.ui("ui_aberration_presentation.trigger.rally", "进击")
		"turn_end":return ExternalText.ui("ui_aberration_presentation.trigger.turn_end", "在你的回合结束时")
		"avenge":return ExternalText.ui("ui_aberration_presentation.trigger.avenge", "复仇")
	return ExternalText.ui("ui_aberration_presentation.trigger.default", "每当触发")

static func item(d: Dictionary,item: Dictionary,p: Dictionary={},round_number: int=1) -> String:
	return body(d,item,p,false)

# Project-authored MIT geometric icon, loaded lazily so the
# headless tests never touch the renderer.
static func badge_texture(host,kind: String) -> Texture2D:
	var path="res://assets/ui/round143_icons/svg/dark_gift__normal.svg" if kind=="deity" else "res://assets/placeholder.svg"
	if not ResourceLoader.exists(path):return null
	var res=load(path)
	return res as Texture2D if res is Texture2D else null

# ---------------------------------------------------------------- HUD / inspector
static func hud_text(engine,p: Dictionary) -> String:
	var progress=Deities.progress(engine,p)
	if progress.is_empty():return ""
	var id=str(progress.id)
	var status=""
	if bool(progress.alive):status=ExternalText.ui("ui_aberration_presentation.hud.awake", "已觉醒")
	elif bool(progress.sleeping):status=ExternalText.ui("ui_aberration_presentation.hud.sleep", "沉睡")
	else:status="%d / %d" % [int(progress.current),int(progress.need)]
	return "%s\n%s" % [deity_name(id,bool(progress.golden)),status]

static func deity_name(id: String,golden: bool=false) -> String:
	var name: String
	match Deities.family(id):
		Deities.CTHUN:name=ExternalText.term("DEITY_CTHUN", "神明甲")
		Deities.YSHAARJ:name=ExternalText.term("DEITY_YSHAARJ", "神明乙")
		Deities.NZOTH:name=ExternalText.term("DEITY_NZOTH", "神明丙")
		_:return ExternalText.ui("ui_aberration_presentation.hud.none", "无神明")
	return "金色"+name if golden else name

static func inspector_text(engine,p: Dictionary) -> String:
	var progress=Deities.progress(engine,p)
	if progress.is_empty():return ""
	var id=str(progress.id)
	var golden=bool(progress.golden)
	var stats=Deities.stats(engine,p)
	var lines=[ExternalText.ui("ui_aberration_presentation.inspector.title", "神明：")+deity_name(id,golden),_deity_text(id,golden,stats.x,stats.y)]
	lines.append("%s %d / %d" % [ExternalText.ui("ui_aberration_presentation.inspector.sacrifices", "牺牲："),int(progress.current),int(progress.need)])
	if bool(progress.alive):lines.append(ExternalText.ui("ui_aberration_presentation.hud.awake", "已觉醒"))
	if int(progress.awakened)>0:lines.append("%s %d" % [ExternalText.ui("ui_aberration_presentation.inspector.times", "本局觉醒次数："),int(progress.awakened)])
	lines.append(ExternalText.ui("ui_aberration_presentation.inspector.discards", "本局弃牌：")+str(preload("res://domain/rules/aberration_rules.gd").discards(engine,p)))
	return "\n".join(lines)
