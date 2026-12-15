extends RefCounted

const RNG = preload("res://domain/rules/deterministic_rng.gd")
const ID = "KW_TW_TIMEWARPED_ZERUS"
const CHOICE = "timewarp_zerus"
const SHIFTED_ROUND = "timewarp_zerus_round"

static func can_shift(engine, card: Dictionary) -> bool:
	if int(card.get(SHIFTED_ROUND, -1)) == int(engine.state.round):
		return false
	return card.has(SHIFTED_ROUND) or engine.content.get_def(card.def_id).effects.any(func(effect):
		return effect.get("handler", "") == CHOICE)

static func candidates(engine, golden: bool) -> Array:
	var stock: Array = engine.Timewarp.stock_minions(engine, "minor")
	var enabled: Array = engine.state.enabled_tribes
	var eligible := []
	for row in engine.Timewarp.roster_rows("minor", "minion"):
		var id: String = engine.Timewarp.row_id(row)
		if id == ID or id not in stock:
			continue
		# A generated choice uses lobby availability, without the tavern display gates.
		var offer_types: Array = row.get("offer_types", [])
		if not offer_types.is_empty() and not engine.content.intersects(offer_types, enabled):
			continue
		if golden:
			id = str(engine.content.get_def(id).get("golden_id", ""))
			var definition: Dictionary = engine.content.get_def(id)
			if not definition.get("golden", false) or not engine.Timewarp.supported_definition(engine, definition):
				continue
		eligible.append(id)
	eligible.sort()
	return eligible

static func recruit_entered(engine, p: Dictionary, card: Dictionary) -> void:
	if not can_shift(engine, card) or engine.resolution_phase == "turn_end" or engine.Timewarp.tavern_open(p):
		return
	var pool := candidates(engine, bool(engine.content.get_def(card.def_id).golden))
	if pool.size() < 2:
		return
	card[SHIFTED_ROUND] = int(engine.state.round)
	var options := []
	for unused in 2:
		var id: String = pool.pop_at(RNG.next(engine.state.streams, "choice", pool.size()))
		options.append(engine.make_card(id, int(p.id)))
	engine.enqueue_choice(p, {"kind": CHOICE, "tier": 3, "options": options,
		"source_instance": int(card.instance_id), "source_form": str(card.def_id), "shift_round": int(engine.state.round)})
	engine.emit("ChoiceOpened", int(p.id), {"kind": CHOICE, "source_instance": int(card.instance_id)})

static func on_turn_start(engine, p: Dictionary) -> void:
	for card in p.board:
		recruit_entered(engine, p, card)

static func source(engine, p: Dictionary, choice: Dictionary) -> Dictionary:
	var index: int = engine.find_index(p.board, int(choice.source_instance))
	if index < 0:
		return {}
	var card: Dictionary = p.board[index]
	if card.def_id != choice.source_form or int(card.get(SHIFTED_ROUND, -1)) != int(choice.shift_round):
		return {}
	return card

static func resolve(engine, p: Dictionary, choice: Dictionary, index: int) -> String:
	var card := source(engine, p, choice)
	p.choices.pop_front()
	if card.is_empty():
		return ""
	var attributes: Vector2i = engine.stats(card)
	var form: Dictionary = engine.prospective_card(str(choice.options[index].def_id), int(p.id))
	form.instance_id = card.instance_id
	form[SHIFTED_ROUND] = card[SHIFTED_ROUND]
	if card.has("acquisition_source"):
		form["acquisition_source"] = card.acquisition_source
	engine.return_pool(card)
	card.clear()
	card.merge(form)
	# Store the difference to the new form so ordinary triples inherit the preserved stats.
	var adjustment: Vector2i = attributes - engine.stats(card)
	if adjustment != Vector2i.ZERO:
		card.modifiers.append({"attack": adjustment.x, "health": adjustment.y, "duration": "permanent", "source": ID})
	engine.Kwnum.assign_from_definition(engine, p, card)
	engine.printed_stats(card)
	engine.emit("CardTransformed", int(p.id), {"instance_id": card.instance_id, "id": card.def_id, "source": ID})
	engine.emit("ChoiceResolved", int(p.id), {"kind": CHOICE, "id": card.def_id})
	engine.Naga.recruit_entered(engine, p, card)
	engine.check_triples(p)
	return ""

static func inherit_triple(merged: Dictionary, material: Dictionary) -> void:
	if material.has(SHIFTED_ROUND):
		merged[SHIFTED_ROUND] = maxi(int(merged.get(SHIFTED_ROUND, -1)), int(material[SHIFTED_ROUND]))
