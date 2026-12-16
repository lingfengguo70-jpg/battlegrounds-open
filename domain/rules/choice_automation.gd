extends RefCounted
const EFFECT_KINDS=["triple","undead","reef_explorer","tavern_spell","fish","demon_damage","tagged_minion","chameleon_discovery","seedling","medivh","round8_discovery","pirate_spell","telescope","hooktusk","sylvanas","choose_one","gold_route","quilboar_gold","r13_seven","r13_gift","r13_globe","r13_factory","r13_hearth","r13_transform","r13_replace","r132_power","r132_element","r132_conviction","r132_start","r132_copy","r132_cookie","r132_naga","r132_elise","r132_galakrond","r132_barov","r132_holmes_hp"]
static func enqueue(engine,p: Dictionary,choice: Dictionary,previous: Dictionary={}) -> void:
	engine.state["selection_seq"]=int(engine.state.get("selection_seq",0))+1
	choice["root_action_id"]=engine.state.get("active_root",engine.cause)
	choice["session_id"]="selection:%d:%d" % [int(p.id),int(engine.state.selection_seq)]
	choice["revision"]=0
	refresh(choice)
	var chain=engine.state.get("auto_chain",{})
	var owned=int(p.id)==0 and chain.get("input_origin","")=="right_click" and chain.get("root_action_id","")==choice.root_action_id
	choice["input_origin"]="right_click" if owned else "manual"
	choice["auto_policy"]="random_legal_effect_option" if owned else "manual"
	var automatic=engine.state.get("automatic_spell_source",{})
	if int(automatic.get("player_id",-1))==int(p.id):
		choice["automatic_source"]=automatic.duplicate(true)
		choice["input_origin"]=automatic.get("input_origin","yogg_automatic");choice["auto_policy"]="random_legal_effect_option"
	if not previous.is_empty():
		for key in ["root_action_id","input_origin","auto_policy"]:choice[key]=previous[key]
		choice.erase("automatic_source")
		if previous.has("automatic_source"):choice["automatic_source"]=previous.automatic_source.duplicate(true)
	var pending=choice.has("battle_round") and engine.state.phase=="combat"
	if pending:p.post_battle_rewards.append(choice)
	elif not previous.is_empty():p.choices.push_front(choice)
	else:p.choices.append(choice)
	var payload={"kind":choice.kind,"session_id":choice.session_id,"root_action_id":choice.root_action_id,"semantics":choice.selection_semantics}
	if pending:payload["post_battle"]=true
	engine.emit("SelectionEnqueued",int(p.id),payload)
static func refresh(choice: Dictionary) -> void:
	choice["selection_semantics"]="entity_target" if choice.kind in ["choose_target","round13_gold_target","r132_target"] else "effect_option" if choice.kind in EFFECT_KINDS else "unknown"
	if choice.kind=="quest_offer":choice.selection_semantics="quest_offer";choice.auto_policy="manual"
	if choice.kind in ["r136_teach","r136_locket","timewarped_amalgam","timewarp_minion","timewarp_evolution","timewarp_reward","timewarp_last_game","timewarp_teach_spell","timewarp_activate_discovery","timewarp_nellie_crew","timewarp_holmes","creation_first","creation_second","timewarp_zerus","s15_zerg_morph","s15_fixed_zerg","buddy_friend","buddy_dice","buddy_etc","buddy_clockwork","buddy_scout_gold","buddy_phyresz"]:choice.selection_semantics="effect_option"
	if choice.kind.begins_with("r134_"):choice.selection_semantics="effect_option"
	if choice.kind in ["r133_route","r133_secret","r133_ticket_discovery","r133_flight_discovery"]:choice.selection_semantics="effect_option"
static func reserved_cards(choice: Dictionary) -> Array:
	# Target and warband previews can carry another zone's stock metadata.
	if choice.get("kind","") in ["choose_target","round13_gold_target","r132_target","buddy_scout_gold","r136_locket"]:return []
	return choice.get("options",[]).filter(func(card):
		return card is Dictionary and (int(card.get("pool_copies",0))>0 or card.get("attached_pool",[]).any(func(part):return int(part.copies)>0)))
static func paid_identity(engine,p: Dictionary,session: Dictionary) -> void:
	engine.state["selection_seq"]=int(engine.state.get("selection_seq",0))+1
	session["session_id"]="paid:%d:%d" % [int(p.id),int(engine.state.selection_seq)]
	session["root_action_id"]=engine.state.get("active_root",engine.cause)
	session["selection_semantics"]="paid_offer";session["auto_policy"]="manual"
static func eligible(engine,p: Dictionary,choice: Dictionary) -> Array:
	var result=[]
	for i in choice.options.size():
		if choice.kind in ["r133_route","r133_secret"] and engine.R133.option_error(engine,p,choice,i)!="":continue
		if choice.kind=="r132_power":
			if choice.options[i].def_id not in engine.R132.source_pool(engine,p,str(choice.source)):continue
		elif choice.kind=="r132_target":
			if engine.R132.target_error(engine,p,choice,int(choice.options[i].instance_id))!="":continue
		elif choice.get("round8",false) and choice.kind=="choose_one":
			var selected=choice.duplicate(true);selected["selected_indices"]=range(choice.options.size()) if choice.get("double",false) else [i]
			if engine.Quilboar.need_target(engine,p,selected,engine.find_target(p,int(choice.get("target_instance",-1)))) and (p.board+p.shop).all(func(c):return engine.Quilboar.need_target(engine,p,selected,c)):continue
		elif choice.kind=="choose_one":
			var branch=engine.content.get_def(choice.options[i].def_id)
			if engine.Quilboar.requires_target(branch) and not engine.Naga.valid_target(engine,p,branch,engine.find_target(p,int(choice.get("target_instance",-1)))):continue
		elif choice.kind in ["gold_route","quilboar_gold"]:
			if engine.find_target(p,int(choice.source_instance)).is_empty():continue
		elif choice.kind=="r13_replace":
			var source=engine.R13Items.item(engine,p,int(choice.source_instance))
			if source.is_empty() or not engine.R136Slots.owner_valid(engine,p,source.get("power_owner",{})):continue
			var item=engine.content.get_def(choice.options[i].def_id)
			if not engine.Selection.Offering.selectable(engine,p,item,choice.get("offered_size","lesser")):continue
		elif choice.kind=="r13_transform":
			if engine.find_target(p,int(choice.target_instance)).is_empty():continue
		elif choice.kind=="round13_gold_target":
			var c=engine.find_target(p,int(choice.options[i].instance_id))
			if c.is_empty() or not engine.R13.gold_target(engine,p,c,choice):continue
		elif choice.kind==engine.Buddies.SCOUT_CHOICE:
			if engine.Buddies.scout_targets(engine,p,[choice.options[i]]).is_empty():continue
		result.append(i)
	return result
static func step(engine,kind: String,args: Dictionary,pid: int=0) -> String:
	
	# apply_command appends immutable log entries. A rollback needs their cursors,
	# not deep copies of the entire match history for each choice and auto-sale.
	var before=engine.action_state();var event_count=engine.events.size();var command_count=engine.command_log.size()
	var history=engine.spell_history.duplicate();var receipts=engine.receipts.duplicate()
	var context=[engine.effect_target,engine.effect_source,engine.current_spell,engine.committing_choice,engine.resolution_phase,engine.cast_destroy_succeeded]
	var error=engine.apply_command(engine.state.players[pid],kind,args)
	if error!="":
		engine.state=before;engine.events.resize(event_count);engine.spell_history=history;engine.receipts=receipts;engine.command_log.resize(command_count)
		engine.effect_target=context[0];engine.effect_source=context[1];engine.current_spell=context[2];engine.committing_choice=context[3];engine.resolution_phase=context[4];engine.cast_destroy_succeeded=context[5]
	return error
