extends "res://tests/fixtures/augment_cases.gd"

const Draft = preload("res://game/augments/draft.gd")
var extra: int
var trade: int

func _initialize() -> void:
	reject([{"on":"on_draft","action":"redraft","start":3}])
	reject([{"on":"on_draft","action":"extra_reroll","count":2}])
	extra = add_pack_card("extra",[{"on":"on_draft","action":"extra_reroll"}],"silver")
	trade = add_pack_card("trade",[{"on":"on_draft","action":"redraft","start":4}],"prismatic")
	_refresh()
	_replacements()
	finish("Extra draft and same-tier replacement")

func _refresh() -> void:
	var s := MatchState.new()
	s.game.augment_pools[0] = [extra]
	s.game.powers[0].augment = extra
	s.game.rng.seed = 145
	s.game.start_hand()
	s.draft_data.plan = [0,2,2]
	s.draft()
	var seed_before: int = s.game.rng.state
	var old := s.offers[0].duplicate() as Array
	check(s.draft_data.reserve[0].size()==4 and s.draft_data.reserve[1].size()==3,"one private bonus")
	for slot in [2,0]:
		check(s.move(0,{"op":"reroll","value":slot}),"first refresh")
		check(not old.has(s.offers[0][slot]),"fresh")
		old.append(s.offers[0][slot])
	check(s.view(0).extra_slots==[0,2] and s.view(1).extra_slots.is_empty(),"shared bonus across spent slots")
	var copy := MatchState.new()
	check(copy.restore(s.save()),"save unspent")
	check(copy.move(0,{"op":"reroll","value":2}) and copy.view(0).rerolls==[false,true,false],"spend bonus")
	check(not copy.move(0,{"op":"reroll","value":0}) and not copy.move(0,{"op":"reroll","value":2}),"can't spend twice")
	check(copy.move(0,{"op":"reroll","value":1}) and copy.game.rng.state==seed_before,"all rerolls preallocated")
	s.game.start_hand()
	s.draft()
	check(s.draft_data.extra[0]==0,"unused bonus expires")
	s.draft_data.erase("extra")
	s.draft_data.erase("trades")
	check(s.view(0).extra_slots.is_empty() and s.move(0,{"op":"reroll","value":0}) and not s.move(0,{"op":"reroll","value":0}),"legacy defaults")

func _between() -> MatchState:
	var s := MatchState.new()
	s.game.rng.seed = 152
	s.game.augment_pools[0] = [Cards.Id.SAVINGS,Cards.Id.SWAP_DOTS,trade]
	s.game.powers[0].augment = Cards.Id.SAVINGS
	s.game.number = 2
	s._start_hand()
	s.game.phase = Round.Phase.FINISHED
	Effects.finish(s.game)
	s.advance()
	return s

func _replacements() -> void:
	var s := _between()
	var view: Dictionary = s.view(0).trade
	var stamp := s.game.rng.state
	var old := Cards.Id.SAVINGS
	check(view.choices==[old,Cards.Id.SWAP_DOTS] and not s.view(1).has("trade"),"only other held cards visible, owner only")
	var saved := s.save()
	check(not s.move(0,{"op":"redraft","value":trade}) and not s.move(1,{"op":"redraft","value":old}) and s.save()==saved,"cannot replace itself or another seat")
	check(s.move(0,{"op":"redraft","value":old}) and not s.move(0,{"op":"redraft","value":Cards.Id.SWAP_DOTS}),"choose outgoing once")
	view = s.view(0).trade
	check(view.target==old and view.choices.size()==3,"three choices")
	for candidate in view.choices:
		check(Cards.CARDS[candidate].tier==Cards.CARDS[old].tier and old!=candidate and candidate!=extra and Cards.can_add([trade,Cards.Id.SWAP_DOTS],candidate),"same tier, legal and new")
	var copy := MatchState.new()
	check(copy.restore(s.save()) and copy.view(0).trade==view,"offers persist")
	check(not copy.move(0,{"op":"replace","value":trade}) and copy.move(0,{"op":"replace","value":view.choices[0]}),"only displayed choices")
	check(copy.game.rng.state==stamp and not copy.game.powers[0].abilities.has(old) and copy.game.powers[0].augment==view.choices[0],"old state removed, rng preserved")
	check(not copy.move(0,{"op":"replace","value":view.choices[1]}) and not copy.view(0).has("trade"),"no double-spend")
	for seat in 4: check(copy.move(seat,{"op":"next"}),"next round")
	var incoming: int = view.choices[0]
	while copy.game.phase==Round.Phase.SUIT:
		var actor := copy.game.actor()
		check(copy.move(actor,copy.bot_command(actor)),"new predeal choice")
	check(copy.game.number==4 and copy.game.powers[0].abilities[incoming].acquired==4 and not copy.game.powers[0].abilities.has(old),"new card acquired")
	Draft.between(copy.game,Cards.official_ids,copy.draft_data,5)
	check(Draft.trade_view(copy.draft_data,0).is_empty(),"once per match")
	check(s.move(0,{"op":"replace","value":-1}) and s.game.has_card(0,old) and not s.view(0).has("trade"),"decline preserves card")
	s.game.number = 4
	Draft.between(s.game,Cards.official_ids,s.draft_data,5)
	check(s.view(0).trade.target==0 and s.move(0,{"op":"redraft","value":-1}),"next opportunity")
	s.game.number = 5
	Draft.between(s.game,Cards.official_ids,s.draft_data,5)
	check(not s.view(0).has("trade"),"not after last hand")
