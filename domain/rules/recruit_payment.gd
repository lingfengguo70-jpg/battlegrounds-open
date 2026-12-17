extends RefCounted

const Attributes=preload("res://domain/rules/spell_attributes.gd")
const Timewarped=preload("res://domain/rules/timewarp_minion_effects.gd")

static func common(engine,p: Dictionary,cost: int,plan: Dictionary,gate: String) -> Dictionary:
	var life=bool(plan.life)
	var damage=engine.Demons.hurt_preview(p,cost if life else 0)
	var reason=gate
	if reason=="":
		if life and int(p.health)<cost-mini(int(p.armor),cost):reason="NOT_ENOUGH_HEALTH"
		elif not life and int(p.coins)<cost:reason="NOT_ENOUGH_COINS"
	var rewind=Timewarped.can_rewind_damage(engine,p) or engine.Buddies.total(engine,p.board,"underling_rewind")>0 or p.board.any(func(c):return not engine.Demons.specs(engine,c,"rewind").is_empty() or not engine.Demons.specs(engine,c,"corrosion").is_empty())
	return {"cost":cost,"plan":plan,"life":life,"damage":damage,"reason":reason,"available":reason=="","rewind":rewind,"source_id":"","remaining":-1}
static func refresh(engine,p: Dictionary) -> Dictionary:
	var gate: String=engine.shop_action_error(p,"refresh")
	if p.trinkets.any(func(v):return v.id=="BG35_MagicItem_930" and v.get("whistle_ready",false)):
		var facts=common(engine,p,0,{"life":false},gate);facts.merge({"kind":"refresh","free":true,"free_count":int(p.free_refresh),"prince_quotas":[],"prince_total":0,"source_id":"BG35_MagicItem_930","remaining":1},true);return facts
	var base=2 if engine.has_power(p,"TB_BaconShop_HP_054") else 1
	var passive_free=engine.Buddies.rat_refresh(engine,p)
	var cost=0 if int(p.free_refresh)>0 or passive_free else base
	var plan=engine.Demons.refresh_payment(engine,p,cost)
	var result=common(engine,p,cost,plan,gate);result["kind"]="refresh";result["free"]=cost==0;result["passive_free"]=passive_free
	result["free_count"]=maxi(0,int(p.free_refresh));result["prince_quotas"]=[]
	for c in p.board:
		var specs=engine.Demons.specs(engine,c,"prince")
		if specs.is_empty():continue
		var limit=int(specs[0].amount);var used=int(c.get("prince_used",0)) if int(c.get("prince_round",-1))==int(engine.state.round) else 0
		result.prince_quotas.append({"instance_id":c.instance_id,"id":c.def_id,"remaining":maxi(0,limit-used)})
	result["prince_total"]=result.prince_quotas.reduce(func(total,q):return total+int(q.remaining),0)
	if plan.has("card"):
		var c=plan.card;result.source_id=str(c.def_id)
		var limit=int(engine.Demons.specs(engine,c,"prince")[0].amount)
		result.remaining=limit-(int(c.get("prince_used",0)) if int(c.get("prince_round",-1))==int(engine.state.round) else 0)
	return result
static func buy(engine,p: Dictionary,c: Dictionary) -> Dictionary:
	var gate: String=engine.shop_action_error(p,"buy")
	if c.is_empty():return {"kind":"buy","available":false,"reason":"CARD_NOT_IN_SHOP" if gate=="" else gate}
	var d=engine.play_definition(c);var plan=engine.Demons.payment(engine,p,d)
	var base_cost=engine.Naga.power_cost(engine,p,d)
	if base_cost>0 and d.kind=="minion" and engine.Mechs.mech(engine,c) and engine.Mechs.magnetic(engine,c.def_id) and engine.R13Items.has(engine,p,"BG35_MagicItem_743"):
		base_cost=2
	var battlecry: bool=d.kind=="minion" and engine.Triggers.has_battlecry(engine,c)
	var quote=engine.Fish.purchase_quote(engine,p,c,base_cost,battlecry)
	var cost=int(quote.cost)
	if d.get("is_tavern_spell",false) and not plan.life:
		var discount=int(p.get("next_spell_discount",0))+int(p.get("timewarp_next_tavern_spell_discount",0))
		discount+=int(p.get("r134",{}).get("discount",0))+int(engine.R135.has(engine,p,"BG28_Reward_500"))
		if engine.has_handler(p,"tae") and int(p.get("tavern_bought",0))%3==2:cost=0
		if Attributes.grants_minion_stats(engine,d):discount+=Timewarped.stat_spell_discount(engine,p)
		cost=maxi(0,cost-discount)
	elif not plan.life and battlecry and cost>0:
		cost=maxi(0,cost-Timewarped.battlecry_minion_discount(engine,p))
	var uses_aranna_free=false
	if not plan.life and d.kind=="minion" and engine.has_power(p,"TB_BaconShop_HP_065t2") and int(p.get("aranna_free_round",-1))!=int(engine.state.round):
		cost=0;uses_aranna_free=true
	var cruiser_free: bool=not plan.life and d.has("battlecruiser_upgrade") and engine.StarCraft.first_upgrade_free(engine,p)
	if cruiser_free:cost=0
	var result=common(engine,p,cost,plan,gate);result["kind"]="buy";result["free"]=cost==0
	result["battlecry"]=battlecry
	result["uses_cruiser_free"]=cruiser_free
	result["uses_shop_discount"]=quote.uses_shop_discount and not uses_aranna_free and not cruiser_free
	result["uses_aranna_free"]=uses_aranna_free
	if gate=="":
		if engine.find_index(p.shop,int(c.instance_id))<0:result.reason="CARD_NOT_IN_SHOP"
		elif p.hand.size()>=int(engine.content.rules.hand_limit):result.reason="HAND_FULL"
	result.available=result.reason==""
	if plan.has("item"):
		result.source_id=str(plan.item.id);result.remaining=1
	elif result.life:result.source_id=str(d.id)
	return result
static func play(engine,p: Dictionary,c: Dictionary) -> Dictionary:
	var d=engine.content.get_def(c.def_id);var hits=0;var sources=[];var discoveries=0
	if d.kind=="minion":
		for listener in p.board:
			for e in engine.Triggers.effects(engine,listener):
				if e.get("handler","")!="round10" or e.get("op","")!="weaver" or e.get("trigger","")!="minion_played":continue
				if e.get("exclude_source",false) and int(listener.instance_id)==int(c.instance_id):continue
				if "恶魔" not in d.card_types and "全部种族" not in d.card_types:continue
				hits+=int(e.amount);sources.append(str(listener.def_id))
		for e in engine.Triggers.effects(engine,c):
			if e.get("handler","")=="round10" and e.get("op","")=="damage_discover" and e.get("trigger","")=="battlecry":
				discoveries+=int(e.amount)*engine.Triggers.battlecry_times(engine,p,c)
	var eligible=engine.state.phase=="recruit" and p.alive and p.choices.is_empty() and not engine.CardLock.locked(engine,p,c) and engine.find_index(p.hand,int(c.instance_id))>=0
	return {"trigger_hits":hits,"sources":sources,"discoveries":discoveries,"immune":bool(p.get("hero_immune",false)),"active":eligible and (hits>0 or discoveries>0),"damage":engine.Demons.hurt_preview(p,hits)}
