extends RefCounted
"""Temporary hand overflow for the Timewarped Tavern.

While the tavern is open the regular hand is inactive but cards won in the
tavern still land in hand so the player can see and play them. The hand may
therefore exceed its normal size for the duration of the visit. Leaving the
tavern resolves any overflow: every card above the normal limit queues into
pending rewards (never burns), whichever path delivered it.
"""

# Push a freshly created card into the hand without the ordinary limit check.
static func push(engine,p: Dictionary,card: Dictionary) -> void:
	card["timewarp_hand"]=true
	p.hand.append(card)
	engine.emit("HandEntered",int(p.id),{"instance_id":card.instance_id,"id":card.def_id,"timewarp":true})
	engine.emit("CardGranted",int(p.id),{"id":card.def_id,"instance_id":card.instance_id,"origin":{"origin_kind":"timewarp","producer_id":"","producer_instance":-1,"root_action_id":engine.cause},"presentation":{}})

# Bring the hand back to its normal limit. Idempotent; safe to call repeatedly.
# Every card beyond the limit is overflow, so nothing is burned mid-visit.
static func flush(engine,p: Dictionary) -> void:
	var limit=int(engine.content.rules.hand_limit)
	while p.hand.size()>limit:
		var c=p.hand.pop_at(limit)
		c["timewarp_hand"]=true
		c["timewarp_queued"]=true
		p.pending_rewards.append(c)
		var origin=c.get("acquisition_source",{"origin_kind":"timewarp","producer_id":"","producer_instance":-1,"root_action_id":engine.cause})
		engine.emit("RewardQueued",int(p.id),{"id":c.def_id,"instance_id":c.instance_id,"origin":origin})
