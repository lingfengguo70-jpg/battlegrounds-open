extends RefCounted

const EMPTY_BOARD = "BG37_Giant_910t"
const COIN_POUCH = "BG37_Giant_910t2"
const GUESS = "timewarp_holmes"

static func previous_board(engine, player: Dictionary) -> Variant:
	if player.has("buddy_last_warband"):
		return player.buddy_last_warband
	if player.has("last_combat_minion_ids"):
		return player.last_combat_minion_ids.map(func(id): return {"def_id":str(id)})
	var history = engine.Pairing.recent(engine, int(player.id))
	if history.is_empty():
		return null
	var last: Dictionary = history[-1]
	# Older saves can prove an empty entry board from the same battle's summary.
	var summary: Dictionary = player.get("public_combat_summary", {})
	if summary.get("sample", "") == "combat_start" and summary.get("round", -1) == last.get("round", 0) and summary.get("board_count", -1) == 0:
		return []
	# A nonempty entry board must still be present in the other seat's record.
	if last.get("ghost", false):
		return null
	var prior_id = int(last.get("opponent", -1))
	if prior_id < 0 or prior_id >= engine.state.players.size():
		return null
	var previous_rival: Dictionary = engine.state.players[prior_id]
	var rival_history = engine.Pairing.recent(engine, int(previous_rival.id))
	if rival_history.is_empty() or int(rival_history[-1].round) != int(last.round) or int(rival_history[-1].opponent) != int(player.id) or rival_history[-1].get("ghost", false):
		return null
	if not previous_rival.has("previous_recruit_board"):
		return null
	return previous_rival.previous_recruit_board

static func opponent(engine, p: Dictionary) -> Dictionary:
	var id = int(p.get("next_opponent", -1))
	if id >= 0 and id < engine.state.players.size() and engine.state.players[id].alive:
		return engine.state.players[id]
	return p.get("next_opponent_ghost", {})

static func available(engine, p: Dictionary) -> bool:
	var rival = opponent(engine, p)
	if rival.is_empty():return false
	var previous=previous_board(engine,rival)
	return previous is Array and (previous.is_empty() or previous.any(func(card):return card.def_id!=engine.Creation.ID or card.has("creation_parts")))

static func question(engine, p: Dictionary) -> Dictionary:
	var rival = opponent(engine, p)
	if rival.is_empty():
		return {}
	var previous = previous_board(engine, rival)
	if not previous is Array:
		return {}
	var warband: Array = previous.filter(func(card): return card.def_id != engine.Creation.ID or card.has("creation_parts"))
	if warband.is_empty() and not previous.is_empty():
		return {}
	var correct = {"def_id":EMPTY_BOARD}
	if not warband.is_empty():
		correct = warband[engine.RNG.next(engine.state.streams, "choice", warband.size())]
	var seen = previous.map(func(card): return engine.R13Items.original_id(engine, card))
	# Public replays show golden and Timewarped decoys, but their sampling pool is hidden.
	var decoys: Array = []
	for seat in engine.state.players:
		if int(seat.id) == int(rival.id) or int(seat.id) == int(p.id) or not seat.alive:
			continue
		var last_board = previous_board(engine, seat)
		if last_board is Array:
			decoys.append_array(last_board)
	decoys = decoys.filter(func(card): return engine.R13Items.original_id(engine, card) not in seen and (card.def_id != engine.Creation.ID or card.has("creation_parts")))
	if decoys.is_empty():
		decoys = engine.content.pool("minion", engine.state.enabled_tribes).filter(func(id): return engine.R13Items.original_id(engine, {"def_id": id}) not in seen).map(func(id): return {"def_id":id})
	if decoys.is_empty():
		return {}
	var decoy = decoys[engine.RNG.next(engine.state.streams, "choice", decoys.size())]
	var snapshots = engine.RNG.shuffle([correct, decoy], engine.state.streams, "choice")
	var options = snapshots.map(func(card): return engine.Creation.fresh(engine, card, int(p.id)))
	return {"options": options, "correct_index": snapshots.find(correct)}

static func open(engine, p: Dictionary, source: Dictionary, amount: int) -> String:
	var choice = question(engine, p)
	if choice.is_empty():
		return "NO_LEGAL_CANDIDATE"
	var origin = engine.Acquisition.context(engine, source)
	choice.merge({"kind": GUESS, "amount": amount, "source_instance": source.instance_id, "acquisition_source": origin})
	engine.enqueue_choice(p, choice)
	return ""

static func resolve(engine, p: Dictionary, choice: Dictionary, index: int) -> String:
	p.choices.pop_front()
	var correct_card: Dictionary = choice.options[int(choice.correct_index)]
	var correct = index == int(choice.correct_index)
	if correct:
		if correct_card.def_id == engine.Creation.ID and not correct_card.has("creation_parts"):
			var previous = previous_board(engine, opponent(engine,p))
			if previous is Array:
				for card in previous:
					if card.def_id==engine.Creation.ID and card.has("creation_parts"):
						correct_card=card
						break
		if correct_card.def_id != engine.Creation.ID or correct_card.has("creation_parts"):
			for unused in int(choice.amount):
				var reward=engine.make_card(COIN_POUCH,int(p.id)) if correct_card.def_id==EMPTY_BOARD else engine.R132.original(engine,p,correct_card)
				engine.receive_card(p,reward,choice.acquisition_source)
	engine.emit("HolmesGuessResolved", int(p.id), {"correct": correct, "answer_id": correct_card.def_id, "source_instance": choice.source_instance})
	return ""

static func valid_choices(engine, p: Dictionary) -> bool:
	for choice in p.get("choices", []):
		if choice.get("kind", "") != GUESS:
			continue
		var options = choice.get("options", [])
		if not options is Array or options.size() != 2 or choice.get("correct_index", -1) not in [0, 1] or choice.get("amount", 0) not in [1, 2]:
			return false
		if not choice.get("acquisition_source") is Dictionary or not choice.has("source_instance"):
			return false
		for option in options:
			if not option is Dictionary or engine.content.get_def(str(option.get("def_id", ""))).get("kind", "") != "minion":
				return false
	return true
