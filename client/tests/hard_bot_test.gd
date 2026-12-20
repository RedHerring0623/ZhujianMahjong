extends "res://tests/fixtures/augment_cases.gd"

const OPEN := [0,1,2,3,4,5,12,13,21,22,23,30,31,31]
const HIDDEN := [0,1,2,3,4,5,9,10,11,18,19,20,30]

func _initialize() -> void:
	for seat in 4:
		_observer(seat)
		_melds(seat)
		_powers(seat)
		_listening(seat)
	_draft()
	_saves()
	_win_policy()
	_styles()
	finish("Hard bot tactics, public information, packs and checkpoints")

func _table(seat: int, held: Array, ids := []) -> MatchState:
	var s := MatchState.new()
	s.stage = "play"
	var g := s.game
	g.rng.seed=123
	g.start_hand()
	g.turn = seat
	g.bot_levels.fill(1)
	g.wildcard = 33
	g.drawn = held.back()
	g.opening_draw = false
	g.hands[seat]=held.duplicate()
	g.flowers[seat]=[]
	g.augment_pools[seat]=ids
	return s

func _observer(seat: int) -> void:
	var state := _table(seat,OPEN)
	var g := state.game
	var rival := (seat+1)%4
	var seed_before := g.rng.state
	var cmd := state.bot_command(seat)
	check(cmd=={"op":"discard","value":30},"drop the isolated wind to wait on two ranks")
	g.wall.reverse()
	g.hands[rival]=HIDDEN.duplicate()
	g.powers[rival].bonus=500
	check(state.bot_command(seat)==cmd and g.rng.state==seed_before,"wall, concealed tiles, counters and match RNG stay private")
	g.augment_pools[rival]=[Cards.Id.OPEN_HAND]
	check(g.bot_discard()!=30,"avoid a confirmed deal-in to a revealed hand")
	g.augment_pools[rival]=[]
	g.augment_pools[seat]=[Cards.Id.TEST_WATERS]
	var probe := state.bot_command(seat)
	check(probe=={"op":"probe","value":30} and g.powers[seat].probes.is_empty(),"ask before using the exact risk")
	check(state.move(seat,probe) and g.bot_discard()!=30,"a paid-for answer now influences play")
	g.augment_pools[seat]=[]
	g.characters[rival]=4
	g.powers[rival].technique={"kind":"predict_wait","faces":[11,16],"truth":11}
	g.powers[rival].listening=true
	var with_riddle := g.bot_discard()
	g.powers[rival].technique.truth=16
	check(g.bot_discard()==with_riddle,"secret decoy is not observable")
	var p = Round.HardBot.new(g,seat,{})
	var complete: int = p.unseen[11]
	g.rivers[rival]=[11,11,11]
	var after = Round.HardBot.new(g,seat,{})
	check(after.unseen[11]==complete-3 and after.danger[11]>0,"public copies reduce outs without guaranteeing safety")
	g.wall=g.wall.slice(0,14)
	g.scores[seat]=70
	g.number=5
	g.multiplayer_names=["甲","乙","丙","丁"]
	var defend = Round.HardBot.new(g,seat,{})
	g.scores[seat]=-70
	var attack = Round.HardBot.new(g,seat,{})
	check(defend.caution>attack.caution and attack.value>defend.value,"standings change the risk and fan tradeoff")

func _melds(seat: int) -> void:
	var s := _table(seat,[0,0,1,1,4,4,11,11,12,12,22,22,30])
	var g := s.game
	g.phase=Round.Phase.CLAIM
	g.turn=(seat+3)%4
	g.offered=2
	g.rivers[g.turn]=[2]
	check(not g.claims(seat).is_empty() and g.bot_claim(seat).is_empty(),"keep six pairs instead of opening")
	g.hands[seat]=[0,1,2,6,7,8,11,12,18,19,20,28,31]
	g.offered=13
	g.rivers[g.turn]=[13]
	check(g.bot_claim(seat).get("kind")=="chow","chow can reduce the distance")
	g.phase=Round.Phase.DISCARD
	g.turn=seat
	g.hands[seat]=[0,0,0,0,4,4,6,6,11,11,13,13,22,29]
	g.drawn=29
	check(not g.own_kongs().is_empty() and g.bot_kongs().is_empty(),"reject a kong that breaks seven pairs")

func _powers(seat: int) -> void:
	var s := _table(seat,OPEN+[29],[Cards.Id.HEROIC])
	var g := s.game
	g.double_draws=[29,30]
	g.powers[seat].locked_tiles=[30]
	var cmd := s.bot_command(seat)
	check(cmd.op=="discard_pair" and not cmd.tiles.has(30) and s.move(seat,cmd),"respect both legal copies and locks")
	var kept := OPEN.duplicate()
	kept.erase(30)
	s=_table(seat,kept,[Cards.Id.STARGAZE])
	g=s.game
	g.phase=Round.Phase.STARGAZE
	g.wall=[6,9,24,11,5,28,29]
	g.drawn=-1
	cmd=s.bot_command(seat)
	check(cmd.op=="stargaze" and g.wall_preview()[cmd.tiles[0]]==11,"select a winning tile from an authorized preview")
	g.wall[0]=33
	check(s.bot_command(seat)==cmd and s.move(seat,cmd) and g.bot_self_win(),"a tile below the preview has no effect")
	s=_table(seat,[0,1,2,6,7,8,18,19,20,9,9,9,28,29],[Cards.Id.COPY])
	cmd=s.bot_command(seat)
	check(cmd.op=="item" and s.move(seat,cmd) and s.game.can_self_win(),"use a deterministic item for a legal self draw")
	s=_table(seat,kept,[Cards.Id.GRAB_BAG])
	g=s.game
	g.effect_seat=seat
	g.effect_card=Cards.Id.GRAB_BAG
	g.phase=Round.Phase.EXCHANGE
	g.powers[seat].exchange_pool=[33,26,0,29,30]
	for step in 20:
		cmd=s.bot_command(seat)
		check(s.move(seat,cmd),"valid repeated exchange")
		if cmd.op=="finish_exchange": break
	check(g.phase!=Round.Phase.EXCHANGE and g.hands[seat].has(33),"exchange stops with a better hand")

func _listening(seat: int) -> void:
	for id in [Cards.Id.NONE,Cards.Id.STARGAZE,Cards.Id.COPY,Cards.Id.LAST_DANCE,Cards.Id.RIGHT_ON_TIME]:
		var s := _table(seat,OPEN,[] if id==Cards.Id.NONE else [id])
		var g := s.game
		g.characters[seat]=4
		g.powers[seat].active_draws=7
		if id==Cards.Id.COPY: g._set_item_wait(seat,id,1)
		var cmd := s.bot_command(seat)
		var commit: bool = id in [Cards.Id.NONE,Cards.Id.RIGHT_ON_TIME]
		check(cmd.op==("technique" if commit else "discard") and s.move(seat,cmd)
			and g.listening(seat)==commit,"prediction weighs the next draw or edit before locking")

func _styles() -> void:
	# Same position and card pool. Only the character, then the score, changes.
	var g := _table(0,[1,2,2,2,3,5,9,13,14,15,15,16,18,27]).game
	g.number=5
	g.multiplayer_names=["东","南","西","北"]
	g.rivers=[[],[9,13,18,13,20,26,11,31,30],[29,17,30,11,2,21,0,19],[7,32,29,20,23,11,27,28,0]]
	g.powers[1].listening=true
	g.wall.resize(62)
	g.characters[0]=2
	check(g.bot_discard()==27,"speed favors cutting the lone wind")
	g.characters[0]=3
	check(g.bot_discard()==9,"defense favors a face already discarded by the ready rival")
	g.characters[0]=0
	g.scores=[75,-25,-25,-25]
	check(g.bot_discard()==9,"protect the last-hand lead")
	g.scores=[-75,25,25,25]
	check(g.bot_discard()==27,"chase a last-hand deficit")
	g=_table(0,[3,3,5,5,9,18,19,19,20,21,23,24,30]).game
	g.phase=Round.Phase.CLAIM
	g.turn=3
	g.offered=4
	g.rivers[3]=[4]
	for hero in Round.Characters.ROSTER:
		g.characters[0]=hero
		var action := g.bot_claim(0)
		check(action==({"kind":"chow","first":3} if hero==2 else {}),"character changes a marginal chow")

func _draft() -> void:
	var copy := add_pack_card("botdraw",[{"on":"before_draw","action":"guided_draw"}])
	var s := MatchState.new()
	s.game.rng.seed=77
	s.draft()
	s.offers[0]=[Cards.Id.ALARM,copy,Cards.Id.ONES]
	check(s.bot_command(0)=={"op":"pick","value":Cards.Id.ALARM},"normal keeps the original first choice")
	s.game.bot_levels[0]=1
	var cmd := s.bot_command(0)
	s.draft_data.reserve[0].reverse()
	check(cmd.op=="reroll" and cmd.value!=1 and s.bot_command(0)==cmd,"preserve the best offer without peeking at reserves")
	s.draft_data.spent[0]=[0,1,2]
	check(s.bot_command(0)=={"op":"pick","value":copy},"the same shared capability works for a pack")
	s.offers[0][1]=Cards.Id.GUIDED_DRAW
	check(s.bot_command(0).value==Cards.Id.GUIDED_DRAW,"same decision for the official counterpart")

func _saves() -> void:
	var s := _table(0,OPEN)
	var data: Array = Marshalls.base64_to_variant(s.save())
	var restored := MatchState.new()
	check(restored.restore(s.save()) and restored.game.hard_bot(3),"hard seats survive serialization")
	data[0].erase("bot_levels")
	check(restored.restore(Marshalls.variant_to_base64(data)) and restored.game.bot_levels==[0,0,0,0],"legacy saves use normal, even on a reused referee")
	for invalid in [[0,1],1,[1,1,1,2],[0,0,0,true],[1,1,1.0,1]]:
		data[0].bot_levels=invalid
		check(not restored.restore(Marshalls.variant_to_base64(data)),"reject invalid levels")

func _win_policy() -> void:
	var s := _table(0,OPEN)
	var g := s.game
	g.number=5
	g.scores=[3,39,-20,-22]
	check(g.bot_accepts_win(0,2,4),"standard hand five is not the end of a match")
	g.multiplayer_names=["甲","乙","丙","丁"]
	g.hands[0].erase(30)
	check(g.bot_accepts_win(0,1,4) and g.bot_accepts_win(0,-1,4),"take a small win that puts us first")
	check(not g.bot_accepts_win(0,2,4),"a tie can make a better live wait worthwhile")
	g.wall.resize(3)
	check(g.bot_accepts_win(0,2,4) and not g.bot_accepts_win(0,2,0),"take a legal win on the final rotation")
