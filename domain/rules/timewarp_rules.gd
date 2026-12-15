extends RefCounted
"""Season 15 Timewarped Tavern (时空扭曲酒馆).

Season 15 replaces the match-wide seasonal mechanics: there is no match-wide
Dark Gift button and no T6/T9 Lesser/Greater Trinket offer. Instead every player
visits the Timewarped Tavern on turn 6 (Minor) and turn 9 (Major).

  * Chronum is the seasonal currency. It is granted when the tavern opens and
    any unspent Chronum vanishes at end of turn.
  * The tavern holds 5 offers: 3 Timewarped Minions and 2 non-minion offers
    (Timewarped tavern spells, or a 2nd Hero Power). Three offers cost 1 Chronum
    and two cost at least 2 Chronum. Each card keeps its printed price.
    The Minor visit shows an eligible 2nd Hero Power while one slot is free.
  * There is no refresh and no freeze inside the tavern.
  * The regular board, hand and Hero Power are inactive while the tavern is
    open. A temporary hand overflow is allowed and the 2nd Hero Power mounts
    into power slot 2.
  * Timewarped minions only triple with other Timewarped copies.

Faction-scoped content (hero powers, hero-scoped Trinkets and Dark Gifts) keeps
its own rules and is handled by the modules that own it.
"""
const RNG=preload("res://domain/rules/deterministic_rng.gd")
const Capabilities=preload("res://domain/rules/capability_registry.gd")
const TimewarpSpells=preload("res://domain/rules/timewarp_spells.gd")
# Only deterministic_rng is preloaded (rule modules use on-demand preload() to
# stay clear of preload cycles).

const MINOR="minor"
const MAJOR="major"
const MINOR_ROUND=6
const MAJOR_ROUND=9
const MORCHIE_POWER="BG34_HERO_004p"
const MUROZOND_POWER="BG34_HERO_000p"
const OFFER_COUNT=5
const MINION_OFFERS=3
const POWER_SLOT=1
# The 34.2 rules grant two on entry. The S15 developer notes carry the system forward.
const CHRONUM_GRANT={"minor":2,"major":2}
const TIMEWARP_FLAG="timewarp"
const ROSTER_PATH="res://content/packs/s15_timewarp_roster.json"
# Prefix used by Timewarped content ids in catalog.json.
const ID_PREFIX="KW_TW_"
static var _manifest: Dictionary={}
static var _manifest_loaded=false

static func manifest() -> Dictionary:
	if not _manifest_loaded:
		_manifest_loaded=true
		if FileAccess.file_exists(ROSTER_PATH):
			var parsed=JSON.parse_string(FileAccess.get_file_as_string(ROSTER_PATH))
			if parsed is Dictionary:_manifest=parsed
	return _manifest

# ---------------------------------------------------------------- state
static func ensure(p: Dictionary) -> void:
	if not p.has("sessions"):p["sessions"]={}
	if not p.has("timewarp"):p["timewarp"]={"opened":{},"chronum":0,"complete":{},"next_bonus_chronum":0}
	if not p.timewarp.has("next_bonus_chronum"):
		p.timewarp["next_bonus_chronum"]=int(p.timewarp.get("bonus_chronum",0))

static func kind_for_round(turn: int) -> String:
	return MINOR if int(turn)==MINOR_ROUND else MAJOR if int(turn)==MAJOR_ROUND else ""

static func opening_kind(engine,p: Dictionary) -> String:
	var turn:=int(engine.state.round)
	# Benchmark-only switch used by the S15 ablation runner. It removes the
	# scheduled visit while preserving hero-triggered early visits.
	if bool(engine.state.get("ablation_no_scheduled_timewarp",false)) and turn in [MINOR_ROUND,MAJOR_ROUND] and (not engine.state.has("ablation_timewarp_seats") or int(p.id) in engine.state.ablation_timewarp_seats):return ""
	if engine.S15.opening_visit(engine,p):return MAJOR
	if turn==5 and engine.Powers.owns(engine,p,MORCHIE_POWER):return MINOR
	if turn==8 and engine.Powers.owns(engine,p,MUROZOND_POWER):return MAJOR
	return kind_for_round(turn)

static func opens_on_round(engine,p: Dictionary) -> bool:
	return opening_kind(engine,p)!=""

static func ledger(p: Dictionary) -> Dictionary:
	ensure(p)
	return p.timewarp

static func matchwide(kind: String) -> bool:
	# The whitelist of match-wide seasonal mechanics S15 disables.
	return kind not in ["gift","lesser","greater"]

static func tavern_open(p: Dictionary) -> bool:
	var visit: Dictionary=p.get("sessions",{}).get("timewarp",{})
	return not bool(visit.get("resolved",true))

static func chronum(p: Dictionary) -> int:
	return int(p.get("timewarp",{}).get("chronum",0))

static func grant_chronum(p: Dictionary,amount: int) -> void:
	ensure(p)
	p.timewarp.chronum=int(p.timewarp.chronum)+int(amount)

static func spent_chronum(p: Dictionary,amount: int) -> void:
	ensure(p)
	p.timewarp.chronum=maxi(0,int(p.timewarp.chronum)-int(amount))

static func wipe_chronum(p: Dictionary) -> void:
	ensure(p)
	p.timewarp.chronum=0

static func used(engine,p: Dictionary) -> bool:
	ensure(p)
	return int(p.timewarp.complete.get(str(int(engine.state.round)),0))>0

# ---------------------------------------------------------------- turn boundary
# The round-start cursor settles mandatory choices before opening a visit.
static func on_turn_start(engine,p: Dictionary) -> void:
	ensure(p)
	var kind=opening_kind(engine,p)
	if kind=="" or used(engine,p) or not p.alive or not p.choices.is_empty():return
	if int(p.sessions.get("timewarp",{}).get("created_round",0))==int(engine.state.round):return
	open_tavern(engine,p,kind)

# Turn end (engine turn_end barrier): unspent Chronum vanishes.
static func on_turn_end(engine,p: Dictionary) -> void:
	ensure(p)
	wipe_chronum(p)
	p.erase("timewarp_drought")

# ---------------------------------------------------------------- opening
static func open_tavern(engine,p: Dictionary,kind: String) -> String:
	ensure(p)
	# Legacy T6/T9 Trinket offers are replaced by the visit; close leftovers.
	for key in ["lesser","greater"]:
		if p.sessions.has(key) and not p.sessions[key].get("resolved",false):p.sessions.erase(key)
	var options=offers(engine,p,kind)
	# played_round marks a live visit created by this build: migrate_on_restore
	# keeps such a session (even once resolved) so a save/load never wipes the turn.
	if options.is_empty():
		p.sessions["timewarp"]={"kind":"timewarp","tier_kind":kind,"options":[],"available":false,"created_round":engine.state.round,"resolved":false,"deferred":false,"played_round":int(engine.state.round),"played":true}
		p.timewarp.complete[str(int(engine.state.round))]=1
		p["timewarp_drought"]=true
		engine.emit("TimewarpDrought",int(p.id),{"kind":kind})
		return ""
	p.sessions["timewarp"]={"kind":"timewarp","tier_kind":kind,"options":options,"available":true,"created_round":engine.state.round,"resolved":false,"deferred":false,"played_round":int(engine.state.round),"played":true}
	var bonus=int(p.timewarp.get("next_bonus_chronum",0))
	var grant=int(CHRONUM_GRANT.get(kind,0))+bonus
	p.timewarp["next_bonus_chronum"]=0
	p.sessions.timewarp["grant"]=grant
	grant_chronum(p,grant)
	p["power_used"]=false
	engine.emit("TimewarpOpened",int(p.id),{"kind":kind,"chronum":int(p.timewarp.chronum),"grant":grant,"bonus_chronum":bonus,"options":options})
	return ""

# Record the visit as done for this round. Called whenever the player closes the
# visit (early exit too) so a save/load on the visit round never re-opens it.
static func record_visit(p: Dictionary) -> void:
	ensure(p)
	var round=int(p.get("round",0))
	if p.sessions.has("timewarp"):round=int(p.sessions.timewarp.get("created_round",round))
	p.timewarp.complete[str(round)]=1
	p.timewarp.opened[str(round)]=true

# ---------------------------------------------------------------- content
static func is_timewarped(engine,c: Dictionary) -> bool:
	if c.get("timewarped",false):return true
	var d=engine.content.get_def(str(c.get("def_id","")))
	if d.get(TIMEWARP_FLAG,false):return true
	# Catalog Timewarped rows carry the flag; retain the exact card-name prefix
	# fallback for generated copies whose definition omitted it.
	return str(d.get("id","")).begins_with(ID_PREFIX+"TIMEWARPED_")

# Splitting the bucket uses the base id: golden base_id equals its own id.
static func effective_base(engine,c: Dictionary) -> String:
	var d=engine.content.get_def(str(c.get("def_id","")))
	if d.is_empty():return ""
	var base=str(d.get("base_id",d.get("id","")))
	if base.ends_with("_G"):base=base.substr(0,base.length()-2)
	return base

static func triples_with(engine,card: Dictionary,other: Dictionary) -> bool:
	if is_timewarped(engine,card)!=is_timewarped(engine,other):return false
	return effective_base(engine,other)==effective_base(engine,card) and effective_base(engine,card)!=""

# Official (wiki.gg): Minor Timewarp = Tier 3 cards only; Major = Tier 5 cards only.
static func tier_window(kind: String) -> Vector2i:
	return Vector2i(3,3) if kind==MINOR else Vector2i(5,5)

# The official launch roster is the membership authority. Catalog rows outside
# the pool list never get added by an ID prefix or an old Timewarp flag.
static func row_id(row: Dictionary) -> String:
	for key in ["engine_id","content_id","canonical_id"]:
		var id:=str(row.get(key,""))
		if not id.is_empty():return id
	var client: Dictionary=row.get("client_record",{})
	for key in ["content_id","id"]:
		var id:=str(client.get(key,""))
		if not id.is_empty():return id
	return ""

static func supported_definition(engine,definition: Dictionary) -> bool:
	if definition.is_empty() or not bool(definition.get("implemented",false)):return false
	for effect in definition.get("effects",[]):
		if not Capabilities.supports(definition,effect):return false
	return true

static func power_offer_for_row(row: Dictionary) -> Dictionary:
	var ids=[row_id(row),str(row.get("external_id","")),str(row.get("canonical_id",""))]
	var offers: Dictionary=manifest().get("power_offers",{})
	for key in offers:
		var offer: Dictionary=offers[key]
		if str(key) in ids or str(offer.get("card_id","")) in ids or str(offer.get("content_id","")) in ids or str(offer.get("engine_id","")) in ids:
			return offer
	return {}

static func catalog_rows(engine,kind: String,pool: String) -> Array:
	var result=[]
	for row in roster_rows(pool,kind):
		if kind=="spell" and not power_offer_for_row(row).is_empty():continue
		var id:=row_id(row)
		if id.is_empty() or not engine.content.definitions.has(id):continue
		var definition: Dictionary=engine.content.get_def(id)
		if str(definition.get("kind",""))!=kind or definition.get("golden",false) or str(id).ends_with("_G"):continue
		if definition.get("timewarp_excluded",false) or not supported_definition(engine,definition):continue
		if kind=="spell":
			var effect_id:=TimewarpSpells.special_id_for_content(engine,id)
			if not TimewarpSpells.has_special_id(effect_id):continue
		result.append(id)
	result.sort()
	return result

static func roster_contains(id:String,kind:String)->bool:
	for pool in ["minor","major"]:
		for row in roster_rows(pool,kind):
			if str(row.get("engine_id",row.get("content_id",row.get("canonical_id",""))))==id:return true
	return false

static func roster_rows(pool: String="",kind: String="") -> Array:
	var data=manifest()
	var result=[]
	for row in data.get("pools",{}).get(pool,{}).get("entries",[]):
		if row.get("disabled",false):continue
		if kind.is_empty() or str(row.get("card_type",""))==kind:result.append(row)
	return result

static func stock_minions(engine,kind: String) -> Array:
	var window=tier_window(kind)
	var result=[]
	for id in catalog_rows(engine,"minion",kind):
		var d=engine.content.get_def(id)
		var tier=int(d.get("tier",0))
		if tier<window.x or tier>window.y:continue
		result.append(id)
	return result

static func stock_spells(engine,kind: String) -> Array:
	return catalog_rows(engine,"spell",kind)

static func power_choices(engine,p: Dictionary) -> Array:
	var owned=engine.Powers.active(engine,p)
	var owned_roots=[]
	for id in owned:
		var definition: Dictionary=engine.content.get_def(str(id))
		owned_roots.append(str(definition.get("root_power_id",id)))
	var result=[]
	for row in roster_rows(MINOR,"spell"):
		var offer:=power_offer_for_row(row)
		if offer.is_empty():continue
		var offer_id:=str(offer.get("content_id",offer.get("engine_id",row_id(row))))
		var spell: Dictionary=engine.content.get_def(offer_id)
		if spell.get("kind","")!="spell" or spell.get("timewarp_excluded",false) or not supported_definition(engine,spell):continue
		var power_id:=str(offer.get("power_id",""))
		var definition: Dictionary=engine.content.get_def(power_id)
		if definition.get("kind","")!="hero_power" or not supported_definition(engine,definition):continue
		var root:=str(definition.get("root_power_id",power_id))
		if power_id in owned or root in owned_roots:continue
		offer=offer.duplicate(true)
		offer["power_id"]=power_id
		offer["id"]=offer_id
		offer["cost"]=int(offer.get("cost",row.get("cost",1)))
		offer["offer_types"]=row.get("offer_types",[])
		offer["offer_weight"]=int(row.get("offer_weight",100))
		result.append(offer)
	return result

# ---------------------------------------------------------------- offers
static func hand_push(engine,p: Dictionary,card: Dictionary) -> void:
	preload("res://domain/rules/timewarp_hand.gd").push(engine,p,card)

static func hand_flush(engine,p: Dictionary) -> void:
	preload("res://domain/rules/timewarp_hand.gd").flush(engine,p)

static func tribe_gate(kind: String) -> int:
	return 2 if kind==MINOR else 3

static func offer_context(engine,p: Dictionary,kind: String) -> Dictionary:
	var lobby: Array=engine.state.enabled_tribes
	var counts={}
	var minion_types=[]
	for tribe in lobby:counts[tribe]=0
	for card in p.board+p.hand:
		if engine.content.get_def(str(card.def_id)).get("kind","")!="minion":continue
		var types: Array=engine.card_types(card)
		if "全部种族" in types:types=lobby
		types=types.filter(func(type):return type in lobby)
		minion_types.append(types)
		for type in types:counts[type]+=1
	var policy: Dictionary=manifest().get("hero_offering",{})
	var hero_types=[]
	for id in engine.Powers.active(engine,p):
		var power: Dictionary=engine.content.get_def(str(id))
		hero_types.append_array(policy.get("types_by_power",{}).get(str(power.get("root_power_id",id)),[]))
	var eligible=[]
	var main_candidates=[]
	var highest=0
	for tribe in lobby:
		if int(counts[tribe])<tribe_gate(kind) and not tribe in hero_types:continue
		eligible.append(tribe)
		if int(counts[tribe])<=0:continue
		if int(counts[tribe])>highest:
			highest=int(counts[tribe]);main_candidates.clear()
		if int(counts[tribe])==highest:main_candidates.append(tribe)
	return {"eligible":eligible,"main_candidates":main_candidates,"minion_types":minion_types}

static func offer_row(kind: String,id: String) -> Dictionary:
	for row in roster_rows(kind):
		if row_id(row)==id:return row
	return {}

static func offer_eligible(engine,p: Dictionary,row: Dictionary,context: Dictionary) -> bool:
	if row.is_empty() or p.board.size()<int(row.get("minimum_board_size",0)):return false
	if row_id(row) in TimewarpSpells.WARBAND_SPELLS and TimewarpSpells.previous_warband(engine,p).is_empty():return false
	var types: Array=row.get("offer_types",[])
	if not types.is_empty() and not types.any(func(type):return type in context.eligible):return false
	match str(row.get("offer_condition","")):
		"outside_nzoth":return p.hero_id!="TB_BaconShop_HERO_93"
		"ordinary_prices":return p.hero_id not in ["TB_BaconShop_HERO_10","TB_BaconShop_HERO_49","TB_BaconShop_HERO_27","TB_BaconShop_HERO_55","BG26_HERO_101","TB_BaconShop_HERO_60"]
		"buddy":
			# Shop offers follow the starting hero. Scroll generation uses the stock directly.
			var hero: Dictionary=engine.content.get_def(str(p.hero_id))
			return not engine.Buddies.implemented_power_buddy(engine,str(hero.get("initial_power_id",""))).is_empty()
		"has_battlecry":return p.board.any(func(card):return engine.Triggers.effects(engine,card).any(func(effect):return effect.get("trigger","")=="battlecry"))
		"summoned_last_combat":return bool(p.get("summoned_in_last_combat",false))
		"menagerie":
			var matched={}
			var types_by_minion: Array=context.minion_types
			for i in types_by_minion.size():
				engine.Undead.assign_type(i,types_by_minion,types_by_minion,matched,{})
				if matched.size()>=3:return true
			return false
	return true

static func eligible_minion(engine,p: Dictionary,id: String,kind: String="") -> bool:
	var d=engine.content.get_def(id)
	if d.is_empty():return false
	# Timewarped rows are not stocked in the ordinary shop pool; their copies live
	# only inside the tavern, so any non-negative pool count is orderable.
	if engine.state.pool.has(id) and int(engine.state.pool[id])<=0:return false
	if kind.is_empty():return engine.content.eligible(d,engine.state.enabled_tribes)
	return offer_eligible(engine,p,offer_row(kind,id),offer_context(engine,p,kind))

static func make_offer(row: Dictionary,kind: String,id: String,pool: String) -> Dictionary:
	var cost:=int(row.get("cost",1))
	return {"kind":kind,"id":id,"cost":cost,"base_cost":cost,"tier_kind":pool,"offer_types":row.get("offer_types",[]),"offer_weight":int(row.get("offer_weight",100))}

static func offers(engine,p: Dictionary,kind: String) -> Array:
	var buckets: Dictionary={"minion":[[],[]],"spell":[[],[]],"power":[[],[]]}
	var context:=offer_context(engine,p,kind)
	var rows={}
	for row in roster_rows(kind):rows[row_id(row)]=row
	for id in stock_minions(engine,kind):
		if engine.state.pool.has(id) and int(engine.state.pool[id])<=0:continue
		if not rows[id].get("tavern_offer",true) or not offer_eligible(engine,p,rows[id],context):continue
		var option:=make_offer(rows[id],"minion",id,kind)
		buckets.minion[int(option.cost!=1)].append(option)
	for id in stock_spells(engine,kind):
		if not offer_eligible(engine,p,rows[id],context):continue
		var option:=make_offer(rows[id],"spell",id,kind)
		buckets.spell[int(option.cost!=1)].append(option)
	if kind==MINOR and engine.Powers.active(engine,p).size()<2:
		for offer in power_choices(engine,p):
			if not offer_eligible(engine,p,offer,context):continue
			var option:=make_offer(offer,"power",str(offer.id),kind)
			option["power_id"]=str(offer.power_id)
			buckets.power[int(option.cost!=1)].append(option)
	var plans:=offer_plans(buckets)
	if plans.is_empty():return []
	var streams: Dictionary=engine.state.streams
	var before_choice:=int(streams.get("choice",1))
	var preferred: Array=context.main_candidates
	var main="" if preferred.is_empty() else str(preferred[RNG.next(streams,"choice",preferred.size())])
	for group in buckets:
		for price in 2:buckets[group][price]=weighted_order(buckets[group][price],streams)
	var ordered_plans:=RNG.shuffle(plans,streams,"choice")
	for count in range(0 if main.is_empty() else 2,-1,-1):
		for plan in ordered_plans:
			var slots=[]
			for group in ["power","minion","spell"]:
				for price in 2:
					for unused in plan[group][price]:slots.append(buckets[group][price])
			var result:=choose_offers(slots,[],main,count)
			if result.is_empty():continue
			for option in result:
				option.erase("offer_types");option.erase("offer_weight")
			result.sort_custom(func(a: Dictionary,b: Dictionary):return int(a.cost)<int(b.cost))
			return result
	streams["choice"]=before_choice
	return []

static func weighted_order(options: Array,streams: Dictionary) -> Array:
	var rest:=options.duplicate()
	var ordered=[]
	while not rest.is_empty():
		var total=0
		for option in rest:total+=int(option.offer_weight)
		var roll:=RNG.next(streams,"choice",total)
		for i in rest.size():
			roll-=int(rest[i].offer_weight)
			if roll>=0:continue
			ordered.append(rest.pop_at(i));break
	return ordered

static func main_minion(option: Dictionary,main: String) -> bool:
	return option.kind=="minion" and main in option.offer_types

static func choose_offers(slots: Array,chosen: Array,main: String,need_main: int) -> Array:
	if slots.is_empty():return chosen if need_main<=0 else []
	if need_main>0:
		var main_slots=slots.filter(func(options):return options.any(func(option):return main_minion(option,main)))
		if main_slots.size()<need_main:return []
	for option in slots.front():
		var conflicts=chosen.any(func(previous):
			return option.id==previous.id or option.offer_types.any(func(type):return type!=main and type in previous.offer_types))
		if conflicts:continue
		var result:=choose_offers(slots.slice(1),chosen+[option],main,need_main-int(main_minion(option,main)))
		if not result.is_empty():return result
	return []

# Choose feasible counts before drawing any card. Each pair is [one Chronum, two or more].
static func offer_plans(buckets: Dictionary) -> Array[Dictionary]:
	var low_count:=int(manifest().get("rules",{}).get("fixed_price_slots",{}).get("cost_1",3))
	var power_count:=0 if buckets.power[0].is_empty() and buckets.power[1].is_empty() else 1
	var spell_count:=OFFER_COUNT-MINION_OFFERS-power_count
	var plans: Array[Dictionary]=[]
	for low_minions in range(MINION_OFFERS+1):
		for low_powers in range(power_count+1):
			var low_spells:=low_count-low_minions-low_powers
			if low_spells<0 or low_spells>spell_count:continue
			var plan: Dictionary={
				"minion":[low_minions,MINION_OFFERS-low_minions],
				"spell":[low_spells,spell_count-low_spells],
				"power":[low_powers,power_count-low_powers]
			}
			var fits:=true
			for item_kind in plan:
				if plan[item_kind][0]>buckets[item_kind][0].size() or plan[item_kind][1]>buckets[item_kind][1].size():
					fits=false
					break
			if fits:plans.append(plan)
	return plans

# Per-row Chronum cost declared on the catalog row (default 1). Keeps displayed
# prices honest for the official "2 or more" slots without inventing content.
static func stored_cost(engine,id: String) -> int:
	for pool in [MINOR,MAJOR]:
		for row in roster_rows(pool):
			if id in [row_id(row),str(row.get("content_id","")),str(row.get("canonical_id","")),str(row.get("external_id",""))]:
				return maxi(1,int(row.get("cost",1)))
	var d: Dictionary = engine.content.get_def(id)
	var c: int = int(d.get("chronum_cost",d.get("cost",1))) if not d.is_empty() else 1
	return maxi(1,c)

static func power_offer_id(_engine,id: String) -> String:
	for row in roster_rows(MINOR,"spell"):
		var offer:=power_offer_for_row(row)
		if not offer.is_empty() and str(offer.get("power_id",""))==str(id):
			return str(offer.get("content_id",offer.get("engine_id",row_id(row))))
	return str(id)

static func minion_offers(session: Dictionary) -> int:
	var n=0
	for option in session.get("options",[]):
		if str(option.get("kind",""))=="minion":n+=1
	return n

# ---------------------------------------------------------------- command
static func command(engine,p: Dictionary,kind: String,args: Dictionary) -> String:
	ensure(p)
	if not p.sessions.has("timewarp"):return "NO_CHOICE"
	var session=p.sessions.timewarp
	if kind=="open_choice":
		if not session.get("available",false):return "TIME_WARP_DROUGHT"
		session.deferred=false;return ""
	if kind=="defer_choice":session.deferred=true;return ""
	if kind=="refresh_choice":return "TIME_WARP_NO_REFRESH"
	if kind!="resolve_choice":return "UNKNOWN_CHOICE_COMMAND"
	if session.resolved:return "TIME_WARP_CLOSED"
	if not session.get("available",false):return "TIME_WARP_DROUGHT"
	var index=int(args.get("index",-1))
	if index<0 or index>=session.options.size():return "INVALID_OPTION"
	var option=session.options[index]
	if args.has("option_id") and str(args.option_id)!=str(option.id):return "STALE_CHOICE"
	if option.get("sold",false):return "TIME_WARP_SOLD_OUT"
	var price=int(option.get("cost",1))
	if chronum(p)<price:return "NOT_ENOUGH_CHRONUM"
	var purchased_stats:=Vector2i.ZERO
	var purchased_types: Array=[]
	if str(option.get("kind",""))=="minion":
		var id=str(option.id)
		if engine.content.get_def(id).is_empty():return "TIME_WARP_STALE_OPTION"
		if engine.state.pool.has(id) and int(engine.state.pool[id])<=0:return "TIME_WARP_SOLD_OUT"
		if engine.state.pool.has(id):engine.state.pool[id]=int(engine.state.pool[id])-1
		var copies:=1 if engine.state.pool.has(id) else 0
		var card=engine.make_card(id,int(p.id),copies)
		card["timewarped"]=true
		engine.S15.lock_opening_purchase(engine,p,card)
		purchased_stats=engine.stats(card)
		purchased_types=engine.card_types(card).duplicate()
		hand_push(engine,p,card)
	elif str(option.get("kind",""))=="power":
		var error := resolve_power_offer(engine, p, option)
		if error != "":return error
	else:
		var id := str(option.id)
		var effect_id: String = engine.TimewarpSpells.special_id_for_content(engine, id)
		if engine.TimewarpSpells.casts_on_purchase(effect_id) and not engine.S15.opening_visit(engine,p):
			if not engine.TimewarpSpells.purchase(engine, p, id):return "TIME_WARP_EFFECT_FAILED"
		elif engine.TimewarpSpells.has_special_id(effect_id) and supported_definition(engine,engine.content.get_def(id)):
			var card: Dictionary=engine.make_card(id,int(p.id))
			engine.S15.lock_opening_purchase(engine,p,card)
			hand_push(engine,p,card)
			if id==engine.TimewarpSpells.SCROLL:
				engine.TimewarpSpells.transform_scroll_card(engine,p,card)
		else:
			return "TIME_WARP_SPELL_NOT_IMPLEMENTED"
	option["sold"]=true
	spent_chronum(p,price)
	engine.emit("TimewarpOfferTaken",int(p.id),{"kind":str(option.get("kind","")),"id":option.id,"types":purchased_types,"attack":purchased_stats.x,"health":purchased_stats.y,"cost":price,"chronum":int(p.timewarp.chronum)})
	engine.check_triples(p)
	return ""

static func resolve_power_offer(engine,p: Dictionary,option: Dictionary) -> String:
	var offer_id:=str(option.get("id",""))
	var power_id:=str(option.get("power_id",""))
	var found:=false
	for row in roster_rows(MINOR,"spell"):
		var offer:=power_offer_for_row(row)
		if offer.is_empty():continue
		var candidate_id:=str(offer.get("content_id",offer.get("engine_id",row_id(row))))
		if candidate_id==offer_id and str(offer.get("power_id",""))==power_id:
			found=true
			break
	if not found:return "TIME_WARP_POWER_NOT_IMPLEMENTED"
	var definition: Dictionary=engine.content.get_def(power_id)
	if definition.get("kind","")!="hero_power" or not supported_definition(engine,definition):return "TIME_WARP_POWER_NOT_IMPLEMENTED"
	var owned=engine.Powers.active(engine,p)
	var root:=str(definition.get("root_power_id",power_id))
	for id in owned:
		var owned_definition: Dictionary=engine.content.get_def(str(id))
		if id==power_id or str(owned_definition.get("root_power_id",id))==root:return "POWER_ALREADY_OWNED"
	if owned.size()>=2:return "TIME_WARP_POWER_SLOT_FILLED"
	return engine.Powers.timewarp_power(engine,p,power_id)

# Leave the tavern early (AI safety valve for drought visits).
static func abandon_command(engine,p: Dictionary) -> String:
	if not p.sessions.has("timewarp"):return "NO_CHOICE"
	var session=p.sessions.timewarp
	if session.resolved:return ""
	session.resolved=true;session.deferred=true
	record_visit(p)
	engine.emit("TimewarpVisited",int(p.id),{"kind":str(session.get("tier_kind",""))})
	hand_flush(engine,p)
	engine.Kwnum.pay_combat_survivors(engine,p)
	engine.Zerus.on_turn_start(engine,p)
	engine.StarCraft.on_turn_start(engine,p)
	return ""

static func close_visit(engine,p: Dictionary) -> void:
	if not p.sessions.has("timewarp"):return
	var session=p.sessions.timewarp
	if not session.resolved:
		session.resolved=true;session.deferred=true
		record_visit(p)
		engine.emit("TimewarpVisited",int(p.id),{"kind":str(session.get("tier_kind",""))})
	hand_flush(engine,p)
	engine.Kwnum.pay_combat_survivors(engine,p)
	# Official: the visit is over. Drop the session so it never lingers on the UI
	# in later rounds; the `complete` ledger already marks this round as visited.
	p.sessions.erase("timewarp")

# ---------------------------------------------------------------- AI
static func ai_action(engine,p: Dictionary) -> Dictionary:
	var session=p.get("sessions",{}).get("timewarp",{})
	if session.is_empty() or session.resolved:return {}
	if bool(engine.state.get("ablation_ai_leave_timewarp",false)) and (not engine.state.has("ablation_ai_leave_timewarp_seats") or int(p.id) in engine.state.ablation_ai_leave_timewarp_seats):return {"kind":"timewarp_close","payload":{}}
	if not session.get("available",false):return {"kind":"timewarp_close","payload":{}}
	var budget=chronum(p)
	var want=-1;var best=0.0
	for i in session.options.size():
		var option=session.options[i]
		if option.get("sold",false) or int(option.get("cost",1))>budget:continue
		var value=1.0
		if str(option.kind)=="minion":
			var d=engine.content.get_def(str(option.id))
			var card=engine.prospective_card(str(option.id),int(p.id))
			value=float(engine.ai_minion_value(card,d))
			# The optional shared scorer uses the same weights as ordinary recruits.
			if not engine.ai_feature_enabled(card,"ai_timewarp_value"):
				var s=engine.stats(card)
				value=float(s.x+s.y+int(d.get("tier",0))*2)
			if engine.state.pool.has(str(option.id)) and int(engine.state.pool[str(option.id)])<=0:value=0.0
		elif str(option.kind)=="power":value=2.0
		else:value=1.5
		value/=float(int(option.get("cost",1)))
		if value>best:best=value;want=i
	if want<0:return {"kind":"timewarp_close","payload":{}}
	return {"kind":"timewarp_buy","payload":{"index":want,"option_id":str(session.options[want].id)}}

# ---------------------------------------------------------------- save helpers
# Legacy saves predate the timewarp ledger. Any leftover T6/T9 Trinket session
# is closed because S15 no longer offers those match-wide.
static func migrate_on_restore(p: Dictionary) -> void:
	ensure(p)
	var l: Dictionary=p.timewarp
	for key in ["opened","complete"]:
		if not l.get(key,{}) is Dictionary:l[key]={}
	if not l.has("chronum"):l["chronum"]=0
	# An UNRESOLVED visit must survive a save/load (the player is mid-visit and
	# re-opens on the same round, guarded by the `complete` ledger in on_turn_start).
	# A RESOLVED visit is finished — drop it so the closed tavern never lingers or
	# re-appears on later rounds.
	if p.sessions.has("timewarp") and p.sessions.timewarp.get("resolved",false):p.sessions.erase("timewarp")
	for key in ["lesser","greater"]:
		if p.sessions.has(key) and not p.sessions[key].get("resolved",false):p.sessions.erase(key)

# ---------------------------------------------------------------- view / validate
static func summary(engine,p: Dictionary) -> Dictionary:
	ensure(p)
	var session=p.sessions.get("timewarp",{})
	var options=[]
	for option in session.get("options",[]):
		var d=engine.content.get_def(str(option.id))
		var sold:=bool(option.get("sold",false))
		options.append({"kind":str(option.kind),"id":str(option.id),"name":str(d.get("name",option.id)),"cost":int(option.get("cost",1)),"sold":sold,"available":not sold and int(option.get("cost",1))<=chronum(p)})
	return {"open":tavern_open(p),"tier_kind":str(session.get("tier_kind","")),"available":bool(session.get("available",false)),"chronum":chronum(p),"grant":int(session.get("grant",CHRONUM_GRANT.get(str(session.get("tier_kind","")),0))),"options":options,"used":used(engine,p)}

static func validate(p: Dictionary) -> String:
	ensure(p)
	var l: Dictionary=p.timewarp
	if not l.get("opened",{}) is Dictionary or not l.get("complete",{}) is Dictionary:return "INVALID_TIMEWARP_LEDGER"
	if typeof(l.get("chronum",0)) not in [TYPE_INT,TYPE_FLOAT] or int(l.get("chronum",0))<0:return "INVALID_CHRONUM"
	# Offers quote catalog ids, not live cards, so a visit can be saved and restored.
	if p.sessions.has("timewarp"):
		var session=p.sessions.timewarp
		if not session.get("options",[]) is Array:return "INVALID_TIMEWARP_SESSION"
		for option in session.options:
			if not option is Dictionary or not option.has("kind") or not option.has("id"):return "INVALID_TIMEWARP_SESSION"
			if typeof(option.get("cost",0)) not in [TYPE_INT,TYPE_FLOAT] or int(option.cost)<1:return "INVALID_TIMEWARP_SESSION"
			if typeof(option.get("sold",false))!=TYPE_BOOL:return "INVALID_TIMEWARP_SESSION"
	return ""
