extends "res://ui/character_voice.gd"

const Motion = preload("res://ui/table_motion.gd")
var _listening := [false,false,false,false]
var _hinted_hand := -1
var _woven_by := -1
var _settled_hand := -1
var _final := false

# A room snapshot can be a reconnect. Only subsequent accepted changes
# acknowledge the player's selection, never a button click or a retry.
func update(previous: Dictionary, view: Dictionary) -> void:
	var me := int(view.seat)
	if previous.is_empty():
		if view.has("settlement"):
			_settled_hand = int(view.number)
		if view.stage=="play" and not view.get("technique",{}).get("groups",[]).is_empty():
			_hinted_hand = int(view.number)
		return
	if previous.stage=="characters" and not previous.character and (view.stage=="characters" or view.has("characters")):
		var id := int(view.character) if view.stage=="characters" else int(view.characters[me])
		if id:
			stop()
			say(id,"confirm",true)
	if not view.has("characters"):
		return
	if previous.stage=="between" and view.number!=previous.number:
		stop()
	if previous.stage=="draft" and not previous.offers.is_empty() and view.get("offers",[]).is_empty():
		say(int(view.characters[me]),"pick")

# Read one *visible* animation at a time. Its owner is an absolute seat,
# including when the viewer is not east or several players chose the same role.
func step(event: Dictionary, audible: bool, leads_to_result: bool) -> void:
	var frame: Dictionary = event.view
	if not frame.has("characters"):
		return
	var owner := int(event.owner)
	var id := int(frame.characters[owner])
	var me := int(frame.seat)
	_woven_by = -1
	match int(event.kind):
		Motion.Kind.DEAL:
			_listening.fill(false)
			if audible:
				if int(frame.dealer)==me:
					say(int(frame.characters[me]),"dealer",true)
				elif int(frame.number)==1:
					say(int(frame.characters[me]),"opening",true)
		Motion.Kind.MELD:
			# Added kongs only emit a meld after the rob-kong window closes.
			if audible:
				say(id,event.meld_kind)
		Motion.Kind.DISCARD:
			var declared: bool = frame.listening_seats[owner]
			if audible and declared and not _listening[owner]:
				say(id,"listen")
			_listening[owner] = declared
		Motion.Kind.TECHNIQUE:
			if id==WEAVER and event.skill=="river_complement":
				_woven_by = owner
				if audible and not leads_to_result:
					say(id,"weave")

func ready_to_act(view: Dictionary) -> void:
	if not view.has("characters"):
		return
	_listening = view.listening_seats.duplicate()
	var me := int(view.seat)
	var skill: Dictionary = view.get("technique",{})
	if int(view.characters[me])==WEAVER and _hinted_hand!=int(view.number) and not skill.get("groups",[]).is_empty():
		_hinted_hand = int(view.number)
		say(WEAVER,"thread",true)

func result(view: Dictionary) -> void:
	if not view.has("characters") or _settled_hand==int(view.number):
		return
	_settled_hand = int(view.number)
	_final = view.stage=="finished" and int(view.number)==5 and int(view.total_hands)==5
	var me := int(view.seat)
	var mine := int(view.characters[me])
	var last: Dictionary = view.history.back()
	var winner := int(last.winner)
	var data: Dictionary = view.settlement
	# A player may press Win before the spoken weave line has finished.
	if winner>=0 and winner==_woven_by and winner==int(data.turn):
		say(WEAVER,"woven_win",_active=="weave")
		return
	stop()
	if winner<0:
		say(mine,"draw")
		return
	var id := int(view.characters[winner])
	if winner==int(data.turn):
		if data.score.details.has("杠上开花"):
			say(id,"kong_win")
		else:
			say(id,"self_draw")
	elif data.rob_kong:
		say(id,"rob_kong")
	else:
		say(id,"win")
		if me==int(data.turn):
			say(mine,"discard_loss",true)

func final_scores(view: Dictionary) -> void:
	if not _final:
		return
	_final = false
	var me := int(view.seat)
	var scores := PackedInt32Array(view.scores)
	var top: int = Array(scores).max()
	var cue := "other" if scores[me]!=top else ("tied" if scores.count(top)>1 else "first")
	say(int(view.characters[me]),cue,true)
