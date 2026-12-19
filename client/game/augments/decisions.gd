extends RefCounted

const Cards = preload("res://game/augments.gd")
const Effects = preload("res://game/augments/effects.gd")
const Edits = preload("res://game/augments/edits.gd")

# Data for a single observer, kept out of the replay stream. Never attach
# another player's preview or a list of all dangerous faces to a probe.
static func view(g, seat: int) -> Dictionary:
	if g.actor()!=seat:
		return {}
	match g.phase:
		g.Phase.REFORGE:
			return {"reforge_limit":g.reforge_limit(),"effect_card":g.effect_card}
		g.Phase.SUIT:
			var pick := Cards.trait_for(g.effect_card,"pick")
			return {"suits":range(34,38) if pick.get("mode")=="season" else Effects.allowed_suits(g,seat),"effect_card":g.effect_card}
		g.Phase.PLEDGE:
			return {"pledge":true,"effect_card":g.effect_card,"hand":g.hands[seat].duplicate(),"wildcard":g.wildcard}
		g.Phase.PREPARE:
			return {"prepare":Edits.context(g,seat,g.effect_card,true)}
		g.Phase.SUPPLEMENT:
			var card: int = g.ability(seat,"choose_tail")
			var count: int = Cards.trait_for(card,"choose_tail").count
			return {"tail":g.wall.slice(0,count),"effect_card":card}
		g.Phase.DISCARD:
			if g.listening(seat):
				return {"withdraw":true} if can_withdraw(g,seat) else {}
			var result := {}
			var technique: Dictionary = g.Technique.context(g,seat)
			if not technique.is_empty():
				result.technique = technique
			for card in g.cards_for(seat):
				var notice := Effects.claim_notice(g,seat,card)
				if not notice.is_empty() and (not result.has("claim_notice") or Cards.has(card,"self_draw_only")):
					result.claim_notice = notice
				if Cards.has(card,"collect_lines"):
					var e := Cards.trait_for(card,"collect_lines")
					if not result.has("collections"):
						result.collections = []
					result.collections.append({"card":card,"marks":Effects.used_targets(g.powers[seat],card,e),
						"bonus":Effects.bonus_for(g.powers[seat],card)})
				if Cards.item_kind(card)=="choice":
					var edit := Edits.context(g,seat,card)
					if not edit.is_empty():
						if not result.has("edits"):
							result.edits = {}
						result.edits[str(card)] = edit
			if g.has_ability(seat,"risk") or g.has_ability(seat,"inspect"):
				result.risk = risk(g,seat)
			return result
	return {}

static func can_withdraw(g, seat: int) -> bool:
	if g.turn!=seat or g.phase!=g.Phase.DISCARD or not g.listening(seat) or g.pass_locked(seat) or g.drawn<0:
		return false
	var card: int = g.ability(seat,"withdraw_listen")
	if not card:
		return false
	var e := Cards.trait_for(card,"withdraw_listen")
	return Effects.spent(g.powers[seat],card,e)<e.limit

static func playable(g, seat: int) -> Array:
	var tiles: Array = g.hands[seat].duplicate()
	if not g.meld_discard:
		for face in g.powers[seat].locked_tiles:
			tiles.erase(face)
	return tiles

static func risk(g, seat: int) -> Dictionary:
	var card: int = g.ability(seat,"risk")
	var paid: int = g.ability(seat,"inspect")
	if (not card and not paid) or g.turn!=seat or g.phase!=g.Phase.DISCARD or g.listening(seat):
		return {}
	var e := Cards.trait_for(card,"risk")
	var p: Dictionary = g.powers[seat]
	var result := {"card":card,"warning":false,"checked":[],"danger":[],"remaining":0,"guard":0,
		"inspect":paid,"charges":0,"inspected":p.inspected.duplicate()}
	var legal := playable(g,seat)
	if paid:
		result.charges = Effects.counter(p,paid,Cards.trait_for(paid,"inspect").name)
	if e.get("mode")=="probe":
		result.checked = p.probes.duplicate()
		result.remaining = e.count-p.probes.size()
	if e.get("mode")=="reveal":
		result.guard = e.get("limit",0)-Effects.spent(p,card,e)
		var reserved: int = g.Technique.protected_face(g,seat)
		if reserved>=0:
			result.protected_face = reserved
			if legal.count(reserved)>legal.size()-(1 if g.double_draws.is_empty() else 2):
				result.guard = 0
	for face in p.inspected:
		if face not in result.checked: result.checked.append(face)
	var seen := {}
	for tile in legal:
		if seen.has(tile) or (not card and not result.checked.has(tile)):
			continue
		seen[tile] = true
		if Effects.dangerous(g,seat,tile):
			result.warning = true
			if e.get("mode")=="reveal" or result.checked.has(tile):
				result.danger.append(tile)
	return result

static func _probe(g, seat: int, face: int, requested: int) -> bool:
	var card: int = g.ability(seat,"risk")
	var paid: int = g.ability(seat,"inspect")
	var p: Dictionary = g.powers[seat]
	if not playable(g,seat).has(face):
		return false
	if paid and (requested==paid or (not card and requested==-1)):
		var name: String = Cards.trait_for(paid,"inspect").name
		if p.inspected.has(face) or Effects.counter(p,paid,name)<1: return false
		Effects.consume(p,paid,{"cost":{name:1}})
		p.inspected.append(face)
		return true
	var e := Cards.trait_for(card,"risk")
	if requested not in [-1,card] or e.get("mode")!="probe" or p.probes.size()>=e.count or p.probes.has(face):
		return false
	p.probes.append(face)
	return true

# The protected face is always the first discarded copy. For two identical
# faces the second is still claimable, so taking it never moves the first.
static func _guard(g, seat: int, tiles: Array, declare: bool) -> bool:
	var card: int = g.ability(seat,"risk")
	var e := Cards.trait_for(card,"risk")
	if not e.has("limit") or Effects.spent(g.powers[seat],card,e)>=e.limit:
		return false
	if tiles.size()!=(1 if g.double_draws.is_empty() else 2) or not g._contains_tiles(playable(g,seat),tiles):
		return false
	if tiles.has(g.Technique.protected_face(g,seat)):
		return false
	if not Effects.dangerous(g,seat,tiles[0]):
		return false
	if declare:
		var ordered := tiles.duplicate()
		ordered.sort()
		if not g.listen_discards(seat).has(ordered):
			return false
	# The ordinary discard path handles locks, bench and charge counters.
	return g._discard(tiles[0],-1,false,declare,card) if tiles.size()==1 else g._discard_pair(tiles,declare,card)

static func act(g, seat: int, op: String, value := -1, extra := -1, tiles := [], card := -1) -> bool:
	if g.actor()!=seat:
		return false
	match g.phase:
		g.Phase.SUIT:
			if op!="choose_suit" or not view(g,seat).suits.has(value):
				return false
			if Cards.has(g.effect_card,"pick"):
				g.powers[seat].picks[g.effect_card] = value
			else:
				g.powers[seat].pair_suit = value
			g._next_suit()
			return true
		g.Phase.PLEDGE:
			if op!="pledge" or value not in [0,1] or (card!=-1 and g.effect_card!=card): return false
			g.powers[seat].abilities[g.effect_card].accepted = value==1
			g._next_opening_effect()
			return true
		g.Phase.PREPARE:
			if op=="skip_prepare":
				g.powers[seat].erase("followup")
				g._next_opening_effect()
				return true
			return op=="prepare" and Edits.apply(g,seat,g.effect_card,true,value,tiles,extra)
		g.Phase.SUPPLEMENT:
			if op!="supplement" or value<0 or value>=view(g,seat).tail.size():
				return false
			var selected: int = g.wall.pop_at(value)
			g.wall.push_front(selected)
			g._perform_draw(seat,true)
			return true
		g.Phase.DISCARD:
			if g.listening(seat):
				if not can_withdraw(g,seat):
					return false
				if op=="continue_listen":
					return g.discard_pickup()
				if op=="withdraw":
					var id: int = g.ability(seat,"withdraw_listen")
					Effects.consume(g.powers[seat],id,Cards.trait_for(id,"withdraw_listen"))
					g.powers[seat].listening = false
					g.powers[seat].listen_draw = -1
					g.Technique.refresh(g,seat)
					g.augment_triggered.emit(seat,id,Cards.CARDS[id].title+" · 撤听",[],[])
					return true
				return false
			match op:
				"technique":
					return g.Technique.act(g,seat,value,extra,tiles)
				"item":
					return Edits.apply(g,seat,card,false,value,tiles,extra)
				"probe":
					return _probe(g,seat,value,card)
				"guard":
					return value in [-1,0,1] and _guard(g,seat,tiles,value==1)
	return false
