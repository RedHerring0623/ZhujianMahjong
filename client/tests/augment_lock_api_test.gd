extends "res://tests/fixtures/augment_cases.gd"

const WAIT := [0,1,2,9,10,11,18,19,20,27,31,31,31]
const LOCK := {"kind":"pass_lock"}
var id: int

func _setup() -> MatchState:
	var s := MatchState.new()
	var g := s.game
	g.augment_pools[0] = [id,Cards.Id.RECONSIDER,Cards.Id.TRICK_BAG]
	g.powers[0].augment = id
	g.rng.seed = 1
	s._start_hand()
	g.hands = [WAIT.duplicate(),[6,6,5,5],[],[]]
	g.powers[0].bench = [27,-1]
	g.powers[0].active_draws = 4
	g.wildcard = 33
	g.wall = [9,7,12,15,6,5]
	g.drawn = -1
	g.phase = Round.Phase.CLAIM
	g.turn = 3
	g.rivers[3] = [27]
	g.offered = 27
	return s

func _initialize() -> void:
	reject([{"on":"on_claim","action":"pass_lock","draws":0}])
	reject([{"on":"on_claim","action":"pass_lock","draws":2},{"on":"before_draw","action":"double_draw"}])
	id = add_pack_card("lock",[{"on":"on_claim","action":"pass_lock","draws":3,"if":{"closed":true}}])
	for card in [Cards.Id.SOLO,Cards.Id.HEROIC,Cards.Id.LAST_DANCE,Cards.Id.RIGHT_ON_TIME]:
		check(not Cards.can_add([id],card) and not Cards.can_add([card],id),"symmetric lock conflict")
	var state := _setup()
	var g := state.game
	var choices := g.claims(0)
	check(choices.has(LOCK) and choices.has({"kind":"win"}) and choices==g.claims(0),"polling preserves legal choices")
	check(not state.move(0,{"op":"claim","value":choices.find(LOCK),"extra":0}),"no division for pass")
	check(state.move(0,{"op":"claim","value":choices.find(LOCK)}),"choose pass")
	var s := MatchState.new()
	check(s.restore(state.save()),"restore pending pass")
	s.advance()
	g = s.game
	check(g.pass_locked(0) and g.listening(0) and not g.powers[0].get("listening",false) and not Decisions.can_withdraw(g,0),"lock does not declare or allow withdrawal")
	check(g.double_draws==[5,6] and not g.can_self_win() and g.powers[0].bench==[-1,-1],"first pair and bench")
	check(not g.discard_pair([5,27]) and g.discard_pickup(),"both must leave")
	check(g.claims(1).has({"kind":"pung","tile":5}) and g.claims(1).has({"kind":"pung","tile":6}),"each may be claimed")
	g.resolve({1:{"kind":"pung","tile":6}})
	check(g.hands[0]==WAIT and g.rivers[0]==[5],"claimed discard cannot alter lock")
	g._draw(0)
	check(g.double_draws==[15,12] and g.discard_pickup(),"second pair")
	g._draw(0)
	check(g.double_draws==[7,9] and g.discard_pickup(),"third pair")
	g.wall = [27,21]
	g._draw(0)
	check(g.double_draws.is_empty() and g.drawn==21 and g.discard_pickup(),"fourth single")
	g.turn = 1
	g.offered = 27
	check(g.claims(0).is_empty() and not g.may_claim_win(0),"lock outlasts double draw")
	g._draw(0)
	check(g.can_self_win() and not g._score(0).details.has(Cards.CARDS[Cards.Id.RECONSIDER].title),"self win retains original hand, no fake listen bonus")
	for pair in [[27,5],[5,27],[34,27,5],[27]]:
		s = _setup()
		g = s.game
		g.wall = pair.duplicate()
		g.resolve({0:LOCK})
		check(g.can_self_win() and g.self_win() and g.winning_tile==27 and g.hands[0].size()==14,"either winning face, flowers and last tile "+str(pair))
	s = _setup()
	g = s.game
	g.resolve({})
	g.turn = 3
	g.hands[0] = WAIT.duplicate()
	g.phase = Round.Phase.CLAIM
	g.offered = 27
	check(not g.claims(0).has(LOCK) and g.claims(0).has({"kind":"win"}),"ordinary pass consumes first offer")
	s = _setup()
	g = s.game
	g.rob_kong = true
	check(not g.claims(0).has(LOCK),"no rob-kong trigger")
	g.rob_kong = false
	g.offered = 5
	g.resolve({0:LOCK})
	check(not g.pass_locked(0) and not g.powers[0].get("lock_offered",false),"forged pass ignored")
	s = _setup()
	g = s.game
	g.hands[1] = [27,27]
	g.resolve({0:LOCK,1:{"kind":"pung"}})
	check(g.pass_locked(0) and g.turn==1 and g.melds[1].size()==1,"pass respects other priority")
	finish("Declined-win lock and paired discard arbitration")
