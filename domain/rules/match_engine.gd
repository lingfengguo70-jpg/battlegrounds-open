extends RefCounted
const RECRUIT_DURATION_MS := 145000
const Pairing=preload("res://domain/rules/round143_pairing.gd")
const ExternalText = preload("res://domain/resources/external_content.gd")
const StartRewards=preload("res://domain/rules/round_start_rewards.gd")
const R136=preload("res://domain/rules/round136_rewards.gd")
const R136Slots=preload("res://domain/rules/round136_slots.gd")
const R135=preload("res://domain/rules/round135_quests.gd")
const R134=preload("res://domain/rules/round134_prizes.gd")
const Yogg=preload("res://domain/rules/yogg_automatic.gd")
const Registry=preload("res://domain/rules/content_registry.gd")
const RNG=preload("res://domain/rules/deterministic_rng.gd")
const Special=preload("res://domain/rules/special_rules.gd")
const Selection=preload("res://domain/rules/selection_service.gd")
const Combat=preload("res://domain/rules/combat_service.gd")
const EffectDispatcher=preload("res://domain/rules/effect_dispatcher.gd")
const ActionAvailability=preload("res://domain/rules/action_availability.gd")
const Triggers=preload("res://domain/rules/trigger_rules.gd")
const Gifts=preload("res://domain/rules/dark_gift_rules.gd")
const Elementals=preload("res://domain/rules/elemental_rules.gd")
const Quilboar=preload("res://domain/rules/quilboar_rules.gd")
const Naga=preload("res://domain/rules/naga_rules.gd")
const SpellHistory=preload("res://domain/rules/spell_history.gd")
const Pirates=preload("res://domain/rules/pirate_rules.gd")
const Beasts=preload("res://domain/rules/beast_rules.gd")
const Fish=preload("res://domain/rules/murloc_rules.gd")
const Demons=preload("res://domain/rules/demon_rules.gd")
const Mechs=preload("res://domain/rules/mech_rules.gd")
const Dragons=preload("res://domain/rules/dragon_rules.gd")
const Kwnum=preload("res://domain/rules/kwnum_rules.gd")
const Aberrations=preload("res://domain/rules/aberration_rules.gd")
const Deities=preload("res://domain/rules/deity_rules.gd")
const R16=preload("res://domain/rules/round16_effects.gd")
const Timewarp=preload("res://domain/rules/timewarp_rules.gd")
const TimewarpSpells=preload("res://domain/rules/timewarp_spells.gd")
const Buddies=preload("res://domain/rules/s15_buddies.gd")
const StarCraft=preload("res://domain/rules/s15_starcraft.gd")
const Zerus=preload("res://domain/rules/timewarp_zerus.gd")
const TimewarpMinions=preload("res://domain/rules/timewarp_minion_effects.gd")
const S15=preload("res://domain/rules/s15_heroes.gd")
const Payment=preload("res://domain/rules/recruit_payment.gd")
const R13Items=preload("res://domain/rules/round13_trinkets.gd")
const R13=preload("res://domain/rules/round13_minions.gd")
const Heroes7=preload("res://domain/rules/round7_heroes.gd")
const Powers=preload("res://domain/rules/power_slots.gd")
const R133=preload("res://domain/rules/round133_rules.gd")
const Secrets133=preload("res://domain/rules/round133_secrets.gd")
const KeywordAlias=preload("res://domain/rules/keyword_alias.gd")
const R132=preload("res://domain/rules/round132_powers.gd")
const Shop132=preload("res://domain/rules/round132_shop.gd")
const CardLock=preload("res://domain/rules/card_lock.gd")
const Combat132=preload("res://domain/rules/round132_combat.gd")
var power_context: Dictionary={}
var content
var state: Dictionary = {}
var events: Array = []
var spell_history: Array=[]
var committing_choice: Dictionary={}
const Persistence=preload("res://domain/rules/save_journal.gd")
var persistence_epoch: int=0
var persistence_cache: Dictionary={}
var loaded_from_backup: bool=false
var receipts: Dictionary = {}
var command_log: Array = []
const UNDO_HISTORY_LIMIT=3
var undo_history: Array=[]
var undo_checkpoint: Dictionary:
	get:return {} if undo_history.is_empty() else undo_history[-1]
var undo_tracking_enabled: bool=true
var cause: String = ""
var draining_effects: bool=false
const Creation=preload("res://domain/rules/undead_creation.gd")
const Undead=preload("res://domain/rules/undead_rules.gd")
var combat_context: Dictionary={}
var record_combat_frames: bool=true
var effect_target: Dictionary={}
var effect_source: Dictionary={}
var resolution_phase: String=""
var current_spell: Dictionary={}
var cast_destroy_succeeded: bool=false
const Acquisition=preload("res://domain/rules/acquisition_source.gd")
const Fast=preload("res://domain/rules/fast_action_policy.gd")
const Choices=preload("res://domain/rules/choice_automation.gd")
const Core=preload("res://domain/rules/core_protection.gd")
const Continuation=preload("res://domain/rules/action_continuation.gd")
var settlement_depth: int=0
var checking_triples: bool=false
var ai_turn_reports: Array=[]
var ai_recruit_models: Dictionary={}
func auto_play_args(p: Dictionary,card: Dictionary) -> Dictionary:
	var args={"instance_id":card.instance_id,"index":p.board.size()}
	var d=play_definition(card)
	if d.effects.any(func(e):return e.handler=="magnetic"):
		for c in p.board:
			if legal_magnetic_target(p,card,c):args["target_id"]=c.instance_id;return args
	if requires_battlecry_target(d):
		for c in p.board+p.shop:
			var candidate=args.duplicate();candidate["target_id"]=c.instance_id
			if validate_hand_play(p,candidate).is_empty():return candidate
	return args
func enqueue_choice(p: Dictionary,choice: Dictionary) -> void:
	Choices.enqueue(self,p,choice)
func legacy_auto_target(root: String="") -> bool:
	var chain=state.get("auto_chain",{})
	return chain.get("target_policy","")=="legacy_first_legal" and (root=="" or root==chain.get("root_action_id",""))
func start_auto_chain(p: Dictionary,instance_id: int,confirmed: bool=false) -> String:
	if R134.sale_blocked(p):return "WHEEL_ANIMATION_PENDING"
	if int(p.id)!=0 or state.phase!="recruit":return "WRONG_PHASE"
	if int(state.get("fast_mode_level",0))!=2:return "FAST_MODE_DISABLED"
	if state.has("auto_chain") or not p.choices.is_empty():return "AUTO_CHAIN_BUSY"
	for session in p.sessions.values():
		if not session.resolved and not session.get("deferred",false):return "UNRELATED_SESSION"
	var i=find_index(p.hand,instance_id)
	if i<0:return "CARD_NOT_IN_HAND"
	var card=p.hand[i]
	if play_definition(card).kind!="minion":return "MINION_REQUIRED"
	var policy=Fast.classify(self,p,card,true)
	if not policy.reasons.is_empty() or policy.unknown_dynamic:return "FAST_EFFECT_REQUIRES_MANUAL"
	var args=auto_play_args(p,card);var error=validate_hand_play(p,args)
	if not error.is_empty():return error
	if not confirmed and Continuation.request(self,p,card,"sell",{"kind":"auto_start","input_origin":"right_click","instance_id":instance_id,"play_args":args,"mode":"play_then_sell","target_policy":"legacy_first_legal"}):return ""
	state["auto_chain"]=Fast.chain(self,p,"play_then_sell",instance_id,"legacy_first_legal")
	error=apply_command(p,"play",args)
	if not error.is_empty():state.erase("auto_chain");return error
	return ""
func advance_auto_chain(_p: Dictionary) -> void:
	
	while state.has("auto_chain") and not state.has("confirmation") and state.phase=="recruit":
		var p=state.players[0];var chain=state.auto_chain
		if int(chain.steps)>=128:stop_auto_chain("PROGRESS_BUDGET");return
		drain_effects();resume_tails(p)
		settle_recruit_deaths()
		if state.phase!="recruit":return
		if state.has("confirmation"):return
		check_triples(p);drain_rewards(p)
		if not p.choices.is_empty():
			var choice=p.choices[0];Choices.refresh(choice)
			if choice.get("root_action_id","")!=chain.root_action_id or not choice.has("session_id") or choice.get("auto_policy","")!="random_legal_effect_option":stop_auto_chain("UNRELATED_CHOICE");return
			var kind="choose";var args={};var legal=[];var rng_before=state.streams.duplicate(true)
			if choice.selection_semantics=="entity_target":
				if not legacy_auto_target():chain.stage="manual_target";return
				if choice.kind=="choose_target":
					var candidates=(p.board+p.shop).filter(func(c):return str(content.get_def(c.def_id).get("kind",""))=="minion" and not Quilboar.need_target(self,p,choice,c))
					if candidates.is_empty():stop_auto_chain("NO_LEGAL_TARGET");return
					kind="choose_target";args={"target_id":candidates[0].instance_id}
				else:
					legal=Choices.eligible(self,p,choice)
					if legal.is_empty():stop_auto_chain("NO_LEGAL_TARGET");return
					args={"index":legal[0]}
			elif choice.selection_semantics=="effect_option":
				legal=Choices.eligible(self,p,choice)
				if legal.is_empty():stop_auto_chain("NO_LEGAL_OPTION");return
				args={"index":legal[RNG.next(state.streams,"choice",legal.size())]}
			else:stop_auto_chain("UNKNOWN_SESSION");return
			var identity={"root_action_id":choice.root_action_id,"session_id":choice.session_id,"revision":choice.revision,"kind":choice.kind,"eligible_indices":legal,"chosen_index":args.get("index",-1),"target_id":args.get("target_id",-1),"RNG_before":rng_before,"RNG_after":state.streams.duplicate(true)}
			var error=Choices.step(self,kind,args)
			if not error.is_empty():state.streams=rng_before;stop_auto_chain(error);return
			state.auto_chain.steps+=1;state.auto_chain.stage="settle"
			emit("AutoSelectionResolved",0,identity);settle_recruit_deaths();continue
		if chain.mode=="play_then_sell" and not chain.sold:
			if R134.sale_blocked(p):stop_auto_chain("WHEEL_ANIMATION_PENDING");return
			var i=find_index(p.board,int(chain.instance_id))
			if i<0:chain.sold=true;emit("AutoChainSourceGone",0,{"instance_id":chain.instance_id});continue
			if Continuation.request(self,p,p.board[i],"sell",{"kind":"command","command":"auto_sell","payload":{"instance_id":chain.instance_id}}):return
			var error=Choices.step(self,"auto_sell",{"instance_id":chain.instance_id})
			if error!="":stop_auto_chain(error);return
			state.auto_chain.steps+=1;settle_recruit_deaths();continue
		emit("AutoChainFinished",0,{"instance_id":chain.instance_id,"mode":chain.mode});state.erase("auto_chain")
func resume_cast_tail(p: Dictionary,children_first: bool=false) -> void:
	if state.has("confirmation") or not state.has("cast_tail"):return
	var tail=state.cast_tail;state.erase("cast_tail")
	var target=find_target(p,int(tail.target_instance))
	if target.is_empty():target=tail.get("target",{})
	var run=func():cast(p,tail.spell,target,int(tail.repeat),int(tail.next_effect),true,int(tail.times))
	if children_first:resolve_before_waiting_effects(run)
	else:run.call()
func resume_minion_play(p: Dictionary, card: Dictionary) -> void:
	var types = card_types(card)
	var types_at_play = types
	# Older saves already recorded the original types before any Battlecry transforms.
	for index in range(events.size() - 1, -1, -1):
		var event: Dictionary = events[index]
		if event.kind == "CardPlayedFromHand" and int(event.owner) == int(p.id) and int(event.payload.get("instance_id", -1)) == int(card.instance_id):
			types_at_play = event.payload.get("types", types)
			break
	emit("CardPlayFinished", int(p.id), {"id": card.def_id, "instance_id": card.instance_id, "types": types, "types_at_play": types_at_play})
	grant_triple_reward(p, card)
func resume_tails(p: Dictionary) -> void:
	resume_cast_tail(p)
	if state.has("confirmation"):return
	if state.has("play_tail"):
		var tail=state.play_tail;state.erase("play_tail")
		var c=find_target(p,int(tail.instance_id))
		if c.is_empty():c=tail.get("card",{})
		if not c.is_empty():
			if tail.get("choice_play",false):run_effects(p,c,"choice_play",{},true,1)
			if tail.get("choice_play",false) and int(c.get("grave_round",0))==int(state.round):Undead.recruit_destroy(self,p,c)
			if state.has("confirmation"):state["play_tail"]={"owner":p.id,"instance_id":c.instance_id,"card":c,"choice_play":false};return
			resume_minion_play(p,c);Demons.feed(self,p)
func stop_auto_chain(reason: String="MANUAL_STOP") -> void:
	if state.has("auto_chain"):emit("AutoChainStopped",0,{"reason":reason,"root_action_id":state.auto_chain.root_action_id})
	state.erase("auto_chain")
func capacity(cards: Array) -> int:
	return Special.capacity(cards)
func recruit_reborn(dead: Dictionary) -> Dictionary:
	var child=Combat.reborn(self,Combat.unit(self,dead))
	for key in ["attack","health","max_health","derived_attack","derived_health","keywords","shield","venom","poison"]:
		child.erase(key)
	child.extra_keywords.erase("REBORN")
	child["reborn_consumed"]=true
	return child
func _init(registry = null) -> void:
	content=registry if registry!=null else Registry.new()
static func tribe_selection(approved: Array,seed_value: int) -> Dictionary:
	var streams={"tribes":posmod(seed_value+131071,2147483646)+1}
	var tribes=RNG.shuffle(approved,streams,"tribes").slice(0,5) if approved.size()>5 else approved.duplicate()
	return {"tribes":tribes,"stream":streams.tribes}
func start(seed_value: int,hero_id: String="BG32_HERO_001",previous_solo_warband: Array=[]) -> String:
	var selection=tribe_selection(content.rules.validation_tribes,seed_value)
	var heroes=content.pool("hero",selection.tribes,false)
	if hero_id not in heroes:return "ILLEGAL_HERO_FOR_MATCH"
	if heroes.size()<8:return "NOT_ENOUGH_LEGAL_HEROES"
	heroes.erase(hero_id)
	var hero_stream={"ai_heroes":posmod(seed_value+"ai_heroes".hash(),2147483646)+1}
	heroes=RNG.shuffle(heroes,hero_stream,"ai_heroes")
	heroes.push_front(hero_id)
	persistence_epoch+=1;persistence_cache={}
	undo_history.clear()
	state={"schema_version":1,"rules_version":content.pack.rules_version,"content_hash":content.content_hash,"numeric_profile_hash":content.numeric_profile_hash,"seed":seed_value,
		"revision":0,"round":1,"phase":"recruit","remaining_ms":RECRUIT_DURATION_MS,"paused":false,"next_instance":1,"event_seq":0,
		"round_start_autosave":{"round":1,"status":"pending"},
		"enabled_tribes":content.rules.validation_tribes.duplicate(),"global_tribes":content.rules.validation_tribes.duplicate(),"streams":{},"players":[],"pool":{},"results":[],"ghosts":[],"champion":-1,"effect_queue":[]}
	if not previous_solo_warband.is_empty():state["previous_solo_warband"]=previous_solo_warband.duplicate(true)
	state.streams["tribes"]=selection.stream;state.enabled_tribes=selection.tribes
	for i in 8: state.streams["shop"+str(i)]=posmod(seed_value+i*7919,2147483646)+1
	for stream in ["combat","pairing","choice","effects"]: state.streams[stream]=posmod(seed_value+stream.hash(),2147483646)+1
	for i in 8:
		var h=content.get_def(heroes[i])
		state.players.append({"id":i,"name":ExternalText.phrase("domain_rules_match_engine.start.7239450b723d", "自己") if i==0 else ExternalText.phrase("domain_rules_match_engine.start.2bb5b7aadde5", "对手 ")+str(i),"hero_id":h.id,
			"health":int(h.health),"armor":int(h.armor),"tier":1,"coins":3,"cap_bonus":0,"turn_start_coin_cap":3,"current_coin_cap":3,"upgrade_cost":5,"buddy_game_gold_spent":0,
			"hand":[],"board":[],"shop":[],"pending_rewards":[],"frozen":false,"alive":true,"rank":0,
			"free_refresh":0,"next_coins":0,"elementals_played":0,"elemental_bonus_attack":0,"elemental_bonus_health":0,"ball_sold_count":0,
			"undead_attack":0,"undead_health":0,"spell_count":0,"tavern_spell_count":0,"power_used":false,"power_used_game":false,
			"choices":[],"post_battle_rewards":[],"sessions":{},"trinkets":[],"voucher_sources":[],"trinket_refreshes":0,"gift_refreshes":0,"gifts_bought":0,"gift_round":0,
			"timewarp":{"opened":{},"chronum":0,"complete":{}}})
	for id in stock_minion_ids():
		state.pool[id]=int(content.rules.pool_copies[int(content.get_def(id).tier)-1])
	events=[]; spell_history=[]; receipts={}; command_log=[]
	Deities.assign(self)
	for p in state.players:
		Powers.ensure(self,p)
		if has_power(p,"TB_BaconShop_HP_054"):p.upgrade_cost+=1
		for slot in p.power_slots:slot["acquired_order"]=StartRewards.stamp(self)
		StarCraft.start(self,p)
		Fish.initialize(self,p);Demons.turn_start(self,p);refill_shop(p,false,true,false,"initial_setup")
	R132.pairings(self)
	for p in state.players: R132.initialize(self,p);R136Slots.sync(self,p);R132.turn_start(self,p);turn_start_judgment(p)
	for p in state.players:Timewarp.on_turn_start(self,p)
	emit("MatchStarted",0,{"seed":seed_value,"mode":"validation_pool"})
	return ""
func round_start_settled(allow_open_visit: bool=false) -> bool:
	if state.get("phase","")!="recruit" or settlement_depth>0 or draining_effects:return false
	if state.players[0].has("hero_gift_due"):return false
	for key in ["round_start_cursor","recruit_end_pending","confirmation","auto_chain","play_tail","cast_tail","devour_tail"]:
		if state.has(key):return false
	if not allow_open_visit and Timewarp.tavern_open(state.players[0]):return false
	return state.get("effect_queue",[]).is_empty() and state.players[0].choices.is_empty() and not R134.pending(state.players[0])
func emit(kind: String,owner: int,payload: Dictionary = {}) -> void:
	state.event_seq+=1
	var entry={"seq":state.event_seq,"kind":kind,"owner":owner,"round":state.round,"phase":state.phase,"cause_id":cause,"root_cause_id":cause,"payload":payload.duplicate(true)}
	events.append(entry)
	if kind in ["AutomaticSpellUnavailable","EmptyDiscoveryPool"] and owner==0 and not entry.payload.has("presentation"):
		entry.payload["presentation"]=SpellHistory.context(self,state.players[owner],{},effect_source)
	SpellHistory.append(self,entry)
	preload("res://domain/rules/timewarp_minion_effects.gd").on_event(self, kind, owner, payload)
	var fact=entry.duplicate(true)
	R132.event(self,fact)
	R133.event(self,fact)
	R135.event(self,fact)
	if kind=="CardPlayFinished" and owner>=0 and owner<state.players.size():
		StarCraft.after_play(self,state.players[owner])
		Buddies.on_card_played(self,state.players[owner],payload,true)
		if content.get_def(str(payload.get("id",""))).get("kind","")=="minion":Aberrations.on_minion_played(self,state.players[owner],int(payload.get("instance_id",-1)))
	if kind=="HandEntered" and not payload.get("timewarp_redelivery",false) and owner>=0 and owner<state.players.size():
		Aberrations.on_obtain(self,Undead.board_player(self,owner),payload)
	if kind=="CardPlayedFromHand" and owner>=0 and owner<state.players.size():Buddies.on_card_played(self,state.players[owner],payload,false)
	if kind=="SpellResolved" and owner>=0 and owner<state.players.size():Buddies.on_spell_resolved(self,state.players[owner],payload)
	if kind=="ShopRefreshed" and owner>=0 and owner<state.players.size():Buddies.on_shop_refresh(self,state.players[owner])
	if owner>=0 and owner<state.players.size() and (kind=="CombatStatsChanged" or kind=="StatsChanged" and combat_context.is_empty()):
		Aberrations.on_stats_changed(self,Undead.board_player(self,owner),payload)
		Dragons.check_attack_threshold_shield(self,Undead.board_player(self,owner))
	if owner>=0 and owner<state.players.size() and kind in ["MinionPlayedFromHand","MinionSummoned"]:
		var entrant_owner=Undead.board_player(self,owner)
		Dragons.check_attack_threshold_shield(self,entrant_owner)
		var entrant_board=Undead.board(self,entrant_owner)
		var entrant_index=find_index(entrant_board,int(payload.get("instance_id",-1)))
		if entrant_index>=0:Buddies.on_dragon_entered(self,entrant_owner,entrant_board[entrant_index])
		if combat_context.is_empty():
			var bp=state.players[owner]
			var bidx=find_index(bp.board,int(payload.get("instance_id",-1)))
			if bidx>=0:Buddies.on_board_entered(self,bp,bp.board[bidx])
	if kind in ["HeroRecruitDamaged","HeroDamaged"] and owner>=0 and owner<state.players.size():R16.on_hero_damage(self,state.players[owner],int(payload.get("damage",payload.get("amount",0))))
	if kind=="CardBought" and owner>=0 and owner<state.players.size():
		R16.on_bought(self,state.players[owner],int(payload.get("cost",0)),str(payload.get("id","")))
		Buddies.on_card_bought(self,state.players[owner],payload)
	if kind=="MinionSold" and owner>=0 and owner<state.players.size():
		Buddies.on_minion_sold(self,state.players[owner],int(payload.get("instance_id",-1)))
	if kind=="CoinsSpent" and owner>=0 and owner<state.players.size():
		var spender=state.players[owner]
		spender["buddy_game_gold_spent"]=int(spender.get("buddy_game_gold_spent",0))+int(payload.get("amount",0))
		R16.on_spend(self,spender,int(payload.get("amount",0)))
	if kind in ["CoinsSpent","TavernUpgraded","CardBought"] and owner>=0 and owner<state.players.size():CardLock.update(self,state.players[owner],fact)
# A prospective card uses the same local setup without reserving an instance ID.
func preserve_surprise_base(card: Dictionary,original_id: String) -> void:
	if original_id!="BG_ELEMENTAL_OF_SURPRISE" or card.has("base_override"):return
	var reward=content.definitions[original_id]
	var canonical=content.get_def(original_id)
	if reward.attack!=canonical.attack or reward.health!=canonical.health:
		card["base_override"]={"attack":int(reward.attack),"health":int(reward.health)}
func prospective_card(id: String,owner: int,copies: int=0) -> Dictionary:
	if id=="BG32_236":id="BG32_236_G"
	var original_id=id
	id=content.canonical_minion_id(id)
	var d=content.get_def(id)
	var card={"instance_id":int(state.next_instance),"def_id":id,"owner":owner,"pool_base":d.get("pool_stock_id",d.get("base_id",id)),
		"pool_copies":copies,"modifiers":[],"extra_keywords":[],"gold_route":"","enhanced_reborn_available":false,"triple_receipt":false,"gifts":[]}
	preserve_surprise_base(card,original_id)
	if d.get("base_id","")=="BG34_320":card["last_rally_count"]=0
	if id=="BG_BOT_312t" and int(state.players[owner].get("satellite_card_bonus",0))>0:
		card["base_override"]={"attack":1+int(state.players[owner].satellite_card_bonus),"health":1+int(state.players[owner].satellite_card_bonus)}
	Fish.generated(self,state.players[owner],card)
	Quilboar.quota(self,card)
	return card
func make_card(id: String,owner: int,copies: int=0) -> Dictionary:
	var card=prospective_card(id,owner,copies)
	state.next_instance+=1
	qualify_gold(card,"created")
	# Printed stats for the card UI follow the same source of truth as gameplay.
	# The combat unit builders (Combat.unit/sanitize_card) re-settle them; the key
	# must exist as soon as the card does.
	if str(content.get_def(card.def_id).get("kind",""))=="minion": printed_stats(card)
	return card
func printed_stats(card: Dictionary) -> void:
	var printed=stats(card)
	card["attack"]=printed.x; card["health"]=printed.y
# A recruit-state change can alter what stats() computes (form swaps, base
# overrides, auras) without going through buff(). Reprint every recruit card of
# the touched owner so the printed values stay equal to stats(). Combat units
# (which carry "keywords") keep their live values.
func reprint_stats(p: Dictionary) -> void:
	for zone in ["board","hand","shop","pending_rewards"]:
		for card in p[zone]:
			if card.has("keywords") or str(content.get_def(card.def_id).get("kind",""))!="minion": continue
			printed_stats(card)
func reprint_stats_everywhere() -> void:
		for owner in state.players: reprint_stats(owner)
func exclude_gold_reward(card: Dictionary,source: String) -> void:
	card.triple_receipt=false
	card.erase("triple_reward_key");card.erase("gold_reward_source")
	card["gold_reward_excluded"]=source
func qualify_gold(card: Dictionary,source: String,no_reward: bool=false) -> void:
	var d=content.get_def(card.def_id)
	if d.get("kind","")!="minion" or not d.get("golden",false):return
	if no_reward or d.get("base_id","")=="BG32_236":
		exclude_gold_reward(card,source);return
	if card.has("gold_reward_excluded") or card.has("triple_reward_key"):return
	card.triple_receipt=true;card["triple_reward_key"]="gold:"+str(card.instance_id);card["gold_reward_source"]=source
func qualify_gold_copy(card: Dictionary,source: String) -> void:
	card.erase("triple_reward_key");card.triple_receipt=false;qualify_gold(card,source)
func stats(card: Dictionary,purpose: String="current") -> Vector2i:
	var d=content.get_def(card.def_id)
	if Beasts.immune(self,card):return Vector2i(0,2 if d.golden else 1)
	var p=state.players[int(card.owner)]
	for context_player in combat_context.get("players",[]):
		if int(context_player.id)==int(card.owner): p=context_player; break
	var base=card.get("base_override",{})
	var result=Vector2i(int(base.get("attack",d.get("attack",0))),int(card.get("reborn_base_health",base.get("health",d.get("health",0)))))
	for e in d.effects:
		if e.handler=="elemental_counter": result+=int(p.elementals_played)*Special.ice_gain(d.golden,int(p.elemental_bonus_attack),int(p.elemental_bonus_health))
		if e.get("handler","")==Buddies.HANDLER and e.get("op","")=="malorne_spend":
			result+=Vector2i.ONE*(int(p.get("buddy_game_gold_spent",0))/3)*int(e.amount)
	for m in card.modifiers: result+=Vector2i(int(m.get("attack",0)),int(m.get("health",0)))
	result+=Beasts.derived(self,p,card,purpose)
	result+=Mechs.derived(d,p)
	result+=R16.derived(self,card)
	result+=Aberrations.discard_stats(d)*Aberrations.discards(self,p)
	result+=Gifts.derived(self,p,card)
	result+=Naga.derived(d,p)
	for spec in d.effects:
		if spec.get("op","")=="extortion":result+=Vector2i(int(spec.attack),int(spec.health))*int(p.get("golden_played",0))
	if d.get("base_id","")=="BG25_008":
		var multiplier=2 if d.golden else 1
		result+=Vector2i(4*multiplier*int(p.get("knight_deaths",0))+int(p.get("knight_extra_attack",0)),2*multiplier*int(p.get("knight_deaths",0))+int(p.get("knight_extra_health",0)))
	if d.get("base_id","")=="BG_TTN_401":
		var n=maxi(0,int(p.get("automaton_summons",0))-(1 if card.get("automaton_counted",false) else 0))
		result+=Vector2i(3,2)*n*(2 if d.golden else 1)
	if "亡灵" in card_types(card) or "全部种族" in card_types(card): result+=Vector2i(int(p.undead_attack),int(p.get("undead_health",0)))
	if combat_context.is_empty():result+=Creation.aura(self,p,card)
	for item in p.trinkets:
		for e in content.get_def(item.id).effects:
			if e.handler=="tribe_attack" and (e.tribe in card_types(card) or "全部种族" in card_types(card)): result.x+=int(e.amount)
	return result
func coin_capacity(p: Dictionary) -> int:
	return int(p.get("current_coin_cap",mini(int(state.round)+2,10)+int(p.cap_bonus)))
func increase_coin_cap(p: Dictionary,amount: int) -> void:
	var previous=coin_capacity(p)
	p.cap_bonus+=amount
	p["current_coin_cap"]=previous+amount
	emit("CoinCapChanged",int(p.id),{"previous":previous,"current":p.current_coin_cap,"amount":amount})
func keywords(card: Dictionary) -> Array:
	var result=KeywordAlias.normalize(content.get_def(card.def_id).get("keywords",[]))
	if card.get("creation_option",false):result=Creation.component(self,str(card.def_id)).keywords.duplicate()
	for k in card.get("removed_keywords",[]):
		var tag=KeywordAlias.to_tag(k)
		if not tag in result: result.append(tag)
		result.erase(tag)
	if card.get("reborn_consumed",false): result.erase("REBORN")
	for k in card.extra_keywords:
		var tag=KeywordAlias.to_tag(k)
		if not tag in result: result.append(tag)
	for m in card.modifiers:
		if m.has("keyword") and not KeywordAlias.to_tag(m.keyword) in result: result.append(KeywordAlias.to_tag(m.keyword))
	return result
func buff(card: Dictionary,a: int,h: int,duration: String="permanent",source: String="effect",quest_gain: bool=true) -> void:
	if Beasts.immune(self,card):return
	# Recruit copies can receive permanent buffs during combat and can carry old derived stats.
	if not combat_context.is_empty() and card.has("max_health"):
		Undead.local_buff(self,card,a,h);return
	
	var layers=card.modifiers
	if not layers.is_empty() and layers[-1].size()==4 and layers[-1].has("attack") and layers[-1].has("health") and layers[-1].get("duration","")==duration and layers[-1].get("source","")==source:
		layers[-1].attack+=a;layers[-1].health+=h
	else:layers.append({"attack":a,"health":h,"duration":duration,"source":source})
	if combat_context.is_empty():R13Items.amalgam_gain(self,card,a,h,false,duration)
	if quest_gain:R135.stat_gain(self,card,a,h)
	emit("StatsChanged",int(card.owner),{"instance_id":card.instance_id,"attack":a,"health":h,"duration":duration})
	if combat_context.is_empty():Buddies.on_stats_gained(self,state.players[int(card.owner)],card,a,h,duration,source!="buddy_watcher",source not in ["buddy_tentacle","buddy_watcher"])
func add_keyword(card: Dictionary,keyword: String,duration: String="permanent") -> void:
	var combat_unit=not combat_context.is_empty() and card.has("keywords")
	var gained=keyword not in R133.bonus_words(self,card) if keyword in R133.WORDS else keyword not in (card.keywords if combat_unit else keywords(card))
	if combat_unit:
		if keyword not in card.keywords:
			card.keywords.append(keyword)
		if gained:
			Dragons.retain_combat_keyword(self,Undead.board_player(self,int(card.owner)),card,keyword)
		if keyword=="DIVINE_SHIELD": card.shield=true
		if keyword=="VENOMOUS": card.venom=true
		if keyword=="POISONOUS": card["poison"]=true
		if Gifts.count(self,card,28)>0 and not card.get("timewarp_chameleon_form",false):
			var p=state.players[int(card.owner)];var index=find_index(p.board,int(card.instance_id))
			if index>=0: add_keyword(p.board[index],keyword)
	elif duration=="permanent":
		if keyword not in card.extra_keywords: card.extra_keywords.append(keyword)
	else: card.modifiers.append({"keyword":keyword,"duration":duration})
	if not gained or keyword not in R133.WORDS:return
	if not combat_context.is_empty() and not combat_unit:return
	var player=Undead.board_player(self,int(card.owner))
	if card not in Undead.board(self,player) or int(card.get("health",1))<=0:return
	if R16.watches_keywords(self,player):R16.add_keyword_game(player,keyword)
	R16.on_bonus_keyword(self,player,card,keyword)
	Kwnum.on_bonus_keywords_gained(self,player,card,keyword)
func return_pool(card: Dictionary) -> void:
	for attached in card.get("attached_pool",[]): return_pool_copies(str(attached.id),int(attached.copies))
	if int(card.pool_copies)>0:
		return_pool_copies(str(card.pool_base),int(card.pool_copies))
func return_pool_copies(id: String,amount: int) -> void:
	if not state.pool.has(id):return
	# A generated card can retire a family whose available stock is already zero.
	# Reserve that loss against its next return without exposing negative stock.
	var debt=state.get("pool_retirement_debt",{})
	var offset=mini(amount,int(debt.get(id,0)))
	if offset>0:
		debt[id]=int(debt[id])-offset
		if int(debt[id])==0:debt.erase(id)
	state.pool[id]=int(state.pool.get(id,0))+amount-offset
func retire_pool_unit(card: Dictionary,reason: String) -> void:
	var id=str(card.pool_base)
	return_pool(card)
	card.pool_copies=0;card["attached_pool"]=[]
	# Spells and out-of-pool tokens have no finite shared stock to retire.
	if content.get_def(card.def_id).get("kind","")!="minion" or not state.pool.has(id):return
	var removed=0
	if int(state.pool[id])>0:state.pool[id]-=1;removed=1
	elif owned_pool_copies(id)>int(state.get("pool_retirement_debt",{}).get(id,0)):
		if not state.has("pool_retirement_debt"):state["pool_retirement_debt"]={}
		state.pool_retirement_debt[id]=int(state.pool_retirement_debt.get(id,0))+1
		removed=1
	emit("PoolUnitRetired",int(card.owner),{"id":id,"amount":removed,"reason":reason,"available":int(state.pool[id]),"debt":int(state.get("pool_retirement_debt",{}).get(id,0))})
func owned_pool_copies(id: String) -> int:
	var amount=0
	for p in state.players:
		if not p.alive:continue
		var owned=[]
		for zone in ["shop","board","hand","pending_rewards"]:owned.append_array(p[zone])
		for choice in p.choices:owned.append_array(Choices.reserved_cards(choice))
		for slot in p.get("power_slots",[]):
			for progress in [slot.progress,slot.get("temporary_restore",{}).get("progress",{})]:
				var ammo=progress.get("ammo",{})
				if not ammo.is_empty():owned.append(ammo.card)
		for c in owned:
			if str(c.get("pool_base",""))==id:amount+=int(c.get("pool_copies",0))
			for attached in c.get("attached_pool",[]):
				if str(attached.id)==id:amount+=int(attached.copies)
	return amount
func refill_shop(p: Dictionary,keep: bool,notify: bool=true,preserve_individual: bool=false,reason: String="ordinary") -> bool:
	return Demons.refill(self,p,keep,notify,"",preserve_individual,reason)
func receive_card(p: Dictionary,card: Dictionary,source: Dictionary={},discovered: bool=false,buddy_gem_copy: bool=false) -> String:
	# Copies and returns to hand are new deliveries. Only drain_rewards redelivers.
	card.erase("timewarp_hand");card.erase("timewarp_queued")
	var ticket_fact=R133.capture(self,p,card)
	Fish.leave_shop(card)
	R133.strip(card)
	Fish.generated(self,p,card)
	Naga.generated(self,p,card)
	var origin=Acquisition.context(self,source)
	var spellcraft=bool(content.get_def(card.def_id).get("is_spellcraft",false))
	var overflow_hand=Timewarp.tavern_open(p)
	if origin.origin_kind=="unclassified_special":emit("AcquisitionSourceMissing",int(p.id),{"instance_id":card.instance_id,"root_action_id":cause})
	card["acquisition_source"]=origin
	var presentation=SpellHistory.context(self,p,card,source) if int(p.id)==0 and str(content.get_def(card.def_id).get("kind",""))=="spell" else {}
	var result="granted"
	if (overflow_hand or p.hand.size()<int(content.rules.hand_limit)) and not ((spellcraft or origin.origin_kind in ["darkmoon_prize","quest_reward"]) and not p.pending_rewards.is_empty()):
		# Keep the hand-entry marker for cards delivered during the visit.
		if overflow_hand:card["timewarp_hand"]=true
		p.hand.append(card)
		if discovered:Buddies.card_discovered(self,p,card)
		emit("HandEntered",int(p.id),{"instance_id":card.instance_id,"id":card.def_id})
		emit("CardGranted",int(p.id),{"id":card.def_id,"instance_id":card.instance_id,"origin":origin,"presentation":presentation})
	elif spellcraft or Acquisition.protected(origin):
		result="queued";p.pending_rewards.append(card)
		if discovered:Buddies.card_discovered(self,p,card)
		emit("RewardQueued",int(p.id),{"id":card.def_id,"instance_id":card.instance_id,"origin":origin,"presentation":presentation})
	else:
		return_pool(card)
		emit("CardBurned",int(p.id),{"id":card.def_id,"instance_id":card.instance_id,"origin":origin,"presentation":presentation})
		return "burned"
	R133.acquired(self,p,card,ticket_fact)
	check_triples(p)
	Pirates.obtained(self,p,card)
	Aberrations.on_obtain_deity_bonus(self,p,card)
	if not buddy_gem_copy:Buddies.after_card_received(self,p,card)
	return result
func drain_rewards(p: Dictionary) -> void:
	if settlement_depth>0 or draining_effects or not state.get("effect_queue",[]).is_empty() or not p.choices.is_empty() or state.has("confirmation"):return
	while p.hand.size()<int(content.rules.hand_limit) and not p.pending_rewards.is_empty():
		var card=p.pending_rewards.pop_front();p.hand.append(card)
		emit("HandEntered",int(p.id),{"instance_id":card.instance_id,"id":card.def_id,"timewarp_redelivery":card.get("timewarp_queued",false)})
		emit("RewardDelivered",int(p.id),{"instance_id":card.instance_id})
		check_triples(p)
		if not p.choices.is_empty() or state.has("confirmation"):break
func gain_coins(p: Dictionary,amount: int) -> void:
	p.coins=int(p.coins)+amount
	Pirates.balance(self,p)
func find_index(zone: Array,id: int) -> int:
	for i in zone.size():
		if int(zone[i].instance_id)==id: return i
	return -1
func find_target(p: Dictionary,id: int) -> Dictionary:
	for c in p.board+p.shop:
		if int(c.instance_id)==id and (str(content.get_def(c.def_id).get("kind",""))=="minion" or c in p.shop and content.get_def(c.def_id).get("is_tavern_spell",false)): return c
	return {}
func action_state() -> Dictionary:
	# Finished combat playback is immutable during recruit. Keep its identity in
	# local rollback/preview copies; external snapshot() still copies everything.
	if state.get("phase","")!="recruit" or not state.has("combat_frames"):return state.duplicate(true)
	var live=state.duplicate();live.erase("combat_frames")
	var copied=live.duplicate(true);var ordered=state.duplicate()
	ordered.merge(copied,true)
	return ordered
func undo_ready() -> bool:
	if state.get("phase","")!="recruit" or state.has("round_start_cursor") or state.has("recruit_end_pending") or state.get("r134_end_requested",false):return false
	if not undo_checkpoint.is_empty() and int(undo_checkpoint.round)==int(state.round):return true
	var marker=state.get("round_start_autosave",{})
	return round_start_settled(true) or (int(marker.get("round",-1))==int(state.round) and marker.get("status","") in ["saved","failed","legacy_complete","loaded_complete"])
func undo_info() -> Dictionary:
	var reason="" if undo_ready() else "本回合开始尚未结算完成" if state.get("phase","")=="recruit" else "战斗或回合结束后不可撤销"
	if reason=="" and (undo_checkpoint.is_empty() or int(undo_checkpoint.round)!=int(state.round)):reason="本回合暂无可撤销操作"
	return {"available":reason=="","depth":undo_history.size(),"label":str(undo_checkpoint.get("label","")),"reason":reason}
func undo_continuation(kind: String,args: Dictionary) -> bool:
	if undo_checkpoint.is_empty():return false
	if kind in ["choose","choose_target","confirm_action","cancel_confirmation","cancel_choice"]:
		return str(state.get("active_root",""))==str(undo_checkpoint.root)
	if kind in ["open_choice","resolve_choice","refresh_choice","defer_choice"]:
		var session=state.players[0].sessions.get(R136Slots.normalize(self,state.players[0],str(args.get("category",""))),{})
		return str(session.get("root_action_id",""))==str(undo_checkpoint.root)
	return false
func undo_changed(before: Dictionary) -> bool:
	# Events, receipts and root bookkeeping alone are not a new player action.
	var left=before.duplicate();var right=state.duplicate()
	for key in ["revision","event_seq","active_root","confirmation_tickets"]:left.erase(key);right.erase(key)
	return left!=right
func undo_last() -> Dictionary:
	var info=undo_info()
	if not info.available:return {"accepted":false,"error_code":"UNDO_UNAVAILABLE","reason":info.reason,"new_revision":state.revision}
	var checkpoint=undo_history.pop_back()
	var autosave=state.get("round_start_autosave",{})
	state=checkpoint.state;events.resize(int(checkpoint.events));command_log.resize(int(checkpoint.commands))
	# Undo restores gameplay, not a round-start save already attempted on disk.
	if int(autosave.get("round",-1))==int(state.round):state["round_start_autosave"]=autosave
	spell_history=checkpoint.history;receipts=checkpoint.receipts;ai_turn_reports=checkpoint.get("ai_turn_reports",[])
	persistence_epoch+=1;persistence_cache={}
	cause="";effect_target={};effect_source={};current_spell={};committing_choice={};power_context={};combat_context={}
	resolution_phase="";cast_destroy_succeeded=false;draining_effects=false;settlement_depth=0;checking_triples=false
	reprint_stats_everywhere()
	return {"accepted":true,"error_code":"","new_revision":state.revision,"undone":checkpoint.label}
func submit(command: Dictionary) -> Dictionary:
	var id=str(command.get("command_id",""))
	if id.is_empty(): return {"accepted":false,"error_code":"MISSING_COMMAND_ID"}
	if receipts.has(id):
		if receipts[id].command!=command: return {"accepted":false,"error_code":"COMMAND_ID_COLLISION"}
		return receipts[id].response.duplicate(true)
	if int(command.get("expected_revision",-1))!=int(state.revision): return {"accepted":false,"error_code":"STALE_REVISION"}
	var pid=int(command.get("player_id",-1))
	if pid<0 or pid>=8: return {"accepted":false,"error_code":"INVALID_PLAYER"}
	var kind=str(command.get("kind",""))
	if kind=="undo":return undo_last() if pid==0 else {"accepted":false,"error_code":"NOT_HOST"}
	var clock_command=str(command.get("kind","")) in ["tick","pause","wheel_advance"]
	if clock_command and (pid!=0 or (state.phase!="recruit" and not (kind=="pause" and state.phase=="combat"))):return {"accepted":false,"error_code":"NOT_HOST" if pid!=0 else "WRONG_PHASE"}
	# A wheel tick can settle effects and try to end recruiting. Keep it transactional.
	var can_rollback=not clock_command or kind=="wheel_advance"
	var rollback_ai_receipts=can_rollback and kind=="end" and bool(state.get("ai_battle",false))
	var receipt_ids_before: Array = receipts.keys() if rollback_ai_receipts else []
	var before=action_state() if can_rollback else {}
	var event_start=events.size()
	# History entries are immutable; only append/pop_front changes this array.
	var history_before=spell_history.duplicate() if can_rollback else []
	var root_kinds=["buy","sell","play","fast_play","fast_play_sell","move","shop_move","refresh","upgrade","power","activate","freeze","timewarp_buy","timewarp_close","open_choice","resolve_choice","refresh_choice","defer_choice","choose","choose_target","confirm_action","cancel_confirmation","cancel_choice"]
	var capture=undo_tracking_enabled and pid==0 and not command.get("internal",false) and kind in root_kinds and undo_ready() and not undo_continuation(kind,command.get("payload",{}))
	# Reuse the transaction rollback state; append-only records need only a cursor.
	var checkpoint={"state":before,"events":event_start,"commands":command_log.size(),"history":history_before,"receipts":receipts.duplicate(),"round":state.round,"root":id,"label":kind,"ai_turn_reports":ai_turn_reports.duplicate(true)} if capture else {}
	cause=id
	if pid==0 and not clock_command and not state.has("active_root"):
		state["active_root"]=id;state["confirmation_tickets"]={}
	settlement_depth+=1
	var error=apply_command(state.players[pid],str(command.get("kind","")),command.get("payload",{}))
	settlement_depth-=1
	if error.is_empty() and state.phase=="recruit" and state.players[pid].alive and not clock_command and not state.has("round_start_cursor"):
		R132.changed(self,state.players[pid])
		R133.changed(self,state.players[pid])
		if str(command.get("kind","")) not in ["wheel_skip","wheel_present"]:R134.advance(self,state.players[pid])
		check_triples(state.players[pid])
		if not state.has("confirmation"):advance_discovery_queue(state.players[pid])
		if state.players[pid].board.size()>capacity(state.players[pid].board):error="RESULT_EXCEEDS_CAPACITY"
	if not error.is_empty():
		if can_rollback:
			state=before
			events.resize(event_start)
			spell_history=history_before
			if rollback_ai_receipts:
				for receipt_id in receipts.keys():
					if not receipt_ids_before.has(receipt_id):receipts.erase(receipt_id)
		return {"accepted":false,"error_code":error,"new_revision":state.revision}
	settle_recruit_deaths()
	if not clock_command:
		for player in state.players:
			if player.alive:drain_rewards(player)
	R132.resume_devour(self)
	if not clock_command and pid==0 and settlement_depth==0 and state.has("auto_chain") and not state.has("confirmation"):advance_auto_chain(state.players[0])
	if state.has("round_start_cursor"):advance_round_start()
	if state.has("recruit_end_pending"):finish_recruit_end()
	else:
		for player in state.players:R135.safe(self,player)
	if pid==0 and not clock_command and state.players[0].choices.is_empty() and not state.has("confirmation") and not state.has("auto_chain") and not state.has("recruit_end_pending"):
		state.erase("active_root");state["confirmation_tickets"]={}
	state.revision+=1
	var result={"accepted":true,"error_code":"","new_revision":state.revision,"event_start":event_start,"event_end":events.size()}
	receipts[id]={"command":command.duplicate(true),"response":result.duplicate(true)}
	if not command.get("internal",false): command_log.append(command.duplicate(true))
	if kind in ["end","continue"] or state.phase!="recruit" or (not before.is_empty() and int(state.round)!=int(before.round)):
		undo_history.clear()
	elif capture and undo_changed(before):
		undo_history.append(checkpoint)
		if undo_history.size()>UNDO_HISTORY_LIMIT:undo_history.pop_front()
	return result
func act(pid: int,kind: String,payload: Dictionary={}) -> Dictionary:
	return submit({"command_id":"local:"+str(int(state.revision)+1)+":"+str(pid)+":"+kind,"expected_revision":state.revision,"player_id":pid,"kind":kind,"payload":payload})
func settlement_error(kind: String) -> String:
	if state.has("devour_tail") and kind not in ["choose","choose_target","confirm_action","cancel_confirmation","tick","pause","wheel_advance","wheel_skip","wheel_present"]:return "DEVOUR_SETTLEMENT_PENDING"
	if state.has("round_start_cursor") and kind not in ["choose","choose_target","confirm_action","cancel_confirmation","tick","pause"]:return "TURN_START_PENDING"
	if state.has("recruit_end_pending") and kind not in ["end","choose","choose_target","confirm_action","cancel_confirmation","tick","pause","wheel_advance","wheel_skip","wheel_present"]:return "MANDATORY_CHOICE"
	return ""
func awaiting_confirmation(p: Dictionary) -> bool:
	return int(p.id)==0 and state.has("confirmation")
func ordinary_tavern_error(p: Dictionary) -> String:
	if Timewarp.tavern_open(p):return "TIME_WARP_OPEN"
	if S15.opening_visit(self,p):return "RECRUIT_SKIPPED"
	return ""
func recruit_skipped(p: Dictionary) -> bool:
	return int(state.round)<int(p.get("skip_recruit_until",0))
func shop_action_error(p: Dictionary,kind: String) -> String:
	var error=settlement_error(kind)
	if error!="":return error
	if awaiting_confirmation(p):return "AWAIT_CONFIRMATION"
	if state.phase!="recruit" or not p.alive:return "WRONG_PHASE"
	error=ordinary_tavern_error(p)
	if error!="":return error
	if not p.choices.is_empty():return "MANDATORY_CHOICE"
	return "RECRUIT_SKIPPED" if recruit_skipped(p) else ""
func apply_command(p: Dictionary,kind: String,args: Dictionary) -> String:
	var pending=settlement_error(kind)
	if pending!="":return pending
	if kind=="end" and state.has("recruit_end_pending"):finish_recruit_end();return ""

	if kind in ["sell","auto_sell","fast_play_sell"] and R134.sale_blocked(p):return "WHEEL_ANIMATION_PENDING"
	if R134.sale_blocked(p):
		if kind in ["play","fast_play"]:
			var i=find_index(p.hand,int(args.get("instance_id",-1)))
			if i>=0 and play_definition(p.hand[i]).get("effects",[]).any(func(e):return e.get("op","") in ["avalanche","invoke","nathanos_sell"]):return "WHEEL_ANIMATION_PENDING"
		if kind=="power":
			var slot=Powers.selected(self,p,int(args.get("slot_id",0)))
			if slot.get("active_power_id","")=="BG20_HERO_301p":return "WHEEL_ANIMATION_PENDING"
		if kind in ["choose","choose_target"] and not p.choices.is_empty() and p.choices[0].get("kind","")=="r132_target":
			var choice=p.choices[0]
			if choice.get("op","")=="swallow":return "WHEEL_ANIMATION_PENDING"
			if choice.get("op","")=="battlecry":
				var source=find_target(p,int(choice.first_id))
				if not source.is_empty() and Triggers.effects(self,source).any(func(e):return e.get("op","")=="nathanos_sell" and e.get("trigger","")=="battlecry"):
					return "WHEEL_ANIMATION_PENDING"
	var right_action=kind=="fast_play" and args.get("right_click",false) or kind=="sell" and args.get("right_click",false)
	if int(p.id)==0 and int(state.get("fast_mode_level",0))==2 and not state.has("auto_chain") and p.choices.is_empty() and right_action:
		state["auto_chain"]=Fast.chain(self,p,"play_only",int(args.get("instance_id",-1)))
	reprint_stats_everywhere()
	var error=_apply_command(p,kind,args)
	if error=="" and p.alive and state.phase=="recruit" and not state.has("confirmation"):
		advance_discovery_queue(p)
	# A pure function of the live state: settle every owners' printed stats after
	# each accepted command so handlers that change stats() through another
	# module (or another player) never leave the card UI stale.
	if error=="" and state.get("phase","")=="recruit" and not state.has("auto_chain"): reprint_stats_everywhere()
	if error=="" and state.has("auto_chain") and kind in ["play","fast_play","fast_play_sell"] and not p.choices.is_empty():
		var choice=p.choices[0]
		if choice.get("from_hand",false) and Choices.eligible(self,p,choice).is_empty():return "NO_LEGAL_TARGET"
	return error
func resolve_acquisition_choice(p: Dictionary,choice: Dictionary,index: int) -> String:
	if R132.cat_copy(choice):
		var error=R132.cat_reward_error(self,p,choice)
		if error!="":return error
		
		
		var origin=Acquisition.context(self,{"def_id":"TB_BaconShop_HP_080"},"cat_elimination_reward")
		origin["eliminated_player_id"]=int(str(choice.copy_source).trim_prefix("eliminated:"))
		origin["selection_session_id"]=str(choice.session_id)
		var delivered=receive_card(p,choice.options[index],origin,true)
		if delivered not in ["granted","queued"]:return "CAT_REWARD_NOT_RECEIVED"
		for i in choice.options.size():
			if i!=index:return_pool(choice.options[i])
		p.choices.pop_front()
		if not p.has("cat_rewards_claimed"):p["cat_rewards_claimed"]={}
		p.cat_rewards_claimed[str(choice.copy_source).trim_prefix("eliminated:")]=str(choice.session_id)
		Fish.discovered(self,p,choice.options[index]);check_triples(p);emit("ChoiceResolved",int(p.id));Pirates.discovered(self,p)
		return ""
	var discovery_snapshot={}
	for i in choice.options.size():
		if i==index:
			R13Items.selected(self,p,choice,choice.options[i])
			if choice.kind==StarCraft.FIXED_ZERG_CHOICE:StarCraft.fix_zerg(self,choice.options[i])
			discovery_snapshot=choice.options[i].duplicate(true)
			if choice.kind=="chameleon_discovery":
				R16.copy_discovered_deathrattle(self,p,int(choice.source_instance),choice.options[i])
			if choice.kind=="mech_magnetic" and choice.damage_source.has("magnetic_discovery_target"):
				attach_discovered_mech(p,choice.options[i],choice.damage_source)
			else:
				receive_card(p,choice.options[i],choice.get("acquisition_source",Acquisition.context(self,{},"ordinary")),Buddies.is_discovery(choice))
			if choice.kind=="demon_damage":Demons.hurt(self,p,int(content.get_def(choice.options[i].def_id).tier),choice.get("damage_source",{}))
		else:return_pool(choice.options[i])
	p.choices.pop_front()
	var producer_id=str(choice.get("acquisition_source",{}).get("producer_id",""))
	R135.discovered(self,p,discovery_snapshot,str(choice.kind),str(choice.get("session_id","")),producer_id)
	Fish.discovered(self,p,choice.options[index]);check_triples(p);emit("ChoiceResolved",int(p.id));Pirates.discovered(self,p)
	if choice.has("stock_discovery_remaining"):
		resolve_discovery(p,choice.stock_discovery_ids,str(choice.kind),int(choice.stock_discovery_remaining),choice.damage_source,bool(choice.stock_discovery_marked),int(choice.tier),true,choice)
	return ""
func _apply_command(p: Dictionary,kind: String,args: Dictionary) -> String:
	if kind=="buy":return _buy_from_shop(p,args)
	if kind=="refresh":return _refresh_shop(p)
	if kind=="fast_play":
		if int(p.id)!=0 or state.phase!="recruit":return "WRONG_PHASE"
		if int(state.get("fast_mode_level",0))!=2:return "FAST_MODE_DISABLED"
		var i=find_index(p.hand,int(args.get("instance_id",-1)))
		if i<0:return "CARD_NOT_IN_HAND"
		if p.hand[i].def_id==Naga.MANUAL_TARGET_SPELL or p.hand[i].get("learned_spell","")==Naga.MANUAL_TARGET_SPELL:return "FAST_EFFECT_REQUIRES_MANUAL"
		if args.get("right_click",false):
			var classification=Fast.classify(self,p,p.hand[i])
			if not classification.reasons.is_empty() or classification.unknown_dynamic:return "FAST_EFFECT_REQUIRES_MANUAL"
		return _apply_command(p,"play",args)
	if kind=="auto_sell":
		if not state.has("auto_chain"):return "NO_AUTO_CHAIN"
		var chain=state.auto_chain
		if chain.get("mode","")!="play_then_sell" or chain.sold or int(args.instance_id)!=int(chain.instance_id) or chain.root_action_id!=state.get("active_root",""):return "INVALID_AUTO_SALE"
		var i=find_index(p.board,int(args.instance_id));var card={} if i<0 else p.board[i]
		state.auto_chain.sold=true
		if not card.is_empty():sell_card(p,card)
		return ""
	if kind in ["confirm_action","cancel_confirmation"]:return Continuation.resolve(self,p,args,kind=="cancel_confirmation")
	if state.has("confirmation") and kind=="wheel_advance":return ""
	if awaiting_confirmation(p) and kind not in ["tick","pause"]:return "AWAIT_CONFIRMATION"
	if kind=="fast_play_sell":return start_auto_chain(p,int(args.get("instance_id",-1)))
	if kind in ["sell","activate","play"] and Core.enabled(self,p):
		var target=find_target(p,int(args.get("instance_id",-1))) if kind=="sell" else find_target(p,int(args.get("target_id",-1)))
		var action="sell" if kind=="sell" else "destroy"
		var destructive=kind=="sell"
		if kind=="activate" and not target.is_empty():
			var source=find_target(p,int(args.get("instance_id",-1)))
			destructive=not source.is_empty() and content.get_def(source.def_id).effects.any(func(e):return e.handler=="activate_destroy")
			var activated=find_target(p,int(args.get("instance_id",-1)))
			if not activated.is_empty() and content.get_def(activated.def_id).effects.any(func(e):return e.handler=="round_abn" and e.get("trigger","")=="activate"):destructive=true
		if kind=="play":
			var validation=validate_hand_play(p,args)
			if not validation.is_empty():return validation
			var i=find_index(p.hand,int(args.get("instance_id",-1)))
			if i>=0:
				var d=play_definition(p.hand[i])
				if d.kind=="spell":
					for spec in d.effects:
						if spec.get("op","") in ["avalanche","invoke"]:action="sell";destructive=true
						if spec.handler in ["slaughter","destroy_generate"]:destructive=true
		if destructive and Continuation.request(self,p,target,action,{"kind":"command","command":kind,"payload":args}):return ""
	if kind=="continue":
		if int(p.id)!=0 or state.phase!="combat":return "WRONG_PHASE"
		state.paused=false
		next_round();return ""
	if kind=="pause" and state.phase=="combat":
		if int(p.id)!=0:return "NOT_HOST"
		state.paused=not state.paused;return ""
	if state.phase!="recruit" or (not p.alive and kind not in ["end","tick","pause","wheel_advance"]): return "WRONG_PHASE"
	# A board-wide tavern spell with no minions on the board is a no-op that the
	# effect dispatcher reports as unsupported (rules diagnostic). Refuse it up front
	# (tavern spellcasting does not route through the AI-only play guard).
	if kind=="play" and p.board.is_empty():
		var held_index=find_index(p.hand,int(args.get("instance_id",-1)))
		if held_index>=0:
			var held_def=content.get_def(p.hand[held_index].def_id)
			if str(held_def.get("kind",""))=="spell" and ai_needs_own_board(held_def): return "NO_OWN_BOARD_TARGET"
	# The visit's own commands (buy an offer / leave) are exempt: the host sends them
	# through the same entry as every other command.
	if kind in ["play","fast_play","fast_play_sell","sell","auto_sell","move","activate","freeze","upgrade","power","shop_move","reward_anomaly"]:
		var tavern_error=ordinary_tavern_error(p)
		if tavern_error!="":return tavern_error
	if kind=="reward_anomaly":R133.anomaly_command(p,bool(args.get("closed",true)));return ""
	if kind=="pause":
		if int(p.id)!=0: return "NOT_HOST"
		state.paused=not state.paused; return ""
	if kind=="wheel_advance":
		if int(p.id)!=0:return "NOT_HOST"
		if state.paused:return ""
		for player in state.players:
			if player.alive:
				var task=R134.presenting(player)
				R134.advance(self,player,64 if task.get("skip_requested",false) else 8,false)
		if state.get("r134_end_requested",false) and not state.players.any(func(player):return R134.pending(player)):
			state.erase("r134_end_requested")
			if state.phase=="recruit" and p.choices.is_empty() and not awaiting_confirmation(p):
				return _apply_command(p,"end",{})
		return ""
	if kind=="wheel_skip":return R134.skip_animation(p,str(args.get("receipt","")))
	if kind=="wheel_present":
		R134.ensure(p)
		for task in p.r134.wheel:
			if task.receipt==str(args.get("receipt","")):
				task.ui_elapsed=maxf(float(task.ui_elapsed),float(args.get("elapsed",0)));task.ui_phase=str(args.get("phase","spin"));task.read=bool(args.get("read",false))
		return ""
	if kind=="tick":
		if int(p.id)!=0: return "NOT_HOST"
		if not state.paused:
			for player in state.players:
				if player.alive:R134.advance(self,player,1,false)
		if not state.paused: state.remaining_ms=maxi(0,int(state.remaining_ms)-clampi(int(args.get("ms",0)),0,1000))
		return ""
	if kind=="cancel_choice":
		if not p.choices.is_empty() and p.choices[0].kind=="r132_target":
			p.choices.pop_front();stop_auto_chain("CHOICE_CANCELLED");return ""
		if p.choices.is_empty() or not p.choices[0].get("round8",false) or not p.choices[0].get("from_hand",false):return "NO_CANCELLABLE_CHOICE"
		state.next_instance=int(p.choices[0].root.choice_before_instance)
		p.choices.pop_front();stop_auto_chain("CHOICE_CANCELLED");return ""
	if kind=="choose_target":
		var error=choice_target_error(p,args)
		if error!="":return error
		if p.choices[0].kind=="r132_target":
			var choice=p.choices[0]
			return R132.resolve(self,p,choice,choice.options.find_custom(func(c):return int(c.instance_id)==int(args.target_id)))
		return Quilboar.resolve_choice(self,p,p.choices[0],args)
	if kind=="choose":
		if p.choices.is_empty(): return "NO_CHOICE"
		var choice=p.choices[0]
		if args.has("session_id") and str(args.session_id)!=str(choice.get("session_id","")):return "STALE_CHOICE"
		var index=int(args.get("index",-1))
		if index<0 or index>=choice.options.size(): return "INVALID_OPTION"
		if choice.get("round8",false):return Quilboar.resolve_choice(self,p,choice,args)
		var new_choice=R136.resolve(self,p,choice,index)
		if new_choice!="UNHANDLED":return new_choice
		var quest_choice=R135.resolve(self,p,choice,index)
		if quest_choice!="UNHANDLED":return quest_choice
		var r134_choice=R134.resolve(self,p,choice,index)
		if r134_choice!="UNHANDLED":return r134_choice
		var r133_choice=R133.resolve(self,p,choice,index)
		if r133_choice!="UNHANDLED":return r133_choice
		var power_choice=R132.resolve(self,p,choice,index)
		if power_choice!="UNHANDLED":return power_choice
		if choice.kind in ["r13_replace","r13_transform"]:return R13Items.special_choice(self,p,choice,index)
		if choice.kind=="round13_gold_target":return R13.resolve_target(self,p,choice,index)
		if choice.kind=="timewarp_teach_spell":return Fish.resolve_teaching(self,p,choice,index)
		if choice.kind=="timewarp_holmes":return R16.TimewarpHolmes.resolve(self,p,choice,index)
		if choice.kind in [Creation.FIRST,Creation.SECOND]:return Creation.resolve_choice(self,p,choice,index)
		if choice.kind==Zerus.CHOICE:return Zerus.resolve(self,p,choice,index)
		if choice.kind==StarCraft.ZERG_CHOICE:return StarCraft.resolve_morph(self,p,choice,index)
		if choice.kind==Buddies.SCOUT_CHOICE:return Buddies.resolve_scout_gold(self,p,choice,index)
		if choice.kind=="timewarp_nellie_crew":return preload("res://domain/rules/timewarp_minion_effects.gd").resolve_crew(self,p,choice,index)
		if choice.kind in ["timewarp_evolution", "timewarp_reward", "timewarp_last_game", "timewarp_spell", "timewarp_beanstalk", "timewarp_seven", "timewarp_golden_seven", "timewarp_prize"]:
			return TimewarpSpells.resolve_choice(self, p, choice, index)
		if choice.kind=="gold_route":
			var source=find_target(p,int(choice.source_instance))
			if source.is_empty(): return "ROUTE_SOURCE_MISSING"
			grant_gold(p,source,str(choice.options[index]));p.choices.pop_front();return ""
		if choice.kind=="choose_one":
			p.choices.pop_front()
			var selected=content.get_def(choice.options[index].def_id)
			var previous_phase=resolution_phase;resolution_phase=choice.get("resolution_phase","")
			var previous_spell=current_spell;current_spell=choice.get("spell_context",{})
			var choice_target=find_target(p,int(choice.get("target_instance",-1)))
			for spec in selected.effects:effect(p,spec,choice_target,choice.get("source",{}))
			current_spell=previous_spell
			resolution_phase=previous_phase
			emit("ChoiceEffectResolved",int(p.id),{"id":selected.id});return ""
		return resolve_acquisition_choice(p,choice,index)
	if not p.choices.is_empty(): return "MANDATORY_CHOICE"
	if kind in ["open_choice","defer_choice","refresh_choice","resolve_choice"]:
		if str(args.get("category",""))=="timewarp":return Timewarp.command(self,p,kind,args)
		return Selection.command(self,p,kind,args)
	if kind in ["timewarp_buy","timewarp_close"]:
		if kind=="timewarp_close":return Timewarp.abandon_command(self,p)
		return Timewarp.command(self,p,"resolve_choice",args)
	if kind=="end":
		if int(p.id)!=0: return "NOT_HOST"
		if Timewarp.tavern_open(p) and (not StarCraft.pending_morphs(self,p).is_empty() or p.board.any(func(c):return Zerus.can_shift(self,c))):
			Timewarp.abandon_command(self,p)
			if not p.choices.is_empty():return ""
		if bool(state.get("ai_battle",false)):
			# Presentation animation is not a gameplay blocker during an automatic
			# match. Settle every living wheel before any seat chooses another action.
			for player in state.players:
				if not player.alive:continue
				for task in player.get("r134",{}).get("wheel",[]):
					task["skip_requested"]=true;task["ui_elapsed"]=6.2
				R134.advance(self,player,1024,false)
		else:
			for player in state.players:
				if player.alive:R134.advance(self,player,32,false)
			if state.players.any(func(player):return R134.pending(player)):
				state["r134_end_requested"]=true;state.paused=false;return ""
		
		state.paused=false
		ai_turn_reports=[]
		for i in range(1,8):
			if not state.players[i].alive:continue
			var seat_report=run_ai_turn(i)
			ai_turn_reports.append(seat_report)
			if bool(state.get("ai_battle",false)) and bool(seat_report.get("stalled",false)):
				return "AI_OPPONENT_"+str(seat_report.get("reason","STALLED"))
			if bool(state.get("ai_battle",false)) and int(seat_report.get("rejected",0))>0:
				return "AI_OPPONENT_REJECTED_"+str(seat_report.get("reason","COMMAND_REJECTED"))
			if state.phase=="finished":return ""
		
		cause="round:"+str(state.round)
		state["triples_deferred_round"]=int(state.round)
		resolution_phase="turn_end"
		for player in state.players:
			if player.alive:
				Timewarp.close_visit(self,player)
				Selection.close_recruit(self,player)
				R134.end(self,player)
				Naga.expire(self,player)
				trigger(player,"turn_end",{})
				Dragons.on_death_round_end(self,player)
				Mechs.on_turn_end(self,player)
				Kwnum.on_turn_end(self,player)
				Aberrations.on_turn_end(self,player)
				R16.on_turn_end(self,player)
				TimewarpSpells.on_turn_end(player)
				Buddies.on_turn_end(self,player)
				R13.on_turn_end(player)
				Timewarp.on_turn_end(self,player)
				trinket_effects(player,"turn_end")
				Gifts.boundary(self,player,"turn_end")
				Heroes7.end(self,player)
				Pirates.end(self,player)
		for player in state.players:
			if player.alive:drain_effects();R132.last_end(self,player)
		resolution_phase=""
		state["recruit_end_pending"]={"powers_restored":false}
		finish_recruit_end();return ""
	if recruit_skipped(p) and kind not in ["freeze","choose"]:return "RECRUIT_SKIPPED"
	if kind=="freeze":
		p.frozen=not p.frozen
		if not p.frozen:
			for offer in p.shop:offer.erase("frozen_card")
		emit("FreezeChanged",int(p.id))
		return ""
	if kind=="upgrade":
		if int(p.tier)>=max_tavern_tier(p): return "MAX_TIER"
		if int(p.coins)<int(p.upgrade_cost): return "NOT_ENOUGH_COINS"
		advance_tavern(p,int(p.upgrade_cost)); return ""
	if kind=="play":
		var token_index=find_index(p.hand,int(args.get("instance_id",-1)))
		if token_index>=0 and R133.token_blocked(self,p,p.hand[token_index]):return ""
		if token_index>=0 and R134.blocked(self,p,p.hand[token_index]):return ""
		var play_error=validate_hand_play(p,args)
		if not play_error.is_empty(): return play_error
		var index=find_index(p.hand,int(args.get("instance_id",-1)))
		if index<0: return "CARD_NOT_IN_HAND"
		var card=p.hand[index]
		var d=play_definition(card)
		var empty_beetle=Quilboar.choice(d) and committing_choice.is_empty() and Quilboar.empty_beetle(self,p,card)
		if Quilboar.choice(d) and committing_choice.is_empty() and not empty_beetle:
			Quilboar.begin_hand(self,p,card,args);return ""
		if empty_beetle:
			d=d.duplicate(true);d["selected_choice_ids"]=[]
			var ds=Quilboar.double_source(self,p,d)
			var quota_card=find_target(p,int(ds.get("quota_instance",-1)))
			if not quota_card.is_empty():quota_card.choice_quota=maxi(0,Quilboar.quota(self,quota_card)-1)
			committing_choice=d
		var play_listeners={}
		for listener in p.board:play_listeners[int(listener.instance_id)]=card_gifts(listener).duplicate(true)
		if d.kind=="minion":
			var types_at_play=card_types(card).duplicate()
			var victim=find_target(p,int(args.get("target_id",-1)))
			if d.effects.any(func(e):return e.handler=="magnetic") and not victim.is_empty():
				if not legal_magnetic_target(p,card,victim): return "MAGNETIC_TARGET_REQUIRED"
				p.hand.remove_at(index); Mechs.attach(self,p,victim,card)
				Mechs.on_minion_played(self,p,card,victim)
				R16.on_minion_played(self,p,card)
				emit("CardPlayedFromHand",int(p.id),{"id":d.id,"instance_id":card.instance_id,"types":card_types(card),"magnetized":true})
				preload("res://domain/rules/timewarp_minion_effects.gd").on_played_magnetic(self,p,card,victim)
				gift_card_played(p,card,play_listeners)
				emit("CardPlayFinished",int(p.id),{"id":d.id,"instance_id":card.instance_id,"types":card_types(card),"types_at_play":types_at_play,"magnetized":true})
				grant_triple_reward(p,card); return ""
			if p.board.size()>=Special.capacity(p.board):
				return "BOARD_FULL"
			effect_target=victim
			card.erase("timewarp_scroll"); card.erase("scroll_enchantment")
			p.hand.remove_at(index)
			p.board.insert(clampi(int(args.get("index",p.board.size())),0,p.board.size()),card)
			if "元素" in d.card_types or "全部种族" in d.card_types: p.elementals_played+=1
			emit("CardPlayedFromHand",int(p.id),{"id":d.id,"instance_id":card.instance_id,"types":card_types(card)})
			emit("MinionPlayedFromHand",int(p.id),{"instance_id":card.instance_id,"id":card.def_id,"battlecry":Triggers.effects(self,card).any(func(e):return e.get("trigger","")=="battlecry")})
			Pirates.played(self,p,card)
			grant_gold(p,card)
			Undead.summon_stats(self,p,card)
			automaton_summoned(p,card)
			Beasts.summoned(self,p,card)
			Naga.recruit_entered(self,p,card)
			Kwnum.on_minion_played(self,p,card)
			R16.on_minion_played(self,p,card)
			Mechs.on_minion_played(self,p,card)
			Kwnum.on_board_full(self,p)
			trigger(p,"minion_played",card)
			trinket_effects(p,"minion_played",card)
			gift_card_played(p,card,play_listeners)
			run_effects(p,card,"battlecry",{},true,-1,int(p.id)==0 and not effect_target.is_empty())
			if state.has("confirmation"):
				state["play_tail"]={"owner":p.id,"instance_id":card.instance_id,"card":card,"choice_play":true};return ""
			if not empty_beetle:run_effects(p,card,"choice_play",{},true,1)
			effect_target={}
			if empty_beetle:
				committing_choice={};Quilboar.choice_used(self,p,d,card)
			if int(card.get("grave_round",0))==int(state.round): Undead.recruit_destroy(self,p,card)
			if state.has("confirmation"):
				state["play_tail"]={"owner":p.id,"instance_id":card.instance_id,"card":card,"choice_play":false};return ""
			emit("CardPlayFinished",int(p.id),{"id":d.id,"instance_id":card.instance_id,"types":card_types(card),"types_at_play":types_at_play})
			grant_triple_reward(p,card)
			Demons.feed(self,p)
		else:
			var target=find_target(p,int(args.get("target_id",-1)))
			if Quilboar.choice(d):
				Quilboar.begin_hand(self,p,card,args);return ""
			if not Naga.valid_target(self,p,d,target):return "INVALID_SPELL_TARGET"
			if not d.effects.is_empty():
				if d.effects[0].get("target","none")=="minion" and target.is_empty(): return "TARGET_REQUIRED"
				if d.effects[0].get("target","")=="friendly_undead" and not Undead.valid_victim(self,p,target): return "FRIENDLY_UNDEAD_REQUIRED"
			card.erase("timewarp_scroll"); card.erase("scroll_enchantment")
			p.hand.remove_at(index)
			emit("CardPlayedFromHand",int(p.id),{"id":d.id})
			gift_card_played(p,card,play_listeners)
			var spell=d.duplicate(true)
			spell["played_from_hand"]=true
			if card.def_id=="TB_BaconShop_Triples_01" and not card.has("reward_key"):
				spell["reward_key"]="loh_legacy:"+str(card.instance_id)
			if spell.id==Naga.MANUAL_TARGET_SPELL:spell["manual_cast_target"]=true
			spell["r134_card"]=card
			if card.get("permanent_spellcraft",false): spell["permanent_spellcraft"]=true
			if card.has("held_buff"):spell["held_buff"]=card["held_buff"]
			for key in ["spellcraft_source","spellcraft_source_snapshot","spellcraft_generated_phase","spellcraft_expires_round","strategic_tier","reward_tier","reward_source","reward_key","r133_reward"]:
				if card.has(key):spell[key]=card[key]
			cast(p,spell,target)
			Naga.hand_used(self,p,card)
		Quilboar.hand_used(self,p,card)
		drain_rewards(p); check_triples(p); return ""
	if kind=="activate":
		var index=find_index(p.board,int(args.get("instance_id",-1)))
		if index<0: return "CARD_NOT_ON_BOARD"
		var r6=p.board[index]
		var mode=str(args.get("ability","native"))
		if mode not in ["native","gold"]:return "INVALID_ACTIVATE_ABILITY"
		if mode=="gold" and r6.gold_route!="恶魔":return "NO_GOLD_ROUTE"
		if r6.gold_route=="恶魔" and (mode=="gold" or content.get_def(r6.def_id).effects.filter(func(e):return e.get("trigger","")=="activate").is_empty()):return Demons.activate(self,p,r6,"gold")
		if not Beasts.activate_query(self,p,r6).is_empty():return Beasts.activate(self,p,r6,args)
		if not Fish.activate_query(self,p,r6).is_empty():return Fish.activate(self,p,r6,args)
		if not Demons.activate_query(self,p,r6,"native").is_empty():return Demons.activate(self,p,r6,"native",int(args.get("target_id",-1)))
		if not R13.activate_query(self,p,r6).is_empty():return R13.activate(self,p,r6,args)
		var abn_ops=content.get_def(r6.def_id).effects.filter(func(e):return e.get("handler","")=="round_abn" and e.get("trigger","")=="activate")
		if not abn_ops.is_empty():
			var resolve=activate_availability(int(p.id),int(r6.instance_id))
			if not resolve.available:return str(resolve.reason)
			var target_id=int(args.get("target_id",-1))
			if target_id not in resolve.targets:return "INVALID_TARGET"
			p.coins-=int(abn_ops[0].get("cost",0));r6["activated_round"]=int(state.round);Elementals.spent(self,p,int(abn_ops[0].get("cost",0)))
			var error=Aberrations.activate(self,p,r6,abn_ops[0],target_id)
			drain_rewards(p);check_triples(p)
			if error=="":emit("MinionActivated",int(p.id),{"instance_id":r6.instance_id})
			return error
		var pirate_operations=Triggers.effects(self,r6).filter(func(e):return e.get("handler","")=="round9" and e.get("trigger","")=="activate")
		if not pirate_operations.is_empty():
			var query=activate_availability(int(p.id),int(r6.instance_id))
			if not query.available:return str(query.reason)
			if int(args.get("target_id",-1))!=-1:return "NO_TARGET_REQUIRED"
			var cost=int(pirate_operations[0].cost);p.coins-=cost;r6["activated_round"]=int(state.round);Elementals.spent(self,p,cost)
			for e in pirate_operations:effect(p,e,r6,r6)
			drain_rewards(p);check_triples(p);emit("MinionActivated",int(p.id),{"instance_id":r6.instance_id});return ""
		var naga_operations=Triggers.effects(self,r6).filter(func(e):return e.get("handler","")=="round7" and e.get("trigger","")=="activate")
		if not naga_operations.is_empty():
			var available=activate_availability(int(p.id),int(r6.instance_id))
			if not available.available:return str(available.reason)
			if int(args.get("target_id",-1))!=-1:return "NO_TARGET_REQUIRED"
			var cost=int(naga_operations[0].cost)
			p.coins-=cost;r6["activated_round"]=int(state.round);Elementals.spent(self,p,cost)
			for e in naga_operations:effect(p,e,r6)
			drain_rewards(p);check_triples(p);emit("MinionActivated",int(p.id),{"instance_id":r6.instance_id});return ""
		var operations=Triggers.effects(self,r6).filter(func(e):return e.get("handler","")=="round6" and e.get("trigger","")=="activate")
		if not operations.is_empty():
			var available=activate_availability(int(p.id),int(r6.instance_id))
			if not available.available: return str(available.reason)
			var target_id=int(args.get("target_id",-1))
			if operations[0].get("target","none") in ["other_friendly","other_minion"] and target_id not in available.targets: return "OTHER_BOARD_TARGET_REQUIRED"
			if operations[0].get("op","")=="multiply_tavern_minions" and target_id!=-1: return "NO_TARGET_REQUIRED"
			p.coins-=int(operations[0].cost);r6["activated_round"]=int(state.round)
			Elementals.spent(self,p,int(operations[0].cost))
			effect_target=find_target(p,target_id)
			for e in operations: effect(p,e,r6)
			effect_target={};drain_rewards(p);check_triples(p)
			emit("MinionActivated",int(p.id),{"instance_id":r6.instance_id}); return ""
		var available=activate_availability(int(p.id),int(args.get("instance_id",-1)))
		if not available.available: return str(available.reason)
		var source=p.board[index]
		var graverobber=TimewarpMinions.graverobber_query(self,p,source)
		if not graverobber.is_empty():return TimewarpMinions.activate_graverobber(self,p,source,graverobber,args)
		var dragon_ops=Triggers.effects(self,source).filter(func(e):return e.get("handler","")=="round15" and e.get("trigger","")=="activate")
		if not dragon_ops.is_empty():
			p.coins-=int(dragon_ops[0].cost);source["activated_round"]=int(state.round)
			Elementals.spent(self,p,int(dragon_ops[0].cost))
			for e in dragon_ops:effect(p,e,source,source)
			drain_rewards(p);check_triples(p);emit("MinionActivated",int(p.id),{"instance_id":source.instance_id});return ""
		if available.has("wallow_pools"):
			return preload("res://domain/rules/timewarp_minion_effects.gd").activate_wallow(self,p,source,available.wallow_pools,args)
		if not R16.activate_query(self,p,source).is_empty():
			var r16=R16.activate_query(self,p,source)
			if not r16.available:return str(r16.reason)
			if not r16.targets.is_empty() and int(args.get("target_id",-1)) not in r16.targets:return "NO_TARGET_REQUIRED" if r16.targets==[-1] else "TARGET_REQUIRED"
			var r16_ops=Triggers.effects(self,source).filter(func(e):return e.get("handler","")=="round16" and str(e.get("op","")) in R16.ACTIVATE)
			var cost=int(r16_ops[0].get("cost",0))
			p.coins-=cost;Elementals.spent(self,p,cost)
			if not bool(source.get("repeat_on_play",false)):source["activated_round"]=int(state.round)
			var target_id=int(args.get("target_id",-1))
			var hand_index=find_index(p.hand,target_id) if r16.get("target_zone","")=="hand" else -1
			effect_source=source;effect_target=p.hand[hand_index] if hand_index>=0 else find_target(p,target_id)
			var error=R16.activate(self,p,effect_target,r16_ops[0])
			effect_source={};effect_target={};drain_rewards(p);check_triples(p)
			if error=="":emit("MinionActivated",int(p.id),{"instance_id":source.instance_id})
			return error
		var effects=content.get_def(source.def_id).effects.filter(func(e):return e.get("trigger","")=="activate")
		if effects.is_empty(): return "NO_ACTIVATE_EFFECT"
		if int(source.get("activated_round",0))==int(state.round): return "ALREADY_ACTIVATED"
		var victim=find_target(p,int(args.get("target_id",-1)))
		if not Undead.valid_different_victim(self,p,victim,source): return "DIFFERENT_FAMILY_REQUIRED"
		if p.coins<int(effects[0].cost): return "NOT_ENOUGH_COINS"
		p.coins-=int(effects[0].cost); source["activated_round"]=int(state.round)
		Elementals.spent(self,p,int(effects[0].cost))
		add_keyword(victim,"REBORN")
		Undead.recruit_destroy(self,p,victim); buff(source,int(effects[0].attack),int(effects[0].health))
		drain_rewards(p); check_triples(p); emit("MinionActivated",int(p.id),{"instance_id":source.instance_id}); return ""
	if kind=="sell":
		var index=find_index(p.board,int(args.get("instance_id",-1)))
		if index<0:return "CARD_NOT_ON_BOARD"
		return "" if sell_card(p,p.board[index]) else "CARD_NOT_ON_BOARD"
	if kind=="move":
		var index=find_index(p.board,int(args.get("instance_id",-1)))
		if index<0: return "CARD_NOT_ON_BOARD"
		var dest=clampi(int(args.get("index",index)),0,p.board.size()-1)
		var card=p.board.pop_at(index); p.board.insert(dest,card)
		emit("BoardReordered",int(p.id)); return ""
	if kind=="power": return use_power(p,args)
	if kind=="shop_move":
		var error=shop_move_error(p,args)
		if error!="":return error
		var slots=[];var minions=[]
		for i in p.shop.size():
			if str(content.get_def(p.shop[i].def_id).get("kind",""))=="minion":slots.append(i);minions.append(p.shop[i])
		var from=find_index(minions,int(args.instance_id));var card=minions.pop_at(from);var dest=int(args.index);minions.insert(dest,card)
		for i in slots.size():p.shop[slots[i]]=minions[i]
		emit("ShopReordered",int(p.id),{"instance_id":card.instance_id,"from":from,"to":dest,"order":minions.map(func(c):return c.instance_id)});return ""
	return "UNKNOWN_COMMAND"
func _refresh_shop(p: Dictionary) -> String:
	var payment=Payment.refresh(self,p)
	if not payment.available:return str(payment.reason)
	if payment.source_id=="BG35_MagicItem_930":
		R13Items.button_refresh(self,p)
		preload("res://domain/rules/timewarp_minion_effects.gd").on_manual_refresh(self,p)
		return ""
	var cost=int(payment.cost)
	var plan=payment.plan
	if plan.life:
		if int(p.health)+int(p.armor)<cost:return "NOT_ENOUGH_HEALTH"
		var source=plan.card
		if int(source.get("prince_round",-1))!=int(state.round):source["prince_round"]=int(state.round);source["prince_used"]=0
		source.prince_used+=1;Demons.hurt(self,p,cost)
	else:
		if int(p.coins)<cost:return "NOT_ENOUGH_COINS"
		p.coins-=cost;Elementals.spent(self,p,cost)
	if cost==0 and not payment.get("passive_free",false):
		p.free_refresh-=1
		if int(p.get("magnus_free_refreshes",0))>0:p["magnus_free_refreshes"]=int(p.magnus_free_refreshes)-1
	if not R13Items.button_refresh(self,p) and not TimewarpSpells.helpful_refresh(self,p):refill_shop(p,false)
	R16.on_refresh(self,p)
	preload("res://domain/rules/timewarp_minion_effects.gd").on_manual_refresh(self,p)
	return ""
func _buy_from_shop(p: Dictionary,args: Dictionary) -> String:
	var index=find_index(p.shop,int(args.get("instance_id",-1)))
	var card={} if index<0 else p.shop[index]
	var payment=Payment.buy(self,p,card)
	if not payment.available:return str(payment.reason)
	var d=play_definition(card)
	var cost=int(payment.cost)
	var payment_plan=payment.plan
	var life_payment=payment_plan.life
	if life_payment:
		var armor_cost=mini(int(p.armor),cost)
		var life_cost=cost-armor_cost
		if int(p.health)<life_cost:return "NOT_ENOUGH_HEALTH"
		Demons.hurt(self,p,cost)
		emit("HealthPurchasePaid",int(p.id),{"cost":cost,"armor":armor_cost,"health":life_cost})
	else:
		if p.coins<cost: return "NOT_ENOUGH_COINS"
		p.coins-=cost
		if d.get("is_tavern_spell",false):
			p["next_spell_discount"]=0
			p.erase("timewarp_next_tavern_spell_discount")
	if payment.uses_shop_discount:p["shop_discount"]=int(p.shop_discount)-1
	if payment.get("uses_aranna_free",false):p["aranna_free_round"]=int(state.round)
	if payment.get("uses_cruiser_free",false):p["cruiser_free_round"]=int(state.round)
	var ticket_fact=R133.capture(self,p,card)
	var purchased_stats=stats(card) if d.kind=="minion" else Vector2i.ZERO
	var purchased_types=card_types(card).duplicate()
	var purchased_keywords=R133.bonus_words(self,card) if d.kind=="minion" else []
	p.shop.remove_at(index);Fish.leave_shop(card);R133.strip(card);p.hand.append(card)
	emit("HandEntered",int(p.id),{"instance_id":card.instance_id,"id":card.def_id})
	R135.bought(self,p,card,d)
	R133.acquired(self,p,card,ticket_fact)
	if not life_payment:Elementals.spent(self,p,cost)
	for source in p.board:
		if d.kind=="minion" and source.has("next_purchase_multiplier"):
			var value=Elementals.Gain.from_source(self,p,stats(card)*int(source.next_purchase_multiplier),{},source);buff(source,value.x,value.y);source.erase("next_purchase_multiplier")
	if d.kind=="minion":
		Pirates.obtained(self,p,card)
		if Undead.tribe(self,card,"海盗"):p["pirate_buy_round"]=int(state.round)
		if has_handler(p,"hogg") and Undead.tribe(self,card,"海盗"):gain_coins(p,1)
	R13.bought(self,p,card)
	check_triples(p)
	Heroes7.bought(self,p,d,payment.battlecry)
	emit("CardBought",int(p.id),{"id":card.def_id,"instance_id":card.instance_id,"kind":d.kind,"types":purchased_types,"keywords":purchased_keywords,"attack":purchased_stats.x,"health":purchased_stats.y,"cost":cost,"base_cost":d.get("cost",3),"tier":d.get("tier",0)})
	if d.kind=="minion":trinket_effects(p,"minion_bought",card)
	Fish.bought(self,p,card,payment.battlecry);R13Items.bought(self,p)
	trinket_effects(p,"tavern_buy",card)
	Demons.bought(self,p,payment_plan)
	Kwnum.on_bought(self,p,card);Aberrations.on_bought(self,p,card);Deities.on_bought(self,p,card);S15.bought(self,p,d)
	if payment.battlecry:
		if int(p.get("next_battlecry_discount",0))>0:p["next_battlecry_discount"]=0
		if not p.get("battlecry_discounts",[]).is_empty():p.battlecry_discounts.pop_front()
	check_triples(p); return ""
func max_tavern_tier(p: Dictionary) -> int:
	return 7 if p.get("tavern_seven_unlocked",false) else 6
func next_upgrade_cost(p: Dictionary) -> int:
	if int(p.tier)>=max_tavern_tier(p):return 0
	return int(content.rules.upgrade_costs[int(p.tier)-1])+int(has_power(p,"TB_BaconShop_HP_054"))
func advance_tavern(p: Dictionary,spent: int) -> void:
	p.coins-=spent; p.tier+=1
	Elementals.spent(self,p,spent)
	p.upgrade_cost=next_upgrade_cost(p)
	if has_handler(p,"upgrade_coins"):gain_coins(p,2)
	trinket_effects(p,"upgraded")
	emit("TavernUpgraded",int(p.id),{"tier":p.tier})
func stock_minion_ids() -> Array:
	return content.pool("minion",state.enabled_tribes)+R13Items.seven_pool(self)
func hero_handler(p: Dictionary) -> String:
	return Powers.handler(self,p)
func active_powers(p: Dictionary) -> Array:
	return Powers.active(self,p)
func has_power(p: Dictionary,id: String) -> bool:
	return Powers.owns(self,p,id)
func has_handler(p: Dictionary,handler: String) -> bool:
	return Powers.has_handler(self,p,handler)
func power_definition(p: Dictionary) -> Dictionary:
	return Powers.definition(self,p)
func power_cost(p: Dictionary) -> int:
	return R132.cost(self,p,Powers.selected(self,p))
func power_used(p: Dictionary,whole_game: bool=false) -> bool:
	return Powers.used(self,p,whole_game)>=(1 if whole_game else Powers.turn_limit(self,p))
func consume_power(p: Dictionary,whole_game: bool=false,target: Dictionary={},deferred_target: bool=false) -> void:
	Powers.consume(self,p,whole_game)
	Buddies.on_power_used(self,p,target,deferred_target)
	# Almost every power acts through stats-affecting helpers; the reprint is a
	# safety net for handlers that mutate stats through another module.
	if state.get("phase","")=="recruit" and combat_context.is_empty(): reprint_stats(p)
func use_power(p: Dictionary,args: Dictionary) -> String:
	var slot_id=int(args.get("slot_id",0));var slot=Powers.selected(self,p,slot_id)
	if slot.is_empty():return "INVALID_POWER_SLOT"
	if args.has("epoch") and int(args.epoch)!=int(slot.epoch):return "STALE_POWER_EPOCH"
	var old=power_context.get(int(p.id),0);power_context[int(p.id)]=slot_id
	var result=_use_power(p,args)
	power_context[int(p.id)]=old
	return result
func _use_power(p: Dictionary,args: Dictionary) -> String:
	var opportunity=R136Slots.power_op(self,p,int(Powers.selected(self,p).get("slot_id",0)))
	if opportunity!="":return R13Items.command(self,p,"open_choice",{"category":opportunity})
	if power_definition(p).get("id","")=="BG30_HERO_304p":return R13Items.command(self,p,"open_choice",{"category":"marin"})
	var h=power_definition(p)
	var handler=hero_handler(p)
	var availability=ActionAvailability.selected_power(self,p)
	if not availability.available: return str(availability.reason)
	if h.get("id","")==Creation.POWER:return Creation.use_power(self,p)
	if power_definition(p).get("id","") in R133.ROOTS:return R133.use(self,p)
	if power_definition(p).effects.any(func(e):return e.get("handler","")=="round132"):return R132.use(self,p,args)
	if handler in ["snake","teron","sylvanas"]:return Beasts.power(self,p,args)
	if hero_handler(p)=="barov":return Fish.power(self,p,args)
	if hero_handler(p)=="rat":return Demons.use_power(self,p)
	if power_definition(p).effects.any(func(e):return e.get("handler","") in ["discover_power","discover_tribe"]):return preload("res://domain/rules/tribe_hero_powers.gd").use(self,p)
	if power_definition(p).effects.any(func(e):return e.get("handler","") in ["discover_dragon_power","discover_tribe_dragon"]):return Dragons.hero_use(self,p)
	if power_definition(p).effects.any(func(e):return e.get("handler","") in [Aberrations.INCUBATE_OP,Aberrations.RITUAL_OP]):return Aberrations.hero_use(self,p,args)
	if handler in Pirates.HEROES:return Pirates.use_power(self,p,args)
	if handler in S15.HANDLERS:return S15.use(self,p)
	if handler in Heroes7.HANDLERS:return Heroes7.use(self,p,args)
	var target=find_target(p,int(args.get("target_id",-1))) if not availability.targets.is_empty() else {}
	match handler:
		"xyrella":
			if p.hand.size()>=16: return "HAND_FULL"
			var index=find_index(p.shop,int(args.get("target_id",-1)))
			if index<0 or not ActionAvailability.legal_power_target(self,p,int(args.get("target_id",-1)),handler): return "SHOP_TARGET_REQUIRED"
			var value=stats(target)
			buff(target,2-value.x,2-value.y)
			p.shop.remove_at(index); receive_card(p,target,content.get_def(p.hero_id))
		"coin_cap": increase_coin_cap(p,1)
		"random_spell":
			var pool=tavern_spell_pool(p)
			if pool.is_empty():return "NO_LEGAL_CANDIDATE"
			receive_card(p,make_card(pool[RNG.next(state.streams,"effects",pool.size())],int(p.id)),content.get_def(p.hero_id))
		"reborn":
			if not ActionAvailability.legal_power_target(self,p,int(args.get("target_id",-1)),handler): return "TARGET_REQUIRED"
			add_keyword(target,"REBORN","next_turn")
		"golden":
			if not ActionAvailability.legal_power_target(self,p,int(args.get("target_id",-1)),handler): return "BOARD_TARGET_REQUIRED"
			var d=content.get_def(target.def_id)
			if d.golden or d.golden_id=="" or str(d.golden_id)==str(target.def_id): return "ALREADY_GOLDEN"
			target.def_id=d.golden_id;Kwnum.refresh_mission_reward(self,target);qualify_gold(target,"hero_golden");reprint_stats(p)

			var old_instance=int(target.instance_id)
			target.instance_id=int(state.next_instance);state.next_instance+=1;target.erase("shaker_round")
			emit("CardTransformed",int(p.id),{"previous_instance":old_instance,"instance_id":target.instance_id,"id":target.def_id})
			Naga.recruit_entered(self,p,target)
			Powers.ledger(self,p).game_used=1
		_: return "POWER_NOT_IMPLEMENTED"
	p.coins-=power_cost(p); consume_power(p,false,target)
	Elementals.spent(self,p,power_cost(p))
	check_triples(p)
	emit("HeroPowerUsed",int(p.id),{"hero":p.hero_id})
	return ""
func trigger(p: Dictionary,trigger_name: String,subject: Dictionary) -> void:
	
	for card in p.board.duplicate(): run_effects(p,card,trigger_name,subject,false)
	drain_effects()
func run_effects(p: Dictionary,card: Dictionary,trigger_name: String,subject: Dictionary={},drain: bool=true,override_times: int=-1,manual_battlecry_target: bool=false) -> void:
	var selected=Triggers.deathrattle_effects(self,card) if trigger_name=="deathrattle" else Triggers.effects(self,card).filter(func(e):return e.get("trigger","")==trigger_name)
	var combat_battlecry=trigger_name=="battlecry" and not combat_context.is_empty()
	if trigger_name=="battlecry" and not combat_battlecry:
		var choices=selected.filter(func(e):return e.get("op","")=="choice")
		selected=selected.filter(func(e):return e.get("op","")!="choice")
		for spec in choices:effect(p,spec,card,card)
	var repeated=[]
	var sale_target=Fish.learned_sale_target(self,p,card) if trigger_name=="battlecry" and Fish.learned_sale(self,card) else -2
	var times=override_times
	if times<0:
		if trigger_name=="battlecry" and not selected.is_empty():times=Triggers.battlecry_times(self,p,card,1,true)
		else:times=Triggers.times(self,p,trigger_name)
	for unused in times: repeated.append_array(selected.duplicate(true))
	if not selected.is_empty() and trigger_name=="battlecry":
		count_trigger(p,trigger_name,times)
		emit("BattlecryTriggered",int(p.id),{"source_instance":card.instance_id,"times":times})
	for e in repeated:
		if e.get("trigger","")!=trigger_name or e.get("op","") in ["colossus_splash","ravager_splash"]: continue
		if e.get("exclude_source",false) and int(subject.get("instance_id",-1))==int(card.instance_id): continue
		if e.has("tribe") and trigger_name in ["minion_played","minion_sold"]:
			if subject.is_empty(): continue
			var types=card_types(subject)
			if e.tribe not in types and "全部种族" not in types: continue
		if e.has("subject_tier") and trigger_name in ["minion_played","minion_sold"]:
			if int(content.get_def(str(subject.get("def_id",""))).get("tier",0))!=int(e.subject_tier):continue
		var selected_target={} if combat_battlecry else effect_target
		if e.get("op","")=="sanders":
			e["manual_gold_target"]=manual_battlecry_target and resolution_phase!="turn_end"
			if int(p.id)==0 and not e.manual_gold_target:selected_target={}
		elif e.get("op","")=="slinger":e["manual_gold_target"]=manual_battlecry_target
		if e.get("op","")=="learned" and card.get("learned_spell","")==Naga.MANUAL_TARGET_SPELL:
			if not manual_battlecry_target:continue
			e["manual_battlecry_target"]=true
		if sale_target!=-2:
			e["learned_sale_target"]=sale_target;selected_target=Fish.learned_sale_card(self,p,sale_target)
		if not combat_battlecry and sale_target==-2 and trigger_name=="battlecry" and selected_target.is_empty() and e.get("op","")!="sanders" and e.get("target","") in ["minion","friendly_minion","friendly_undead"]:
			var candidates=battlecry_candidates(p,card,e)
			if candidates.is_empty():emit("BattlecrySkippedNoTarget",int(p.id),{"source_instance":card.instance_id});continue
			selected_target=candidates[0] if legacy_auto_target() and int(p.id)==0 else candidates[RNG.next(state.streams,"effects",candidates.size())]
		var phase="combat" if combat_battlecry else resolution_phase if resolution_phase!="" else "turn_end" if trigger_name=="turn_end" else ""
		state.effect_queue.append(effect_job(p,card,e,selected_target,phase))
	if drain: drain_effects()
func repeat_battlecry(p: Dictionary,card: Dictionary,amount: int,drain: bool=true) -> void:
	var previous_target=effect_target
	effect_target={}
	var times=Triggers.battlecry_times(self,p,card,amount,true) if Triggers.has_battlecry(self,card) else 0
	run_effects(p,card,"battlecry",{},drain,times)
	effect_target=previous_target
func effect_job(p: Dictionary,card: Dictionary,spec: Dictionary,target: Dictionary,phase: String) -> Dictionary:
	return {"owner":int(p.id),"source_instance":int(card.instance_id),"target":card,"source":card,"effect_target":target,"bindings":{"target":queued_binding(card),"source":queued_binding(card),"effect_target":queued_binding(target)},"spec":spec.duplicate(true),"root_action_id":state.get("active_root",cause),"trigger":spec.trigger,"resolution_phase":phase}
func queued_binding(card: Dictionary) -> Dictionary:
	
	if card.is_empty():return {}
	for i in combat_context.get("players",[]).size():
		for live in combat_context.boards[i]:
			if is_same(live,card):return {"scope":"combat","owner":int(combat_context.players[i].id),"zone":"board","instance":int(card.instance_id)}
	for player in state.players:
		for zone in ["board","hand","shop","pending_rewards"]:
			for live in player[zone]:
				if is_same(live,card):return {"scope":"recruit","owner":int(player.id),"zone":zone,"instance":int(card.instance_id)}
	return {} 
func legacy_queued_binding(job: Dictionary,role: String) -> Dictionary:
	
	
	var card=job.get(role,{})
	if card.is_empty() or (role!="effect_target" and (job.get("trigger","")=="sell" or int(card.get("instance_id",-1))!=int(job.get("source_instance",-2)))):return {}
	var owner=int(card.get("owner",job.owner));var instance=int(card.get("instance_id",-1))
	if card.has("attack"):
		for i in combat_context.get("players",[]).size():
			if int(combat_context.players[i].id)!=owner:continue
			for live in combat_context.boards[i]:
				if int(live.instance_id)==instance:return {"scope":"combat","owner":owner,"zone":"board","instance":instance}
		return {}
	if owner<0 or owner>=state.players.size():return {}
	for zone in (["board","shop"] if role=="effect_target" else ["board"]):
		for live in state.players[owner][zone]:
			if int(live.instance_id)==instance and live.def_id==card.get("def_id",""):return {"scope":"recruit","owner":owner,"zone":zone,"instance":instance}
	return {}
func queued_card(job: Dictionary,role: String) -> Dictionary:
	var saved=job.get(role,job.get("target",{}) if role=="source" else {})
	var binding=job.bindings.get(role,{}) if job.has("bindings") else legacy_queued_binding(job,role)
	if binding.is_empty():return saved
	var zone=[];var owner=int(binding.owner)
	if binding.scope=="combat":
		for i in combat_context.get("players",[]).size():
			if int(combat_context.players[i].id)==owner:zone=combat_context.boards[i];break
	elif owner>=0 and owner<state.players.size():zone=state.players[owner].get(binding.zone,[])
	for card in zone:
		if int(card.instance_id)==int(binding.instance):return card
	
	
	return saved
func drain_effects() -> void:
	if draining_effects: return
	draining_effects=true
	var count=0
	while not state.effect_queue.is_empty() and count<4096 and not state.has("confirmation"):
		var job=state.effect_queue.pop_front()
		emit("EffectResolved",int(job.owner),{"source_instance":job.source_instance,"handler":job.spec.handler,"trigger":job.trigger})
		var previous_phase=resolution_phase;resolution_phase=job.get("resolution_phase","")
		var previous_target=effect_target;effect_target=queued_card(job,"effect_target")
		var target=queued_card(job,"target");var source=queued_card(job,"source")
		var children_first=bool(job.get("resolve_children_first",false))
		var combat_battlecry=resolution_phase=="combat" and job.trigger=="battlecry"
		var player=Undead.board_player(self,int(job.owner)) if resolution_phase=="combat" and (combat_battlecry or children_first) else state.players[int(job.owner)]
		var needs_target=job.trigger=="battlecry" and job.spec.get("target","") in ["minion","friendly_minion","friendly_undead"]
		if not job.spec.has("learned_sale_target") and needs_target and job.spec.get("op","")!="sanders" and (combat_battlecry or legacy_auto_target(job.get("root_action_id",""))):
			var live=battlecry_candidates(player,source,job.spec)
			if live.is_empty():
				if combat_battlecry:emit("BattlecrySkippedNoTarget",int(job.owner),{"source_instance":source.instance_id})
				count+=1;effect_target=previous_target;resolution_phase=previous_phase;continue
			effect_target=live[RNG.next(state.streams,"effects",live.size())] if combat_battlecry else live[0]
		if children_first: effect_with_children_first(player,job.spec,target,source)
		else: effect(player,job.spec,target,source)
		if job.trigger=="deathrattle" and job.spec.handler!="gift_deathrattle":
			TimewarpMinions.on_deathrattle_resolved(self,player)
		effect_target=previous_target;resolution_phase=previous_phase
		count+=1
	if not state.effect_queue.is_empty() and not state.has("confirmation"):
		state["diagnostic_queue"]=state.effect_queue.duplicate(true)
		state.effect_queue.clear()
		state["rules_error"]="EFFECT_BUDGET"
		state.phase="diagnostic"
		emit("RulesBudgetExceeded",0,{"seed":state.seed,"queue":state.diagnostic_queue})
	draining_effects=false
func effect_with_children_first(p: Dictionary,spec: Dictionary,target: Dictionary,source: Dictionary) -> void:
	resolve_before_waiting_effects(func():effect(p,spec,target,source))
func resolve_before_waiting_effects(run: Callable) -> void:
	# Effects already waiting in the queue follow this job's child effects.
	var waiting: Array=state.effect_queue
	state.effect_queue=[]
	var was_draining=draining_effects
	draining_effects=true
	run.call()
	draining_effects=was_draining
	for child in state.effect_queue:
		child["resolve_children_first"]=true
	state.effect_queue.append_array(waiting)
	if state.has("confirmation") and state.confirmation.resume.kind=="effect":
		state.confirmation.resume["resolve_children_first"]=true
func effect(p: Dictionary,e: Dictionary,target: Dictionary,source: Dictionary={}) -> void:
	if e.get("handler","")=="round132" and e.get("op","")=="identity":
		R132.discover_power(self,p,"identity",int(p.power_slots[-1].slot_id));return
	if state.has("confirmation"):return
	if combat_context.is_empty() and Continuation.before_effect(self,p,e,target,source):return
	var previous_source=effect_source
	effect_source=target if source.is_empty() else source
	if not EffectDispatcher.execute(self,p,e,target):
		state["rules_error"]="UNSUPPORTED_RUNTIME_EFFECT:"+str(e.get("handler",""))
		state.phase="diagnostic"
		emit("RulesCapabilityRejected",int(p.id),{"handler":str(e.get("handler","")),"trigger":str(e.get("trigger",""))})
	effect_source=previous_source
func cast(p: Dictionary,spell: Dictionary,target: Dictionary,start_repeat: int=0,start_effect: int=0,resumed: bool=false,frozen_times: int=-1) -> void:
	spell=spell.duplicate(true)
	spell["effects"]=spell.get("effects",[]).filter(func(spec):return spec.get("trigger","")!="discard")
	# A spell with no effects has nothing to cast; never index effects[0] below.
	if spell.effects.is_empty():return
	if spell.id==Naga.MANUAL_TARGET_SPELL and (not spell.get("manual_cast_target",false) or target.is_empty()):return
	if not resumed and not Naga.valid_target(self,p,spell,target):return
	var previous_target=effect_target
	if not resumed:
		var aura=spell_aura(p,spell);spell["aura_attack"]=aura.x;spell["aura_health"]=aura.y
		var honey=R13Items.aura(self,p);spell["non_honey_aura_attack"]=aura.x-honey.x;spell["non_honey_aura_health"]=aura.y-honey.y
		if spell.has("reward_key"):
			if not state.has("reward_tokens_used"):state["reward_tokens_used"]={}
			var key=str(spell.reward_key);spell["reward_cast_authorized"]=key!="" and not state.reward_tokens_used.has(key)
			if spell.reward_cast_authorized:state.reward_tokens_used[key]=true
	var automatic=Quilboar.automatic_choice(self,p,spell,target);spell=automatic.spell;target=automatic.target
	var presentation=SpellHistory.context(self,p,spell) if int(p.id)==0 else {}
	var target_view=SpellHistory.actor(self,target) if not target.is_empty() else {}
	effect_target=target
	var casting_board=Undead.board(self,p)
	var friendly=not target.is_empty() and find_index(casting_board,int(target.instance_id))>=0
	var times=frozen_times if frozen_times>=0 else 1
	if frozen_times<0 and spell.get("counts_player_cast",true):
		times+=R136.extra_cast(self,p,spell)+R13Items.extra_cast(self,p,spell)
		times+=Special.extra_casts(casting_board,content.definitions,spell,friendly)
		times+=Naga.extra(self,p,spell)+Pirates.extra(self,p,spell)
	if spell.get("is_darkmoon_prize",false) or spell.id==R134.TOKEN:times=1
	for i in range(start_repeat,times):
		spell["reward_repeat_index"]=i
		if not (resumed and i==start_repeat):
			var honey=R13Items.aura(self,p);spell.aura_attack=int(spell.get("non_honey_aura_attack",spell.get("aura_attack",0)))+honey.x;spell.aura_health=int(spell.get("non_honey_aura_health",spell.get("aura_health",0)))+honey.y
			if not presentation.is_empty():presentation.spell.aura_attack=spell.aura_attack;presentation.spell.aura_health=spell.aura_health
		if i>start_repeat and not Naga.valid_target(self,p,spell,target):break
		if spell.id=="BG28_830" and Pirates.touch_targets(self,p).is_empty():
			emit("AutomaticSpellUnavailable",int(p.id),{"id":spell.id,"repeat_index":i,"reason":"NO_TOUCH_TARGET"});break
		var player_cast=spell.get("counts_player_cast",true)
		if player_cast and not (resumed and i==start_repeat):p.spell_count+=1
		if player_cast and spell.get("is_tavern_spell",false) and not (resumed and i==start_repeat):
			p.tavern_spell_count+=1
		if not presentation.is_empty():
			presentation.player.spell_count=int(p.spell_count);presentation.player.tavern_spell_count=int(p.tavern_spell_count)
		if not (resumed and i==start_repeat):emit("SpellCast",int(p.id),{"id":spell.id,"repeat_index":i,"root_cast_id":cause,"is_tavern_spell":spell.get("is_tavern_spell",false),"counts_player_cast":player_cast})
		var previous_spell=current_spell
		current_spell=spell
		effect_target=target
		var friendly_cast=not target.is_empty() and find_index(casting_board,int(target.instance_id))>=0
		if player_cast and spell.get("is_tavern_spell",false) and not (resumed and i==start_repeat):
			Aberrations.before_tavern_spell(self,p)
		cast_destroy_succeeded=i>0 and spell.effects[0].handler=="destroy_generate"
		if spell.effects[0].handler=="destroy_generate" and i==0: cast_destroy_succeeded=Undead.valid_victim(self,p,target)
		for ei in range(start_effect if resumed and i==start_repeat else 0,spell.effects.size()):
			effect(p,spell.effects[ei],target,spell)
			if state.has("confirmation"):
				state["cast_tail"]={"spell":spell,"target_instance":target.get("instance_id",-1),"target":target,"repeat":i,"next_effect":ei+1,"times":times}
				current_spell=previous_spell;effect_target=previous_target;return
		current_spell=previous_spell
		if player_cast:
			trinket_effects(p,"spell_cast",target)
			Mechs.on_spell_cast(self,p,target)
		if spell.get("is_tavern_spell",false):
			if player_cast and spell.get("played_from_hand",false) and not spell.get("automatic",false):p["last_tavern_spell"]=spell.id
			if player_cast:
				trinket_effects(p,"tavern_spell_cast",target)
				trigger(p,"tavern_spell_cast",target)
				Dragons.on_tavern_spell(self,p)
				Aberrations.on_tavern_spell(self,p)
		if player_cast:Kwnum.on_spell_on_self(self,p,target);R16.on_spell_on_self(self,p,target,spell);Kwnum.on_board_full(self,p)
		if player_cast and not target.is_empty() and find_index(casting_board,int(target.instance_id))>=0:run_effects(p,target,"targeted_spell")
		if player_cast:Naga.spell_resolved(self,p,spell,target);Fish.spell_resolved(self,p,target)
		if player_cast:Quilboar.player_cast(self,p,spell,target)
		R13Items.after_spell(self,p,spell,target,friendly_cast)
		if player_cast:Demons.feed(self,p)
		var resolved={"id":spell.id,"repeat_index":i,"presentation":presentation,"target":target_view,"target_instance":target.get("instance_id",-1),"played_from_hand":spell.get("played_from_hand",false) and not spell.get("automatic",false),"is_tavern_spell":spell.get("is_tavern_spell",false),"counts_player_cast":player_cast}
		if friendly_cast and player_cast:
			resolved["friendly_target"]=true
			if resolved.is_tavern_spell:resolved["reflector_eligible"]=true
			for key in ["held_buff","selected_choice_ids","permanent_spellcraft","manual_cast_target"]:
				if spell.has(key):resolved[key]=spell[key]
		emit("SpellResolved",int(p.id),resolved)
	effect_target=previous_target
	if spell.get("played_from_hand",false) and not spell.get("automatic",false) and spell.get("counts_player_cast",true):
		var instance=int(spell.get("root_instance",spell.get("r134_card",{}).get("instance_id",-1)))
		Aberrations.on_hand_spell_resolved(self,p,instance)
		emit("CardPlayFinished",int(p.id),{"id":spell.id})
# Recruit-time effects (hand spells, activated abilities, battlecries) must only
# touch the player's real board. Undead.board() also returns live combat copies,
# whose stat ops would corrupt recruit snapshots and later combats.
func arena_board(p: Dictionary) -> Array:
	return p.board
func tavern_spells_this_round(p: Dictionary) -> int:
	# Timewarped Nalaa already records every recruit-phase tavern spell cast this turn.
	return int(p.get("timewarp_nalaa_spells_this_turn",0))
func spell_aura(p: Dictionary,spell: Dictionary={}) -> Vector2i:
	var value=Naga.aura(self,p)+R13Items.aura(self,p)+R136.aura(self,p)
	if spell.get("is_tavern_spell",false):value.y+=int(p.get(Dragons.SPELL_HEALTH_BONUS,0))
	for c in arena_board(p):
		for e in Triggers.effects(self,c):
			if e.get("op","")=="spell_aura": value+=Vector2i(int(e.get("attack",0)),int(e.get("health",0)))
	return value
func grant_gold(p: Dictionary,card: Dictionary,selected_route: String="") -> void:
	if card.get("all_tribes",false): return
	var route_def=content.get_def(card.def_id).duplicate();route_def.card_types=card_types(card)
	var routes=Special.eligible_routes(route_def,state.enabled_tribes)
	if routes.is_empty():return
	if card.gold_route=="海盗":Pirates.gold_cards(self,p,{"max_tier":"player_tier","amount":1,"route":true},card);return
	if card.gold_route=="野猪人":Quilboar.gold(self,p,card);return
	if card.gold_route!="": return
	if routes.size()>1 and selected_route=="":
		enqueue_choice(p,{"kind":"gold_route","source_instance":card.instance_id,"options":routes});return
	card.gold_route=selected_route if selected_route in routes else routes[0]
	var previous_keywords=keywords(card)
	match str(card.gold_route):
		"龙": add_keyword(card,"DIVINE_SHIELD"); add_keyword(card,"WINDFURY")
		"元素": add_keyword(card,"WINDFURY")
		"亡灵": add_keyword(card,"REBORN"); card.enhanced_reborn_available=true
		"鱼人":
			if content.get_def(card.def_id).get("base_id","")=="BG33_318":add_keyword(card,"DIVINE_SHIELD");add_keyword(card,"WINDFURY")
			else:add_keyword(card,"VENOMOUS")
		"野猪人": Quilboar.gold(self,p,card)
		"海盗": Pirates.gold_cards(self,p,{"max_tier":"player_tier","amount":1,"route":true},card)
	card["gold_route_added_keywords"]=keywords(card).filter(func(k):return k not in previous_keywords)
	emit("GoldenRouteGranted",int(p.id),{"instance_id":card.instance_id,"route":card.gold_route})
func tavern_spell_pool(p: Dictionary) -> Array:
	return content.pool("spell",state.enabled_tribes,true,mini(int(p.tier),max_tavern_tier(p)))
func triples_deferred() -> bool:
	return checking_triples or resolution_phase=="turn_end" or state.phase=="combat" or state.has("recruit_end_pending") or int(state.get("triples_deferred_round",-1))>=int(state.round)
func check_triples(p: Dictionary) -> void:
	# End receipts stay settled, but their ordinary materials must still fight.
	# State-backed protection survives effect queues, end barriers and saves.
	if triples_deferred():return
	checking_triples=true
	_check_triples(p)
	checking_triples=false
func triple_candidates(p: Dictionary,ordered: Array,surprises: Array) -> Array:
	var groups={}
	for card in ordered:
		if CardLock.locked(self,p,card):continue
		var definition=content.get_def(card.def_id)
		if definition.kind!="minion" or definition.get("golden_id","")=="":continue
		var warped=Timewarp.is_timewarped(self,card)
		if definition.base_id=="BG26_175" and not warped:surprises.append(card)
		if definition.get("golden",false):continue
		var bucket=Timewarp.effective_base(self,card)+("|T" if warped else "")
		if not groups.has(bucket): groups[bucket]=[]
		groups[bucket].append(card)
	var candidates=[]
	for key in groups:
		var first=groups[key][0]
		var needed=2 if R135.has(self,p,"BG24_Reward_350") or has_power(p,"BG34_HERO_002p") or Pirates.has_item(self,p,"two_merge") and Undead.tribe(self,first,"海盗") else 3
		var materials=groups[key].slice(0,needed)
		var missing=needed-materials.size()
		if missing>0:
			if surprises.is_empty() or Timewarp.is_timewarped(self,first) or not Undead.tribe(self,first,"元素"):continue
			for wildcard in surprises:
				if wildcard not in materials:materials.append(wildcard)
				if materials.size()==needed:break
		if materials.size()<needed:continue
		candidates.append({"base":first.def_id,"materials":materials,"missing":missing,"order":materials.map(func(card):return ordered.find(card))})
	
	candidates.sort_custom(func(a,b):
		if a.missing!=b.missing:return a.missing<b.missing
		for i in mini(a.order.size(),b.order.size()):
			if a.order[i]!=b.order[i]:return a.order[i]<b.order[i]
		return str(a.base)<str(b.base))
	return candidates

func _check_triples(p: Dictionary) -> void:
	var surprises=[]
	var candidates=triple_candidates(p,p.board+p.hand,surprises)
	for selected in candidates.slice(0,1):
		var id=selected.base;var materials=selected.materials
		var merged=make_card(content.get_def(id).golden_id,int(p.id))
		merged.triple_receipt=true
		merged["triple_reward_key"]="triple:"+str(merged.instance_id)
		for c in materials:
			if c.has("deryl_hats"):merged["deryl_hats"]=int(merged.get("deryl_hats",0))+int(c.deryl_hats)
			# A copied ordinary material earns a fresh receipt through merging.
			# The copy's own reward exclusion does not belong to the new gold card.
			if c.has("gold_reward_excluded") and c.gold_reward_excluded!="hero_copy":exclude_gold_reward(merged,str(c.gold_reward_excluded))
			Quilboar.inherited(c,merged)
			Zerus.inherit_triple(merged,c)
			StarCraft.inherit_triple(merged,c)
			if c.has("buddy_elements"):
				if not merged.has("buddy_elements"):merged["buddy_elements"]=[]
				for element in c.buddy_elements:
					if element not in merged.buddy_elements:merged.buddy_elements.append(element)
			if c.has("last_rally_count"):merged["last_rally_count"]=int(merged.get("last_rally_count",0))+int(c.last_rally_count)
			if c.has("timewarp_scout_bonus"):merged["timewarp_scout_bonus"]=int(merged.get("timewarp_scout_bonus",0))+int(c.timewarp_scout_bonus)
			for key in ["timewarp_jungle_growth", "timewarp_kiljaeden_bonus", "timewarp_sergeant_bonus", "abn_deity_growth", "satellite_growth_count"]:
				if c.has(key):
					merged[key] = int(merged.get(key, 0)) + int(c[key])
			# These fields include the normal +1/+1 base; only their growth stacks on the golden +2/+2.
			for key in ["timewarp_painter_attack", "timewarp_painter_health", "timewarp_molten_attack", "timewarp_molten_health"]:
				if c.has(key):merged[key]=int(merged.get(key,2))+int(c[key])-1
			if c.has("scaling_total"):
				var normal_effects=Dragons.specs(self,c,"scaling_rally_all")
				var golden_effects=Dragons.specs(self,merged,"scaling_rally_all")
				if not normal_effects.is_empty() and not golden_effects.is_empty():
					var growth=int(c.scaling_total)-int(normal_effects[0].amount)
					merged["scaling_total"]=int(merged.get("scaling_total",golden_effects[0].amount))+growth
			if int(c.get("behemoth_count",0))>0:
				merged["behemoth_inherited"]=int(merged.get("behemoth_inherited",0))+int(c.behemoth_count)
			for key in ["parrot_damage","pirate_spent","pirate_obtained","timewarp_phalanx_plays","carrier_upgrades","colossus_gold_spent"]:
				if c.has(key):merged[key]=maxi(int(merged.get(key,0)),int(c[key]))
			if c.get("parrot_done",false):merged["parrot_done"]=true
			if c.has("discovery_tier"):merged["discovery_tier"]=maxi(int(merged.get("discovery_tier",1)),int(c.discovery_tier))
			if c.has("strategic_tier"):merged["strategic_tier"]=maxi(int(merged.get("strategic_tier",1)),int(c.strategic_tier))
			if c.has("buddy_tychus_spells"):merged["buddy_tychus_spells"]=maxi(int(merged.get("buddy_tychus_spells",0)),int(c.buddy_tychus_spells))
			p.hand.erase(c); p.board.erase(c)
			if c.pool_base==merged.pool_base: merged.pool_copies+=int(c.pool_copies)
			elif int(c.pool_copies)>0:
				if not merged.has("attached_pool"):merged["attached_pool"]=[]
				merged.attached_pool.append({"id":c.pool_base,"copies":c.pool_copies,"source_instance":c.instance_id})
			for gift in card_gifts(c): merged.gifts.append(gift.duplicate(true))
			for m in c.modifiers:
				if m.get("duration","permanent")=="permanent": merged.modifiers.append(m.duplicate(true))
			for attached in c.get("attached_pool",[]):
				if not merged.has("attached_pool"): merged["attached_pool"]=[]
				merged.attached_pool.append(attached.duplicate(true))
			for k in c.extra_keywords:
				if k not in merged.extra_keywords: merged.extra_keywords.append(k)
			if c in surprises and "DIVINE_SHIELD" in keywords(c) and "DIVINE_SHIELD" not in keywords(merged):
				merged.extra_keywords.append("DIVINE_SHIELD")
			for inherited in c.get("attached_effects",[]):
				if StarCraft.merge_upgrade_effect(merged,inherited):continue
				if not merged.has("attached_effects"): merged["attached_effects"]=[]
				merged.attached_effects.append(inherited.duplicate(true))
		Kwnum.inherit_triple_mission(self,p,merged,materials)
		for group in p.get("abn_linked_minions",[]):
			var linked=false
			for material in materials:
				if int(material.instance_id) in group.instances:
					group.instances.erase(int(material.instance_id));linked=true
			if linked:group.instances.append(int(merged.instance_id))
		var ritual=p.get("abn_ritual_picks",[])
		var ritual_merged=false
		for material in materials:
			if int(material.instance_id) in ritual:ritual.erase(int(material.instance_id));ritual_merged=true
		if ritual_merged:ritual.append(int(merged.instance_id))
		receive_card(p,merged,Acquisition.context(self,{},"triple_body"))
		emit("TripleCreated",int(p.id),{"id":merged.def_id})
		_check_triples(p)
		return
func grant_triple_reward(p: Dictionary,card: Dictionary) -> void:
	if card.has("gold_reward_excluded"):
		exclude_gold_reward(card,str(card.gold_reward_excluded));return
	if not card.get("triple_receipt",false):return
	var key=str(card.get("triple_reward_key","legacy:"+str(card.instance_id)))
	card["triple_reward_key"]=key;card.triple_receipt=false
	if not state.has("triple_rewards_used"):state["triple_rewards_used"]={}
	if state.triple_rewards_used.has(key):return
	state.triple_rewards_used[key]=true
	if R13Items.has(self,p,R134.TOME):
		R134.give(self,p,R134.TOKEN,R134.TOME,key)
		emit("TomeTripleRewardGranted",int(p.id),{"key":key,"source_instance":card.instance_id});return
	if has_power(p,"BG34_HERO_002p"):
		receive_card(p,make_card("BG28_810",int(p.id)),Acquisition.context(self,card,"gold_play_reward"))
		emit("DoubleSpeedCoinGranted",int(p.id),{"key":key,"source_instance":card.instance_id});return
	grant_triple_reward_card(p,card,key)
func grant_triple_reward_card(p: Dictionary,source: Dictionary,key: String="") -> void:
	var reward=make_card("BG_TRIPLE_REWARD_R92",int(p.id))
	var receipt=key if not key.is_empty() else "direct:"+str(reward.instance_id)
	reward["reward_tier"]=mini(int(p.tier)+1,max_tavern_tier(p))
	reward["reward_key"]=receipt
	reward["reward_source"]={"def_id":source.def_id,"instance_id":source.instance_id,"owner":p.id}
	receive_card(p,reward,Acquisition.context(self,source,"gold_play_reward"))
	emit("TripleRewardCardGranted",int(p.id),{"source_instance":source.instance_id,"instance_id":reward.instance_id,"tier":reward.reward_tier,"key":receipt})
func discover(p: Dictionary,tier: int,source: Dictionary={}) -> void:
	resolve_discovery(p,discovery_candidates(p,{"tier":tier},source),"triple",1,source,false,tier,true)
func resolve_discovery(p: Dictionary,pool: Array,kind: String,amount: int=1,source: Dictionary={},marked: bool=false,tier: int=-1,stock: bool=false,previous: Dictionary={}) -> void:
	var in_combat=not combat_context.is_empty()
	var convert=resolution_phase=="turn_end" or in_combat
	if stock and not convert and amount>0 and not pool.is_empty() and previous.is_empty():
		var automatic=state.get("automatic_spell_source",{})
		var token=automatic.get("token","") if int(automatic.get("player_id",-1))==int(p.id) else ""
		if p.choices.any(func(choice):return choice.get("automatic_source",{}).get("token","")==token and (choice.has("waiting_stock_discovery") or not Choices.reserved_cards(choice).is_empty())):
			# Save the later request in queue order. The earlier pick can return unchosen cards to stock.
			var choice={"kind":kind,"tier":tier,"options":[],"source_instance":source.get("instance_id",-1),"damage_source":source.duplicate(true),"acquisition_source":Acquisition.context(self,source),"discover_minion":true}
			choice["waiting_stock_discovery"]={"ids":pool.duplicate(),"amount":amount,"marked":marked}
			Choices.enqueue(self,p,choice)
			return
	for drawn in amount:
		var candidates=pool.filter(func(id):return not stock or int(state.pool.get(id,0))>0)
		if candidates.is_empty():
			emit("EmptyDiscoveryPool",int(p.id),{"kind":kind,"tier":tier});continue
		if convert:
			var gifted={}
			if kind=="r13_gift" or source.get("discover_dark_gifts",false):
				var options=preload("res://domain/rules/timewarp_minion_effects.gd").gift_discovery_options(self,p,candidates)
				if options.is_empty():
					emit("EmptyDiscoveryPool",int(p.id),{"kind":kind,"tier":tier});continue
				gifted=options[RNG.next(state.streams,"effects",options.size())]
			var id=gifted.id if not gifted.is_empty() else candidates[RNG.next(state.streams,"effects",candidates.size())]
			# A Magnetic attachment to a combat copy disappears after the fight.
			var take_stock=stock and not (in_combat and kind=="mech_magnetic")
			if take_stock:state.pool[id]-=1
			var card=make_card(id,int(p.id),1 if take_stock else 0)
			Quilboar.reward_metadata(card,source)
			if marked:card["grave_round"]=int(state.round)
			if kind==StarCraft.FIXED_ZERG_CHOICE:StarCraft.fix_zerg(self,card)
			if not gifted.is_empty():
				card["r13_gift_id"]=int(gifted.gift_id)
				R13Items.selected(self,p,{"kind":kind},card)
			var discovery_snapshot=card.duplicate(true)
			if kind=="mech_magnetic":attach_discovered_mech(p,card,source)
			else:receive_card(p,card,source,kind!="timewarp_evolution")
			if not in_combat:R135.discovered(self,p,discovery_snapshot,kind,"converted:"+str(state.event_seq))
			if kind=="demon_damage":Demons.hurt(self,p,int(content.get_def(id).tier),source)
			emit("DiscoveryConverted",int(p.id),{"kind":kind,"id":id,"source_instance":source.get("instance_id",-1),"resolution_phase":"combat" if in_combat else resolution_phase})
			if not in_combat:Pirates.discovered(self,p);Fish.discovered(self,p,card)
		else:
			var origin=Acquisition.context(self,source) if previous.is_empty() else previous.acquisition_source
			var choice={"kind":kind,"tier":tier,"options":[],"source_instance":source.get("instance_id",-1),"damage_source":source.duplicate(true),"acquisition_source":origin,"discover_minion":true}
			fill_discovery_options(p,choice,candidates,marked,stock)
			if choice.options.is_empty():
				emit("EmptyDiscoveryPool",int(p.id),{"kind":kind,"tier":tier});return
			if stock and drawn+1<amount:save_discovery_picks(choice,pool,amount-drawn-1,marked)
			Choices.enqueue(self,p,choice,previous)
			emit("ChoiceOpened",int(p.id),{"kind":kind,"marked":marked})
			if stock:return
func draw_discovery_ids(candidates: Array,streams: Dictionary) -> Array:
	var ids=[]
	while not candidates.is_empty() and ids.size()<3:
		ids.append(candidates.pop_at(RNG.next(streams,"choice",candidates.size())))
	return ids
func fill_discovery_options(p: Dictionary,choice: Dictionary,candidates: Array,marked: bool,stock: bool) -> void:
	if choice.kind=="r13_gift" or choice.damage_source.get("discover_dark_gifts",false):
		for option in preload("res://domain/rules/timewarp_minion_effects.gd").gift_discovery_options(self,p,candidates):
			if stock:state.pool[option.id]-=1
			var card=make_card(option.id,int(p.id),1 if stock else 0)
			card["r13_gift_id"]=int(option.gift_id)
			choice.options.append(card)
		return
	for id in draw_discovery_ids(candidates,state.streams):
		if stock:state.pool[id]-=1
		var card=make_card(id,int(p.id),1 if stock else 0)
		Quilboar.reward_metadata(card,choice.damage_source)
		if marked:card["grave_round"]=int(state.round)
		choice.options.append(card)
func attach_discovered_mech(p: Dictionary,card: Dictionary,source: Dictionary) -> void:
	var board=Undead.board(self,p)
	var index=find_index(board,int(source.get("magnetic_discovery_target",-1)))
	if index<0 or not Mechs.mech(self,board[index]) or int(board[index].get("health",1))<=0:
		return_pool(card)
		return
	Mechs.attach(self,p,board[index],card)
func save_discovery_picks(choice: Dictionary,pool: Array,remaining: int,marked: bool) -> void:
	choice["stock_discovery_remaining"]=remaining
	choice["stock_discovery_ids"]=pool.duplicate()
	choice["stock_discovery_marked"]=marked
func advance_discovery_queue(p: Dictionary) -> void:
	var automatic=state.get("automatic_spell_source",{})
	while not p.choices.is_empty():
		var choice=p.choices[0]
		if int(automatic.get("player_id",-1))==int(p.id) and choice.get("automatic_source",{}).get("token","")!=automatic.token:return
		var recheck_options=choice.kind in ["round13_gold_target",Buddies.SCOUT_CHOICE,"r13_replace"]
		if recheck_options:
			var legal=Choices.eligible(self,p,choice)
			if not legal.is_empty():
				if legal.size()!=choice.options.size():
					var updated=choice.duplicate()
					updated.options=legal.map(func(i):return choice.options[i])
					p.choices.pop_front()
					Choices.enqueue(self,p,updated,choice)
				return
		var invalid_evolution=choice.kind=="timewarp_evolution" and not TimewarpSpells.prepare_evolution_choice(self,p,choice)
		if recheck_options or invalid_evolution or (choice.kind==Zerus.CHOICE and Zerus.source(self,p,choice).is_empty()):
			for card in Choices.reserved_cards(choice):return_pool(card)
			p.choices.pop_front()
			emit("DiscoveryTargetMissing",int(p.id),{"kind":choice.kind,"session_id":choice.get("session_id","")})
			continue
		if not choice.has("waiting_stock_discovery"):return
		var waiting=choice.waiting_stock_discovery
		var candidates=waiting.ids.filter(func(id):return int(state.pool.get(id,0))>0)
		fill_discovery_options(p,choice,candidates,bool(waiting.marked),true)
		if choice.options.is_empty():
			p.choices.pop_front()
			var payload={"kind":choice.kind,"tier":choice.tier}
			if int(p.id)==0:payload["presentation"]=SpellHistory.context(self,p,{},choice.damage_source)
			emit("EmptyDiscoveryPool",int(p.id),payload)
			continue
		choice.erase("waiting_stock_discovery")
		if int(waiting.amount)>1:save_discovery_picks(choice,waiting.ids,int(waiting.amount)-1,bool(waiting.marked))
		emit("ChoiceOpened",int(p.id),{"kind":choice.kind,"marked":waiting.marked})
func sale_snapshot(card: Dictionary) -> Dictionary:
	var temporary=[];var sum=Vector2i.ZERO
	for modifier in card.modifiers:
		if modifier.get("duration","permanent")!="permanent":
			var value=Vector2i(int(modifier.get("attack",0)),int(modifier.get("health",0)))
			sum+=value;temporary.append(modifier.duplicate(true))
	var p=state.players[int(card.owner)]
	var aura=Beasts.goldrinn_aura(self,p,card)
	if aura!=Vector2i.ZERO:
		sum+=aura;temporary.append({"attack":aura.x,"health":aura.y,"duration":"next_turn","source":"goldrinn_aura"})
	return {"permanent":stats(card)-sum,"temporary":temporary,"source_instance":card.instance_id}
func transfer_sale_stats(p: Dictionary,snapshot: Dictionary,origin: String) -> void:
	for other in p.board:
		if Undead.tribe(self,other,"元素"):
			for modifier in snapshot.temporary:buff(other,int(modifier.get("attack",0)),int(modifier.get("health",0)),str(modifier.duration),origin)
			buff(other,snapshot.permanent.x,snapshot.permanent.y,"permanent",origin)
			emit("SaleStatsTransferred",int(p.id),{"source_instance":snapshot.source_instance,"target_instance":other.instance_id,"origin":origin})
			return
	emit("SaleStatsNoReceiver",int(p.id),{"source_instance":snapshot.source_instance,"origin":origin})
func sell_card(p: Dictionary,card: Dictionary) -> bool:
	if R134.sale_blocked(p):return false
	var index=find_index(p.board,int(card.get("instance_id",-1)))
	if index<0:return false
	var snapshot=sale_snapshot(card)
	p.board.remove_at(index)
	Kwnum.on_sell(self,p,card);Aberrations.on_sell(self,p,card);R16.on_sell(self,p,card)
	return_pool(card); gain_coins(p,1)
	Heroes7.sold(self,p);Fish.sold(self,p)
	if card.gold_route=="元素":transfer_sale_stats(p,snapshot,"elemental_sale")
	if int(card.get("deryl_hats",0))>0:R132.pass_deryl_hats(self,p,int(card.deryl_hats))
	emit("MinionSold",int(p.id),{"instance_id":card.instance_id,"id":card.def_id})
	run_effects(p,card,"sell")
	if d_has_ball(card):
		p.ball_sold_count+=1
		emit("BallSoldCountChanged",int(p.id),{"count":p.ball_sold_count,"source_instance":card.instance_id})
	trinket_effects(p,"minion_sold",card)
	trigger(p,"minion_sold",card); drain_rewards(p); return true
func player_view(pid: int) -> Dictionary:
	var view={"revision":state.revision,"round":state.round,"phase":state.phase,"self":state.players[pid].duplicate(true),"opponents":[]}
	for p in state.players:
		if int(p.id)!=pid: view.opponents.append({"id":p.id,"health":p.health,"armor":p.armor,"tier":p.tier,"alive":p.alive,"board":p.board.duplicate(true)})
	return view
# ---------------------------------------------------------------- AI helpers
# Bounded, deterministic helpers for the AI seat. They read the public player view
# and catalog data only; no RNG is used, so the same state always yields the same
# action.
func ai_worth_buying_spell(d: Dictionary) -> bool:
	# Tavern spells (Elemental Invocations, board buffs, economy) that never hurt
	# the AI: no sacrifice/destroy/self-damage ops, nothing that targets an enemy.
	for e in d.get("effects",[]):
		if e.get("trigger", "")=="discard":continue
		if not e.get("trigger","") in ["", "battlecry", "cast"]: return false
		if e.get("handler","") in ["slaughter","destroy_generate","destroy"]: return false
		if str(e.get("op","")) in ["avalanche","invoke","self_damage","hurt_self"]: return false
		if str(e.get("target","none")) in ["enemy_minion","enemy"]: return false
	return true
func ai_needs_own_board(d: Dictionary) -> bool:
	# Board-wide buffs do nothing without a board; casting one then is a no-op the
	# effect dispatcher reports as unsupported (it would derail the whole match).
	for e in d.get("effects",[]):
		var handler=str(e.get("handler",""))
		if handler in ["grow_self","board_buff"]: return true
		if handler=="buff" and str(e.get("target","none"))=="none" and str(e.get("trigger",""))=="": return true
		if str(e.get("op","")) in ["shop_buff","board_buff","left_buff"]: return true
	return false
func ai_spell_strength(d: Dictionary) -> int:
	var value=0
	for e in d.get("effects",[]):
		value+=int(e.get("attack",0))+int(e.get("health",0))+int(e.get("amount",0))
	return value+maxi(0,int(d.get("tier",1))-1)
const AI_FEATURE_DEFAULTS := {
	"ai_synergy_value": false,
	"ai_timewarp_value": false,
	"ai_composition_value": false,
}
const AI_MACAW := "BGS_078"
const AI_GOLDRINN := "BGS_018"
const AI_TITUS := "BG25_354"
const AI_GEM_GROWER := "BG33_885"
const AI_GEM_WARLORD := "BG33_884"
const AI_GEM_SHAMAN := "BG35_431"
const AI_DRAKKARI := "BG26_ICC_901"
const RECRUIT_PROFILE := "2a7134b042ca41bc342449da990a0bd59b6ef5116e094a3a42beae6dfc1fee18"
const RECRUIT_V1 := {"tier":4,"keyword":1,"recurring":9,"deathrattle":0,"partner":8,"tribe":0,"pair":8}

func supports_recruit_model() -> bool:
	return content.pack.rules_version=="s15.1.0-v78" and content.numeric_profile_hash==RECRUIT_PROFILE

func recruit_model(pid: int) -> Dictionary:
	if ai_recruit_models.has(pid):return ai_recruit_models[pid]
	if pid>0 and pid<8 and state.get("ai_recruit_version",0)==1 and not state.get("ai_battle",false) and supports_recruit_model():return RECRUIT_V1
	return {}

func ai_feature_enabled(card: Dictionary,key: String) -> bool:
	var seats_key=key+"_seats"
	if state.has(seats_key):return int(card.get("owner",-1)) in state.get(seats_key,[])
	return bool(state.get(key,AI_FEATURE_DEFAULTS.get(key,true)))
func ai_uses_reference_value(card: Dictionary) -> bool:
	return ai_feature_enabled(card,"ai_reference_value")
func ai_triple_ready(p: Dictionary,card: Dictionary) -> bool:
	if triples_deferred() or p.hand.size()>=int(content.rules.hand_limit):return false
	var candidates=triple_candidates(p,p.board+p.hand+[card],[])
	return not candidates.is_empty() and card in candidates[0].materials

func ai_triple_purchase(p: Dictionary) -> Dictionary:
	var best={}
	var score=-1
	for card in p.shop:
		var definition=content.get_def(card.def_id)
		if definition.kind!="minion" or not Payment.buy(self,state.players[int(p.id)],card).available:continue
		if not ai_triple_ready(p,card):continue
		var value=ai_minion_value(card,definition)
		if value>score:score=value;best=card
	return {} if best.is_empty() else {"kind":"buy","payload":{"instance_id":best.instance_id}}

func ai_recruit_value(card: Dictionary,definition: Dictionary,replaced: int,model: Dictionary) -> int:
	var player=state.players[int(card.owner)]
	var allies=player.board+player.hand
	var body=stats(card)
	var tier=int(card.get("damage_star",definition.get("tier",1)))
	var value=body.x+body.y+int(model.tier)*tier
	if definition.get("golden",false):value+=6
	for keyword in keywords(card):
		if keyword in ["DIVINE_SHIELD","REBORN","WINDFURY","VENOMOUS"]:value+=int(model.keyword)
		elif keyword=="TAUNT":value+=2
	var effects=Triggers.effects(self,card)
	if effects.any(func(effect):return effect.get("trigger","") in ["turn_end","turn_start","rally"]):value+=int(model.recurring)
	if effects.any(func(effect):return effect.get("trigger","")=="deathrattle"):value+=int(model.deathrattle)
	var types=card_types(card)
	var matching=0
	var pair=false
	var partners=0
	var family=Timewarp.effective_base(self,card)
	for ally in allies:
		if int(ally.instance_id) in [int(card.instance_id),replaced]:continue
		var other=content.get_def(ally.def_id)
		if other.kind!="minion":continue
		var other_family=Timewarp.effective_base(self,ally)
		if family==other_family and not definition.get("golden",false) and not other.get("golden",false) and Timewarp.is_timewarped(self,card)==Timewarp.is_timewarped(self,ally) and not CardLock.locked(self,player,ally):pair=true
		var other_types=card_types(ally)
		if not types.is_empty() and not other_types.is_empty() and ("全部种族" in types or "全部种族" in other_types or types.any(func(tribe):return tribe in other_types)):matching+=1
		for timing in Triggers.AURAS:
			var aura=Triggers.AURAS[timing]
			if other_family==aura and effects.any(func(effect):return effect.get("trigger","")==timing):partners+=1
			if family==aura and Triggers.effects(self,ally).any(func(effect):return effect.get("trigger","")==timing):partners+=1
	var composition=ai_composition_bonus(card,definition,allies,replaced)
	value+=int(model.partner)*(mini(partners,3)+roundi(composition/6.0))
	value+=int(model.tribe)*mini(matching,4)
	return value+int(model.pair) if pair else value

func ai_minion_value(card: Dictionary,d: Dictionary,replaced_instance: int=-1) -> int:
	var model=recruit_model(int(card.owner))
	if not model.is_empty():return ai_recruit_value(card,d,replaced_instance,model)
	var minion_stats := stats(card)
	var value=minion_stats.x+minion_stats.y+int(d.get("tier",1))
	var reference=ai_uses_reference_value(card)
	var synergy=ai_feature_enabled(card,"ai_synergy_value")
	if reference:
		value+=int(d.get("tier",1))*2
		if d.get("golden",false):value+=6
		for keyword in keywords(card):
			if keyword in ["DIVINE_SHIELD","TAUNT","REBORN","WINDFURY","VENOMOUS"]:value+=3
	var composition=ai_feature_enabled(card,"ai_composition_value")
	if not synergy and not composition:return value
	var owner=state.players[int(card.owner)]
	if composition:value+=ai_composition_bonus(card,d,owner.board+owner.hand,replaced_instance)
	if not synergy:return value
	var family=str(d.get("base_id",d.get("id","")))
	var pair=0
	var type_matches=0
	var candidate_types=card_types(card)
	for mate in owner.get("board",[])+owner.get("hand",[]):
		if int(mate.get("instance_id",-1)) in [int(card.get("instance_id",-2)),replaced_instance]:continue
		var mate_def=content.get_def(str(mate.get("def_id","")))
		if str(mate.get("def_id",""))==str(card.get("def_id","")) or str(mate_def.get("base_id",mate.get("def_id","")))==family:pair+=1
		if candidate_types.any(func(t):return t in card_types(mate)):type_matches+=1
	if pair>0:value+=15
	value+=mini(type_matches,3)*2
	value+=mini(int(d.get("effects",[]).size())*2,6)
	return value
func ai_composition_bonus(card: Dictionary,d: Dictionary,allies: Array,replaced_instance: int) -> int:
	var family=str(d.get("base_id",d.id))
	var families={}
	var rally_partner=false
	for ally in allies:
		if int(ally.instance_id) in [int(card.instance_id),replaced_instance]:continue
		var other=content.get_def(ally.def_id)
		families[other.get("base_id",other.id)]=true
		if family==AI_GEM_WARLORD and Triggers.has_rally(self,ally):rally_partner=true
	var bonus=0
	match family:
		AI_GOLDRINN:
			if families.has(AI_MACAW):bonus+=9
			if families.has(AI_TITUS):bonus+=9
		AI_MACAW,AI_TITUS:
			if families.has(AI_GOLDRINN):bonus+=9
		AI_GEM_WARLORD:
			if rally_partner:bonus+=6
			if families.has(AI_GEM_GROWER):bonus+=6
		AI_GEM_SHAMAN:
			if families.has(AI_DRAKKARI):bonus+=9
			if families.has(AI_GEM_GROWER):bonus+=6
		AI_DRAKKARI:
			if families.has(AI_GEM_SHAMAN):bonus+=9
		AI_GEM_GROWER:
			if families.has(AI_GEM_SHAMAN):bonus+=6
	if families.has(AI_GEM_WARLORD) and Triggers.has_rally(self,card):bonus+=6
	return bonus
func ai_card_score(card: Dictionary,player: Dictionary) -> int:
	var d=content.get_def(str(card.get("def_id","")))
	if d.get("kind","")=="minion":return ai_minion_value(card,d)
	if d.get("kind","")=="spell":return ai_spell_strength(d)+2
	return int(d.get("tier",0))*2+int(d.get("cost",0))
func ai_choice_index(p: Dictionary) -> int:
	if p.choices.is_empty():return -1
	var choice=p.choices[0]
	var legal=Choices.eligible(self,p,choice)
	if legal.is_empty():return -1
	var owner={"owner":p.id}
	if not ai_feature_enabled(owner,"ai_choice_value"):return int(legal[0])
	var best_index=int(legal[0])
	var best_score=ai_choice_option_score(p,choice,best_index)
	for raw_index in legal:
		var index=int(raw_index)
		var score=ai_choice_option_score(p,choice,index)
		if score>best_score:best_index=index;best_score=score
	return best_index
func ai_choice_option_score(p: Dictionary,choice: Dictionary,index: int) -> int:
	var option=choice.options[index]
	if not option is Dictionary:return 0
	if choice.kind=="triple" and option.has("def_id") and not recruit_model(int(p.id)).is_empty():
		return ai_card_score(option,p)+(30 if ai_triple_ready(p,option) else 0)
	var id=str(option.get("def_id",option.get("reward_id",option.get("id",""))))
	if content.definitions.has(id):return ai_card_score(prospective_card(id,int(p.id)),p)
	if choice.kind=="quest_offer":return 1000-int(option.get("threshold",1000))
	return int(option.get("tier",0))*2+int(option.get("amount",0))
func ai_target_harmful(d: Dictionary) -> bool:
	for e in d.get("effects",[]):
		if e.get("handler","")=="round_abn" and e.get("trigger","")=="activate" and e.get("op","") in ["activate_discard","activate_aberrations","activate_spell"]:return true
		if str(e.get("handler","")) in ["slaughter","destroy_copy","destroy_discover","destroy_generate","activate_destroy",Aberrations.INCUBATE_OP]:return true
		if str(e.get("op","")) in ["slaughter","destroy","destroy_generate","consume","sacrifice","avalanche","invoke","activate_discard_gems"]:return true
	return false

func ai_best_target(card: Dictionary,d: Dictionary,legal: Array) -> int:
	if legal.is_empty():return -1
	if card.has("owner") and not ai_feature_enabled(card,"ai_target_value"):return int(legal[0].get("instance_id",-1))
	legal.sort_custom(func(a,b):return ai_minion_value(a,content.get_def(a.def_id))<ai_minion_value(b,content.get_def(b.def_id)))
	return int((legal[0] if ai_target_harmful(d) else legal[-1]).get("instance_id",-1))
func ai_best_ability_target(p: Dictionary,source: Dictionary,available: Dictionary) -> int:
	var targets=[]
	var targets_hand=available.get("target_zone","")=="hand"
	for raw_id in available.get("targets",[]):
		var target_id=int(raw_id)
		if target_id<0:continue
		if targets_hand:
			var index=find_index(p.hand,target_id)
			if index>=0:targets.append(p.hand[index])
		else:
			var target=find_target(p,target_id)
			if not target.is_empty():targets.append(target)
	if targets.is_empty():return -1
	if not targets_hand:return ai_best_target(source,content.get_def(source.def_id),targets)
	if not ai_feature_enabled(source,"ai_target_value"):return int(targets[0].instance_id)
	targets.sort_custom(func(a,b):return ai_card_score(a,p)<ai_card_score(b,p))
	return int((targets[0] if ai_target_harmful(content.get_def(source.def_id)) else targets[-1]).instance_id)
func ai_sacrifice_worthwhile(p: Dictionary,card: Dictionary,d: Dictionary,victim: Dictionary) -> bool:
	if victim.get("gold_route","")=="野兽":return false
	var e=d.effects[0]
	var remaining=p.board.filter(func(ally):return int(ally.instance_id)!=int(victim.instance_id))
	var victim_score=ai_minion_value(victim,content.get_def(victim.def_id))
	match str(e.get("op","")):
		"avalanche":
			if R134.sale_blocked(p):return false
			var receivers=remaining.filter(func(ally):return Elementals.elemental(self,ally)).size()
			var transferred=sale_snapshot(victim).permanent
			return receivers>=2 and (transferred.x+transferred.y)*receivers>victim_score
		"invoke":
			if R134.sale_blocked(p) or p.board.size()<capacity(p.board) or remaining.is_empty():return false
			var after_sale=p.duplicate()
			after_sale.board=remaining
			return p.hand.any(func(held):
				var definition=play_definition(held)
				return definition.get("kind","")=="minion" and int(held.get("grave_round",0))!=int(state.round) and ai_minion_value(held,definition,int(victim.instance_id))>victim_score+4 and not ai_hand_play_payload(after_sale,held,definition).is_empty())
	match str(e.get("handler","")):
		"slaughter":
			var receivers=remaining.filter(func(ally):return Undead.tribe(self,ally,"亡灵")).size()
			var spell=d.duplicate()
			var aura=spell_aura(p,spell)
			spell["aura_attack"]=aura.x;spell["aura_health"]=aura.y
			if card.has("held_buff"):spell["held_buff"]=card.held_buff
			var gain=preload("res://domain/rules/spell_attributes.gd").value(spell,e,p)
			return receivers>0 and receivers*(gain.x+gain.y)>victim_score
		"destroy_generate":
			return victim_score<=5*int(e.get("amount",1)) and not generation_candidates(p,e,d).is_empty()
	return false

func ai_best_play_target(p: Dictionary,card: Dictionary,d: Dictionary) -> int:
	var targets=[]
	for e in d.get("effects",[]):
		var mode=str(e.get("target","none"))
		if mode not in ["minion","friendly_minion","friendly_undead"]:continue
		if d.get("kind","")=="minion":targets.append_array(battlecry_candidates(p,card,e))
		else:targets.append_array(p.board+p.shop)
	if d.id=="BG28_830":targets=Pirates.touch_targets(self,p)
	var spell=d.get("kind","")=="spell"
	var sacrifice=spell and ai_target_harmful(d) and d.effects.any(func(e):return e.get("target","") in ["friendly_minion","friendly_undead"])
	var buff=spell and d.effects.any(func(e):return e.get("handler","")=="buff" or e.get("op","") in ["gem","target_buff"])
	var legal=[]
	for target in targets:
		if not target is Dictionary:continue
		if buff and find_index(p.board,int(target.instance_id))<0:continue
		if legal.any(func(existing):return int(existing.instance_id)==int(target.instance_id)):continue
		var args={"instance_id":card.instance_id,"target_id":target.instance_id}
		if validate_hand_play(p,args)!="":continue
		if spell and d.id=="BG30_804" and target.get("gold_route","")=="野兽" and p.board.size()>7:
			if not preview_action(int(p.id),"play",args).accepted:continue
		if sacrifice and not ai_sacrifice_worthwhile(p,card,d,target):continue
		legal.append(target)
	return ai_best_target(card,d,legal)
func ai_magnetic_targets(p: Dictionary,card: Dictionary,d: Dictionary) -> Array:
	if not ai_feature_enabled(card,"ai_magnetic"):return []
	if not d.get("effects",[]).any(func(effect):return effect.get("handler","")=="magnetic"):return []
	return p.board.filter(func(target):return legal_magnetic_target(p,card,target))

func ai_best_magnetic_target(card: Dictionary,d: Dictionary,targets: Array) -> int:
	if targets.size()<2 or not ai_feature_enabled(card,"ai_magnetic_echo_value"):
		return ai_best_target(card,d,targets)
	# A direct attachment skips that recipient's echoes. Keep the general
	# target scorer for parts that multiply or gild the chosen recipient.
	if not Mechs.specs(self,card,"multiply_magnetic_target").is_empty() or not Buddies.specs(self,card,"probius_gold").is_empty():
		return ai_best_target(card,d,targets)
	if targets.any(func(target):return int(target.get("magnetic_multiply_round",-1))==int(state.round)):
		return ai_best_target(card,d,targets)
	var fewest_lost=2147483647
	var best_targets=[]
	for target in targets:
		var lost=0
		if Mechs.mech(self,target) and int(target.get("health",1))>0:
			for effect in Mechs.specs(self,target,"attach_leader"):
				lost+=int(effect.amount)
		if lost<fewest_lost:
			fewest_lost=lost
			best_targets.clear()
		if lost==fewest_lost:best_targets.append(target)
	return ai_best_target(card,d,best_targets)

func ai_hand_play_payload(p: Dictionary,card: Dictionary,d: Dictionary) -> Dictionary:
	if d.get("unplayable",false) or CardLock.locked(self,p,card):return {}
	var args={"instance_id":card.instance_id}
	if d.get("kind","")=="minion" and p.board.size()>=capacity(p.board):
		var magnetic_target=ai_best_magnetic_target(card,d,ai_magnetic_targets(p,card,d))
		if magnetic_target<0:return {}
		args["target_id"]=magnetic_target
		return args if validate_hand_play(p,args)=="" else {}
	if d.get("kind","")=="spell":
		# Purchase-only and discard effects do not call for a hand play.
		if not d.effects.any(func(e):return e.get("trigger","") in ["","cast","battlecry"]):return {}
		if p.board.is_empty() and ai_needs_own_board(d):return {}
		if R133.token_empty(self,p,card) or R134.valid(self,p,content.get_def(card.def_id),{})=="NO_LEGAL_CANDIDATE":return {}
	var target_id=ai_best_play_target(p,card,d)
	if target_id>=0:args["target_id"]=target_id
	return args if validate_hand_play(p,args)=="" else {}

func ai_best_hand_play(p: Dictionary) -> Dictionary:
	var spells=p.hand.filter(func(c):return content.get_def(str(c.get("def_id",""))).get("kind","")=="spell")
	var minions=p.hand.filter(func(c):return content.get_def(str(c.get("def_id",""))).get("kind","")=="minion")
	for cards in [spells,minions]:
		if cards.size()>1:
			var scores={}
			for card in cards:scores[card.instance_id]=ai_card_score(card,p)
			cards.sort_custom(func(left,right):return scores[left.instance_id]>scores[right.instance_id])
		for card in cards:
			var args=ai_hand_play_payload(p,card,play_definition(card))
			if not args.is_empty():return {"kind":"play","payload":args}
	return {}
func ai_weakest_board_card(p: Dictionary) -> Dictionary:
	var weakest={}
	var score=2147483647
	for c in p.board:
		var value=ai_minion_value(c,content.get_def(c.def_id))
		if value<score:weakest=c;score=value
	return weakest
func ai_best_hand_replacement(p: Dictionary) -> Dictionary:
	if p.board.is_empty() or p.hand.is_empty() or R134.sale_blocked(p):return {}
	var options=[]
	for card in p.hand:
		var definition=play_definition(card)
		if definition.get("kind","")=="minion" and int(card.get("grave_round",0))!=int(state.round):
			options.append({"card":card,"definition":definition})
	if options.is_empty():return {}
	var margin=4 if ai_feature_enabled({"owner":p.id},"ai_replacement_value") else 0
	var candidates=[]
	for index in p.board.size():
		var card=p.board[index]
		candidates.append({"index":index,"value":ai_minion_value(card,content.get_def(card.def_id))})
	candidates.sort_custom(func(left,right):return left.index<right.index if left.value==right.value else left.value<right.value)
	for candidate in candidates:
		var victim=p.board[candidate.index]
		var after_sale=p.duplicate()
		after_sale.board=p.board.filter(func(other):return int(other.instance_id)!=int(victim.instance_id))
		if after_sale.board.size()>=capacity(after_sale.board):continue
		var threshold=candidate.value+margin
		for option in options:
			if ai_minion_value(option.card,option.definition,int(victim.instance_id))<=threshold:continue
			if not ai_hand_play_payload(after_sale,option.card,option.definition).is_empty():
				return {"kind":"sell","payload":{"instance_id":victim.instance_id}}
	return {}

func ai_attack_priority(card: Dictionary,has_goldrinn: bool) -> int:
	var d=content.get_def(card.def_id)
	var family=str(d.get("base_id",d.id))
	if family in [AI_TITUS,AI_GEM_WARLORD]:return -1
	if family==AI_GOLDRINN:return 5
	if family==AI_MACAW and has_goldrinn and not Triggers.has_deathrattle(self,card) and stats(card).x>0:return 6
	if stats(card).x<=0:return 0
	if Triggers.has_rally(self,card):return 4
	if Triggers.effects(self,card).any(func(e):return e.get("op","")=="cleave"):return 3
	if "DIVINE_SHIELD" in keywords(card) or Triggers.has_deathrattle(self,card):return 2
	return 1

func ai_board_move(p: Dictionary) -> Dictionary:
	if p.board.size()<2:return {}
	var has_goldrinn=p.board.any(func(card):return content.get_def(card.def_id).get("base_id",card.def_id)==AI_GOLDRINN)
	var desired=[]
	for index in p.board.size():
		var card=p.board[index]
		desired.append({"index":index,"priority":ai_attack_priority(card,has_goldrinn),"instance_id":card.instance_id})
	desired.sort_custom(func(a,b):return a.index<b.index if a.priority==b.priority else a.priority>b.priority)
	for index in desired.size():
		if int(desired[index].index)!=index:
			return {"kind":"move","payload":{"instance_id":desired[index].instance_id,"index":index}}
	return {}

func run_ai(pid: int,action_limit: int=45,choice_limit: int=128) -> Dictionary:
	var report={"player_id":pid,"actions":0,"choices":0,"rejected":0,"stalled":false,"reason":"","last_action":{},"rejection":{}}
	if pid<0 or pid>=state.players.size() or not state.players[pid].alive:
		report.stalled=true;report.reason="PLAYER_UNAVAILABLE";return report
	# Wheel animation time is presentation-only for a scripted seat. Settle its
	# pending steps before choosing another command so sale eligibility cannot
	# come from a stale pre-wheel board.
	var wheel_owner: Dictionary=state.players[pid]
	if R134.sale_blocked(wheel_owner):
		R134.advance(self,wheel_owner,64)
		for task in wheel_owner.r134.wheel:
			if task.phase!="done" or float(task.get("ui_elapsed",0))<6.2:
				task["skip_requested"]=true;task["ui_elapsed"]=6.2
		R134.advance(self,wheel_owner,64)
		if R134.pending(wheel_owner):
			report.stalled=true;report.reason="WHEEL_PENDING";return report
	var actions_used=0
	var choices_used=0
	# Let the planner inspect one more step after the action budget is spent. A
	# pending choice still resolves, while a remaining ordinary action is reported
	# as an interrupted budget instead of executing beyond the requested limit.
	while true:
		if state.phase!="recruit" or not state.players[pid].alive:break
		if not state.players[pid].choices.is_empty() and choices_used>=choice_limit:break
		var p: Dictionary=state.players[pid].duplicate(true)
		var action={}
		if not p.choices.is_empty():
			var index=ai_choice_index(state.players[pid])
			if index<0:
				report.stalled=true;report.reason="NO_LEGAL_CHOICE";return report
			action={"kind":"choose","payload":{"index":index,"session_id":state.players[pid].choices[0].session_id}}
		elif Timewarp.tavern_open(p):
			action=Timewarp.ai_action(self,state.players[pid])
		elif recruit_skipped(p) or ordinary_tavern_error(p)!="":
			report["no_legal_action"]=true
			break
		else:
			var actor=state.players[pid]
			var categories=actor.power_slots.map(func(s):return R136Slots.power_op(self,actor,int(s.slot_id)))
			categories.append_array(["lesser","greater",R136Slots.normalize(self,actor,"voucher")])
			for category in categories:
				if category=="":continue
				if p.sessions.has(category) and not p.sessions[category].resolved:
					var session: Dictionary = p.sessions[category]
					for i in session.options.size():
						var quote: Dictionary = session.options[i]
						if int(quote.cost)>int(p.coins): continue
						if not Selection.Offering.selectable(self,actor,content.get_def(quote.id),session.get("offered_size", "")): continue
						action={"kind":"resolve_choice","payload":{"category":category,"index":i,"revision":session.get("revision",0)}}
						break
				elif R13Items.available(self,p,category) and not p.trinkets.any(func(t):return t.get("slot_size",t.size)==category):
					action={"kind":"open_choice","payload":{"category":category}}
				if not action.is_empty(): break
		if action.is_empty() and not recruit_model(pid).is_empty():action=ai_triple_purchase(p)
		if action.is_empty() and not p.hand.is_empty():action=ai_best_hand_play(p)
		if action.is_empty() and not p.hand.is_empty() and p.board.size()>=Special.capacity(p.board):action=ai_best_hand_replacement(p)
		if action.is_empty():
			for c in p.board:
				for ability in (["native","gold"] if c.gold_route=="恶魔" else ["native"]):
					var available=activate_availability(pid,int(c.instance_id),ability)
					if available.available:
						var target_id=ai_best_ability_target(p,c,available)
						action={"kind":"activate","payload":{"instance_id":c.instance_id,"ability":ability,"target_id":target_id}};break
				if not action.is_empty():break
		if action.is_empty() and int(p.tier)<max_tavern_tier(p) and p.coins>=p.upgrade_cost and p.board.size()>=3 and (int(state.round)%2==0 or p.upgrade_cost<=1):
			action={"kind":"upgrade"}
		if action.is_empty() and p.hand.size()<16:
			var best={}
			var score=-1
			var full_board=p.board.size()>=capacity(p.board)
			var replacement=ai_weakest_board_card(p) if full_board and ai_feature_enabled({"owner":pid},"ai_replacement_value") else {}
			var replacement_score=ai_minion_value(replacement,content.get_def(replacement.def_id))+4 if not replacement.is_empty() else -1
			var replaced_instance=int(replacement.get("instance_id",-1))
			for c in p.shop:
				var d=content.get_def(str(c.get("def_id","")))
				if not Payment.buy(self,state.players[pid],c).available: continue
				if d.get("kind","")=="minion":
					var value=ai_minion_value(c,d,replaced_instance)
					if full_board and ai_magnetic_targets(p,c,play_definition(c)).is_empty():
						if not replacement.is_empty() and value<=replacement_score:continue
						if not ai_feature_enabled({"owner":pid},"ai_replacement_value") and p.hand.size()>2:continue
					if value>score: score=value; best=c
				elif d.get("kind","")=="spell":
					# Beneficial Tavern Spells (Elemental Invocations, buffs, economy)
					# are worth a buy even with a full board; harmful ones never are.
					if p.hand.size()>=14 or not ai_worth_buying_spell(d): continue
					if d.has("battlecruiser_upgrade") and not StarCraft.can_upgrade(self,state.players[pid],d):continue
					if p.board.is_empty() and ai_needs_own_board(d): continue
					var value=ai_spell_strength(d)+2
					if value>score: score=value; best=c
			if not best.is_empty(): action={"kind":"buy","payload":{"instance_id":best.instance_id}}
		if action.is_empty():
			for slot in state.players[pid].power_slots:
				if R136Slots.power_op(self,state.players[pid],int(slot.slot_id))!="":continue
				var available=ActionAvailability.power(self,state.players[pid],int(slot.slot_id))
				if available.available:
					var target_id=ai_best_ability_target(p,{"owner":pid,"def_id":slot.active_power_id},available)
					if slot.active_power_id=="BG21_HERO_020p":
						# Cookie should cook shop stock, not dismantle its combat board.
						var food={};var food_score=0
						for candidate in p.shop:
							if int(candidate.instance_id) not in available.targets:continue
							var value=stats(candidate).x+stats(candidate).y+int(content.get_def(candidate.def_id).tier)
							if food.is_empty() or value<food_score:food=candidate;food_score=value
						if food.is_empty():continue
						target_id=int(food.instance_id)
					action={"kind":"power","payload":{"slot_id":slot.slot_id,"epoch":slot.epoch}}
					if target_id>=0:action.payload["target_id"]=target_id
					break
		if action.is_empty():
			for c in p.board:
				var available=activate_availability(pid,int(c.instance_id))
				if available.available:
					var target_id=ai_best_ability_target(p,c,available)
					action={"kind":"activate","payload":{"instance_id":c.instance_id,"target_id":target_id}};break
				if c.gold_route=="恶魔":
					var gold=activate_availability(pid,int(c.instance_id),"gold")
					if gold.available:action={"kind":"activate","payload":{"instance_id":c.instance_id,"ability":"gold"}};break
		# Refresh only when it can reveal a purchase or the refresh is free; never
		# spin coins away once every shop offer is already unaffordable.
		if action.is_empty() and (p.free_refresh>0 or Buddies.rat_refresh(self,p) or (p.coins>0 and p.trinkets.any(func(v):return v.id=="BG35_MagicItem_930" and v.get("whistle_ready",false)))):
			action={"kind":"refresh"}
		elif action.is_empty() and p.coins>0:
			var cheapest=999
			for c in p.shop:
				var price=Payment.buy(self,state.players[pid],c)
				if price.available: cheapest=mini(cheapest,int(price.cost))
			if p.coins>=cheapest and Payment.refresh(self,state.players[pid]).available: action={"kind":"refresh"}
		if action.is_empty() and not Timewarp.tavern_open(p) and settlement_error("move")=="":action=ai_board_move(p)
		if action.is_empty():
			# Spending the last available coin and having no legal move left is a
			# normal end to a seat's planning. Only an unfinished budget is a stall.
			report["no_legal_action"]=true
			break
		if action.kind!="choose" and actions_used>=action_limit:break
		report.last_action=action.duplicate(true)
		var response=submit({"command_id":"ai:"+str(pid)+":"+str(state.revision),"expected_revision":state.revision,"player_id":pid,"kind":action.kind,"payload":action.get("payload",{}),"internal":true})
		if not response.accepted:
			report.rejected+=1;report.reason=str(response.get("error_code","AI_COMMAND_REJECTED"));report.rejection=response.duplicate(true);break
		if action.kind=="choose":choices_used+=1;report.choices+=1
		else:actions_used+=1;report.actions+=1
	if not state.players[pid].choices.is_empty() and report.reason=="":
		report.stalled=true;report.reason="CHOICE_BUDGET"
	elif actions_used>=action_limit and state.phase=="recruit" and state.players[pid].alive and report.reason=="" and not bool(report.get("no_legal_action",false)):
		report.stalled=true;report.reason="ACTION_BUDGET"
	return report

func run_ai_turn(pid: int) -> Dictionary:
	var action_limit=int(state.get("ai_action_limit",45))
	var choice_limit=int(state.get("ai_choice_limit",128))
	var report=run_ai(pid,action_limit,choice_limit)
	var actions=int(report.actions)
	var choices=int(report.choices)
	while state.get("ai_retry_action_budget",false) and report.stalled and report.reason=="ACTION_BUDGET" and action_limit<10000:
		action_limit=mini(10000,maxi(action_limit+1,action_limit*2))
		report=run_ai(pid,action_limit,choice_limit)
		actions+=int(report.actions)
		choices+=int(report.choices)
	report.actions=actions
	report.choices=choices
	return report

# Late rewards may open a wheel or a choice after all seats finished shopping.
func advance_ai_recruit_end() -> Dictionary:
	if state.players.any(func(p):return R134.pending(p)):
		return act(0,"wheel_advance")
	for player in state.players:
		if not player.alive or player.choices.is_empty():continue
		var index=ai_choice_index(player)
		if index<0:return {"accepted":false,"error_code":"NO_LEGAL_CHOICE","player_id":player.id}
		var result=act(int(player.id),"choose",{"session_id":player.choices[0].session_id,"index":index}).duplicate()
		result["player_id"]=player.id
		return result
	return act(0,"end")

func run_ai_match(max_steps: int=10000,retry_action_budget: bool=false) -> Dictionary:
	state["ai_retry_action_budget"]=retry_action_budget
	var report={"status":"finished","seed":int(state.get("seed",0)),"steps":0,"rounds":0,"rejected_commands":0,"ai_actions":0,"ai_choices":0,"seat_actions":{},"seat_choices":{},"seat_rejections":{},"reason":"","seat_stalls":[]}
	var previous_round=int(state.get("round",1))
	while state.phase!="finished" and int(report.steps)<max_steps:
		report.steps=int(report.steps)+1
		var phase=str(state.phase)
		if phase=="recruit" and state.has("recruit_end_pending"):
			var step=advance_ai_recruit_end()
			var seat=str(step.get("player_id",0))
			if not step.accepted:
				report.status="aborted"
				report.reason=step.error_code
				if report.reason=="NO_LEGAL_CHOICE":
					report.seat_stalls.append({"player_id":int(seat),"reason":report.reason})
				else:
					report.rejected_commands+=1
					report.seat_rejections[seat]=int(report.seat_rejections.get(seat,0))+1
				break
			if step.has("player_id"):
				report.ai_choices+=1
				report.seat_choices[seat]=int(report.seat_choices.get(seat,0))+1
		elif phase=="recruit":
			var host_report={"actions":0,"choices":0,"rejected":0,"stalled":false,"reason":"","last_action":{},"rejection":{}}
			if state.players[0].alive:
				host_report=run_ai_turn(0)
			var host_key=str(0)
			report.ai_actions=int(report.ai_actions)+int(host_report.actions)
			report.ai_choices=int(report.ai_choices)+int(host_report.choices)
			report.rejected_commands=int(report.rejected_commands)+int(host_report.rejected)
			report.seat_actions[host_key]=int(report.seat_actions.get(host_key,0))+int(host_report.actions)
			report.seat_choices[host_key]=int(report.seat_choices.get(host_key,0))+int(host_report.choices)
			report.seat_rejections[host_key]=int(report.seat_rejections.get(host_key,0))+int(host_report.rejected)
			if int(host_report.rejected)>0:report["rejection"]={"player_id":0,"action":host_report.last_action,"response":host_report.rejection}
			if bool(host_report.get("stalled",false)):
				report.seat_stalls.append({"player_id": 0, "reason": str(host_report.reason)})
				report.status="aborted";report.reason=str(host_report.reason);break
			if int(host_report.rejected)>0 or (state.players[0].alive and not state.players[0].choices.is_empty()) or state.has("confirmation") or state.has("round_start_cursor"):
				report.status="aborted";report.reason=str(host_report.reason if host_report.reason!="" else "HOST_CHOICE_PENDING");break
			if state.phase=="finished":break
			var end_response=act(0,"end")
			var opponent_failure: Dictionary={}
			for seat_report in ai_turn_reports:
				var opponent_key=str(int(seat_report.player_id))
				report.ai_actions=int(report.ai_actions)+int(seat_report.actions)
				report.ai_choices=int(report.ai_choices)+int(seat_report.choices)
				report.rejected_commands=int(report.rejected_commands)+int(seat_report.rejected)
				report.seat_actions[opponent_key]=int(report.seat_actions.get(opponent_key,0))+int(seat_report.actions)
				report.seat_choices[opponent_key]=int(report.seat_choices.get(opponent_key,0))+int(seat_report.choices)
				report.seat_rejections[opponent_key]=int(report.seat_rejections.get(opponent_key,0))+int(seat_report.rejected)
				if bool(seat_report.stalled):
					report.seat_stalls.append({"player_id": int(seat_report.player_id), "reason": str(seat_report.reason)})
					opponent_failure=seat_report
				if str(seat_report.reason)=="CHOICE_BUDGET":
					opponent_failure=seat_report
				elif report.reason=="":
					report.reason=str(seat_report.reason)
				if int(seat_report.rejected)>0:opponent_failure=seat_report
				if int(seat_report.rejected)>0:report["rejection"]={"player_id":seat_report.player_id,"action":seat_report.last_action,"response":seat_report.rejection}
			if not opponent_failure.is_empty():
				report.status="aborted"
				report.reason=str(opponent_failure.get("reason","AI_OPPONENT_FAILED"))
				if not end_response.accepted:
					report.rejected_commands=int(report.rejected_commands)+1
					report.seat_rejections[host_key]=int(report.seat_rejections.get(host_key,0))+1
				break
			if not end_response.accepted:
				report.rejected_commands=int(report.rejected_commands)+1
				report.seat_rejections[host_key]=int(report.seat_rejections.get(host_key,0))+1
				report.status="aborted";report.reason=str(end_response.get("error_code","END_REJECTED"));break
		elif phase=="combat":
			var continue_response=act(0,"continue")
			if not continue_response.accepted:
				report.rejected_commands=int(report.rejected_commands)+1
				report.status="aborted";report.reason=str(continue_response.get("error_code","CONTINUE_REJECTED"));break
		else:
			report.status="aborted";report.reason="UNEXPECTED_PHASE_"+phase;break
		if int(state.round)!=previous_round:
			previous_round=int(state.round);report.rounds=int(report.rounds)+1
	if state.phase!="finished" and report.status=="finished":
		report.status="truncated";report.reason="STEP_LIMIT"
	if state.phase=="finished" and int(report.rejected_commands)>0 and report.status=="finished":
		report.status="aborted";report.reason="REJECTED_COMMAND"
	report.finished=state.phase=="finished"
	report.rounds=int(state.round)
	# A confirmed match can still contain an unfinished AI budget. Keep the
	# stall list, and make it the primary result failure in the benchmark.
	if report.status=="finished" and report.reason=="":report.reason=""
	report.ranks=state.players.map(func(p):return int(p.rank))
	return report
func eliminate_player(p: Dictionary,rank: int,origin: String) -> void:
	if not p.alive and int(p.rank)>0:return
	var eliminated=p.board.duplicate(true)
	p["eliminated_board"]=eliminated
	# Lethal recruit damage can already mark the seat dead; rank records settlement.
	for receiver in state.players:
		if receiver.alive and int(receiver.id)!=int(p.id) and has_power(receiver,"TB_BaconShop_HP_080"):
			var provenance={}
			if state.phase=="combat":
				var slots=receiver.power_slots.filter(func(slot):return slot.active_power_id==StartRewards.CAT)
				slots.sort_custom(func(a,b):return int(a.get("acquired_order",0))<int(b.get("acquired_order",0)))
				var owner=StartRewards.power_receipt(slots[0])
				provenance={"battle_round":int(state.round),"power_owner":owner,"source_order":owner.order}
			if eliminated.is_empty():
				if provenance.is_empty():receive_card(receiver,make_card("TB_BaconShop_HP_080t",int(receiver.id)),{"def_id":StartRewards.CAT})
				else:
					provenance["kind"]="cat_consolation"
					provenance["eliminated_id"]=int(p.id)
					receiver.post_battle_rewards.append(provenance)
			else:R132.copy_discover(self,receiver,eliminated,"eliminated:"+str(p.id),false,provenance)
	Powers.restore_temporary(self,p)
	Combat132.after_battle(self,p)
	p.alive=false;p.rank=rank
	state.ghosts.append(p.duplicate(true))
	for zone in [p.hand,p.board,p.shop,p.pending_rewards]:
		for c in zone:return_pool(c);c.pool_copies=0
	for choice in p.choices:
		for c in Choices.reserved_cards(choice):return_pool(c)
	p.shop=[];p.choices=[];p["post_battle_rewards"]=[]
	emit("PlayerEliminated",int(p.id),{"rank":rank,"origin":origin})
func eliminate_players(dying: Array,rank: int,origin: String) -> void:
	dying.sort_custom(func(a,b):
		var a_health=int(a.health)+int(a.armor);var b_health=int(b.health)+int(b.armor)
		return int(a.id)>int(b.id) if a_health==b_health else a_health<b_health)
	for p in dying:
		eliminate_player(p,rank,origin)
		rank-=1
func settle_champion(alive: Array) -> void:
	if alive.size()==1:alive[0].rank=1
	# If everyone went out together, the elimination order has already assigned first place.
	state.champion=-1
	for p in state.players:
		if int(p.rank)==1:
			state.champion=int(p.id)
			break
func settle_recruit_deaths() -> void:
	if state.phase!="recruit":return
	var dying=state.players.filter(func(p):return int(p.health)<=0 and int(p.rank)==0)
	if dying.is_empty():return
	var rank=state.players.filter(func(p):return p.alive or p in dying).size()
	eliminate_players(dying,rank,"recruit_damage")
	Pairing.ensure(self)
	var alive=state.players.filter(func(p):return p.alive)
	var human_died=dying.any(func(p):return int(p.id)==0)
	if (human_died and not bool(state.get("ai_battle",false))) or alive.size()<=1:
		settle_champion(alive)
		state["match_over"]=true;state.phase="finished"
		state.erase("recruit_end_pending")
		stop_auto_chain("PLAYER_ELIMINATED");state.erase("confirmation")
		state.erase("cast_tail");state.erase("play_tail");state.erase("active_root")
		state["confirmation_tickets"]={};state.effect_queue=[]
		emit("MatchEnded",0,{"origin":"recruit_damage","rank":state.players[0].rank,"champion":state.champion})
func recruit_end_waiting() -> bool:
	return state.has("devour_tail") or state.has("confirmation") or state.has("cast_tail") or state.has("play_tail") or state.has("auto_chain") or not state.get("effect_queue",[]).is_empty() or state.players.any(func(p):return p.alive and (not p.choices.is_empty() or R134.pending(p)))
func finish_recruit_end() -> void:
	if not state.has("recruit_end_pending") or state.phase!="recruit":return
	if state.has("confirmation"):return
	settle_recruit_deaths()
	if state.phase!="recruit":return
	var gold_target_choices=["round13_gold_target",Buddies.SCOUT_CHOICE]
	for p in state.players:
		if not p.alive:continue
		if not p.choices.is_empty() and p.choices[0].kind in gold_target_choices:advance_discovery_queue(p)
		# Turn-end effects or another seat's elimination can leave choices after the AI has acted.
		if int(p.id)==0 or p.choices.is_empty():continue
		var choice=p.choices[0]
		var solo_power=choice.kind=="r132_power" and not state.get("ai_battle",false)
		if choice.kind in gold_target_choices or R132.cat_copy(choice) or solo_power:
			settle_start_choices(p)
	if state.has("confirmation") or state.players.any(func(p):return p.alive and not p.choices.is_empty()):return
	var saved_depth=settlement_depth;settlement_depth=0
	drain_effects()
	if not recruit_end_waiting():
		for player in state.players:
			if player.alive:check_triples(player);drain_rewards(player)
	if not recruit_end_waiting():
		
		for player in state.players:
			if player.alive:R135.safe(self,player)
		for player in state.players:
			if player.alive:check_triples(player);drain_rewards(player)
	if not recruit_end_waiting() and not state.recruit_end_pending.powers_restored:
		state.recruit_end_pending.powers_restored=true
		for player in state.players:Powers.restore_temporary(self,player,"recruit_end")
	if not recruit_end_waiting():
		
		for player in state.players:
			if player.alive:Naga.expire(self,player)
	settlement_depth=saved_depth
	if recruit_end_waiting():return
	# Effects resumed above can also eliminate a player and create a choice.
	settle_recruit_deaths()
	if state.phase!="recruit" or recruit_end_waiting():return
	state.erase("recruit_end_pending")
	resolve_round()
func resolve_round() -> void:
	settle_recruit_deaths()
	if state.phase=="finished":return
	Pairing.ensure(self)
	if state.pairing_plan.get("relaxation","")=="HARD_CONSTRAINT_UNSATISFIABLE":
		emit("PairingConstraintBlocked",0,{"plan":state.pairing_plan.duplicate(true)})
		return
	Pairing.capture(self)
	state.phase="combat"
	emit("RecruitEnded",0)
	var living=state.players.filter(func(p):return p.alive)
	var frozen_plan=state.pairing_plan.duplicate(true)
	var results=[]
	var playback_frames=[]
	var spectating_after_elimination := bool(state.get("ai_battle",false)) and not bool(state.players[0].alive)
	var damages={}
	for pair in frozen_plan.pairs:
		var a=state.players[int(pair[0])]
		var b
		var ghost=false
		if int(pair[1])>=0: b=state.players[int(pair[1])]
		else:
			if frozen_plan.ghost.is_empty():continue
			b=frozen_plan.ghost.duplicate(true); b["is_ghost"]=true; ghost=true
		a["previous_recruit_board"]=b.board.duplicate(true)
		if not ghost:b["previous_recruit_board"]=a.board.duplicate(true)
		var result=Combat.fight(self,a,b)
		Pirates.combat_result(self,a,int(result.get("winner",-1)),0)
		if not ghost:Pirates.combat_result(self,b,int(result.get("winner",-1)),1)
		a["last_combat_outcome"]=1 if int(result.get("winner",-1))==0 else (0 if int(result.get("winner",-1))==1 else -1)
		if not ghost:b["last_combat_outcome"]=1 if int(result.get("winner",-1))==1 else (0 if int(result.get("winner",-1))==0 else -1)
		a["last_combat_lost"]=int(result.get("winner",-1))==1
		if not ghost: b["last_combat_lost"]=int(result.get("winner",-1))==0
		var caps=content.rules.get("damage_caps",[5,10,15])
		var cap=5 if int(caps[0])<=0 else int(caps[2])
		if state.round<=3: cap=int(caps[0])
		elif state.round<=7: cap=int(caps[1])
		else: cap=int(caps[2]) if int(caps[2])>0 else 99
		if living.size()<=4: cap=99
		if int(result.get("winner",-1))==0: result.damage=mini(int(result.get("damage",0)),cap)
		elif int(result.get("winner",-1))==1: result.damage=mini(int(result.get("damage",0)),cap)
		Pairing.record(self,a,b,result,ghost)
		if int(result.get("winner",-1))==0 and not ghost: damages[b.id]=int(result.get("damage",0))
		elif int(result.get("winner",-1))==1: damages[a.id]=int(result.get("damage",0))
		if int(a.id)==0 or (int(b.id)==0 and not ghost) or (spectating_after_elimination and playback_frames.is_empty()):
			playback_frames=result.frames
			state["human_left"]=int(a.id); state["human_right"]=int(b.id)
			state["human_opponent_ghost"]=b.duplicate(true) if ghost else {}
		result.erase("frames"); results.append(result)
	state["combat_frames"]=playback_frames
	for pid in damages:
		var p=state.players[int(pid)]
		var damage=int(damages[pid])
		if R13Items.battle_damage(self,p,damage):continue
		var armor_loss=mini(int(p.armor),damage)
		p.armor-=armor_loss; p.health-=damage-armor_loss
		emit("HeroDamaged",int(pid),{"damage":damage})
	eliminate_players(living.filter(func(p):return int(p.health)<=0),living.size(),"combat_damage")
	state.results=results
	var alive=living.filter(func(p):return p.alive)
	if alive.size()<=1 or (not bool(state.get("ai_battle",false)) and not state.players[0].alive):
		settle_champion(alive)
		state["match_over"]=true
	if bool(state.get("match_over",false)):
		stop_auto_chain("MATCH_OVER")
		state.erase("confirmation");state.erase("cast_tail");state.erase("play_tail")
		state.erase("active_root");state["confirmation_tickets"]={};state.effect_queue=[]
		emit("MatchEnded",0,{"origin":"combat_damage","rank":int(state.players[0].rank),"champion":int(state.champion)})
	emit("CombatEnded",0,{"results":results})
func next_round() -> void:
	undo_history.clear()
	for player in state.players:Powers.restore_temporary(self,player,"all" if state.get("match_over",false) else "before_start")
	if state.get("match_over",false):
		for player in state.players:player["post_battle_rewards"]=[]
		state.phase="finished";return
	state.round+=1;state.phase="recruit";state.remaining_ms=RECRUIT_DURATION_MS
	for player in state.players: reprint_stats(player)
	state["round_start_autosave"]={"round":int(state.round),"status":"pending"}
	# Freeze before start effects/forced discoveries can query or reveal the rival.
	R132.pairings(self)
	state["round_start_cursor"]={"player":0,"stage":0}
	advance_round_start()
func advance_round_start() -> void:
	if not state.has("round_start_cursor"):return
	var cursor=state.round_start_cursor
	while int(cursor.player)<state.players.size():
		var p=state.players[int(cursor.player)]
		if not p.alive:
			cursor.player+=1;cursor.stage=0
			for key in ["reward_jobs","reward_index","rewards_settled","start_finalize_pending"]:cursor.erase(key)
			continue
		if int(cursor.stage)==0:
			cursor.stage=1
			R136.revert(self,p)
			if int(p.get("goldrinn_expires",-1))<=int(state.round):p["goldrinn_attack"]=0;p["goldrinn_health"]=0
			p["turn_start_coin_cap"]=mini(int(state.round)+2,10)+int(p.cap_bonus)
			p["current_coin_cap"]=int(p.turn_start_coin_cap)
			p.coins=int(p.turn_start_coin_cap)+int(p.next_coins);p.next_coins=0;p["coins_spent_round"]=0
			p.upgrade_cost=maxi(0,int(p.upgrade_cost)-1);p.power_used=false
			if int(p.get("norgannon_upgrade_round",-1))==int(state.round):
				p.erase("norgannon_upgrade_round")
				if int(p.tier)<max_tavern_tier(p):advance_tavern(p,0)
			p["timewarp_nalaa_spells_this_turn"]=0
			for c in p.hand+p.board+p.shop+p.pending_rewards:
				if c in p.hand or c in p.board or c in p.shop:
					c.modifiers=c.modifiers.filter(func(m):return m.get("duration","permanent")!="next_turn")
				if c.has("attached_effects"):
					c.attached_effects=c.attached_effects.filter(func(e):return not e.has("expires_round") or int(e.expires_round)>int(state.round))
			Quilboar.turn_start(self,p);p["corrosion_bonus"]=0
			refill_shop(p,p.frozen,true,true,"turn_start")
			TimewarpSpells.on_turn_start(self,p)
			check_triples(p);drain_rewards(p);trigger(p,"turn_start",{});trigger(p,"spellcraft",{})
			trinket_effects(p,"turn_start",{},{},"other_start");Heroes7.start(self,p);Demons.turn_start(self,p);R136Slots.start(self,p)
			R16.on_turn_start(self,p)
		if int(cursor.stage)==1:
			if not settle_start_choices(p):return
			if not cursor.get("rewards_settled",false) and not StartRewards.advance(self,p,cursor):return
			if not R135.turn_start(self,p):
				if int(p.id)>0 and not p.choices.is_empty() and settle_start_choices(p):continue
				return
			cursor.stage=2
		if int(cursor.stage)==2:
			cursor.stage=3
			cursor["start_finalize_pending"] = true
			CardLock.update(self,p);R132.changed(self,p);R132.turn_start(self,p,false,false);R133.turn_start(self,p);R134.start(self,p,false)
			for c in p.board+p.hand:
				if c.has("locked_until_round") and int(c.locked_until_round)<=int(state.round):c.erase("locked_until_round");emit("CardUnlocked",int(p.id),{"instance_id":c.instance_id})
			turn_start_judgment(p);Gifts.boundary(self,p,"turn_start");R135.safe(self,p,true)
		if int(cursor.stage)==3:
			if not settle_start_choices(p):return
			cursor.stage=4
			# Includes late start rewards before the cube offers a replacement.
			if cursor.get("start_finalize_pending",false):R13Items.start_after(self,p)
		if int(cursor.stage)==4:
			if not settle_start_choices(p):return
			cursor.stage=5
			# Old stage-3 saves already issued Nguyen's discovery; do not issue it again.
			if cursor.get("start_finalize_pending",false):
				Powers.restore_temporary(self,p)
				R132.nguyen_start(self,p)
		if not settle_start_choices(p):return
		if p.has("buddy_waiting_for_power"):
			Buddies.resolve_start_power_buddies(self,p)
			if not settle_start_choices(p):return
		# The Timewarped Tavern completes before this recruit choice on its visit rounds.
		if not Timewarp.opens_on_round(self,p) or Timewarp.used(self,p):
			Zerus.on_turn_start(self,p)
			StarCraft.on_turn_start(self,p)
			if not settle_start_choices(p):return
		cursor.player+=1;cursor.stage=0;cursor.erase("start_finalize_pending");cursor.erase("rewards_settled")
	# Season 15: open the Timewarped Tavern on T6/T9 once room start settles.
	for player in state.players:
		if not player.alive:continue
		Timewarp.on_turn_start(self,player)
		if not Timewarp.tavern_open(player):Kwnum.pay_combat_survivors(self,player)
	state.erase("round_start_cursor");emit("TurnStarted",0,{"round":state.round});R132.pairings(self)
func settle_start_choices(p: Dictionary) -> bool:
	if state.has("confirmation"):return false
	if not p.choices.is_empty() and p.choices[0].kind in [Zerus.CHOICE,"round13_gold_target"]:advance_discovery_queue(p)
	if int(p.id)==0:return p.choices.is_empty()
	for unused in 128:
		if p.choices.is_empty():return true
		var choice=p.choices[0];var ids=Choices.eligible(self,p,choice)
		if ids.is_empty():return false
		if Choices.step(self,"choose",{"index":ids[0],"session_id":choice.session_id},int(p.id))!="":return false
	return false
func turn_start_judgment(p: Dictionary) -> void:
	Pirates.balance(self,p)
	emit("TurnStartJudgment",int(p.id))
	check_triples(p)
func snapshot() -> Dictionary:
	return {"state":state.duplicate(true),"events":events.duplicate(true),"spell_history":spell_history.duplicate(true),"receipts":receipts.duplicate(true),"command_log":command_log.duplicate(true)}
func restore(data: Dictionary) -> String:
	if not data.has("state") or data.state.get("schema_version",0)!=1: return "INCOMPATIBLE_SCHEMA"
	var saved_profile_hash=str(data.state.get("numeric_profile_hash",""))
	var saved_content_hash=str(data.state.get("content_hash",""))
	# Keep each resource profile's verified predecessors separate.
	var legacy_default="6bbfba193f29cd4d294d528abb745ecdc60f95f48e74bd205d325a02ab5b75e5"
	var legacy_chinese="ec84630a76d4561ee8f2c21423eba6f4d2e2ae0cc9b8e277660c5773e22f9b0d"
	var pre_factory_default="c4600e975725935d1bf5e53210d14ee44a215cf15af8e8c0ba60aafa019527e6"
	var corrected_factory_default="0bad0730c3c49e8bb30f607b879e6d99b4ab180db3ac449bfa854744091df16e"
	var previous_profiles={pre_factory_default:[legacy_default],
		corrected_factory_default:[pre_factory_default,legacy_default],
		"7f458bb0238e65718238734db95d99927bae101ffdab8fcf337221a86be9f901":[legacy_chinese],
		# The restored heroes add numeric fields to both standard resource profiles.
		"c0723204047e660dbb11d534f61da052cb281ee617ad08876f5fa60faf03a108":["b7419f79804383daaa08ae5efe4180106f4209d2f2b298821602fafa48cbf999",corrected_factory_default,pre_factory_default,legacy_default],
		"14528396e270236695999ee57b429cea920a32fec7c866394efcd40f75ed7de7":["102bf43192bd8a341d55f2279ac11cc23189033993d1ae1535a5226a802d316f","7f458bb0238e65718238734db95d99927bae101ffdab8fcf337221a86be9f901",legacy_chinese]}
	var current_profile=content.numeric_profile_hash
	var old_profile=Creation.previous_profile(self)
	var allowed_previous: Array=previous_profiles.get(old_profile,[]).duplicate()
	var pre_volumizer_profile=Mechs.previous_profile(self)
	if not pre_volumizer_profile.is_empty():allowed_previous.append(pre_volumizer_profile)
	for definitions in Aberrations.previous_definitions(self):
		allowed_previous.append(ExternalText.numeric_hash(definitions))
		allowed_previous.append(Creation.previous_profile(self,definitions))
		var profile=Mechs.previous_profile(self,definitions)
		if not profile.is_empty():allowed_previous.append(profile)
	var profile_predecessors={
		"5ee2000b5ff42c72bf5d7251ab8ffc786dab0d2fa0179f7490bc642e15d03da4":["a349a8e27c75085e45308330539aab3677e69580db308375bc09b13d5dffa303","46a861ae11ac8cc588fedd23955f36d4a547aec58d811c16c364d62c0df6831b"],
		"befb6afcd80ef42e4a3385c665c53191078e3ecc55dcdae189c2fefe38669897":["f21a028cb429269248235a85045b10cc0ef56bb7a544e452fd5fa78b1b193f1a","4c350849a818c93be9d3569b4193011e2fe94afd8838c9a4bfa59a8707c6062b"],
		"a349a8e27c75085e45308330539aab3677e69580db308375bc09b13d5dffa303":["a1022d89a0c0e363ae19067e8b28e2c0ffd7e02d7eb8635df07c18295c338251","6625d74f82ca28aa3a44b3288b44b17aedba68cfe799bc23e66d737290308059"],
		"f21a028cb429269248235a85045b10cc0ef56bb7a544e452fd5fa78b1b193f1a":["27a179033c4691479b536575b2ecf3ea30635a2879a094eb3a97e6956c2c3580","c9a399a6efc512439759bbd0c8360def0e315d5a10e33100c5652d25b9cd0016"],
		"a1022d89a0c0e363ae19067e8b28e2c0ffd7e02d7eb8635df07c18295c338251":["2962e07442342cafdf7e793f18fe467dcf58f975a476d453fc9ae7f5f729e6c4","8d61a78255f4bce963581bdc040e2581843650c112c353b20d0afaedd06b076c"],
		"27a179033c4691479b536575b2ecf3ea30635a2879a094eb3a97e6956c2c3580":["bda5372361eebb2cc98fb5da0a8fbc9209677e73924a12f7b9fa89d939bfd401","6bd3626614114a24630f050cea7bb448a6be8bebd9fe53584d9ec034db9ae8b1"],
		"eb2a49af8f6713f693a7ec8af7a47bc9ad78d6eaecc0ec9bbb9791be4563960b":["c0723204047e660dbb11d534f61da052cb281ee617ad08876f5fa60faf03a108","fb0ecb0277dfcd24d3bf60e6aa0b91766cbbb847fcab30b04ec715bb0c5c1a77"],
		"62799c8cb835c05633675e2ba65fc41c57e9b3fa1d5a27e16b3d738e96c752e1":["14528396e270236695999ee57b429cea920a32fec7c866394efcd40f75ed7de7","9d50bd6316bb927eed21f05be5aa9f76e8214ecb0b459b62723e34bf317e4e92"],
		"5e4d5c9560720e92202b269a7685080b9bb0e0b42b3b3f8e36960686956f0ca2":["eb2a49af8f6713f693a7ec8af7a47bc9ad78d6eaecc0ec9bbb9791be4563960b","c8834b93dcbc98d96197e0cd8c255e7547dc75f1f3128ba4e836c4357fb2b3d3"],
		"098138926fa4aa8cee1a6beba8dae6e1a60d49f7763c8c587e275f4f480850fd":["62799c8cb835c05633675e2ba65fc41c57e9b3fa1d5a27e16b3d738e96c752e1","32815339cc7df6ee52545fafb77f64e52cf35c3bcf2e308150b4b9b9ab98baf4"],
		"5752238964bf5f4ebece4bfa243e12f9763764087c36ec2895e784a8d05c3ef0":["5e4d5c9560720e92202b269a7685080b9bb0e0b42b3b3f8e36960686956f0ca2","983312ccb9afcb40045fb55316db7d98ace0117d3a4c96c3f6769bdaa3b1ca7c"],
		"e347e22f14c972d0d817bca9ca3811de8eba33d1987bb076297a25a8ac97d570":["098138926fa4aa8cee1a6beba8dae6e1a60d49f7763c8c587e275f4f480850fd","c172bfec05817bca15b882f17e4bbc95fade211999660a9be822aa3be51caac2"],
		"8b8b1f88dcfb4504e554c6844ae0fed616506fed92d0c5a4184142d824e658c0":["5752238964bf5f4ebece4bfa243e12f9763764087c36ec2895e784a8d05c3ef0","431f3c9edc1b2dd02ab06ce49f66f519f1dfdd0134c60fb66031ee5f049bfbe7"],
		"1ed932cdbceacbf0851f086627e08065dc4402a84495b8498d3348350953b76b":["e347e22f14c972d0d817bca9ca3811de8eba33d1987bb076297a25a8ac97d570","9c56093d64a339ba1903d15dca7460877cf19746570212f1bc4669a7ea5876e9"],
		"9d9e002318b5f5af6ae47f9e1b8083f88761a824d496ca8b1fa9d8ed2690d956":["8b8b1f88dcfb4504e554c6844ae0fed616506fed92d0c5a4184142d824e658c0","069e118416495806541b65b1ad7cdcdc73ff65709fa7db0fa1040138f7af4688"],
		"ca563e373ad727306a4511a56b3815dd7fa1ff02fd165fe0d7559a427dddac34":["1ed932cdbceacbf0851f086627e08065dc4402a84495b8498d3348350953b76b","4f07b1b34edd4dbdac15ffd18d0d9be6562b83784fda928ab459ef87f67be779"],
		"888b62f61821c482a07f199941d26159bdd6910254e0281cdfa8498d2cf4281b":["9d9e002318b5f5af6ae47f9e1b8083f88761a824d496ca8b1fa9d8ed2690d956","f0695b32fab15be36335e9ca64b787d1257d2e765eea4356f58d72d522d9053c"],
		"b2839a79eee801f557fa696aefa629c1c8e408a873fb1024cd65d422a3102ce9":["ca563e373ad727306a4511a56b3815dd7fa1ff02fd165fe0d7559a427dddac34","17ccbbf0fb3704bf5b20ecc44d392c94aacc39d3bf6276ea82321dcdb2a41897"],
		"a7ddbd96022fc07dcba2236853e9dd1c6abff054506fe929a68cfe02d8c82ccc":["888b62f61821c482a07f199941d26159bdd6910254e0281cdfa8498d2cf4281b","4f681ac8678cf68d4f7879a90e86c3d7767b46d52847fe6f28ed3542865d6344"],
		"0106321b2b32e27acefa5e0fe89926cc0b53edb37fcaee225772bc960f94825f":["b2839a79eee801f557fa696aefa629c1c8e408a873fb1024cd65d422a3102ce9","36a5ce8cfb0d40f96dc46fc85b0e49b6855b0c85b431bfa4fd8aa74cb567426e"],
		"9ece449adade1eacb74cf5b9b2a8ef2b2cf3e273620e9cdb2dd4813f3e8b3661":["a7ddbd96022fc07dcba2236853e9dd1c6abff054506fe929a68cfe02d8c82ccc","da9642657b3c67e60a8fce5e136da44afd219aa48c8838e228e46974a8fcd3c3"],
		"cd2ee323bcd56ea473e43dae3ac6fcad0d924fe138302ec47cffcc1a4116f80a":["0106321b2b32e27acefa5e0fe89926cc0b53edb37fcaee225772bc960f94825f","a934a84d4c8275ae214a20749ce44ab6c0b1cd42d8703a39a150bf00474cfc93"],
		"2962e07442342cafdf7e793f18fe467dcf58f975a476d453fc9ae7f5f729e6c4":["9ece449adade1eacb74cf5b9b2a8ef2b2cf3e273620e9cdb2dd4813f3e8b3661","22ee0b144cb374d123b08d3664e75fa17d03ab34bf91e3cb19298119a08fa676"],
		"bda5372361eebb2cc98fb5da0a8fbc9209677e73924a12f7b9fa89d939bfd401":["cd2ee323bcd56ea473e43dae3ac6fcad0d924fe138302ec47cffcc1a4116f80a","66986f65ef0cbab6a39d9584e537ad699e7f2b16e140cc633b29866259c67358"]}
	var profiles=allowed_previous.duplicate();profiles.append(old_profile)
	for profile in profiles:
		var cursor_profile=str(profile)
		if previous_profiles.has(cursor_profile):allowed_previous.append_array(previous_profiles[cursor_profile])
		while profile_predecessors.has(cursor_profile):
			var predecessor: Array=profile_predecessors[cursor_profile]
			allowed_previous.append_array(predecessor)
			cursor_profile=str(predecessor[0])
			if previous_profiles.has(cursor_profile):allowed_previous.append_array(previous_profiles[cursor_profile])
	if old_profile!=current_profile:allowed_previous.append(old_profile)
	var current_default=old_profile==legacy_default or legacy_default in allowed_previous
	var compatible_catalogs: Array=content.pack.get("compatible_catalog_hashes",[])
	var migrate_magnetic_stats=current_default and saved_profile_hash=="239980be0c8fdfc2d014bd142b8019aea8e179ddb567c92f817857c1f8d42ae2" \
		and saved_content_hash in ["dd8592772490353f299d009662fe52391bbf7d223ebf08dd70fefd0b2382e62a", "c1806fb26c4e1c8310aee777f9abd9975ccb2a81120580dfbe27fc7548ac75f3"]
	var migrate_fortify_price=current_default and saved_profile_hash=="02d38b0c9c3da01cddf4e36cdecc396a37f839eff341a51b35848f366386816a" \
		and saved_content_hash in ["9a10a0d3b88ab9f389832c9dd894957a9f4cdbb46ace52b6360fc38c22955f4e", "1e51357d43abe4d68940b5f445b7202a4292f9904cba11391332f4666fe8b5bc", \
			"ad2ae06684108d461dc7fb5f6cf2001cacf4ef4e9c9ad9d6ec958944921cc047", "dd5cbfc520ee7ec51799730c4c11ad020bc40a0b2e7b881262252e0990c967d4"]
	if not migrate_magnetic_stats and not migrate_fortify_price:
		if saved_profile_hash!=content.numeric_profile_hash and saved_profile_hash not in allowed_previous:return "NUMERIC_PROFILE_MISMATCH"
		if saved_content_hash!=content.content_hash and saved_content_hash not in content.pack.get("compatible_content_hashes",[]):
			if not compatible_catalogs.any(func(hash):return saved_content_hash==content.profile_content_hash(str(hash),saved_profile_hash)):return "CONTENT_VERSION_MISMATCH"
	if data.state.get("rules_version","")!=content.pack.rules_version and data.state.get("rules_version","") not in content.pack.get("compatible_rules_versions",[]):return "RULES_VERSION_MISMATCH"
	if data.state.get("players",[]).size()!=8: return "INVALID_SAVE"
	if data.state.has("round_start_cursor"):
		var cursor=data.state.round_start_cursor
		if not cursor is Dictionary or int(cursor.get("player",-1)) not in range(0,8) or int(cursor.get("stage",-1)) not in range(0,6):return "INVALID_START_CURSOR"
		if not StartRewards.valid_cursor(cursor):return "INVALID_START_REWARDS"
	var live_instances={}
	for player in data.state.players:
		var power_error=Powers.validate(self,player,data.state.get("enabled_tribes",[]))
		if power_error!="":return power_error
		for zone in ["hand","board","shop","pending_rewards"]:
			if not player.get(zone) is Array: return "INVALID_SAVE_ZONE"
			for card in player[zone]:
				if not card is Dictionary or not content.definitions.has(card.get("def_id","")): return "INVALID_SAVE_CARD"
				var iid=int(card.get("instance_id",-1))
				if iid<0 or live_instances.has(iid):return "DUPLICATE_SAVE_INSTANCE"
				live_instances[iid]=true
				if not card.get("modifiers") is Array or not card.get("extra_keywords") is Array: return "INVALID_SAVE_CARD_STATE"
				if not card.get("gifts",[]) is Array: return "INVALID_SAVE_GIFTS"
				for gift in card.get("gifts",[]):
					if not gift is Dictionary or int(gift.get("id",0))<1 or int(gift.get("id",0))>45 or int(gift.get("acquired_round",0))<1: return "INVALID_SAVE_GIFTS"
		if not player.get("sessions") is Dictionary: return "INVALID_SAVE_CHOICES"
		if not R16.TimewarpHolmes.valid_choices(self,player):return "INVALID_HOLMES_CHOICE"
		for session in player.sessions.values():
			if not session.get("options") is Array: return "INVALID_SAVE_CHOICES"
			for option in session.options:
				if not content.definitions.has(option.get("id","")): return "INVALID_SAVE_CHOICE_ID"
	data=data.duplicate(true)
	var spent_history={}
	for event in data.get("events",[]):
		if event.get("kind","")!="CoinsSpent":continue
		var owner=int(event.get("owner",-1))
		spent_history[owner]=int(spent_history.get(owner,0))+int(event.payload.get("amount",0))
	for player in data.state.players:
		if not player.has("buddy_game_gold_spent"):player["buddy_game_gold_spent"]=int(spent_history.get(int(player.id),0))
		if not player.has("ball_sold_count"):
			if player.has("ball_attack") or player.has("ball_health"):
				var history=data.get("events",[])
				if history.is_empty() or not history.any(func(event):return event.get("kind","")=="MatchStarted") or int(history[0].get("seq",0))!=1 or int(history[-1].get("seq",0))!=int(data.state.get("event_seq",-1)):return "LEGACY_BALL_HISTORY_UNAVAILABLE"
				var n=0;var previous=0
				for event in history:
					if int(event.get("seq",0))!=previous+1:return "LEGACY_BALL_HISTORY_UNAVAILABLE"
					previous=int(event.seq)
					if event.get("kind","")=="MinionSold" and int(event.get("owner",-1))==int(player.id) and content.get_def(str(event.payload.get("id",""))).get("base_id","") in ["BG31_816","BG31_818","BG36_181"]:n+=1
				player["ball_sold_count"]=n
			else:player["ball_sold_count"]=0
		player.erase("ball_attack");player.erase("ball_health")
		R16.restore_fighter_discounts(self,player)
	data=normalize_numbers(data)
	undo_history.clear()
	persistence_epoch+=1;persistence_cache={}
	state=data.state.duplicate(true); state.content_hash=content.content_hash;state.rules_version=content.pack.rules_version
	state.numeric_profile_hash=content.numeric_profile_hash
	var legal_stock=stock_minion_ids()
	if saved_content_hash!=content.content_hash:
		restore_merged_minion_stock(legal_stock)
		migrate_minion_references(state)
	for player in state.players:
		# Older saves deferred Hammer Hero's combat buff to the next recruit phase.
		player.erase("r16_shield_events")
		# Older saves did not retain the start-of-turn cap. Keep them loadable;
		# the next turn records the exact cap before any start effects or bonus coins.
		if not player.has("turn_start_coin_cap"):player["turn_start_coin_cap"]=mini(int(state.round)+2,10)+int(player.cap_bonus)
		if not player.has("current_coin_cap"):player["current_coin_cap"]=mini(int(state.round)+2,10)+int(player.cap_bonus)
		var legacy_powers=not player.has("power_slots")
		Powers.ensure(self,player)
		if legacy_powers:R132.changed(self,player)
		player["undead_health"]=int(player.get("undead_health",0))
		for zone in [player.hand,player.board,player.shop,player.pending_rewards]:
			for card in zone:
				if not is_same(zone,player.shop):Fish.leave_shop(card)
				Creation.repair_evolution(self,card)
				if card.has("discard_growth") and not card.has("abn_deity_growth"):card["abn_deity_growth"]=floori(float(card.discard_growth)/2.0)
				if card.has("mission") and saved_content_hash==content.content_hash:
					Kwnum.refresh_mission_reward(self,card)
				if card.get("triple_receipt",false) and not card.has("triple_reward_key"):card["triple_reward_key"]="legacy:"+str(card.instance_id)
				for gift in card_gifts(card):
					if int(gift.id)==2 and not gift.has("attack"):
						var acquired=int(gift.acquired_round);gift["attack"]=3 if acquired>=5 else 2;gift["health"]=4 if acquired>=5 else 3 if acquired==4 else 2
	
	for id in state.pool.keys():
		if id not in legal_stock:state.pool.erase(id)
	var debt=state.get("pool_retirement_debt",{})
	for id in debt.keys():
		if id not in legal_stock:debt.erase(id)
	for id in legal_stock:
		var tier=int(content.get_def(id).tier)
		if not state.pool.has(id):state.pool[id]=maxi(0,int(content.rules.pool_copies[tier-1])-owned_pool_copies(id)-int(debt.get(id,0)))
	
	
	var ambiguous=state.has("auto_chain") and (int(state.auto_chain.get("v",1))<3 or state.auto_chain.get("input_origin","")!="right_click")
	var held=state.get("confirmation",{})
	if held.get("resume",{}).get("kind","")=="auto_start" and held.resume.get("input_origin","")!="right_click":
		ambiguous=true
		held.resume={"kind":"legacy_play","play_args":held.resume.get("play_args",{"instance_id":held.target_instance})}
	if ambiguous:
		state.erase("auto_chain")
		for choice in state.players[0].choices:
			choice["auto_policy"]="manual";choice["input_origin"]="legacy_unknown"
		if held.get("resume",{}).get("command","")=="auto_sell":held.resume={"kind":"legacy_hold"}
	events=data.get("events",[]).duplicate(true)
	spell_history=[]
	for event in events:SpellHistory.append(self,event)
	receipts=data.get("receipts",{}).duplicate(true); command_log=data.get("command_log",[]).duplicate(true)
	R132.migrate_devour(self)
	for player in state.players:
		R136Slots.sync_vouchers(self,player);Timewarp.migrate_on_restore(player)
		if player.alive and not Timewarp.tavern_open(player):Timewarp.hand_flush(self,player)
	if state.phase=="recruit":
		for player in state.players:R132.retry_hero_gift(self,player)
	Pairing.migrate(self)
	settle_recruit_deaths()
	if state.phase=="recruit" and not state.has("confirmation"):
		for player in state.players:
			if player.alive:advance_discovery_queue(player)
	var checkpoint=state.get("round_start_autosave",{})
	if not checkpoint is Dictionary or int(checkpoint.get("round",-1))!=int(state.round) or checkpoint.get("status","") not in ["pending","saved","failed","legacy_complete","loaded_complete"]:
		state["round_start_autosave"]={"round":int(state.round),"status":"pending" if state.has("round_start_cursor") else "legacy_complete"}
	elif checkpoint.status=="pending" and round_start_settled():
		# A loaded, already-complete checkpoint must not rewrite the same round.
		checkpoint.status="loaded_complete"
	if migrate_magnetic_stats or saved_content_hash!=content.content_hash:
		reprint_stats_everywhere()
		for player in state.players:
			for choice in player.choices:
				for card in choice.get("options",[]):
					if card is Dictionary and card.has("owner") and content.get_def(card.get("def_id","")).get("kind","")=="minion":printed_stats(card)
	return ""
func migrate_minion_references(value) -> void:
	if value is Array:
		for item in value:migrate_minion_references(item)
	elif value is Dictionary:
		var old_id=str(value.get("def_id",""))
		if not old_id.is_empty():
			var id=content.canonical_minion_id(old_id)
			preserve_surprise_base(value,old_id)
			value["def_id"]=id
			if value.has("mission"):Kwnum.migrate_mission(self,value,old_id)
		for key in ["id","pool_base","attached_source_id","source_id"]:
			if value.get(key) is String:value[key]=content.canonical_minion_id(value[key])
		if value.has("stock_discovery_ids"):value.stock_discovery_ids=migrate_stock_ids(value.stock_discovery_ids)
		if value.get("waiting_stock_discovery") is Dictionary:
			value.waiting_stock_discovery.ids=migrate_stock_ids(value.waiting_stock_discovery.get("ids",[]))
		for nested in value.values():migrate_minion_references(nested)
func migrate_stock_ids(ids: Array) -> Array:
	var canonical_ids=[]
	for id in ids:
		var canonical=content.canonical_minion_id(str(id))
		if canonical not in canonical_ids:canonical_ids.append(canonical)
	return canonical_ids
func restore_merged_minion_stock(legal_stock: Array) -> void:
	for id in state.pool.keys():
		var canonical=content.canonical_minion_id(id)
		if canonical==id or canonical not in legal_stock:continue
		# Retire duplicate stock, preserving both live copies and actual retirements.
		var limit=int(content.rules.pool_copies[int(content.get_def(canonical).tier)-1])
		var debt=state.get("pool_retirement_debt",{})
		var owned=owned_pool_copies(canonical)
		var old_owned=owned_pool_copies(id)
		var retired=maxi(0,limit-int(state.pool.get(canonical,limit))-owned)
		retired+=maxi(0,limit-int(state.pool[id])-old_owned)
		retired+=int(debt.get(id,0))+int(debt.get(canonical,0))
		var remaining=limit-owned-old_owned-mini(limit,retired)
		state.pool[canonical]=maxi(0,remaining)
		if remaining<0:
			debt[canonical]=-remaining
			state["pool_retirement_debt"]=debt
		else:debt.erase(canonical)
func save_to(path: String) -> Error:
	# Validate the previous journal before appending to it or rotating its checkpoint.
	var previous=Persistence.read_checkpoint(path,false)
	var saved: Dictionary=previous.get("cache",{})
	var cached: Dictionary=persistence_cache.get(path,{})
	if not cached.is_empty() and (cached.path!=saved.get("path") or cached.offset!=saved.get("offset") or cached.chain!=saved.get("chain")):
		persistence_cache.erase(path)
	var prepared=Persistence.prepare(self,path)
	if prepared.error!=OK:return prepared.error
	var raw=var_to_bytes(prepared.body)
	var size_bytes=PackedByteArray();size_bytes.resize(8);size_bytes.encode_u64(0,raw.size())
	var body=size_bytes+raw.compress(FileAccess.COMPRESSION_ZSTD)
	var envelope="BG92SAVE\n".to_utf8_buffer()+Persistence.hash_bytes(body).hex_encode().to_utf8_buffer()+body
	var staged=Persistence.stage_checkpoint(path+".tmp",envelope)
	if staged!=OK:return staged
	if previous.error=="":
		var backup_tmp=path+".bak.tmp"
		var backup=Persistence.stage_checkpoint(backup_tmp,previous.bytes)
		if backup!=OK:return backup
		backup=DirAccess.rename_absolute(backup_tmp,path+".bak")
		if backup!=OK:return backup
	var committed=DirAccess.rename_absolute(path+".tmp",path)
	if committed==OK:persistence_cache[path]=prepared.cache
	return committed
func load_from(path: String) -> String:
	var from_backup=path.ends_with(".bak")
	var checkpoint=Persistence.read_checkpoint(path)
	if not from_backup and checkpoint.error!="" and FileAccess.file_exists(path+".bak"):
		var backup=Persistence.read_checkpoint(path+".bak")
		if backup.error=="" or checkpoint.error=="SAVE_NOT_FOUND":
			checkpoint=backup
			from_backup=true
	if checkpoint.error!="":return str(checkpoint.error)
	var error=restore(checkpoint.data)
	if error=="":
		loaded_from_backup=from_backup
		# Start a new history after backup recovery to preserve older checkpoints.
		if not from_backup and checkpoint.has("cache"):
			checkpoint.cache["epoch"]=persistence_epoch
			persistence_cache[path]=checkpoint.cache
	return error


static func normalize_numbers(value):
	if value is float and value==floor(value): return int(value)
	if value is Array:
		var result=[]
		for x in value: result.append(normalize_numbers(x))
		return result
	if value is Dictionary:
		var result={}
		for key in value: result[key]=normalize_numbers(value[key])
		return result
	return value

func trinket_effects(p: Dictionary,trigger_name: String,subject: Dictionary={},only: Dictionary={},start_mode: String="all") -> void:
	var items=[only] if not only.is_empty() else p.trinkets.duplicate()
	if trigger_name=="turn_end":
		var originals=items.duplicate()
		for unused in range(1,Triggers.times(self,p,"turn_end")): items.append_array(originals)
	for item in items:
		if trigger_name=="obtain":
			if item.get("r13_obtained",false):continue
			item["r13_obtained"]=true
		for raw in content.get_def(item.id).effects:
			var matches=raw.get("trigger","")==trigger_name or (raw.get("trigger","")=="obtain_and_start" and trigger_name in ["obtain","turn_start"])
			if not matches: continue
			if start_mode!="all" and StartRewards.item_effect(raw)!=(start_mode=="card_rewards"):continue
			
			if raw.get("handler","")=="buff" and subject.is_empty(): continue
			if raw.has("tribe") and trigger_name=="minion_played":
				if subject.is_empty() or (raw.tribe not in card_types(subject) and "全部种族" not in card_types(subject)): continue
			var e=raw.duplicate(true)
			if e.get("bound_tribe",false): e["tribe"]=item.bound_tribe
			effect(p,e,subject,item)
	if trigger_name=="obtain":Pirates.balance(self,p)
func gift_card_played(p: Dictionary,played: Dictionary={},listeners: Variant=null) -> void:
	Fish.played(self,p,played)
	Gifts.used(self,p,played,listeners)
	if str(content.get_def(played.def_id).get("kind",""))=="minion":Naga.hand_used(self,p,played)
	# A hand play has one receipt even when the spell repeats or pauses for confirmation.
	trinket_effects(p,"card_used",played)
func trigger_stats(p: Dictionary,card: Dictionary) -> Vector2i:
	return Gifts.derived(self,p,card)+Mechs.derived(content.get_def(card.def_id),p)
func count_trigger(p: Dictionary,kind: String,amount: int) -> void:
	var previous={}
	if not combat_context.is_empty():
		for card in Undead.board(self,p):
			if card.has("max_health") and int(card.health)>0:
				previous[int(card.instance_id)]=trigger_stats(p,card)
	p[kind+"_count"]=int(p.get(kind+"_count",0))+amount
	if kind=="battlecry":
		for unused in amount:Dragons.on_battlecry(self,p)
	if not combat_context.is_empty():
		for card in Undead.board(self,p):
			if not previous.has(int(card.instance_id)) or int(card.health)<=0:continue
			var delta=trigger_stats(p,card)-previous[int(card.instance_id)]
			if delta==Vector2i.ZERO:continue
			# Reborn and copied bodies compare the live stats to these baselines.
			card.derived_attack=int(card.get("derived_attack",card.attack))+delta.x
			card.derived_health=int(card.get("derived_health",card.max_health))+delta.y
			card.attack+=delta.x
			card.health+=delta.y
			card.max_health+=delta.y
			emit("CombatStatsChanged",int(p.id),{"instance_id":card.instance_id,"attack":delta.x,"health":delta.y})
	emit("TriggerCountChanged",int(p.id),{"trigger":kind,"amount":amount,"total":p[kind+"_count"]})
func automaton_summoned(p: Dictionary,c: Dictionary) -> void:
	var family=str(content.get_def(c.def_id).get("base_id",""))
	if family!="BG_TTN_401":return
	var summons=int(p.get("automaton_summons",0))
	var previously_counted=bool(c.get("automaton_counted",false)) and summons>0
	c["automaton_counted"]=true
	p["automaton_summons"]=summons+1
	if not combat_context.is_empty():
		for unit in Undead.board(self,p):
			var definition=content.get_def(unit.def_id)
			if definition.get("base_id","")!=family or int(unit.health)<=0:continue
			# A new body already has the prior count. A copied or revived body can
			# still carry the previous body's self-exclusion in its combat stats.
			if int(unit.instance_id)==int(c.instance_id) and not previously_counted:continue
			var multiplier=2 if definition.golden else 1
			var attack=3*multiplier;var health=2*multiplier
			unit.attack+=attack;unit.health+=health;unit.max_health+=health
			unit.derived_attack+=attack;unit.derived_health+=health
			R135.stat_gain(self,unit,attack,health)
			emit("CombatStatsChanged",int(p.id),{"instance_id":unit.instance_id,"attack":attack,"health":health})
	if not p.get("is_ghost",false):
		for card in p.board+p.hand+p.shop+p.pending_rewards:
			if content.get_def(card.def_id).get("base_id","")==family:printed_stats(card)
func card_types(card: Dictionary) -> Array:
	return ["全部种族"] if card.get("all_tribes",false) else card.get("type_override",content.get_def(card.def_id).get("card_types",[]))
func play_definition(card: Dictionary) -> Dictionary:
	var definition=Fish.learned_definition(self,card)
	definition=Creation.component_definition(self,card,definition)
	if definition.get("kind","")=="spell" and card.has("is_tavern_spell"):
		definition=definition.duplicate()
		definition["is_tavern_spell"]=bool(card.is_tavern_spell)
	return definition

func copy_tavern_spell(id: String,owner: int) -> Dictionary:
	var copy=make_card(id,owner)
	if Quilboar.is_blood_gem(id):copy["is_tavern_spell"]=true
	return copy
func attach_magnetic(p: Dictionary,target: Dictionary,card: Dictionary,echo: bool=false) -> void:
	var echo_card=card.duplicate(true)
	echo_card["magnetic_echo_stats"]=stats(card)
	var value=card.get("magnetic_echo_stats",stats(card))+Mechs.magnetic_bonus(self,p)
	buff(target,value.x,value.y)
	for k in keywords(card):
		if k!="MAGNETIC": add_keyword(target,k)
	if not target.has("attached_effects"): target["attached_effects"]=[]
	for e in Triggers.effects(self,card):
		if e.handler!="magnetic" and e.get("op","") not in ["multiply_magnetic_target","probius_gold"]:
			var inherited=e.duplicate(true); inherited["attached_source_instance"]=card.instance_id; inherited["attached_source_id"]=card.def_id
			target.attached_effects.append(inherited)
	if not target.has("attached_pool"): target["attached_pool"]=[]
	target.attached_pool.append({"id":card.pool_base,"copies":0 if echo else card.pool_copies,"source_instance":card.instance_id})
	if not echo:
		for attached in card.get("attached_pool",[]):
			target.attached_pool.append(attached.duplicate(true))
	for gift in card_gifts(card): target.gifts.append(gift.duplicate(true))
	R16.on_magnetic_attached(self,p)
	Mechs.multiply_attached_target(self,target,card)
	if not Buddies.specs(self,card,"probius_gold").is_empty():Buddies.make_golden(self,target)
	emit("MagneticAttached",int(p.id),{"instance_id":card.instance_id,"id":card.def_id,"target":target.instance_id,"attack":value.x,"health":value.y,"types":card_types(card)})
	Mechs.on_board_magnetized(self,p)
	Mechs.on_magnetic(self,p,target)
	if combat_context.is_empty() and state.phase=="recruit":
		p["mech_magnetized"]=int(p.get("mech_magnetized",0))+1
	if not echo:Mechs.volumizer_used(self,p,card)
	if not echo:Mechs.copy_for_beatboxers(self,p,target,echo_card)
static func card_gifts(card: Dictionary) -> Array:
	if card.has("gifts"): return card.gifts
	
	if int(card.get("gift_id",0))>0: return [{"id":int(card.gift_id),"acquired_round":int(card.get("gift_acquired_round",1))}]
	return []

func discovery_candidates(p: Dictionary,spec: Dictionary,source: Dictionary={}) -> Array:
	var options=generation_candidates(p,spec,source)
	if not spec.has("tier"): options=options.filter(func(id):return int(content.get_def(id).tier)<=int(p.tier))
	var d=content.get_def(str(source.get("def_id",source.get("id",""))))
	if d.get("kind","")=="minion":
		var family=str(d.get("base_id",d.get("id","")))
		options=options.filter(func(id):return str(content.get_def(id).get("base_id",id))!=family)
	return options
func requires_battlecry_target(d: Dictionary) -> bool:
	return d.get("effects",[]).any(func(e):return e.get("trigger","")=="battlecry" and e.get("target","") in ["minion","friendly_minion","friendly_undead"])
func d_has_ball(card: Dictionary) -> bool:
	return content.get_def(card.def_id).get("base_id","") in ["BG31_816","BG31_818","BG36_181"]
func battlecry_candidates(p: Dictionary,source: Dictionary,e: Dictionary) -> Array:
	var in_combat=not combat_context.is_empty()
	var mode=str(e.get("target",""))
	var candidates=Undead.board(self,p).duplicate()
	if mode=="minion":
		if in_combat:candidates.append_array(combat_context.boards[1-combat_context.players.find(p)])
		else:candidates.append_array(p.shop)
	if in_combat:candidates=candidates.filter(func(c):return int(c.health)>0)
	if e.get("op","")=="learned":
		var spell=content.get_def(source.get("learned_spell",""))
		if not in_combat:candidates=p.board+p.shop
		return candidates.filter(func(c):return Naga.valid_target(self,p,spell,c))
	if mode not in ["minion","friendly_minion","friendly_undead"]:return []
	candidates=candidates.filter(func(c):return int(c.instance_id)!=int(source.get("instance_id",-1)) and str(content.get_def(c.def_id).get("kind",""))=="minion")
	if e.has("tribe"):candidates=candidates.filter(func(c):return Undead.tribe(self,c,e.tribe))
	if e.get("op","")=="sanders":candidates=candidates.filter(func(c):return R13.gold_target(self,p,c))
	if e.get("op","")=="slinger":candidates=candidates.filter(func(c):return R13.gold_target(self,p,c,{"murloc_source":source.instance_id}))
	if e.get("handler","")==Buddies.HANDLER:
		if e.get("op","")=="zerick_transform":candidates=candidates.filter(func(c):return c in p.shop)
		if e.get("op","")=="deathrattle_gold":candidates=candidates.filter(func(c):return Buddies.can_make_golden(self,c) and Triggers.has_deathrattle(self,c))
		if e.get("op","")=="scout_gold":candidates=candidates.filter(func(c):return Buddies.can_make_golden(self,c) and content.get_def(c.def_id).get("buddy",false))
	if mode=="friendly_undead":candidates=candidates.filter(func(c):return Undead.valid_victim(self,p,c,source))
	return candidates
func validate_hand_play(p: Dictionary,args: Dictionary,placement_only: bool=false) -> String:
	var index=find_index(p.hand,int(args.get("instance_id",-1)))
	if index<0: return "CARD_NOT_IN_HAND"
	var card=p.hand[index]; var d=play_definition(card)
	if CardLock.locked(self,p,card):return "CARD_LOCKED"
	# No effects: nothing to target, nothing to validate (guards effects[0] below).
	if d.get("effects",[]).is_empty(): return ""
	var prize_error=R134.valid(self,p,d,find_target(p,int(args.get("target_id",-1))))
	if prize_error!="":return prize_error
	if d.id=="EBG_Spell_037" and R132.source_pool(self,p,"identity").is_empty():return "NO_LEGAL_CANDIDATE"
	if d.id=="BG28_512" and Quilboar.steal_targets(self,p).is_empty():return "NO_LEGAL_TARGET"
	if d.get("unplayable",false):return "CARD_UNPLAYABLE"
	if d.id in TimewarpSpells.WARBAND_SPELLS and TimewarpSpells.previous_warband(self,p).is_empty():return "NO_LEGAL_CANDIDATE"
	if d.id==Naga.MANUAL_TARGET_SPELL and int(p.id)!=0:return "TARGET_REQUIRED"
	if d.id=="BG28_830" and Pirates.touch_targets(self,p).is_empty():return "NO_TOUCH_TARGET"
	if d.kind=="spell" and not Demons.valid_target(self,p,d,find_target(p,int(args.get("target_id",-1)))):return "INVALID_SPELL_TARGET"
	if d.kind=="spell" and not Pirates.valid_target(self,p,d,find_target(p,int(args.get("target_id",-1)))):return "INVALID_SPELL_TARGET"
	if d.has("battlecruiser_upgrade") and not StarCraft.can_upgrade(self,p,d):return "NO_LEGAL_TARGET"
	if d.kind=="spell" and not Beasts.valid_target(self,p,d,find_target(p,int(args.get("target_id",-1)))):return "INVALID_SPELL_TARGET"
	if d.kind=="spell" and Quilboar.choice(d):return ""
	var victim=find_target(p,int(args.get("target_id",-1)))
	if d.kind=="minion":
		if d.effects.any(func(e):return e.handler=="magnetic") and not victim.is_empty():
			if not legal_magnetic_target(p,card,victim): return "MAGNETIC_TARGET_REQUIRED"
			return ""
		if p.board.size()>=capacity(p.board): return "BOARD_FULL"
		if placement_only: return ""
		for e in d.effects:
			if e.get("trigger","")!="battlecry": continue
			var mode=str(e.get("target",""))
			if mode in ["minion","friendly_minion","friendly_undead"]:
				var candidates=battlecry_candidates(p,card,e)
				if candidates.is_empty() and victim.is_empty() and int(args.get("target_id",-1))<0:continue
				if victim.is_empty() or not candidates.any(func(c):return int(c.instance_id)==int(victim.instance_id)):return "FRIENDLY_UNDEAD_REQUIRED" if mode=="friendly_undead" else "TARGET_REQUIRED"
	elif not d.effects.is_empty():
		var mode=str(d.effects[0].get("target","none"))
		if mode=="minion" and victim.is_empty(): return "TARGET_REQUIRED"
		if mode=="friendly_minion" and (victim.is_empty() or find_index(p.board,int(victim.instance_id))<0): return "BOARD_TARGET_REQUIRED"
		if mode=="friendly_undead" and not Undead.valid_victim(self,p,victim): return "FRIENDLY_UNDEAD_REQUIRED"
		if d.effects[0].get("op","")=="chef" and card_types(victim).is_empty():return "INVALID_SPELL_TARGET"
		if d.kind=="spell" and not Naga.valid_target(self,p,d,victim):return "INVALID_SPELL_TARGET"
	return ""
func legal_magnetic_target(p: Dictionary,source: Dictionary,target: Dictionary) -> bool:
	if find_index(p.board,int(target.instance_id))<0:return false
	return Undead.tribe(self,target,"机械") or (content.get_def(source.def_id).get("base_id","")=="BG_DEEP_015" and Undead.tribe(self,target,"亡灵"))
func preview_placement(pid: int,args: Dictionary) -> Dictionary:
	if pid<0 or pid>=state.players.size(): return {"accepted":false,"error_code":"INVALID_PLAYER"}
	var p=state.players[pid]
	var error="WRONG_PHASE" if state.phase!="recruit" or not p.alive else "MANDATORY_CHOICE" if not p.choices.is_empty() else validate_hand_play(p,args,true)
	return {"accepted":error.is_empty(),"error_code":error}
func generation_candidates(p: Dictionary,spec: Dictionary,source: Dictionary={}) -> Array:
	var options=[]
	var source_def=content.get_def(str(source.get("def_id",source.get("id",""))))
	var source_base=str(source_def.get("base_id",source_def.get("id","")))
	# Explicit reward pools can reach Tier 7 even without unlocking the Tavern.
	var pool=R13Items.seven_pool(self,bool(spec.get("golden",false))) if int(spec.get("tier",-1))==7 else stock_minion_ids() if int(p.tier)>=7 else content.pool("minion",state.enabled_tribes)
	for id in pool:
		var d=content.get_def(id)
		
		if not spec.has("tier") and int(d.tier)>int(p.tier): continue
		if source_def.get("kind","")=="minion" and str(d.get("base_id",id))==source_base: continue
		
		
		if spec.get("random_tier",false) and int(d.tier)>int(p.tier): continue
		if spec.get("exclude_source_base",false) and str(d.get("base_id",id))==source_base: continue
		if spec.get("max_tier","")=="player_tier" and int(d.tier)>int(p.tier): continue
		if spec.has("tribe") and spec.tribe not in d.card_types and "全部种族" not in d.card_types: continue
		if spec.has("global_tribe") and spec.global_tribe not in d.card_types and "全部种族" not in d.card_types: continue
		if spec.has("tier") and int(spec.tier)!=int(d.tier): continue
		if spec.get("deathrattle",false) and not d.effects.any(func(x):return x.get("trigger","")=="deathrattle"):continue
		if spec.get("battlecry",false) and not d.effects.any(func(x):return x.get("trigger","")=="battlecry"): continue
		options.append(id)
	return options

func activate_availability(pid: int,source_id: int,ability: String="native") -> Dictionary:
	if pid<0 or pid>=state.players.size(): return {"available":false,"targets":[],"reason":"INVALID_PLAYER"}
	var p=state.players[pid]; var index=find_index(p.board,source_id)
	if state.phase!="recruit" or not p.alive: return {"available":false,"targets":[],"reason":"WRONG_PHASE"}
	if not p.choices.is_empty(): return {"available":false,"targets":[],"reason":"MANDATORY_CHOICE"}
	if index<0: return {"available":false,"targets":[],"reason":"CARD_NOT_ON_BOARD"}
	var source=p.board[index]; var effects=content.get_def(source.def_id).effects.filter(func(e):return e.get("trigger","")=="activate")
	if ability not in ["native","gold"]:return {"available":false,"targets":[],"reason":"INVALID_ACTIVATE_ABILITY"}
	if ability=="gold" and source.gold_route!="恶魔":return {"available":false,"targets":[],"reason":"NO_GOLD_ROUTE"}
	if source.gold_route=="恶魔" and (ability=="gold" or effects.is_empty()):return Demons.activate_query(self,p,source,"gold")
	var abn_activate=content.get_def(source.def_id).effects.filter(func(e):return e.get("handler","")=="round_abn" and e.get("trigger","")=="activate")
	if not abn_activate.is_empty():
		if int(source.get("activated_round",0))==int(state.round):return {"available":false,"targets":[],"reason":"ALREADY_ACTIVATED"}
		if int(p.coins)<int(abn_activate[0].get("cost",0)):return {"available":false,"targets":[],"reason":"NOT_ENOUGH_COINS"}
		if str(abn_activate[0].get("op",""))=="activate_prizes":
			var legal=not R134.pool(self,p,int(abn_activate[0].tier)).is_empty()
			return {"available":legal,"targets":[-1] if legal else [],"reason":"" if legal else "NO_LEGAL_CANDIDATE"}
		if str(abn_activate[0].get("op",""))=="activate_discard_linked_spells":
			var legal=not Aberrations.willbreaker_pool(self,p).is_empty()
			return {"available":legal,"targets":[-1] if legal else [],"reason":"" if legal else "NO_LEGAL_CANDIDATE"}
		var op=str(abn_activate[0].get("op",""))
		if op=="activate_spell" and Aberrations.willbreaker_pool(self,p).is_empty():return {"available":false,"targets":[],"reason":"NO_LEGAL_CANDIDATE"}
		if op=="activate_aberrations" and Aberrations.aberration_pool(self,p).is_empty():return {"available":false,"targets":[],"reason":"NO_LEGAL_CANDIDATE"}
		if op=="activate_discard_all":return {"available":not p.hand.is_empty(),"targets":[-1] if not p.hand.is_empty() else [],"reason":"" if not p.hand.is_empty() else "HAND_EMPTY"}
		var targets=p.hand.filter(func(held):return not CardLock.locked(self,p,held)).map(func(held):return int(held.instance_id))
		return {"available":not targets.is_empty(),"targets":targets,"target_zone":"hand","target_prompt":"选择要弃掉的手牌","reason":"" if not targets.is_empty() else "HAND_EMPTY"}
	var beast_query=Beasts.activate_query(self,p,source)
	if not beast_query.is_empty():return beast_query
	var fish_query=Fish.activate_query(self,p,source)
	if not fish_query.is_empty():return fish_query
	var demon_query=Demons.activate_query(self,p,source,"native")
	if not demon_query.is_empty():return demon_query
	var r13_query=R13.activate_query(self,p,source)
	if not r13_query.is_empty():return r13_query
	var wallow=preload("res://domain/rules/timewarp_minion_effects.gd").wallow_query(self,p,source)
	if not wallow.is_empty():return wallow
	var round16_query=preload("res://domain/rules/round16_effects.gd").activate_query(self,p,source)
	if not round16_query.is_empty():return round16_query
	var graverobber=TimewarpMinions.graverobber_query(self,p,source)
	if not graverobber.is_empty():return graverobber
	if effects.is_empty(): return {"available":false,"targets":[],"reason":"NO_ACTIVATE_EFFECT"}
	if int(source.get("activated_round",0))==int(state.round): return {"available":false,"targets":[],"reason":"ALREADY_ACTIVATED"}
	if int(p.coins)<int(effects[0].cost): return {"available":false,"targets":[],"reason":"NOT_ENOUGH_COINS"}
	if effects[0].get("handler","")=="round9":
		var legal=effects[0].get("op","")!="discover_spell" or not Naga.spell_pool(self,p).is_empty()
		if effects[0].get("op","")=="discover_gold_tier":legal=not Pirates.gold_pool(self,p,{"tier":int(effects[0].tier)},source).is_empty()
		return {"available":legal,"targets":[-1] if legal else [],"reason":"" if legal else "NO_LEGAL_CANDIDATE"}
	if effects[0].get("handler","")=="round7" and effects[0].get("op","")=="conjurer":
		var legal=not Naga.conjurer_pool(self,p,source).is_empty()
		return {"available":legal,"targets":[-1] if legal else [],"reason":"" if legal else "NO_LEGAL_CANDIDATE"}
	if effects[0].get("handler","")=="round6":
		var legal=[]
		if effects[0].get("target","none") in ["other_friendly","other_minion"]:
			var candidates=p.board+(p.shop if effects[0].target=="other_minion" or effects[0].get("op","")=="activate_set" else [])
			for victim in candidates:
				if int(victim.instance_id)!=source_id and content.get_def(str(victim.get("def_id",""))).get("kind","")=="minion": legal.append(int(victim.instance_id))
		else: legal=[-1]
		if effects[0].get("op","") in ["activate_steal","multiply_tavern_minions"] and not p.shop.any(func(c):return content.get_def(str(c.get("def_id",""))).get("kind","")=="minion"): legal=[]
		return {"available":not legal.is_empty(),"targets":legal,"reason":"" if not legal.is_empty() else "NO_LEGAL_TARGET"}
	var targets=[]
	for victim in p.board:
		if Undead.valid_different_victim(self,p,victim,source): targets.append(int(victim.instance_id))
	return {"available":not targets.is_empty(),"targets":targets,"reason":"" if not targets.is_empty() else "NO_LEGAL_TARGET"}
func choice_target_error(p: Dictionary,args: Dictionary) -> String:
	if state.phase!="recruit" or not p.alive:return "WRONG_PHASE"
	if p.choices.is_empty():return "NO_CHOICE"
	var session=p.choices[0]
	if session.kind=="r132_target":return R132.target_error(self,p,session,int(args.get("target_id",-1)),args)
	if session.kind!="choose_target" or not session.get("round8",false):return "CHOICE_TARGET_NOT_PENDING"
	var target=find_target(p,int(args.get("target_id",-1)))
	return "INVALID_SPELL_TARGET" if target.is_empty() or Quilboar.need_target(self,p,session,target) else ""
func shop_move_error(p: Dictionary,args: Dictionary) -> String:
	if state.phase!="recruit" or not p.alive:return "WRONG_PHASE"
	if not p.choices.is_empty():return "MANDATORY_CHOICE"
	var minions=p.shop.filter(func(c):return str(content.get_def(c.def_id).get("kind",""))=="minion")
	if find_index(minions,int(args.get("instance_id",-1)))<0:return "SHOP_MINION_REQUIRED"
	if int(args.get("index",-1))<0 or int(args.index)>=minions.size():return "INVALID_SHOP_POSITION"
	return ""
func preview_action(pid: int,kind: String,payload: Dictionary={}) -> Dictionary:
	if kind=="shop_move":
		if pid<0 or pid>=state.players.size():return {"accepted":false,"error_code":"INVALID_PLAYER"}
		var error=shop_move_error(state.players[pid],payload);return {"accepted":error=="","error_code":error}
	if kind in ["refresh","buy"]:
		if pid<0 or pid>=state.players.size():return {"accepted":false,"error_code":"INVALID_PLAYER"}
		var p=state.players[pid];var selected={}
		if kind=="buy":
			var i=find_index(p.shop,int(payload.get("instance_id",-1)))
			if i>=0:selected=p.shop[i]
		var facts=Payment.refresh(self,p) if kind=="refresh" else Payment.buy(self,p,selected)
		return {"accepted":facts.available,"error_code":facts.reason}
	if kind=="choose_target":
		if pid<0 or pid>=state.players.size():return {"accepted":false,"error_code":"INVALID_PLAYER"}
		var error=choice_target_error(state.players[pid],payload)
		return {"accepted":error=="","error_code":error}
	if kind=="activate":
		var availability=activate_availability(pid,int(payload.get("instance_id",-1)),str(payload.get("ability","native")))
		var error=str(availability.reason)
		if availability.available and int(payload.get("target_id",-1)) not in availability.targets: error="DIFFERENT_FAMILY_REQUIRED"
		return {"accepted":error.is_empty(),"error_code":error}
	
	if kind=="play":
		if pid<0 or pid>=state.players.size(): return {"accepted":false,"error_code":"INVALID_PLAYER"}
		var p=state.players[pid]
		var play_error="WRONG_PHASE" if state.phase!="recruit" or not p.alive else "MANDATORY_CHOICE" if not p.choices.is_empty() else validate_hand_play(p,payload)
		if play_error.is_empty() and p.board.any(func(c):return c.get("gold_route","")=="野兽"):
			var sim=get_script().new(content);sim.undo_tracking_enabled=false;sim.state=action_state()
			return sim.act(pid,kind,payload)
		return {"accepted":play_error.is_empty(),"error_code":play_error}
	
	var simulation=get_script().new(content)
	simulation.undo_tracking_enabled=false
	simulation.state=action_state()
	simulation.spell_history=spell_history.duplicate()
	return simulation.act(pid,kind,payload)
