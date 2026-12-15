extends RefCounted
"""Season 15 Timewarped Tavern presentation.

Computes neutral, pack-replaceable copy for the Chronum HUD badge, the tavern
visitor overlay (title, Chronum, offers, buy/exit controls) and the inspector.
Resource packs replace these placeholder strings through ui_assets / phrases.
"""
const ExternalText = preload("res://domain/resources/external_content.gd")
const Timewarp = preload("res://domain/rules/timewarp_rules.gd")

const GOLD = Color("f4c95d")
const MUTED = Color("9aa4b2")
const TEXT = Color("e6e9ee")
const CHRONUM = Color("8ad7ff")

static func kind_name(kind: String) -> String:
	match kind:
		Timewarp.MINOR: return "小型时空扭曲"
		Timewarp.MAJOR: return "大型时空扭曲"
	return "时空扭曲酒馆"

static func kind_round(kind: String) -> int:
	return Timewarp.MINOR_ROUND if kind == Timewarp.MINOR else Timewarp.MAJOR_ROUND if kind == Timewarp.MAJOR else 0

# ---------------------------------------------------------------- icon
static func chronum_texture() -> Texture2D:
	var path := "res://assets/ui/round143_icons/svg/refresh__normal.svg"
	if not ResourceLoader.exists(path):
		path = "res://assets/ui/round143_icons/png/refresh__normal.png"
	if not ResourceLoader.exists(path): return null
	var res = load(path)
	return res as Texture2D if res is Texture2D else null

# ---------------------------------------------------------------- HUD
static func chronum_text(amount: int, grant: int) -> String:
	if grant > 0: return "时序 · %d / %d" % [amount, grant]
	return "时序 · %d" % amount

static func hud_text(engine, p: Dictionary) -> String:
	var s = Timewarp.summary(engine, p)
	if not bool(s.open):
		# Show the next due visit so the player knows when it arrives.
		var round_now := int(engine.state.round) if engine != null else 0
		var next_kind := ""
		if round_now < Timewarp.MINOR_ROUND: next_kind = Timewarp.MINOR
		elif round_now < Timewarp.MAJOR_ROUND: next_kind = Timewarp.MAJOR
		if next_kind == "": return chronum_text(int(s.chronum), 0)
		return "%s · 第 %d 回合\n%s" % [chronum_text(int(s.chronum), 0), kind_round(next_kind), kind_name(next_kind)]
	return "%s\n%s 开启" % [chronum_text(int(s.chronum), int(s.grant)), kind_name(str(s.tier_kind))]

# ---------------------------------------------------------------- title / overlay
static func title(summary: Dictionary) -> String:
	return kind_name(str(summary.get("tier_kind", "")))

static func subtitle(summary: Dictionary) -> String:
	if not bool(summary.get("available", false)):
		return "本次无可用时空扭曲随从（不消耗时序）。"
	return "在时空扭曲酒馆中：3 个时空扭曲随从（1 或 2 时序）+ 2 个非随从（酒馆法术 / 第二英雄技能）。"

static func body(summary: Dictionary) -> String:
	var lines := [title(summary), chronum_text(int(summary.get("chronum", 0)), int(summary.get("grant", 0)))]
	lines.append("离开前无法使用常规酒馆、手牌与英雄技能；无刷新、无冻结。")
	lines.append("未花费的时序将在回合结束时消失。")
	return "\n".join(lines)

static func offer_body(option: Dictionary) -> String:
	var cost := int(option.get("cost", 1))
	var kind := str(option.get("kind", ""))
	var tag := "时空扭曲随从" if kind == "minion" else "第二英雄技能" if kind == "power" else "酒馆法术"
	return "[%s] %s\n%d 时序" % [tag, str(option.get("name", option.get("id", ""))), cost]

# ---------------------------------------------------------------- inspector
static func inspector_text(engine, p: Dictionary) -> String:
	var s = Timewarp.summary(engine, p)
	var lines := ["时空扭曲酒馆"]
	lines.append("第 6 回合：小型时空扭曲（%d 时序）" % int(Timewarp.CHRONUM_GRANT.get("minor", 0)))
	lines.append("第 9 回合：大型时空扭曲（%d 时序）" % int(Timewarp.CHRONUM_GRANT.get("major", 0)))
	lines.append("当前：" + chronum_text(int(s.chronum), 0))
	if bool(s.open): lines.append("状态：" + title(s) + " 进行中")
	return "\n".join(lines)

# ---------------------------------------------------------------- controls
# Returns the buttons to render beside the tavern: each is {label, action, kind}.
static func controls(summary: Dictionary) -> Array:
	if not bool(summary.open): return []
	var result := [{"label": "离开时空扭曲酒馆", "action": "timewarp_close", "kind": "close"}]
	if not bool(summary.get("available", true)):
		result.push_front({"label": "离开", "action": "timewarp_close", "kind": "close"})
	return result

# Keep purchased offers in place with an inactive button.
static func offer_button(option: Dictionary, chronum: int) -> Dictionary:
	var cost := int(option.get("cost", 1))
	var sold := bool(option.get("sold", false))
	var label := "已购买" if sold else "购买 · %d 时序" % cost
	return {"label": label, "enabled": not sold and bool(option.get("available", chronum >= cost)), "action": "timewarp_buy", "cost": cost}

# The default match-wide Trinket / Dark Gift buttons must not show in S15.
static func default_button_visible(category: String) -> bool:
	return Timewarp.matchwide(category)
