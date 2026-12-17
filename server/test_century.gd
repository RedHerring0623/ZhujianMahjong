extends "test_draft.gd"

# Drive real JSON through the referee and the same controls used by both
# local rooms and online play. Only seat 0 is human.
const Id = Cards.Id
const Round = preload("res://game/round.gd")
var actions := []
var revision := 1
var prefix := ""
var checkpoint := ""

func _run() -> void:
	for mobile in [false,true]:
		Phone.active = mobile
		prefix = "phone" if mobile else "desktop"
		await _opening()
		await _double()
		await _deadline()
		await _refresh_bonus()
		await _trade()
		await _post_pung()
		await _scout()
		await _lock_choice()
	print("Century JSON, reconnect and controls: %d checks, %d failures."%[checks,failures])
	quit(int(failures>0))

func _start(pool: Array, hand := 5) -> MatchState:
	var state := MatchState.new()
	state.game.augment_pools[0] = pool
	state.game.powers[0].augment = pool[0]
	state.game.number = hand-1
	state.game.rng.seed = 152
	state._start_hand()
	return state

func _board(state: MatchState) -> Board:
	var b := Board.new()
	revision = 1
	actions.clear()
	checkpoint = state.save()
	b.size = Phone.BASE
	b.settled_round = state.game.number
	b.room = _json({"code":"TEST","rev":revision,"game":state.view(0),"members":MEMBERS})
	b.play.connect(func(cmd): actions.append(cmd))
	root.add_child(b)
	b.set_process(false)
	return b

func _submit(b: Board, op: String) -> Dictionary:
	check(actions.size()==1 and actions.front().op==op,"single "+op+" submitted")
	if actions.is_empty(): return {}
	var result := _step(checkpoint,actions.pop_front())
	check(not result.has("error"),"referee accepts "+op+": "+str(result.get("error","")))
	if result.has("error"): return {}
	checkpoint = result.state
	revision += 1
	_present_move(b,result,revision)
	var copy := MatchState.new()
	check(copy.restore(checkpoint),"reconnect "+op)
	var restored: Dictionary = _json(copy.view(0))
	for key in ["hand","cards","progress","trade","suits","pledge","prepare","pair","rerolls","extra_slots","scoring_joker","claim_notice","risk","edits","item_waits"]:
		check(restored.get(key)==b.g.get(key),op+" same "+key+" on reconnect")
	return result

func _opening() -> void:
	var state := _start([Id.DEEP_INK,Id.SEASON_POUCH,Id.FLAWLESS_JADE])
	var b := _board(state)
	await process_frame
	_find_button(b.controls,"筒").pressed.emit()
	var result := _submit(b,"choose_suit")
	var panel := b.controls.get_node("AugmentDecision")
	var seasons := panel.get_children().filter(func(n): return n is Button)
	check(seasons.size()==4 and not result.views[1].has("suits"),"private season choice")
	await _capture(prefix+"-seasons")
	seasons[2].pressed.emit()
	result = _submit(b,"choose_suit")
	check(b.g.hand.size()==13 and b.g.pledge and not result.views[1].has("pledge"),"deal before private pledge")
	await process_frame
	var choice := b.controls.get_node("AugmentDecision")
	for l in choice.get_children():
		if l is Label: check(choice.panel.encloses(l.get_rect()),"entire pledge text fits "+str(l.get_rect()))
	await _capture(prefix+"-pledge")
	var original := int(b.g.wildcard)
	_find_button(b.controls,"封印").pressed.emit()
	result = _submit(b,"pledge")
	check(b.g.scoring_joker==-1 and b.g.hand.size()==14 and b.g.actor==0,"natural tile scoring after pledge")
	for seat in BOTS:
		check(result.views[seat].scoring_joker==original and result.views[seat].revealed[0].is_empty(),"separate scoring and hidden hand")
	await _capture(prefix+"-century")
	_find_button(b.controls,"番型表").pressed.emit()
	b.book._select(3)
	await process_frame
	await _capture(prefix+"-fans")
	check(b.cancel_action() and b.g.hand.size()==14 and actions.is_empty(),"book closes without action")
	b.free()
	await process_frame

func _deadline() -> void:
	var state := _start([Id.FIRST_STRIKE,Id.LAST_STAND,Id.ALL_IN])
	var g := state.game
	check(state.move(0,{"op":"pledge","value":1,"card":Id.ALL_IN}),"opt in before draw")
	g.powers[0].active_draws = 8
	g.powers[0].last_discard_draw = 7
	g.hands[0] = range(14)
	g.drawn = 13
	g.wildcard = 33
	g.wall = range(23)
	state.events = [[],[],[],[]]
	var b := _board(state)
	await process_frame
	check(b.hint().contains("本次出牌后") and b.g.progress[str(Id.ALL_IN)].contains("8 / 8"),"eighth draw shown privately")
	check(b.g.progress[str(Id.FIRST_STRIKE)].contains("已过第 5 摸"),"expired speed bonus")
	var other: Dictionary = _json(state.view(1))
	check(not other.has("claim_notice") and other.progress.is_empty(),"opponent has no information on the pledge")
	b.g.risk = {"warning":true}
	check(b.hint().begins_with("有险") and b.hint().contains("出牌后"),"danger and deadline shown together")
	b.g.erase("risk")
	await _capture(prefix+"-deadline")
	actions.append({"op":"item","card":Id.LAST_STAND,"value":0,"tiles":[0],"extra":1})
	_submit(b,"item")
	check(b.hint().contains("仅可自摸") and b.g.kongs.is_empty(),"item immediately changes the restriction")
	await _capture(prefix+"-self-only")
	b.free()
	await process_frame

func _double() -> void:
	var state := _start([Id.HEROIC,Id.MOON_CUP,Id.CLEAR_SPRING])
	var g := state.game
	g.hands[0] = [0,1,2,3,4,5,6,7,8,15,16,29,32]
	g.active_draws = 3
	g.wall = [2,3,5,6,8]
	g._draw(0)
	var b := _board(state)
	await process_frame
	var stars: Board.Stargaze = b.controls.get_children().filter(func(n): return n is Board.Stargaze)[0]
	check(stars.choose_one and stars.slots.size()==2,"two-card choice")
	stars.slots[1].pressed.emit()
	b.update_room(_json(b.room))
	check(stars.selected==1,"wall choice survives same revision")
	await _capture(prefix+"-moon")
	_find_button(b.controls,"确认摸入").pressed.emit()
	var result := _submit(b,"stargaze")
	check(PackedInt32Array(b.g.pair)==PackedInt32Array([6,5]),"correct double draw after reorder")
	for seat in BOTS:
		var event: Dictionary = result.views[seat].events.back()
		check(not event.has("tiles") and event.count==2 and result.views[seat].preview.is_empty(),"no leak of wall choice")
	b.free()
	await process_frame

func _refresh_bonus() -> void:
	var s := _start([Id.KEEN_EYE],1)
	s.draft_data.plan = [0,2,1]
	s.draft()
	s.run_bots(BOTS)
	var b := _board(s)
	await process_frame
	var panel := b.draft_panel
	for i in 2:
		var btn := panel.refresh_buttons[0]
		check(btn.bonus==bool(i) and not btn.disabled,"extra refresh available only after first")
		var before := panel.faces[0].card_id
		btn.pressed.emit()
		var result := _submit(b,"reroll")
		if panel.flipping: await panel.faces[0].motion.finished
		await process_frame
		check(result.views[1].extra_slots.is_empty() and panel.faces[0].card_id!=before,"refresh visible to owner only")
		if i==0:
			await _capture(prefix+"-extra")
			var offers := panel.offers.duplicate()
			_click(_find_button(panel,"番型表"))
			check(is_instance_valid(b.book) and b.book.return_text=="返回选卡","open table from draft")
			await process_frame
			b.update_room(_json(b.room))
			_click(b.book.close_button)
			check(b.book==null and actions.is_empty() and panel.offers==offers and panel.refresh_buttons[0].bonus,"book preserves offers and bonus refresh")
	check(panel.refresh_buttons[0].disabled and not panel.refresh_buttons[1].disabled,"bonus spent once")
	b.free()
	await process_frame

func _trade() -> void:
	var s := _start([Id.MONEY_TREE,Id.FLAWLESS_JADE,Id.STAR_SWAP],3)
	s.game.phase = Round.Phase.FINISHED
	s.game.result = "流局"
	Round.Effects.finish(s.game)
	s.run_bots(BOTS)
	var b := _board(s)
	await process_frame
	var panel: Board.CardPanel = b.controls.get_child(0)
	check(panel.faces.size()==2 and not panel.offers.has(Id.STAR_SWAP),"can only choose another owned card")
	panel.faces[0].pressed.emit()
	await panel.chosen
	# A request that did not reach the server must not lock the draft.
	b.retry_unconfirmed_pick()
	check(b.controls.get_child(0)!=panel and not b.controls.get_child(0).selecting,"retry after lost redraft")
	actions.clear()
	panel = b.controls.get_child(0)
	panel.faces[0].pressed.emit()
	await panel.chosen
	var result := _submit(b,"redraft")
	panel = b.controls.get_child(0)
	check(panel.faces.size()==3 and panel.offers.all(func(n):return Cards.CARDS[int(n)].tier==Cards.Tier.PRISMATIC),"three prismatic alternatives")
	for seat in BOTS: check(not result.views[seat].has("trade"),"private trade")
	await process_frame
	await _capture(prefix+"-swap")
	var incoming := int(panel.offers[1])
	_click(_find_button(panel,"番型表"))
	await process_frame
	check(b.book.return_text=="返回换卡" and b.cancel_action() and actions.is_empty() and panel.offers[1]==incoming,"inspect before accepting replacement")
	panel.faces[1].pressed.emit()
	await panel.chosen
	_submit(b,"replace")
	check(b.g.cards[0]==incoming and not b.g.has("trade"),"new pool after one swap")
	await process_frame
	_click(_find_button(b.controls,"番型表"))
	check(b.book.return_text=="返回结算" and b.cancel_action() and actions.is_empty(),"check scoring from between-hand summary")
	_find_button(b.controls,"继续下一局").pressed.emit()
	_submit(b,"next")
	check(b.g.number==4 and b.g.cards[0]==incoming,"carry new card to hand four")
	b.free()
	await process_frame

func _post_pung() -> void:
	var s := _start([Id.JADE_BAIT,Id.WORTH_WAITING,Id.QUICK_PUNG])
	var g := s.game
	g.wildcard = 33
	g.hands[0] = [0,0,2,3,4,5,6,7,8,9,11,13,16]
	g.turn = 3
	g.offered = 0
	g.rivers[3] = [0]
	g.phase = Round.Phase.CLAIM
	for seat in [1,2]: g.hands[seat] = [1,2,4,6,9,11,13,15,17,20,24,26,30]
	var b := _board(s)
	await process_frame
	_find_button(b.controls,"碰").pressed.emit()
	var result := _submit(b,"claim")
	check(b.g.prepare.pung and not result.views[2].has("prepare"),"private post-pung action")
	var panel := b.controls.get_node("AugmentDecision")
	panel._pick(0)
	panel._target(0)
	await _capture(prefix+"-pung")
	_find_button(panel,"确认使用").pressed.emit()
	result = _submit(b,"prepare")
	check(b.g.phase==Round.Phase.CONVERT and b.g.bonus==3 and b.g.hand.size()==11,"convert follows pair-making")
	check(result.views[1].events.back().before.is_empty() and result.views[1].events.back().after.is_empty(),"hidden pair conversion")
	b.free()
	await process_frame

func _next_item(b: Board, index: int) -> void:
	if Phone.active:
		_find_button(b.item_bar,"切换道具").pressed.emit()
	else:
		var select: OptionButton = b.item_bar.get_child(1)
		select.item_selected.emit(index)
	check(b.selected_item==b.g.cards[index] and not b.item_bar.toggle.disabled,"switch to available item "+str(index))
	b.item_bar.toggle.pressed.emit()

func _use(b: Board, source: int, target: int) -> void:
	var picker := b.controls.get_node("AugmentDecision")
	var i := int(picker.payload.hand.find(source))
	check(i in picker.selectable[picker.mode],"allowed source "+str(source))
	picker._pick(i)
	var option := int(picker.options.find([target]))
	check(option>=0,"allowed target "+str(target))
	picker._target(option)
	_find_button(picker,"确认使用").pressed.emit()
	var result := _submit(b,"item")
	for seat in BOTS:
		var view: Dictionary = result.views[seat]
		check(not view.has("edits") and not view.has("risk") and view.events.back().before.is_empty() and view.events.back().after.is_empty(),"private item choice and animation")

func _scout() -> void:
	var s := _start([Id.WIND_SCOUT,Id.COURTESY,Id.TREASURE_ORB])
	var g := s.game
	g.wildcard = 33
	g.hands[0] = range(14)
	g.drawn = 13
	g.hands[1] = [0,1,2,7,9,10,11,18,19,20,31,31,31]
	g.hands[2] = [3,4,5,12,13,14,21,22,23,27,27,27,29]
	g.hands[3] = [6,7,8,15,16,17,24,25,26,30,32,32,32]
	g.wall = [17,27,28,19,21,23,25,26]
	g.rivers[1] = [18,28]
	Round.Effects.emit(g,0,"on_discard_claimed",{"tile":5,"source":1})
	for seat in BOTS:
		g.powers[seat].listening = true
		Round.Effects.others(g,seat,"on_other_listen")
	s.events = [[],[],[],[]]
	var b := _board(s)
	await process_frame
	check(b.item_bar.toggle.disabled and b.g.risk.charges==3 and not b.g.risk.warning,"no free risk information")
	_find_button(b.controls,"查险").pressed.emit()
	b.controls.get_node("AugmentDecision")._pick(7)
	var result := _submit(b,"probe")
	check(b.g.risk.charges==2 and PackedInt32Array(b.g.risk.danger)==PackedInt32Array([7]),"inspect one dangerous face")
	check(_step(checkpoint,{"op":"probe","value":7,"card":Id.WIND_SCOUT}).has("error"),"cannot charge for a repeat inspection")
	for seat in BOTS:
		check(not result.views[seat].has("risk") and result.views[seat].events.is_empty(),"invisible inspection")
	await _capture(prefix+"-scout")
	b.item_bar.toggle.pressed.emit()
	_use(b,7,16)
	check(b.g.risk.danger.is_empty() and b.item_bar.toggle.disabled,"spent escape and removed danger")
	_next_item(b,1)
	_use(b,0,28)
	_next_item(b,2)
	var panel := b.controls.get_node("AugmentDecision")
	check(_find_button(panel,"复·险牌").disabled,"replay also needs a dangerous source")
	_find_button(panel,"复·下家").pressed.emit()
	await _capture(prefix+"-replay")
	_use(b,1,18)
	check(PackedInt32Array(b.g.rivers[1])==PackedInt32Array([18,28]) and b.item_bar.toggle.disabled,"both borrowed faces remain and orb is spent")
	b.hand_click(PackedInt32Array(b.g.hand).find(13),false)
	result = _submit(b,"discard")
	check(b.g.actor==0 and b.g.hand.size()==14 and b.g.risk.inspected.is_empty() and b.g.risk.charges==2,"next turn clears inspected faces but preserves unspent charges")
	check(result.views[0].events.filter(func(e): return e.kind=="draw").size()==4,"three bots and next human draw")
	b.free()
	await process_frame

func _lock_choice() -> void:
	var s := _start([Id.SNOWBOUND,Id.CLEAR_SPRING,Id.FIRST_STRIKE],3)
	var g := s.game
	# The same discard pair allows two different wins and two chows.
	g.wildcard = 33
	g.hands[0] = [1,2,9,10,11,18,19,20,27,27,31,31,31]
	g.hands[1] = [3,4,5,12,13,14,21,22,23,29,30,30,30]
	g.hands[2] = [6,7,8,15,16,17,24,25,26,28,32,32,32]
	g.hands[3] = [9,10,11,12,13,14,18,19,20,26,28,28,28]
	g.augment_pools[3] = [Id.HEROIC]
	g.powers[3].augment = Id.HEROIC
	for seat in BOTS: g.powers[seat].listening = true
	g.phase = Round.Phase.CLAIM
	g.turn = 3
	g.offered = 0
	g.offered_pair = [0,3]
	g.rivers[3] = [0,3]
	g.wall = [30,29,0,3,22,21,17,16,15,14]
	s.events = [[],[],[],[]]
	var b := _board(s)
	await process_frame
	check(b.g.claims.filter(func(c): return c.kind=="win").size()==2 and b.g.claims.filter(func(c): return c.kind=="pass_lock").size()==1,"one lock decision for two offered wins")
	if Phone.active:
		var row := b.controls.get_node("Actions")
		check(row.position.y>610 and row.get_child_count()==6,"six replies fit below the turn prompt")
		check(_find_button(row,"吃一万").accessibility_name.contains("一万起") and _find_button(row,"吃四万").accessibility_name.contains("二万起"),"full chow names remain accessible")
	await _capture(prefix+"-lock")
	_click(_find_button(b.controls,"过胡锁手"))
	var result := _submit(b,"claim")
	var discarded: Array = result.views[0].events.filter(func(e): return e.kind=="discard" and e.owner==0)
	check(discarded.size()==1 and PackedInt32Array(discarded[0].tiles)==PackedInt32Array([14,15]),"first pair auto-discarded in the same request")
	check(b.g.pass_locked and b.g.win and b.g.progress[str(Id.SNOWBOUND)].contains("还剩 1 次"),"second pair stops for a win")
	check(_find_button(b.controls,"打出两张")==null and _find_button(b.controls,"跳过自摸")!=null,"only win or skip after locking")
	var index := int(b.g.options.find_custom(func(o): return o.winning_face==0))
	check(index>=0 and b.g.options.any(func(o): return o.winning_face==3),"both new tiles can win")
	await process_frame
	_click(_find_button(b.controls,"自摸胡牌"))
	check(b.picking_win and actions.is_empty(),"inspect the two available divisions before submitting")
	b.confirm_win(index)
	result = _submit(b,"win")
	var hand: Dictionary = result.views[0].history.back()
	check(hand.winner==0 and hand.tile==0 and hand.hand.size()==14 and 3 not in PackedInt32Array(hand.hand),"settle chosen tile and remove spare")
	check(hand.details.get("清泉见底")==6 and hand.details.get("先声夺人")==8,"both card bonuses retained")
	b.free()
	await process_frame
