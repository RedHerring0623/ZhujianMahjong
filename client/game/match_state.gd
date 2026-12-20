extends RefCounted

const Round = preload("res://game/round.gd")
const Cards = preload("res://game/augments.gd")
const Item = preload("res://game/augments/item.gd")
const DecisionBot = preload("res://game/augments/decision_bot.gd")
const Draft = preload("res://game/augments/draft.gd")
const DraftBot = preload("res://game/bots/draft_bot.gd")
const BotResources = preload("res://game/bots/resources.gd")
const FIELDS := ["hands","melds","rivers","flowers","wall","scores","opening_scores","previous_winner","dealer","number",
	"turn","phase","drawn","offered","rob_kong","kong_draw","opening_draw","winner","winning_tile","winning_river_index",
	"wildcard","winning_score","result","payment","last_play","last_river_seat","powers","opening_queue",
	"effect_seat","effect_card","augment_pools","meld_discard","multiplayer_names","double_draws","offered_pair","supplement_for_pair","pending_carry","characters","bot_levels"]
var game := Round.new()
const DRAFT_HANDS := 3
var total_hands := 5
var ruleset := Cards.signature
var restore_error := ""
var stage := "draft"
var offers := []
var draft_data := Draft.initial(game)
var picked := [-1,-1,-1,-1]
var replies := {}
var divisions := {}
var carried := [[],[],[],[]]
var history := []

# Record intermediate positions while resolving claims and bot turns.
# Each seat's event stream uses the same visibility rules as its settled board.
var viewers := [0,1,2,3]
var events := [[], [], [], []]

func _init() -> void:
	game.opening_dealt.connect(_deal_event)
	game.tiles_drawn.connect(_draw_event)
	game.tiles_discarded.connect(_discard_event)
	game.meld_formed.connect(_meld_event)
	game.augment_triggered.connect(_augment_event)
	game.technique_used.connect(_technique_event)
	game.technique_resolved.connect(_technique_resolution)

func _deal_event(_tiles: Array) -> void:
	_record("deal", game.dealer)

func _draw_event(seat: int, tiles: Array) -> void:
	_record("draw", seat, {"tiles":tiles})

func _discard_event(seat: int, tiles: Array) -> void:
	_record("discard", seat, {"tiles":tiles})

func _meld_event(seat: int, meld: Dictionary) -> void:
	_record("meld", seat, {"index":game.melds[seat].rfind(meld)})

func _augment_event(seat: int, id: int, caption: String, before: Array, after: Array) -> void:
	_record("augment", seat, {"id":id,"caption":caption,"before":before,"after":after})

func _technique_event(seat: int, caption: String, before: Array, after: Array) -> void:
	_record("technique",seat,{"caption":caption,"before":before,"after":after})

func _technique_resolution(seat: int, caption: String, faces: Array) -> void:
	_record("technique",seat,{"caption":caption,"before":[],"after":[],"faces":faces})

func _record(kind: String, owner: int, detail := {}) -> void:
	for viewer in viewers:
		var event := {"kind":kind, "owner":owner, "board":_board(viewer).duplicate(true)}
		event.merge(detail.duplicate(true))
		if kind == "draw":
			event.count = detail.tiles.size()
			if not game.can_see_hand(viewer, owner):
				event.erase("tiles")
		if kind in ["augment","technique"] and viewer != owner:
			event.before = []
			event.after = []
		events[viewer].append(event)

func _board(seat: int) -> Dictionary:
	var power: Dictionary = game.powers[seat]
	var actor := game.actor()
	var own_draw := game.phase == Round.Phase.DISCARD and game.turn == seat
	var revealed := [[], [], [], []]
	var seat_cards := []
	var techniques := []
	for owner in range(4):
		seat_cards.append(game.cards_for(owner))
		techniques.append(Round.Technique.status(game,owner,seat))
		if owner != seat and game.can_see_hand(seat, owner):
			revealed[owner] = game.hands[owner]
	var waits := {}
	for card in game.cards_for(seat):
		if Cards.ITEMS.has(card):
			waits[str(card)] = game.item_wait(seat,card)
	var board := {"seat_cards":seat_cards,"listening":game.listening(seat),"pass_locked":game.pass_locked(seat),"item_waits":waits,"progress":Round.Effects.progress(game,seat),"stage":"play","cards":game.cards_for(seat),"total_hands":total_hands,"seat":seat,"number":game.number,"scores":game.scores,
		"hand":game.hands[seat],"counts":game.hands.map(func(h): return h.size()),
		"rivers":game.rivers,"guarded":game.powers.map(func(p): return p.guarded),"melds":game.melds,"flowers":game.flowers,"dealer":game.dealer,
		"wildcard":game.wildcard,"scoring_joker":game.scoring_wildcard(seat),"wall":game.wall.size(),"last":game.last_play,
		"last_river_seat":game.last_river_seat,"turn":game.turn,"actor":actor,"phase":game.phase,
		"drawn":game.drawn if own_draw else -1,"pair":game.double_draws if own_draw else [],
		"supplement_for_pair":own_draw and game.supplement_for_pair,"card":power.augment,
		"locks":power.locked_tiles,"bench":power.bench,"active_draws":power.active_draws,"dance_finished":power.dance_finished,"bonus":power.bonus,"revealed":revealed}
	if techniques.any(func(data): return not data.is_empty()):
		board.techniques = techniques
	if board.has("techniques") or game.powers.any(func(p): return p.get("listening",false)):
		board.listening_seats = game.powers.map(func(p): return p.get("listening",false))
	if not game.characters.has(0):
		board.characters = game.characters.duplicate()
	return board

func start(names: Array, enable_characters := false, bot_level := Round.Difficulty.NORMAL) -> void:
	game.multiplayer_names = names
	game.bot_levels.fill(bot_level)
	game.rng.randomize()
	game.characters = [0,0,0,0]
	draft_data = Draft.initial(game)
	if enable_characters:
		stage = "characters"
	else:
		draft()

func _catalog() -> Array:
	return Cards.official_ids if ruleset.is_empty() else Cards.CARDS.keys()

func draft() -> void:
	stage = "draft"
	picked.fill(-1)
	replies.clear()
	offers = Draft.deal(game,_catalog(),total_hands>DRAFT_HANDS,draft_data)

# Private checkpoint for the referee. Keep integers (including RNG state) lossless.
func save() -> String:
	var fields := {}
	for key in FIELDS:
		fields[key] = game.get(key)
	return Marshalls.variant_to_base64([fields, game.rng.state, stage, offers, picked, replies, divisions, carried, history, total_hands,ruleset,draft_data])

func restore(data: String) -> bool:
	restore_error = ""
	var saved = Marshalls.base64_to_variant(data)
	if not saved is Array or saved.size() < 9 or not saved[0] is Dictionary:
		return false
	var required = saved[10] if saved.size() > 10 else ""
	if not required is String or (not required.is_empty() and required != Cards.signature):
		restore_error = "扩展包缺失或版本不符，请恢复开局时的扩展包并重启。原存档已保留。"
		return false
	ruleset = required
	var levels = saved[0].get("bot_levels",[0,0,0,0])
	if not levels is Array or levels.size()!=4 or levels.any(func(level): return not level is int or level not in Round.Difficulty.values()):
		restore_error = "存档中的人机难度无效。"
		return false
	game.bot_levels = levels
	var roster = saved[0].get("characters",[0,0,0,0])
	if not roster is Array or roster.size()!=4 or roster.any(func(id): return not id is int or (id!=0 and not Round.Characters.profiles.has(id))):
		restore_error = "存档中的角色不受当前版本支持。"
		return false
	if saved[2]!="characters" and roster.count(0) not in [0,4]:
		return false
	game.characters = roster
	game.pending_carry = []
	game.previous_winner = -1
	for key in FIELDS:
		if saved[0].has(key):
			game.set(key, saved[0][key])
	for seat in range(4):
		Round.Effects.restore(game.powers[seat],game.cards_for(seat))
	game.rng.state = saved[1]
	stage = saved[2]
	offers = saved[3]
	picked = saved[4]
	replies = saved[5]
	divisions = saved[6]
	carried = saved[7]
	history = saved[8]
	total_hands = int(saved[9]) if saved.size() > 9 else 3
	draft_data = saved[11] if saved.size()>11 else Draft.initial(game,offers)
	if not saved[0].has("effect_card"):
		game.effect_card = game.powers[game.effect_seat].augment
		game.opening_queue = game.opening_queue.map(func(seat): return [seat,game.powers[seat].augment])
	return true

func carry_options(seat: int) -> Array:
	if not game.has_ability(seat,"carry") or Cards.has(Draft.incoming(draft_data,seat,game.number),"carry"):
		return []
	var pool: Array = game.hands[seat].duplicate()
	for meld in game.melds[seat]:
		pool.append_array(meld.tiles)
	return pool

func _start_hand() -> void:
	replies.clear()
	divisions.clear()
	game._deal_four(carried)
	carried = [[],[],[],[]]
	stage = "play"

func move(seat: int, cmd: Dictionary) -> bool:
	if seat<0 or seat>3 or not cmd.get("op") is String or not cmd.get("tiles",[]) is Array or cmd.get("tiles",[]).size()>7:
		return false
	for key in ["value","extra","card"]:
		if not Cards.Spec.integer(cmd.get(key,-1),-1000000,100000+0x0fffffff):
			return false
	var op: String = cmd.op
	var value := int(cmd.get("value", -1))
	var extra := int(cmd.get("extra", -1))
	var tiles := []
	for item in cmd.get("tiles", []):
		if not Cards.Spec.integer(item,0,33):
			return false
		tiles.append(int(item))
	if stage == "characters":
		if op!="character" or game.characters[seat]!=0 or not Round.Characters.profiles.has(value):
			return false
		game.characters[seat] = value
		if not game.characters.has(0):
			draft()
		return true
	if stage == "draft":
		if op=="reroll" and picked[seat]==-1:
			return Draft.reroll(game,_catalog(),total_hands>DRAFT_HANDS,draft_data,seat,offers[seat],value)
		if op != "pick" or picked[seat] != -1 or not offers[seat].has(value):
			return false
		if game.characters[seat] and not Cards.can_add(game.cards_for(seat),value,game.character_profile(seat)):
			return false
		picked[seat] = value
		if not picked.has(-1):
			for i in range(4):
				if total_hands > DRAFT_HANDS:
					game.augment_pools[i].append(picked[i])
					game.powers[i].augment = game.augment_pools[i][0]
				else:
					game.powers[i].augment = picked[i]
			_start_hand()
		return true
	if stage == "between":
		if op in ["redraft","replace"] and not replies.has(seat):
			return Draft.trade_card(game,draft_data,seat,op,value)
		var pool := carry_options(seat)
		if op != "next" or replies.has(seat) or (not tiles.is_empty() and (tiles.size()!=5 or not game._contains_tiles(pool,tiles))):
			return false
		carried[seat] = tiles
		replies[seat] = true
		if replies.size() == 4:
			if game.number < DRAFT_HANDS:
				draft()
			else:
				_start_hand()
		return true
	if stage != "play":
		return false
	if op == "bench":
		return game.set_bench(value,extra,seat)
	var id := int(cmd.get("card",-1))
	if op in ["technique","choose_suit","pledge","prepare","skip_prepare","supplement","probe","guard","withdraw","continue_listen"] or (op=="item" and Cards.item_kind(id)=="choice"):
		return Round.Decisions.act(game,seat,op,value,extra,tiles,id)
	if game.listening(seat) and game.phase == Round.Phase.DISCARD and game.turn == seat:
		if op == "skip_win":
			return game.can_self_win() and game.discard_pickup()
		if op != "win":
			return false
	if game.phase == Round.Phase.CLAIM:
		var choices := game.claims(seat)
		if op != "claim" or choices.is_empty() or replies.has(seat) or value < -1 or value >= choices.size():
			return false
		if extra != -1 and (value < 0 or choices[value].kind != "win" or extra < 0 or extra >= game.wildcard_win_options(seat, choices[value].get("tile", game.offered)).size()):
			return false
		replies[seat] = {} if value == -1 else choices[value]
		divisions[seat] = extra
	elif game.phase in [Round.Phase.REFORGE, Round.Phase.EXCHANGE]:
		if game.effect_seat != seat:
			return false
		match op:
			"reforge": return game.reforge(tiles)
			"swap": return game.exchange_pick(value,extra)
			"finish_exchange": return game.finish_exchange()
			_: return false
	elif game.turn == seat:
		match op:
			"listen":
				return game.declare_listen(seat,tiles)
			"item":
				return game.use_item(value,extra,int(cmd.get("card",-1)))
			"discard":
				if not game.discard(value,-1,extra==1): return false
			"discard_pair":
				return game.discard_pair(tiles)
			"stargaze":
				return game.confirm_stargaze(tiles)
			"convert":
				return game.convert_to_wildcard(value,extra)
			"win":
				if not game.self_win(value): return false
			"kong":
				var kongs := game.own_kongs()
				if value < 0 or value >= kongs.size() or not game.declare_kong(kongs[value]): return false
			_: return false
	else:
		return false
	return true

# Reuse the same legal replies for both arbitration and the outgoing private views.
func advance(bots: Array = []) -> Dictionary:
	var pending := {}
	if stage != "play":
		return pending
	if game.phase == Round.Phase.CLAIM:
		for seat in range(4):
			if replies.has(seat) or seat == game.turn:
				continue
			if seat in bots:
				replies[seat] = game.bot_claim(seat)
				continue
			var choices := game.claims(seat)
			if not choices.is_empty():
				pending[seat] = choices
		if not pending.is_empty():
			return pending
		game.resolve(replies, divisions)
		replies.clear()
		divisions.clear()
	if game.phase == Round.Phase.FINISHED:
		history.append(_hand_result())
		stage = "finished" if game.number >= total_hands else "between"
		if stage=="between":
			Draft.between(game,_catalog(),draft_data,total_hands)
		replies.clear()
	return pending

func _hand_result() -> Dictionary:
	return game.hand_result()

# Both referees stop at the same human decision, even after a whole chain of
# automatic discards, bot claims, opening effects or between-hand confirmations.
func run_bots(bots: Array) -> Dictionary:
	# Human choices are independent. Let bots fill unclaimed roles only after
	# every human has locked in, so their choices cannot leak a hidden pick.
	if stage=="characters":
		for seat in 4:
			if seat not in bots and not game.characters[seat]:
				return {"pending":{}}
	while true:
		var pending := advance(bots)
		if stage == "play" and game.phase == Round.Phase.DISCARD and game.listening(game.turn) and not game.can_self_win() and not Round.Decisions.can_withdraw(game,game.turn):
			if not game.discard_pickup():
				return {"error":"自动摸切失败"}
			continue
		var acted := false
		for seat in bots:
			var action := bot_command(seat)
			if not action.is_empty():
				if not move(seat,action):
					return {"error":"人机操作失败"}
				acted = true
				break
		if not acted:
			return {"pending":pending}
	return {}

func bot_command(seat: int) -> Dictionary:
	if stage=="characters" and not game.characters[seat]:
		var remaining := Round.Characters.profiles.keys().filter(func(id): return not game.characters.has(id))
		return {"op":"character","value":remaining[game.rng.randi_range(0,remaining.size()-1)]}
	if stage == "draft" and picked[seat] == -1:
		if game.hard_bot(seat):
			return DraftBot.pick(game,seat,offers[seat],Draft.available(draft_data,seat,offers[seat]),total_hands)
		if game.characters[seat]:
			for id in offers[seat]:
				if Round.Characters.likes(game.characters[seat],Cards.CARDS[id]):
					return {"op":"pick","value":id}
		return {"op":"pick","value":offers[seat][0]}
	if stage == "between" and not replies.has(seat):
		var trade := Draft.trade_view(draft_data,seat)
		if game.hard_bot(seat):
			if not trade.is_empty(): return DraftBot.trade(game,seat,trade,total_hands)
			return {"op":"next","tiles":DraftBot.carry(carry_options(seat))}
		if not trade.is_empty() and (trade.target or game.number+1==total_hands):
			return {"op":"replace" if trade.target else "redraft","value":trade.choices[0]}
		var pool := carry_options(seat)
		return {"op":"next","tiles":pool.slice(0,5) if pool.size() >= 5 else []}
	if stage != "play":
		return {}
	if game.phase in [Round.Phase.SUIT,Round.Phase.PLEDGE,Round.Phase.PREPARE,Round.Phase.SUPPLEMENT]:
		if game.hard_bot(seat) and seat==game.actor():
			if game.phase==Round.Phase.PREPARE:
				return BotResources.prepare(Round.HardBot.new(game,seat,{}),Round.Decisions.view(game,seat).prepare)
			if game.phase==Round.Phase.SUPPLEMENT:
				return BotResources.draw(Round.HardBot.new(game,seat,{}),Round.Decisions.view(game,seat).tail,true)
		return DecisionBot.mandatory(game,seat)
	if game.phase in [Round.Phase.REFORGE, Round.Phase.EXCHANGE]:
		if game.effect_seat != seat:
			return {}
		if game.hard_bot(seat):
			if game.phase==Round.Phase.REFORGE: return BotResources.reforge(game,seat)
			return BotResources.exchange(Round.HardBot.new(game,seat,{}))
		if game.phase == Round.Phase.REFORGE:
			return {"op":"reforge","tiles":game.hands[seat].slice(0,mini(2,game.reforge_limit()))}
		return {"op":"swap","value":0} if game.needs_exchange_draw() else {"op":"finish_exchange"}
	if game.turn != seat:
		return {}
	match game.phase:
		Round.Phase.STARGAZE:
			if game.hard_bot(seat): return BotResources.draw(Round.HardBot.new(game,seat,{}),game.wall_preview())
			return {"op":"stargaze","tiles":range(game.wall_preview().size())}
		Round.Phase.CONVERT:
			var face := game.bot_discard()
			var bench: Array = game.powers[seat].bench
			var slot := bench.find(face) if bench.count(face) == game.hands[seat].count(face) else -1
			return {"op":"convert","value":face,"extra":slot}
		Round.Phase.DISCARD:
			if game.bot_self_win():
				return {"op":"win"}
			if game.listening(seat):
				if game.can_self_win():
					return {"op":"skip_win"}
				if Round.Decisions.can_withdraw(game,seat):
					return {"op":"withdraw"} if game.wall.size()>12 else {"op":"continue_listen"}
				return {}
			var kongs := game.bot_kongs()
			if not kongs.is_empty():
				return {"op":"kong","value":game.own_kongs().find(kongs[0])}
			var planner = Round.HardBot.new(game,seat,Round.Decisions.risk(game,seat)) if game.hard_bot(seat) else null
			var first: int = game.bot_discard() if planner==null else planner.discards()[0]
			for card in game.cards_for(seat):
				if not Cards.ITEMS.has(card) or game.item_wait(seat,card) != 0:
					continue
				if planner!=null:
					var change := BotResources.item(planner,card)
					if not change.is_empty(): return change
					continue
				if Cards.item_kind(card)=="choice":
					var edit := DecisionBot.edit(game,seat,Round.Edits.context(game,seat,card))
					if not edit.is_empty():
						return edit
					continue
				var hand: Array = game.hands[seat]
				var cmd := Item.bot(Cards.item_kind(card),card,hand,hand.find(first),game.wildcard,game.rivers[seat])
				if not cmd.is_empty():
					return cmd
			var action := DecisionBot.discard(game,seat,first,planner)
			return BotResources.bench(planner,action) if planner!=null else action
	return {}

func view(seat: int, pending: Variant = null) -> Dictionary:
	var g = game
	var v := {"stage":stage,"total_hands":total_hands,"cards":g.cards_for(seat).duplicate(),"seat":seat,"number":g.number,"scores":g.scores,"history":history,"events":events[seat]}
	v.bot_levels = g.bot_levels.duplicate()
	if stage=="characters":
		v.number = 1
		v.character_ids = Round.Characters.profiles.keys()
		v.character = g.characters[seat]
		v.ready = 4-g.characters.count(0)
		return v
	if not g.characters.has(0):
		v.characters = g.characters.duplicate()
	if stage == "draft":
		v.number += 1
		v.offers = offers[seat].duplicate() if picked[seat] == -1 else []
		v.rerolls = Draft.available(draft_data,seat,v.offers)
		v.extra_slots = range(v.offers.size()).filter(func(i): return Draft.extra_slot(draft_data,seat,i))
		if picked[seat] >= 0:
			if total_hands == 3: v.cards.clear()
			v.cards.append(picked[seat])
		v.ready = 4-picked.count(-1)
		return v
	if stage != "play":
		v.ready = replies.size()
		v.confirmed = replies.has(seat)
		v.settlement = {"turn":g.turn,"dealer":g.dealer,"rob_kong":g.rob_kong,"wildcard":g.wildcard,
			"rivers":g.rivers,"winning_river_index":g.winning_river_index,
			"opening_scores":g.opening_scores,"melds":[] if g.winner < 0 else g.melds[g.winner],
			"score":g.winning_score.duplicate()}
		v.settlement.score.erase("options")
		v.carry = carry_options(seat) if stage == "between" else []
		if stage=="between" and not v.confirmed:
			var trade := Draft.trade_view(draft_data,seat)
			if not trade.is_empty(): v.trade = trade
		return v
	var power: Dictionary = g.powers[seat]
	var choices: Array = []
	if g.phase == Round.Phase.CLAIM and not replies.has(seat):
		choices = g.claims(seat) if pending == null else pending.get(seat, [])
	var actor: int = g.actor()
	var my_discard: bool = actor == seat and g.phase == Round.Phase.DISCARD
	v.merge(_board(seat))
	v.merge(Round.Decisions.view(g,seat))
	v.merge({"offered":g.offered,"meld_discard":g.meld_discard,"bench":power.bench,"pool":power.exchange_pool,
		"needs_draw":actor==seat and g.phase==Round.Phase.EXCHANGE and g.needs_exchange_draw(),
		"claims":choices,"kongs":g.own_kongs() if my_discard else [],"win":my_discard and g.can_self_win()})
	v.listen_discards = g.listen_discards(seat) if my_discard else []
	v.item_wait = power.get("item_wait", 0)
	v.recommended = g.recommended_discards(seat) if my_discard else []
	v.preview = g.wall_preview() if seat == actor else []
	v.options = g.wildcard_win_options(seat) if v.win else []
	v.claim_options = {}
	for i in range(choices.size()):
		if choices[i].kind == "win":
			v.claim_options[str(i)] = g.wildcard_win_options(seat, choices[i].get("tile", g.offered))
	return v
