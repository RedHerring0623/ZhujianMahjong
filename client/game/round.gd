extends RefCounted

signal opening_dealt(player_tiles: Array)
signal hand_finished
signal tiles_drawn(seat: int, tiles: Array)
signal guided_draw_selected(seat: int, pool: int, available: int, held_pace: bool)
signal meld_formed(seat: int, meld: Dictionary)
signal tiles_discarded(seat: int, tiles: Array)
signal augment_triggered(seat: int, id: int, caption: String, old_tiles: Array, new_tiles: Array)
signal technique_used(seat: int, caption: String, before: Array, after: Array)
signal technique_resolved(seat: int, caption: String, faces: Array)

const Tiles = preload("res://game/tiles.gd")
const Scoring = preload("res://game/scoring.gd")
const Augments = preload("res://game/augments.gd")
const Oracle = preload("res://game/oracle.gd")
const Effects = preload("res://game/augments/effects.gd")
const Draw = preload("res://game/augments/draw.gd")
const Actions = preload("res://game/augments/actions.gd")
const Edits = preload("res://game/augments/edits.gd")
const Decisions = preload("res://game/augments/decisions.gd")
const Technique = preload("res://game/augments/technique.gd")
const Characters = preload("res://game/characters.gd")
const HardBot = preload("res://game/bots/hard.gd")
enum Phase { DISCARD, CLAIM, FINISHED, REFORGE, EXCHANGE, CARRY, CONVERT, STARGAZE, SUIT, PREPARE, SUPPLEMENT, PLEDGE }
enum ScoreMode { BEST, OPTIONS, CHECK }
enum Difficulty { NORMAL, HARD }
const BOT_MIN_FAN := 8
const PRIORITY := {"pass": 0, "pass_lock":0, "chow": 1, "pung": 2, "kong": 2, "win": 3}

var rng := RandomNumberGenerator.new()
var guided_weights := [34, 33, 32, 1]
var guided_hold_percent := 95
var last_guided_pool := -1
var _listen_key := []
var _listen_choices := []
var _oracle_state := {}
var _oracle_faces := []
var hands := [[], [], [], []]
var melds := [[], [], [], []]
var rivers := [[], [], [], []]
var flowers := [[], [], [], []]
var kong_draw := false
var opening_draw := false
var wall: Array = []
var scores := [0, 0, 0, 0]
var opening_scores := [0, 0, 0, 0]
var dealer := 0
var number := 0
var turn := 0
var phase := Phase.FINISHED
var drawn := -1
var offered := -1
var double_draws: Array = []
var supplement_for_pair := false
var offered_pair: Array = []
var rob_kong := false
var previous_winner := -1
var winner := -1
var winning_river_index := -1
var winning_tile := -1
var result := ""
var wildcard := -1
var winning_score := {}
var payment := ""
var last_play := ""
var last_river_seat := -1
# Each seat owns its card and its temporary effects. The solo UI reads seat zero.
var powers := [{}, {}, {}, {}]
var opening_queue: Array = []
var pending_carry: Array = []
var effect_seat := 0
var effect_card := Augments.Id.NONE
var augment_pools := [[], [], [], []]
var characters := [0,0,0,0]
# A room sets one level for every bot. Seat-local levels also let the test
# referee rotate the two policies without changing the deck or the rules.
var bot_levels := [0,0,0,0]
var meld_discard := false
var carry_pool: Array = []
var multiplayer_names: Array = []

func _init() -> void:
	for seat in range(4):
		powers[seat] = _power(Augments.Id.NONE)

func _power(card: int) -> Dictionary:
	return Effects.power(card)

func hard_bot(seat: int) -> bool:
	return bot_levels[seat] == Difficulty.HARD

static func difficulty_name(level: int) -> String:
	return "困难" if level == Difficulty.HARD else "一般"

static func bot_name(nickname: String, level: int) -> String:
	return nickname+"·"+difficulty_name(level)

func ability(seat: int, action: String) -> int:
	return Augments.find(cards_for(seat),action)

func has_ability(seat: int, action: String) -> bool:
	return ability(seat,action) != Augments.Id.NONE

func technique_for(seat: int) -> Dictionary:
	if characters[seat]:
		return character_profile(seat).traits.technique
	return Augments.trait_for(ability(seat,"technique"),"technique")

func character_profile(seat: int) -> Dictionary:
	return Characters.profiles.get(characters[seat],{})

func cards_for(seat: int) -> Array:
	if not augment_pools[seat].is_empty():
		return augment_pools[seat]
	var card: int = powers[seat].augment
	return [] if card == Augments.Id.NONE else [card]

func has_card(seat: int, card: int) -> bool:
	return powers[seat].augment == card or augment_pools[seat].has(card)

func actor() -> int:
	return effect_seat if phase in [Phase.SUIT,Phase.PREPARE,Phase.PLEDGE,Phase.EXCHANGE,Phase.REFORGE] else turn

func stored_wait(seat: int, card: int) -> int:
	var p: Dictionary = powers[seat]
	return p.get("item_wait",0) if p.augment==card else p.get("item_waits",{}).get(card,0)

func item_wait(seat: int, card: int) -> int:
	return Effects.item_status(self,seat,card,stored_wait(seat,card))

func _set_item_wait(seat: int, card: int, wait: int) -> void:
	if powers[seat].augment == card:
		powers[seat].item_wait = wait
	else:
		powers[seat].item_waits[card] = wait

var augment: int:
	get: return powers[0].augment
	set(value): powers[0].augment = value
var active_draws: int:
	get: return powers[0].active_draws
	set(value): powers[0].active_draws = value
var dance_finished: bool:
	get: return powers[0].dance_finished
	set(value): powers[0].dance_finished = value
var dance_can_self_draw: bool:
	get: return powers[0].dance_can_self_draw
	set(value): powers[0].dance_can_self_draw = value
var exchange_pool: Array:
	get: return powers[0].exchange_pool
	set(value): powers[0].exchange_pool = value
var bench: Array:
	get: return powers[0].bench
	set(value): powers[0].bench = value
var locked_tiles: Array:
	get: return powers[0].locked_tiles
	set(value): powers[0].locked_tiles = value
var converted_after_pung: bool:
	get: return powers[0].converted_after_pung
	set(value): powers[0].converted_after_pung = value

func seat_name(seat: int) -> String:
	if multiplayer_names.size() == 4:
		return str(multiplayer_names[seat])
	return Tiles.WINDS[posmod(seat - dealer, 4)] + ("家（你）" if seat == 0 else "家")

func start_hand() -> void:
	_deal([])

func _deal(carried: Array) -> void:
	_deal_four([carried, [], [], []])

func _deal_four(carried: Array) -> void:
	opening_queue.clear()
	double_draws.clear()
	offered_pair.clear()
	supplement_for_pair = false
	meld_discard = false
	carry_pool.clear()
	for seat in range(4):
		powers[seat] = Effects.power(powers[seat].augment,powers[seat])
	drawn = -1
	kong_draw = false
	opening_draw = false
	dealer = number % 4
	previous_winner = winner if number>0 else -1
	number += 1
	winner = -1
	winning_river_index = -1
	winning_tile = -1
	opening_scores = scores.duplicate()
	result = ""
	winning_score = {}
	payment = ""
	wildcard = rng.randi_range(0, 33)
	offered = -1
	last_river_seat = -1
	rob_kong = false
	hands = [[], [], [], []]
	melds = [[], [], [], []]
	rivers = [[], [], [], []]
	flowers = [[], [], [], []]
	wall.clear()
	for tile in range(34):
		for copy in range(4):
			wall.append(tile)
	for flower in range(34, 42):
		wall.append(flower)
	for i in range(wall.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: int = wall[i]
		wall[i] = wall[j]
		wall[j] = tmp
	turn = dealer
	pending_carry = carried.duplicate(true)
	for seat in 4:
		for card in cards_for(seat):
			if Augments.has(card,"pick") or Augments.trait_for(card,"give_pairs").get("pattern")=="consecutive":
				opening_queue.append([seat,card])
	_next_suit()

func _next_suit() -> void:
	if not opening_queue.is_empty():
		var choice: Array = opening_queue.pop_front()
		effect_seat = choice[0]
		effect_card = choice[1]
		phase = Phase.SUIT
		last_play = seat_name(effect_seat)+("选择花牌" if Augments.trait_for(effect_card,"pick").get("mode")=="season" else "选择起手花色")
		return
	var carried := pending_carry
	pending_carry = []
	var opening_events := [[],[],[],[]]
	var gifts := carried.duplicate(true)
	Effects.opening(self,carried,gifts,opening_events)
	for i in range(13):
		for seat in range(4):
			if i < gifts[seat].size():
				hands[seat].append(gifts[seat][i])
			else:
				hands[seat].append(wall.pop_back())
	for offset in range(4):
		var seat := (dealer + offset) % 4
		for tile: int in hands[seat].duplicate():
			if tile >= 34:
				flowers[seat].append(tile)
				Effects.flower(self,seat)
				hands[seat].erase(tile)
				hands[seat].append(_take_tile(seat, true))
		opening_events[seat].append_array(Draw.replace_hand_suits(self,seat,range(hands[seat].size())))
	turn = dealer
	last_play = seat_name(dealer) + "坐庄"
	opening_dealt.emit(hands[0].duplicate())
	for hand in hands:
		hand.sort()
	for seat in range(4):
		for event in opening_events[seat]:
			augment_triggered.emit(seat,event[0],Augments.CARDS[event[0]].title+" · 起手",event[1],event[2])
		Effects.emit(self,seat,"after_deal")
	_next_opening_effect()

func _next_opening_effect() -> void:
	Actions.next_opening(self)

func _opening_pickup() -> void:
	_draw(dealer)
	opening_draw = true

func _take_tile(seat: int, from_tail: bool, growth := false, guided := false) -> int:
	while not wall.is_empty():
		var index := 0 if from_tail else wall.size()-1
		if growth and wall[index] < 34:
			return Draw.take_growth(self,seat,index,guided)
		if guided and wall[index] < 34:
			Draw.select_guided(self,seat,index)
		var tile: int = wall.pop_front() if from_tail else wall.pop_back()
		if tile < 34:
			return tile
		flowers[seat].append(tile)
		Effects.flower(self,seat)
		from_tail = true
		kong_draw = false
	return -1

func _draw(seat: int, supplement := false) -> void:
	if not supplement:
		for i in range(4):
			if not powers[seat].dance_finished:
				break
			seat = (seat + 1) % 4
		if powers[seat].dance_finished:
			phase = Phase.FINISHED
			result = "四家舞毕 · 流局"
			Effects.finish(self)
			return
	turn = seat
	offered_pair.clear()
	if not supplement:
		double_draws.clear()
	supplement_for_pair = supplement and not double_draws.is_empty()
	offered = -1
	rob_kong = false
	opening_draw = false
	kong_draw = supplement
	powers[seat].active_pickup = false
	if supplement and has_ability(seat,"choose_tail") and wall.size()>1:
		phase = Phase.SUPPLEMENT
		drawn = -1
		return
	if not supplement:
		powers[seat].active_draws += 1
		Technique.refresh(self,seat)
		if Draw.before_draw(self,seat):
			return
	_perform_draw(seat, supplement)

func wall_preview() -> Array:
	return Draw.wall_preview(self)

func confirm_stargaze(order: Array) -> bool:
	return Draw.confirm_stargaze(self,order)

func _perform_draw(seat: int, supplement: bool) -> void:
	var plan := Draw.plan(self,seat,supplement)
	var preferred := -1 if supplement else Draw.winning_index(self,seat)
	var pickup := []
	var replacements := []
	for i in plan.count:
		# Preserve the other previewed tile for the next player. When only
		# one tile remains the second draw must still exhaust the wall.
		if i==1 and plan.reserve and wall.size()>1:
			wall.append(wall.pop_at(wall.size()-2))
		var original: int = wall.pop_at(preferred) if i==0 and preferred>=0 else _take_tile(seat,supplement,plan.growth != 0,plan.guided != 0)
		if original < 0:
			break
		drawn = Draw.replace_suit(self,seat,original)
		pickup.append(drawn)
		if original != drawn:
			replacements.append([Draw.replacement_card(self,seat,original),original,drawn])
	if pickup.is_empty():
		if supplement: _end_pair_after_kong(seat)
		drawn = -1
		phase = Phase.FINISHED
		result = "牌墙摸尽 · 流局"
		Effects.finish(self)
		return
	if pickup.size() == 2:
		double_draws = pickup.duplicate()
	hands[seat].append_array(pickup)
	hands[seat].sort()
	powers[seat].active_pickup = not supplement
	phase = Phase.DISCARD
	tiles_drawn.emit(seat, pickup)
	if preferred>=0:
		var card := ability(seat,"winning_draw")
		augment_triggered.emit(seat,card,Augments.CARDS[card].title+" · 摸牌",[],[pickup[0]])
		if pickup.size()==1:
			plan.guided = 0
			plan.growth = 0
	for change in replacements:
		augment_triggered.emit(seat,change[0],Augments.CARDS[change[0]].title,[change[1]],[change[2]])
	Draw.after_draw(self,seat,pickup,plan,supplement)

func can_self_win(minimum_fan := 1) -> bool:
	if phase != Phase.DISCARD or drawn < 0 or (powers[turn].dance_finished and not powers[turn].dance_can_self_draw):
		return false
	if minimum_fan <= 1:
		return not _score(turn,-1,ScoreMode.CHECK).is_empty()
	return int(_score(turn).get("fan",0)) >= minimum_fan

func scoring_wildcard(seat: int) -> int:
	return -1 if Effects.active(self,seat,"seal_wildcard") else wildcard

func claims_blocked(seat: int) -> bool:
	return Effects.active(self,seat,"self_draw_only")

func may_claim_win(seat: int) -> bool:
	return not pass_locked(seat) and not claims_blocked(seat) and not Effects.active(self,seat,"deny_win")

func _score(seat: int, extra := -1, mode := ScoreMode.BEST) -> Dictionary:
	if extra >= 0 and not may_claim_win(seat):
		return {}
	if extra>=0 and phase==Phase.CLAIM and not rob_kong and powers[turn].get("protected_discard",-1)==extra:
		return {}
	if extra >= 0 or double_draws.is_empty():
		var hand: Array = hands[seat] if extra < 0 else hands[seat] + [extra]
		return _score_hand(seat, hand, drawn if extra < 0 else extra, extra, mode)
	var remaining: Array = hands[seat].duplicate()
	if supplement_for_pair:
		remaining.erase(drawn)
	var spares: Array = []
	for face in double_draws:
		if remaining.has(face) and not spares.has(face):
			spares.append(face)
	# If a kong used both original draws, any one surplus tile can be set aside.
	if spares.is_empty() and supplement_for_pair:
		for face in remaining:
			if not spares.has(face):
				spares.append(face)
	var best := {}
	var options := []
	for spare in spares:
		var win: int = drawn if supplement_for_pair else double_draws[1 - double_draws.find(spare)]
		var hand: Array = hands[seat].duplicate()
		hand.erase(spare)
		var score := _score_hand(seat, hand, win, -1, mode)
		if score.is_empty():
			continue
		if mode == ScoreMode.CHECK:
			return score
		score.winning_face = win
		score.spare = spare
		if best.is_empty() or score.fan > best.fan:
			best = score
		for division in score.get("options", []):
			division.winning_face = win
			division.spare = spare
			options.append(division)
	if mode == ScoreMode.OPTIONS and not best.is_empty():
		options.sort_custom(func(a,b): return a.fan > b.fan)
		best.options = options
	return best

func _score_hand(seat: int, hand: Array, win: int, extra: int, mode: ScoreMode, wall_after := -1) -> Dictionary:
	var flags := Scoring.SELF_DRAW if extra < 0 else 0
	if wall_after == 0 or (wall_after < 0 and wall.is_empty()):
		flags |= Scoring.LAST_WALL
	if (extra < 0 and kong_draw) or (extra >= 0 and rob_kong):
		flags |= Scoring.KONG
	if extra < 0 and (opening_draw or (wall_after >= 0 and seat == dealer and powers[seat].active_draws == 1 and last_river_seat == -1)):
		flags |= Scoring.INITIAL
	if not rob_kong:
		var visible := 0
		for other in range(4):
			visible += rivers[other].count(win)
			for meld in melds[other]:
				if meld.kind != "concealed":
					visible += meld.tiles.count(win)
		if extra >= 0:
			visible -= 1 # The offered discard is already in its river.
		if visible == 3:
			flags |= Scoring.LAST_COPY
	# A win requires one base fan before flowers or augments. A legal first
	# division suffices for availability, even when bonuses reorder the options.
	var check_only := mode == ScoreMode.CHECK
	var divisions := not check_only and (mode == ScoreMode.OPTIONS or Effects.needs_divisions(self,seat))
	var score := Scoring.evaluate(hand, melds[seat], scoring_wildcard(seat), win, flags, posmod(seat-dealer,4),
		round_wind(), 0 if check_only else flowers[seat].size(), divisions, check_only)
	if check_only:
		return score
	if not score.is_empty():
		Effects.score(self,seat,score,hand,win,extra<0,wall.size() if wall_after<0 else wall_after)
		if mode != ScoreMode.OPTIONS:
			score.erase("options")
	return score

func wildcard_win_options(seat: int, claim_face := -1) -> Array:
	var extra := -1
	if phase == Phase.CLAIM and seat != turn:
		extra = offered if claim_face < 0 else claim_face
	elif phase != Phase.DISCARD or seat != turn or drawn < 0:
		return []
	if (extra >= 0 or double_draws.is_empty()) and (scoring_wildcard(seat) < 0 or (not hands[seat].has(wildcard) and extra != wildcard)):
		return []
	return _score(seat, extra, ScoreMode.OPTIONS).get("options", [])

func _settlement_score(seat: int, extra: int, option: int) -> Dictionary:
	if option == -1:
		return _score(seat, extra)
	var options := wildcard_win_options(seat, extra)
	return options[option] if option >= 0 and option < options.size() else {}

func round_wind() -> int:
	return maxi(number-1, 0) / 4 % 4

func self_win(option := -1) -> bool:
	if phase != Phase.DISCARD or drawn < 0 or (powers[turn].dance_finished and not powers[turn].dance_can_self_draw):
		return false
	var score := _settlement_score(turn, -1, option)
	if score.is_empty():
		return false
	if score.has("spare"):
		_set_aside(turn,score.spare)
		drawn = score.winning_face
	_finish_win(turn, -1, score)
	return true

func pass_locked(seat: int) -> bool:
	return powers[seat].has("lock_until")

func listening(seat: int) -> bool:
	# Both kinds of locked hands use automatic discard. Only an explicit
	# declaration awards on_listen and listening fan.
	return pass_locked(seat) or powers[seat].get("listening",false)

func listen_discards(seat: int) -> Array:
	if phase != Phase.DISCARD or seat != turn or listening(seat):
		return []
	var hand: Array = hands[seat]
	var paired := not double_draws.is_empty()
	var locks: Array = [] if meld_discard else powers[seat].locked_tiles
	var joker := scoring_wildcard(seat)
	var key := [hand, melds[seat], joker, paired, locks]
	if key == _listen_key:
		return _listen_choices
	_listen_key = key.duplicate(true)
	_listen_choices = []
	var playable := hand.duplicate()
	for face in locks:
		playable.erase(face)
	playable.sort()
	for i in range(playable.size()):
		if i > 0 and playable[i] == playable[i-1]:
			continue
		var remaining := hand.duplicate()
		remaining.erase(playable[i])
		if not paired:
			if Scoring.is_waiting(remaining,melds[seat],joker):
				_listen_choices.append([playable[i]])
			continue
		for j in range(i+1,playable.size()):
			if j > i+1 and playable[j] == playable[j-1]:
				continue
			var after := remaining.duplicate()
			after.erase(playable[j])
			if Scoring.is_waiting(after,melds[seat],joker):
				_listen_choices.append([playable[i],playable[j]])
	return _listen_choices

func declare_listen(seat: int, tiles: Array) -> bool:
	if seat != turn or not listen_discards(seat).has(tiles):
		return false
	return _discard(tiles[0],-1,false,true) if tiles.size() == 1 else _discard_pair(tiles,true)

func discard_pickup() -> bool:
	if phase != Phase.DISCARD or not listening(turn) or drawn < 0:
		return false
	return discard(drawn) if double_draws.is_empty() else discard_pair(double_draws.duplicate())

func use_item(source: int, target := -1, card := -1) -> bool:
	return Actions.use_item(self,source,target,card)

func discard(tile: int, bench_slot := -1, locked_copy := false) -> bool:
	if listening(turn) and (tile != drawn or locked_copy):
		return false
	return _discard(tile,bench_slot,locked_copy,false)

func _discard(tile: int, bench_slot: int, locked_copy: bool, declare: bool, guard := 0) -> bool:
	if phase != Phase.DISCARD or not double_draws.is_empty() or not hands[turn].has(tile):
		return false
	if powers[turn].locked_tiles.has(tile):
		if hands[turn].count(tile) == powers[turn].locked_tiles.count(tile):
			locked_copy = true
		if locked_copy and not meld_discard:
			return false
	elif locked_copy:
		return false
	if bench_slot >= 0:
		if bench_slot >= powers[turn].bench.size() or powers[turn].bench[bench_slot] != tile:
			return false
		powers[turn].bench[bench_slot] = -1
	_remove_tile(turn, tile, locked_copy)
	_offer_discards([tile],declare,guard)
	return true

func discard_pair(tiles: Array) -> bool:
	if listening(turn) and tiles != double_draws:
		return false
	return _discard_pair(tiles,false)

func _discard_pair(tiles: Array, declare: bool, guard := 0) -> bool:
	if phase != Phase.DISCARD or double_draws.is_empty() or tiles.size() != 2 or not _contains_tiles(hands[turn], tiles):
		return false
	if not meld_discard:
		var available: Array = hands[turn].duplicate()
		for face in powers[turn].locked_tiles:
			available.erase(face)
		if not _contains_tiles(available,tiles):
			return false
	for tile in tiles:
		var forced_lock: bool = hands[turn].count(tile) == powers[turn].locked_tiles.count(tile)
		_remove_tile(turn,tile,forced_lock)
	double_draws.clear()
	offered_pair = tiles.duplicate() if guard==0 else []
	_offer_discards(tiles,declare,guard)
	return true

func _offer_discards(tiles: Array, declare: bool, guard := 0) -> void:
	if guard:
		Effects.consume(powers[turn],guard,Augments.trait_for(guard,"risk"))
		powers[turn].guarded.append(rivers[turn].size())
	if declare:
		powers[turn].listening = true
		powers[turn].bench.fill(-1)
	var protected_face := Technique.discard(self,tiles)
	Effects.discard(self,tiles,declare)
	meld_discard = false
	powers[turn].dance_can_self_draw = false
	rivers[turn].append_array(tiles)
	last_river_seat = turn
	opening_draw = false
	kong_draw = false
	last_play = seat_name(turn) + "打出" + "、".join(tiles.map(Tiles.title))
	if guard:
		last_play += "（横放%s）" % Tiles.title(tiles[0])
	if protected_face>=0:
		var prefix := "仅首张" if tiles.count(protected_face)>1 else ""
		last_play += "（%s%s免点胡）" % [prefix,Tiles.title(protected_face)]
	offered = tiles[0] if not guard else (tiles[1] if tiles.size()==2 else -1)
	drawn = -1
	rob_kong = false
	phase = Phase.CLAIM
	tiles_discarded.emit(turn, tiles)
	if protected_face>=0:
		var caption: String = Characters.ROSTER.get(characters[turn],{}).get("passive",technique_for(turn).name)
		technique_resolved.emit(turn,caption+" · 免点胡",[protected_face])
	Technique.resolve_discard(self,turn,tiles[0])

func can_see_hand(viewer: int, owner: int) -> bool:
	return viewer == owner or has_ability(viewer,"reveal") or has_ability(owner,"reveal")

func recommended_discards(seat: int) -> Array:
	if seat != turn or phase != Phase.DISCARD or not has_ability(seat,"recommend"):
		return []
	var visible := []
	var cards := []
	var seen_flowers := []
	for who in range(4):
		visible.append(hands[who] if can_see_hand(seat,who) else [])
		cards.append(cards_for(who).filter(func(card): return Augments.has(card,"guided_draw") or (Augments.has(card,"self_draw_only") and Augments.trait_for(card,"self_draw_only").get("if",{}).is_empty())))
		seen_flowers.append_array(flowers[who])
	var state := {"seat":seat, "dealer":dealer, "number":number, "joker":wildcard,
		"scoring_joker":scoring_wildcard(seat),"may_win":may_claim_win(seat),
		"paired":not double_draws.is_empty(),"locks":[] if meld_discard else powers[seat].locked_tiles,
		"visible":visible, "counts":hands.map(func(hand): return hand.size()), "cards":cards,
		"melds":melds, "rivers":rivers, "seen_flowers":seen_flowers, "wall_size":wall.size()}
	if _oracle_state != state:
		_oracle_state = state.duplicate(true)
		_oracle_faces = Oracle.recommend(state,get_script())
	return _oracle_faces

func claims(seat: int) -> Array:
	var options := []
	if phase != Phase.CLAIM or offered<0 or seat == turn or claims_blocked(seat):
		return options
	var faces := [offered]
	if not offered_pair.is_empty() and offered_pair[1] != offered:
		faces.append(offered_pair[1])
	for face: int in faces:
		var choices := _meld_claims(seat, hands[seat], face)
		if not _score(seat, face, ScoreMode.CHECK).is_empty():
			choices.push_front({"kind":"win"})
		for choice in choices:
			if not offered_pair.is_empty():
				choice.tile = face
			options.append(choice)
	if _can_offer_lock(seat) and options.any(func(option): return option.kind=="win"):
		options.append({"kind":"pass_lock"})
	return options

func _can_offer_lock(seat: int) -> bool:
	return not rob_kong and not powers[seat].get("lock_offered",false) and Effects.active(self,seat,"pass_lock")

# The choice is a pass, independent of which opponent takes the discard.
# Only adjudication consumes the first opportunity. Polls and invalid win
# divisions must never change a player's hand or their remaining opportunity.
func _settle_passes(choices: Dictionary) -> void:
	for seat in 4:
		if seat==turn or not _can_offer_lock(seat) or not claims(seat).has({"kind":"pass_lock"}):
			continue
		var p: Dictionary = powers[seat]
		p.lock_offered = true
		if choices.get(seat,{})!={"kind":"pass_lock"}:
			continue
		var card := ability(seat,"pass_lock")
		p.lock_until = p.active_draws+Augments.trait_for(card,"pass_lock").draws
		p.bench.fill(-1)
		Technique.refresh(self,seat)
		augment_triggered.emit(seat,card,Augments.CARDS[card].title+" · 过胡锁手",[],[])

func _meld_claims(seat: int, hand: Array, face: int) -> Array:
	var options := []
	if listening(seat) or rob_kong or wall.is_empty():
		return options
	if hand.count(face) >= 3:
		options.append({"kind": "kong"})
	if hand.count(face) >= 2:
		options.append({"kind": "pung"})
	var ordinary := Actions.may_chow(self,seat)
	if ordinary or powers[seat].has("technique"):
		for first in Tiles.chow_starts(hand, face):
			if ordinary or Technique.matches_chow(self,seat,face,first):
				options.append({"kind": "chow", "first": first})
	return options

func own_kongs() -> Array:
	var options := []
	if phase != Phase.DISCARD or drawn < 0 or wall.is_empty() or powers[turn].dance_finished or listening(turn):
		return options
	for tile in range(34):
		if hands[turn].count(tile) >= 4:
			options.append({"kind": "concealed", "tile": tile})
	for meld in melds[turn]:
		if not claims_blocked(turn) and meld.kind == "pung" and hands[turn].has(meld.tiles[0]):
			options.append({"kind": "added", "tile": meld.tiles[0]})
	return options

func declare_kong(option: Dictionary) -> bool:
	if not own_kongs().has(option):
		return false
	var tile: int = option.tile
	if option.kind == "added":
		offered = tile
		drawn = -1
		rob_kong = true
		phase = Phase.CLAIM
		last_play = seat_name(turn) + "申报补杠" + Tiles.title(tile)
	else:
		for i in range(4):
			_remove_tile(turn, tile)
		melds[turn].append({"kind": "concealed", "tiles": [tile, tile, tile, tile]})
		_on_meld(turn, melds[turn].back())
		last_play = seat_name(turn) + "暗杠"
		_draw(turn, true)
	return true

# Resolve all choices together. Equal priority follows distance from the discarder.
func resolve(choices: Dictionary, win_indices: Dictionary = {}) -> void:
	if phase != Phase.CLAIM:
		return
	var best := {"kind": "pass"}
	var claimant := -1
	var score := {}
	for distance in range(1, 4):
		var seat := (turn + distance) % 4
		var choice: Dictionary = choices.get(seat, {})
		var kind: String = choice.get("kind", "pass")
		if PRIORITY.get(kind, 0) <= PRIORITY[best.kind]:
			continue
		if claims_blocked(seat):
			continue
		var face: int = choice.get("tile", offered)
		if offered<0 or (offered_pair.is_empty() and face!=offered):
			continue
		var target := choice.duplicate()
		if not offered_pair.is_empty():
			if not target.has("tile") or not offered_pair.has(face):
				continue
			target.erase("tile")
		if kind == "win":
			if target != {"kind":"win"}:
				continue
			score = _settlement_score(seat, face, win_indices.get(seat, -1))
			if score.is_empty():
				if win_indices.get(seat, -1) != -1 and not _score(seat, face).is_empty():
					return # Keep a valid win pending if the selected division is stale.
				continue
			best = choice
			claimant = seat
			break
		if _meld_claims(seat, hands[seat], face).has(target):
			best = choice
			claimant = seat
	if best.kind!="win":
		_settle_passes(choices)
	offered = best.get("tile", offered)
	offered_pair.clear()
	if best.kind == "win":
		if rob_kong:
			_remove_tile(turn, offered)
			_end_pair_after_kong(turn)
		else:
			winning_river_index = rivers[turn].rfind(offered)
			rivers[turn].remove_at(winning_river_index)
		hands[claimant].append(offered)
		hands[claimant].sort()
		_finish_win(claimant, turn, score)
	elif rob_kong:
		for meld in melds[turn]:
			if meld.kind == "pung" and meld.tiles[0] == offered:
				meld.kind = "added"
				meld.tiles.append(offered)
				_on_meld(turn, meld)
				break
		_remove_tile(turn, offered)
		Technique.refresh(self,turn)
		last_play = seat_name(turn) + "补杠" + Tiles.title(offered)
		_draw(turn, true)
	elif claimant == -1:
		_draw((turn + 1) % 4)
	else:
		rivers[turn].remove_at(rivers[turn].rfind(offered))
		last_river_seat = -1
		var tiles := [offered, offered, offered]
		if best.kind == "chow":
			tiles = [best.first, best.first + 1, best.first + 2]
		elif best.kind == "kong":
			tiles.append(offered)
		var from_hand := tiles.duplicate()
		from_hand.erase(offered)
		for tile in from_hand:
			_remove_tile(claimant, tile)
		Effects.emit(self,turn,"on_discard_claimed",{"tile":offered,"source":claimant})
		melds[claimant].append({"kind": best.kind, "tiles": tiles})
		_on_meld(claimant, melds[claimant].back())
		turn = claimant
		last_play = seat_name(turn) + {"pung":"碰", "kong":"明杠", "chow":"吃"}[best.kind] + Tiles.title(offered)
		offered = -1
		drawn = -1
		phase = Phase.DISCARD
		if best.kind == "kong":
			_draw(turn, true)
		elif best.kind == "pung":
			Actions.after_pung(self)

func _on_meld(seat: int, meld: Dictionary) -> void:
	meld_discard = true
	var reward := Effects.meld(self,seat,meld)
	Technique.refresh(self,seat)
	meld_formed.emit(seat, meld)
	if reward:
		var e := technique_for(seat)
		technique_resolved.emit(seat,"%s · +%d 番"%[e.get("bonus_name",e.name),e.value],[])

func convert_to_wildcard(face: int, bench_slot := -1) -> bool:
	return Actions.convert_to_wildcard(self,face,bench_slot)

func begin_carry() -> bool:
	return Actions.begin_carry(self)

func confirm_carry(selected: Array) -> bool:
	return Actions.confirm_carry(self,selected)

# A robbed added kong or an exhausted supplement ends the hand without
# the normal paired discard. Keep the extra pickup out of next hand's carry.
func _end_pair_after_kong(seat: int) -> void:
	if double_draws.is_empty(): return
	var hand: Array = hands[seat]
	if hand.size()+3*melds[seat].size()==14:
		for i in range(double_draws.size()-1,-1,-1):
			var face: int = double_draws[i]
			if hand.count(face)>powers[seat].locked_tiles.count(face):
				_set_aside(seat,face)
				return
		# Both incoming copies might already have gone into kongs.
		var playable := Decisions.playable(self,seat)
		_set_aside(seat,playable.back() if not playable.is_empty() else hand.back())
	else:
		double_draws.clear()
		supplement_for_pair = false

func _set_aside(seat: int, face: int) -> void:
	_remove_tile(seat,face,hands[seat].count(face)==powers[seat].locked_tiles.count(face))
	double_draws.clear()
	supplement_for_pair = false

func _finish_win(seat: int, payer: int, score: Dictionary) -> void:
	winner = seat
	winning_tile = drawn if payer == -1 else offered
	phase = Phase.FINISHED
	winning_score = score
	# A winning prediction can be revealed only after the win is committed.
	# An unrelated winning tile leaves both the choice and the decoy private.
	if powers[seat].get("technique",{}).has("truth") and Technique.bonus(self,seat,winning_tile)>0:
		var e := technique_for(seat)
		technique_resolved.emit(seat,"%s · +%d 番"%[e.get("bonus_name",e.name),e.value],[winning_tile])
	var fan: int = score.fan
	var method := "自摸" if payer == -1 else ("抢杠胡" if rob_kong else "点胡")
	result = "%s · %d 番" % [method, fan]
	for other in range(4):
		scores[other] += 24 if other == seat else -8
	if payer == -1:
		for other in range(4):
			scores[other] += fan * 3 if other == seat else -fan
		payment = "三家各付 %d 分，赢家共得 %d 分" % [fan + 8, (fan + 8) * 3]
	else:
		scores[seat] += fan
		scores[payer] -= fan
		payment = "%s付 %d 分，另外两家各付 8 分" % [seat_name(payer), fan + 8]
	Effects.finish(self)

# One hand's net transfers, independent of any scores carried in from earlier hands.
func hand_result() -> Dictionary:
	if phase != Phase.FINISHED or number == 0:
		return {}
	var delta := []
	for seat in range(4):
		delta.append(scores[seat] - opening_scores[seat])
	var record := {"winner":winner,"result":result,"delta":delta,"payment":payment,
		"details":winning_score.get("details",{}),"tile":winning_tile,
		"hand":[] if winner < 0 else hands[winner].duplicate()}
	if not characters.has(0):
		record.characters = characters.duplicate()
	return record

func _contains_tiles(pool: Array, selected: Array) -> bool:
	var remaining := pool.duplicate()
	for face in selected:
		if not remaining.has(face):
			return false
		remaining.erase(face)
	return true

func reforge_limit() -> int:
	return Augments.trait_for(effect_card,"reforge").get("count",7)

func reforge(selected: Array) -> bool:
	return Actions.reforge(self,selected)

func exchange_pick(pool_index: int, hand_index := -1) -> bool:
	return Actions.exchange_pick(self,pool_index,hand_index)

func needs_exchange_draw() -> bool:
	return Actions.needs_exchange_draw(self)

func finish_exchange() -> bool:
	return Actions.finish_exchange(self)

func set_bench(slot: int, face: int, seat := 0) -> bool:
	return Actions.set_bench(self,slot,face,seat)

func _roll_bench(seat := 0) -> void:
	Actions.roll_bench(self,seat)

func _replace_hand_tile(seat: int, index: int, after: int) -> void:
	var hand: Array = hands[seat]
	var before: int = hand[index]
	if after == before:
		return
	var copy := hand.slice(0,index).count(before)
	var power: Dictionary = powers[seat]
	var lock_index: int = power.locked_tiles.find(before)
	if copy < power.locked_tiles.count(before):
		power.locked_tiles[lock_index] = after
	var bench_copy := copy
	for slot in range(power.bench.size()):
		if power.bench[slot] == before:
			if bench_copy == 0:
				power.bench[slot] = after
				break
			bench_copy -= 1
	if seat == turn and phase == Phase.DISCARD:
		if index == hand.rfind(drawn):
			drawn = after
		var right := hand.count(before)-1-copy
		for i in range(double_draws.size()-1,-1,-1):
			if double_draws[i] == before:
				if right == 0:
					double_draws[i] = after
					break
				right -= 1
	hand[index] = after
	Technique.refresh(self,seat)

func _remove_tile(seat: int, face: int, use_lock := true) -> void:
	hands[seat].erase(face)
	if use_lock:
		powers[seat].locked_tiles.erase(face)
	if powers[seat].bench.has(face) and hands[seat].count(face) < powers[seat].bench.count(face):
		powers[seat].bench[powers[seat].bench.find(face)] = -1

# These plans use only the bot's own tiles, exposed groups and the wall count.
enum BotPattern { STANDARD, SEVEN_PAIRS, ALL_PUNGS, PURE_SUIT, MIXED_SUIT }

func _bot_plan(seat: int) -> Dictionary:
	var plan := {"pattern":BotPattern.STANDARD, "suit":-1}
	if wall.size() < 24 or powers[seat].dance_finished:
		return plan
	var pairs := 0
	var sets := 0
	var paired_faces := 0
	var suits := [0,0,0,0]
	var exposed := [0,0,0,0]
	var chow := false
	var counts := Tiles.counts(hands[seat])
	for tile in range(34):
		if tile == scoring_wildcard(seat):
			continue
		var n := counts[tile]
		suits[tile / 9] += n
		pairs += n / 2
		paired_faces += int(n >= 2)
		sets += int(n >= 3)
	for meld in melds[seat]:
		var family: int = int(meld.tiles[0]) / 9
		exposed[family] += 1
		suits[family] += 3
		chow = chow or meld.kind == "chow"
		sets += int(meld.kind != "chow")
	var suit := 0
	for i in [1,2]:
		if suits[i] > suits[suit]:
			suit = i
	var suit_allowed: bool = exposed[suit] + exposed[3] == melds[seat].size()
	if suit_allowed and exposed[3] == 0 and suits[suit] >= 9:
		plan.pattern = BotPattern.PURE_SUIT
		plan.suit = suit
	elif melds[seat].is_empty() and pairs >= 4 and (sets <= 1 or pairs >= 5):
		plan.pattern = BotPattern.SEVEN_PAIRS
	elif not chow and sets >= 1 and paired_faces + melds[seat].size() >= 4:
		plan.pattern = BotPattern.ALL_PUNGS
	elif suit_allowed and suits[suit] >= 6 and suits[3] >= 2 and suits[suit] + suits[3] >= 10:
		plan.pattern = BotPattern.MIXED_SUIT
		plan.suit = suit
	return plan

func _bot_wants_suit(plan: Dictionary, tile: int) -> bool:
	return tile / 9 == plan.suit or (plan.pattern == BotPattern.MIXED_SUIT and tile >= 27)

func bot_kongs() -> Array:
	var options := own_kongs()
	if options.is_empty():
		return options
	if hard_bot(turn):
		return HardBot.new(self,turn,Decisions.risk(self,turn)).kongs(options)
	var plan := _bot_plan(turn)
	if plan.pattern == BotPattern.SEVEN_PAIRS:
		return []
	if plan.suit >= 0:
		return options.filter(func(option): return _bot_wants_suit(plan,option.tile))
	return options

func bot_accepts_win(seat: int, payer: int, fan: int) -> bool:
	if hard_bot(seat):
		return HardBot.accepts_win(self,seat,payer,fan)
	return normal_accepts_win(seat,payer,fan)

func normal_accepts_win(seat: int, payer: int, fan: int) -> bool:
	if fan<1: return false
	if fan>=BOT_MIN_FAN or (payer<0 and pass_locked(seat)): return true
	if number!=5 or not characters[seat]: return false
	var projected: int = scores[seat]+24+fan*(3 if payer<0 else 1)
	for other in 4:
		if other==seat: continue
		var loss := 8+(fan if payer<0 or payer==other else 0)
		if projected<=scores[other]-loss: return false
	return true

func bot_self_win() -> bool:
	if hard_bot(turn):
		return can_self_win() and bot_accepts_win(turn,-1,_score(turn).fan)
	if number!=5 or not characters[turn]:
		return can_self_win(1 if pass_locked(turn) else BOT_MIN_FAN)
	return can_self_win() and bot_accepts_win(turn,-1,_score(turn).fan)

func bot_claim(seat: int) -> Dictionary:
	var options := claims(seat)
	if options.is_empty():
		return {}
	if hard_bot(seat):
		return HardBot.new(self,seat,{}).claim(options)
	var plan := _bot_plan(seat)
	var best := {}
	var best_fan := -1
	for option in options:
		var face: int = option.get("tile",offered)
		if option.kind == "win":
			var fan: int = _score(seat,face).fan
			if not bot_accepts_win(seat,turn,fan):
				continue
			if fan > best_fan:
				best = option
				best_fan = fan
			continue
		if option.kind=="pass_lock":
			if best_fan<0 and wall.size()>=4: best = option
			continue
		if option.kind=="chow" and Technique.matches_chow(self,seat,face,option.first):
			if PRIORITY[best.get("kind","pass")]<=PRIORITY.chow:
				best = option
			continue
		if plan.pattern == BotPattern.SEVEN_PAIRS or (plan.pattern == BotPattern.ALL_PUNGS and option.kind == "chow"):
			continue
		if plan.suit >= 0 and not _bot_wants_suit(plan,face):
			continue
		if PRIORITY[option.kind] > PRIORITY.get(best.get("kind", "pass"), 0):
			best = option
	return best

func bot_discard(exclude_one := -1) -> int:
	if hard_bot(turn):
		var tiles := HardBot.new(self,turn,Decisions.risk(self,turn)).discards()
		if exclude_one>=0:
			tiles.erase(exclude_one)
		return tiles[0]
	var hand: Array = hands[turn]
	if exclude_one >= 0:
		hand = hand.duplicate()
		hand.erase(exclude_one)
	var count := Tiles.counts(hand)
	var playable := hand
	if not meld_discard and not powers[turn].locked_tiles.is_empty():
		playable = hand.duplicate()
		for face in powers[turn].locked_tiles:
			playable.erase(face)
	if has_ability(turn,"recommend"):
		var hints := recommended_discards(turn).duplicate()
		if exclude_one >= 0:
			hints.erase(exclude_one)
		for hint in hints:
			if playable.has(hint):
				return hint
	var plan := _bot_plan(turn)
	var joker := scoring_wildcard(turn)
	var avoid_wildcard := playable.count(joker) < playable.size()
	var lowest := INF
	var selected: int = playable[0]
	for tile: int in playable:
		if tile == joker and avoid_wildcard:
			continue
		var value := float(count[tile] - 1) * 3.0
		if plan.suit >= 0 and _bot_wants_suit(plan,tile):
			value += 6.0
		if plan.pattern == BotPattern.SEVEN_PAIRS:
			value = 8.0 if count[tile] % 2 == 0 else 0.0
		elif tile < 27 and plan.pattern != BotPattern.ALL_PUNGS:
			for offset in [-2, -1, 1, 2]:
				var other: int = tile + offset
				if other >= 0 and other < 27 and other / 9 == tile / 9 and count[other] > 0:
					value += 1.5 if absi(offset) == 1 else 0.7
		value += rng.randf() * 0.2
		if value < lowest:
			lowest = value
			selected = tile
	return selected
