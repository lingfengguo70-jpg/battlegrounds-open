extends RefCounted
"""Mech and Dragon hero powers: discover a typed minion once per turn."""
const Mechs=preload("res://domain/rules/mech_rules.gd")
const Dragons=preload("res://domain/rules/dragon_rules.gd")
static func supports(d: Dictionary,e: Dictionary) -> bool:
	return d.get("kind","") in ["hero","hero_power"] and e.get("handler","") in ["discover_power","discover_tribe"]
static func pool(engine,p: Dictionary,d: Dictionary) -> Array:
	var effect=d.effects[0]
	var tribe=str(effect.get("tribe",d.get("tribe","龙")))
	var candidates=engine.discovery_candidates(p,{"tribe":tribe,"global_tribe":tribe})
	if effect.get("magnetic",false):return candidates.filter(func(id):return Mechs.magnetic(engine,id))
	return candidates
static func availability(engine,p: Dictionary) -> Dictionary:
	var d=engine.power_definition(p)
	var handler=str(d.effects[0].get("handler","")) if not d.effects.is_empty() else ""
	if handler not in ["discover_power","discover_tribe"]:return {}
	var cost=int(engine.power_cost(p))
	if engine.power_used(p):return {"available":false,"reason":"POWER_ALREADY_USED","targets":[],"cost":cost,"handler":handler}
	if int(p.tier)<int(d.get("unlock_tier",4)):return {"available":false,"reason":"POWER_LOCKED","targets":[],"cost":cost,"handler":handler}
	if int(p.coins)<cost:return {"available":false,"reason":"NOT_ENOUGH_COINS","targets":[],"cost":cost,"handler":handler}
	if pool(engine,p,d).is_empty():return {"available":false,"reason":"NO_LEGAL_CANDIDATE","targets":[],"cost":cost,"handler":handler}
	return {"available":true,"reason":"","targets":[],"cost":cost,"handler":handler}
static func use(engine,p: Dictionary) -> String:
	var q=availability(engine,p)
	if q.is_empty():return "POWER_NOT_IMPLEMENTED"
	if not q.available:return q.reason
	p.coins-=int(q.cost);engine.consume_power(p);engine.Elementals.spent(engine,p,int(q.cost))
	var d=engine.power_definition(p)
	engine.resolve_discovery(p,pool(engine,p,d),"tribe_power",1,d)
	engine.emit("HeroPowerUsed",int(p.id),{"hero":p.hero_id,"power_id":engine.power_definition(p).id});return ""
static func description(engine,p: Dictionary) -> String:
	if availability(engine,p).is_empty():return ""
	return str(engine.power_definition(p).get("text",""))
