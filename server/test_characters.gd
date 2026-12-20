extends "res://tests/fixtures/augment_cases.gd"

const Referee = preload("match.gd")
const NAMES := ["东","南","西","北"]
const WAIT := [0,1,2,6,7,8,12,14,19,20,21,27,27]

func _initialize() -> void:
	_pick()
	_contest()
	_visibility()
	_match()
	finish("Character referee, JSON, replay privacy and five-hand matches")

func _request(command: Dictionary) -> Dictionary:
	var reply := Referee.new().process_command(JSON.parse_string(JSON.stringify(command)))
	return JSON.parse_string(JSON.stringify(reply))

func _pick() -> void:
	var result := _request({"names":NAMES,"characters":true,"bots":[2,3]})
	check(result.stage=="characters" and result.views[1].ready==0,"wait for human seats")
	for action in [{"op":"pick","value":1},{"op":"character","value":1.25},{"op":"character","value":0},{"op":"character","value":6}]:
		check(_request({"state":result.state,"seat":0,"action":action}).has("error"),"invalid choice "+str(action))
	check(5 in PackedInt32Array(result.views[0].character_ids),"referee advertises the available roles")
	var choice := {"op":"character","value":2}
	result = _request({"state":result.state,"seat":0,"action":choice,"bots":[2,3]})
	check(result.views[0].character==2 and result.views[1].character==0 and not result.views[1].has("characters") and result.views[1].ready==1,"secret choice before reveal")
	check(_request({"state":result.state,"seat":0,"action":choice}).has("error"),"cannot change ready choice")
	result = _request({"state":result.state,"seat":1,"action":choice,"bots":[2,3]})
	var list := PackedInt32Array(result.views[0].characters)
	check(result.stage=="draft" and result.views[0].ready==2 and list.count(2)==2 and list[2]!=list[3],"simultaneous duplicate humans, unique bots")
	check(result.views.all(func(v):return PackedInt32Array(v.characters)==list),"roster revealed before first draft")
	var state := Referee.new()
	check(state.restore(result.state),"resume draft")
	check(not Cards.can_add([],Cards.Id.SOLO,state.game.character_profile(0)),"incompatible with compulsory self draw")
	var other := add_pack_card("another",[{"action":"technique","on":"before_discard","kind":"guard_face","draws":1,"name":"自保"}])
	for seed_value in range(42):
		state.game.rng.seed = seed_value
		state.draft_data = state.Draft.initial(state.game)
		state.offers = state.Draft.deal(state.game,Cards.CARDS.keys(),true,state.draft_data)
		for seat in 4:
			var pool: Array = state.offers[seat]+state.draft_data.reserve[seat]
			check(other not in pool and (seat>1 or Cards.Id.SOLO not in pool),"conflicts excluded on deal and refresh")
	# Legacy checkpoints omit the roster entirely. Reusing a referee must
	# not retain any part of a previously restored character match.
	var legacy := Referee.new()
	legacy.start(NAMES)
	var old: Array = Marshalls.base64_to_variant(legacy.save())
	old[0].erase("characters")
	check(state.restore(Marshalls.variant_to_base64(old)) and not state.view(1).has("characters"),"old draft stays unchanged")
	old[0].characters = [1,2,3,99]
	check(not state.restore(Marshalls.variant_to_base64(old)),"unsupported roster is rejected")

func _table() -> Referee:
	var state := Referee.new()
	state.stage = "play"
	var g := state.game
	g.multiplayer_names = NAMES
	g.characters = [3,1,2,4]
	g.rng.seed = 332
	g.start_hand()
	g.flowers = [[],[],[],[]]
	g.wildcard = 33
	g.opening_draw = false
	g.hands = [[0,1,4,6,8,10,13,17,20,26,27,28,29,31],[0,1,2,3,4,5,12,13,21,23,26,31,31],
		[1,3,7,11,12,15,17,18,20,22,24,27,28,29],WAIT+[29]]
	g.drawn = 29
	return state

func _contest() -> void:
	for outcome in ["claimed","remains","won"]:
		var state := _table()
		var g := state.game
		g.turn = 3
		check(state.move(3,{"op":"technique","value":13,"extra":16,"tiles":[29]}),"riddle")
		g.turn = 2
		g.phase = Round.Phase.DISCARD
		check(state.move(2,{"op":"technique","value":11,"extra":12,"tiles":[29]}),"chow")
		g.rivers[1] = [4]
		g.turn = 0
		g.phase = Round.Phase.DISCARD
		if outcome!="won":
			check(state.move(0,{"op":"technique","value":13,"tiles":[29]}),"cover")
			g._draw(0)
		g.wall = [5,6,7,30]
		var result := _request({"state":state.save(),"seat":0,"action":{"op":"discard","value":13}})
		var chow: int = result.views[2].claims.find_custom(func(choice): return choice.kind=="chow" and int(choice.first)==11)
		var win: int = result.views[3].claims.find_custom(func(choice): return choice.kind=="win")
		check(chow>=0 and (win>=0)==(outcome=="won"),"cover only prevents point win")
		for view in result.views:
			check(view.events[0].kind=="discard" and int(view.events[0].tiles[0])==13,"all four receive the public discard")
			check(view.events.size()==(1 if outcome=="won" else 2),"passive plays after actual discard")
		for seat in [2,3,1]:
			var view: Dictionary = result.views[seat]
			if view.stage!="play" or int(view.phase)!=Round.Phase.CLAIM or view.claims.is_empty(): continue
			var index: int = [-1,-1,chow,win][seat] if outcome!="remains" else -1
			result = _request({"state":result.state,"seat":seat,"action":{"op":"claim","value":index}})
		check(state.restore(result.state),"reconnect after arbitration")
		g = state.game
		match outcome:
			"claimed":
				check(result.views[1].events.map(func(e):return e.kind)==["meld","technique"],"meld and reward in order")
				check(g.turn==2 and g.Technique.bonus(g,2,13)==4 and not g.rivers[0].has(13),"actual chow earns bonus")
				g._draw(1)
				check(g.Technique.context(g,1).targets.is_empty(),"claimed tile no longer available")
			"remains":
				check(g.turn==1 and g.Technique.act(g,1,g.hands[1].find(26),22,[]) and g.discard(30),"weave after other seats pass")
				check(g._score(1,11).fan==4 and g._score(1,14).fan==11,"four versus eleven fan")
			"won":
				check(g.winner==3 and g.winning_score.fan==12 and g.winning_score.details.get("揭底")==8 and not g.Technique.bonus(g,2,13),"win takes priority, riddle alone scores")
				for view in result.views:
					var reveal: Dictionary = view.events.back()
					check(reveal.kind=="technique" and PackedInt32Array(reveal.faces)==PackedInt32Array([13]) and reveal.caption.contains("揭底"),"only reveal the actual winning tile on settlement")
					check(reveal.board.techniques[3].has("truth")==(int(view.seat)==3),"no private fields in the settlement cue")

func _visibility() -> void:
	var state := _table()
	var g := state.game
	g.turn = 3
	var result := _request({"state":state.save(),"seat":3,"action":{"op":"technique","value":13,"extra":10,"tiles":[29]}})
	for seat in 4:
		var v: Dictionary = result.views[seat]
		for board in [v]+v.events.map(func(event):return event.board):
			var status: Dictionary = board.techniques[3]
			check(PackedInt32Array(status.faces)==PackedInt32Array([10,13]) and status.has("truth")== (seat==3),"sort signs and conceal truth across frames")
		check(not v.has("technique") or seat==v.actor,"only actor may preview")
	check(state.restore(result.state) and state.game.powers[3].technique.truth==13,"truth retained on server")
	state = _table()
	g = state.game
	g._draw(1)
	g.rivers = [[13],[4],[],[]]
	result = _request({"state":state.save(),"seat":1,"action":{"op":"technique","value":g.hands[1].find(26),"extra":22}})
	for seat in 4:
		var ev: Dictionary = result.views[seat].events.back()
		check(ev.kind=="technique" and ev.before.size()==int(seat==1) and ev.after.size()==int(seat==1),"private edit in JSON replay")
		check(result.views[seat].techniques[1].used,"spent flag survives")
	var next := _request({"state":result.state,"seat":1,"action":{"op":"technique","value":0,"extra":22}})
	check(next.has("error"),"repeat activation rejected")

func _match() -> void:
	var state := Referee.new()
	state.start(NAMES,true)
	state.game.rng.seed = 8149
	var result := state.run_bots([1,2,3])
	check(not result.has("error") and state.stage=="characters","bots defer")
	check(state.move(0,{"op":"character","value":1}),"human lock")
	var witnessed := false
	var roster := []
	for step in 600:
		result = state.run_bots([1,2,3])
		if result.has("error"):
			check(false,result.error)
			return
		var v := state.view(0,result.pending)
		if roster.is_empty():
			roster = v.characters.duplicate()
			check(roster.size()==4 and roster.all(func(id):return Round.Characters.profiles.has(id) and roster.count(id)==1) and roster[0]==1,"one human, three distinct bots")
		check(v.characters==roster,"fixed seats")
		if v.stage=="finished": break
		if v.stage=="play":
			check(v.cards.size()==mini(3,v.number),"abilities do not occupy card slots")
			witnessed = witnessed or v.events.any(func(e):return e.kind=="technique")
		var cmd := state.bot_command(0)
		if v.stage=="play" and not v.claims.is_empty():
			cmd = {"op":"claim","value":v.claims.find(state.game.bot_claim(0))}
		var wire = JSON.parse_string(JSON.stringify(cmd))
		var next := Referee.new()
		next.viewers = [0]
		if not next.restore(state.save()) or not next.move(0,wire):
			check(false,"could not advance "+str([step,wire,v.stage]))
			return
		state = next
	check(state.stage=="finished" and state.history.size()==5 and witnessed,"finish five rounds with a skill")
	check(state.history.all(func(h):return h.characters==roster and h.delta.reduce(func(a,b):return a+b)==0),"roster in history and zero sum")
