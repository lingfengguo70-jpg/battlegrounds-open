extends RefCounted

const HANDLERS=["eternus","vanessa","mukla"]
const ETERNUS_LOCK=45
const VANESSA_COST=2

static func supports(d: Dictionary,e: Dictionary) -> bool:
	return str(e.get("handler","")) in HANDLERS and str(d.get("kind","")) in ["hero","hero_power"]

static func opening_visit(engine,p: Dictionary) -> bool:
	return int(engine.state.round)==1 and engine.Powers.has_handler(engine,p,"eternus")

static func lock_opening_purchase(engine,p: Dictionary,card: Dictionary) -> void:
	if opening_visit(engine,p):
		card["card_lock"]={"debt":ETERNUS_LOCK,"source":"eternus"}

static func discovery_tier(engine,p: Dictionary) -> int:
	var round_now:=int(engine.state.round)
	return mini(6,1+int(p.get("vanessa_buys",0))) if int(p.get("vanessa_buy_round",0))==round_now else 1

static func availability(engine,p: Dictionary) -> Dictionary:
	var handler=str(engine.hero_handler(p))
	if handler not in HANDLERS:return {}
	if handler!="vanessa":return {"available":false,"reason":"PASSIVE_POWER","targets":[],"cost":0}
	if engine.power_used(p):return {"available":false,"reason":"POWER_ALREADY_USED","targets":[],"cost":VANESSA_COST}
	if int(p.coins)<VANESSA_COST:return {"available":false,"reason":"NOT_ENOUGH_COINS","targets":[],"cost":VANESSA_COST}
	var candidates: Array=engine.discovery_candidates(p,{"tier":discovery_tier(engine,p)})
	return {"available":not candidates.is_empty(),"reason":"NO_LEGAL_CANDIDATE" if candidates.is_empty() else "","targets":[],"cost":VANESSA_COST,"handler":"vanessa"}

static func use(engine,p: Dictionary) -> String:
	var query:=availability(engine,p)
	if not query.get("available",false):return str(query.get("reason","POWER_NOT_IMPLEMENTED"))
	var tier:=discovery_tier(engine,p)
	var pool: Array=engine.discovery_candidates(p,{"tier":tier})
	p.coins-=VANESSA_COST
	engine.Elementals.spent(engine,p,VANESSA_COST)
	var power: Dictionary=engine.power_definition(p)
	engine.resolve_discovery(p,pool,"vanessa",1,{"origin_kind":"hero_power","producer_id":str(power.id),"producer_instance":-1,"root_action_id":engine.cause},false,tier)
	engine.consume_power(p)
	engine.emit("HeroPowerUsed",int(p.id),{"hero":p.hero_id})
	return ""

static func bought(engine,p: Dictionary,d: Dictionary) -> void:
	if not engine.Powers.has_handler(engine,p,"vanessa") or str(d.get("kind",""))!="minion":return
	if int(p.get("vanessa_buy_round",0))!=int(engine.state.round):
		p["vanessa_buy_round"]=int(engine.state.round)
		p["vanessa_buys"]=0
	p.vanessa_buys=int(p.vanessa_buys)+1

static func description(engine,p: Dictionary) -> String:
	match str(engine.hero_handler(p)):
		"eternus":
			var remaining:=0
			for card in p.hand+p.pending_rewards:
				var lock: Dictionary=card.get("card_lock",{})
				if lock.get("source","")=="eternus":remaining=maxi(remaining,int(lock.get("debt",0)))
			if opening_visit(engine,p):remaining=ETERNUS_LOCK
			return "首回合前往大型时空扭曲。在其中购买的牌需累计花费 45 枚铸币解锁。\n剩余 %d 枚。" % remaining
		"vanessa":return "2 枚铸币：发现一个 %d 星随从。本回合每购买一个随从，发现等级提高 1。" % discovery_tier(engine,p)
		"mukla":return "回合开始 · 自己领 2 张增益牌，其余玩家各领 1 张。"
	return ""
