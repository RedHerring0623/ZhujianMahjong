extends "res://ui/character_voice.gd"

const Motion = preload("res://ui/table_motion.gd")
const Characters = preload("res://game/characters.gd")
const Round = preload("res://game/round.gd")
var _listening := [false,false,false,false]
var _opened_hand := [-1,-1,-1,-1]
var _last_beat := [false,false,false,false]
var _hinted_hand := -1
var _woven_by := -1
var _settled_hand := -1
var _final := false
var _pending_suit := ""
const BELL := preload("res://assets/audio/chime.wav")

func _suit_response(cue: String) -> void:
	say(CHIME,cue,false,BELL if cue=="echo" else null)

# A room snapshot can be a reconnect. Only subsequent accepted changes
# acknowledge the player's selection, never a button click or a retry.
func update(previous: Dictionary, view: Dictionary) -> void:
	var me := int(view.seat)
	if previous.is_empty():
		if view.has("settlement"):
			_settled_hand = int(view.number)
		if view.has("characters") and view.has("techniques"):
			for owner in 4:
				_track_marks(view,owner,true,false)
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
		_pending_suit = ""
		stop()
	if previous.stage=="draft" and not previous.offers.is_empty() and view.get("offers",[]).is_empty():
		say(int(view.characters[me]),"pick")

# Track public marks even during skipped steps. A show-chow mark can also
# vanish on a discard or a meld; only expiration on the second draw speaks.
func _track_marks(frame: Dictionary, owner: int, pickup: bool, audible: bool) -> void:
	if not frame.has("techniques"):
		return
	var status: Dictionary = frame.techniques[owner]
	var remaining := int(status.get("draws",-1))
	var id := int(frame.characters[owner])
	if id==DRUMMER:
		var expired: bool = _last_beat[owner] and remaining<0 and not status.has("earned")
		_last_beat[owner] = remaining==1
		if expired and pickup and audible:
			say(id,"expire")
	# An open umbrella stays at zero on later draws until consumed.
	elif id==UMBRELLA and pickup and remaining==0 and _opened_hand[owner]!=int(frame.number):
		_opened_hand[owner] = int(frame.number)
		if audible:
			say(id,"open")

# Read one *visible* animation at a time. Its owner is an absolute seat,
# including when the viewer is not east or several players chose the same role.
func step(event: Dictionary, audible: bool, leads_to_result: bool, pending_claim := false) -> void:
	var frame: Dictionary = event.view
	if not frame.has("characters"):
		return
	var owner := int(event.owner)
	var id := int(frame.characters[owner])
	var me := int(frame.seat)
	_woven_by = -1
	var kind := int(event.kind)
	# A human may still be deciding whether to win this discard. Resume the
	# reaction only when a later public action proves it was not won.
	if not _pending_suit.is_empty() and kind in [Motion.Kind.DRAW,Motion.Kind.MELD,Motion.Kind.DISCARD]:
		if audible and not leads_to_result: _suit_response(_pending_suit)
		_pending_suit = ""
	# An exchange can take over an active draw before a pickup is animated.
	var pickup := kind==Motion.Kind.DRAW or (kind==Motion.Kind.AUGMENT and int(frame.phase)==Round.Phase.EXCHANGE)
	_track_marks(frame,owner,pickup,audible)
	match kind:
		Motion.Kind.DEAL:
			_listening.fill(false)
			_last_beat.fill(false)
			if audible:
				if int(frame.dealer)==me:
					say(int(frame.characters[me]),"dealer",true)
				elif int(frame.number)==1:
					say(int(frame.characters[me]),"opening",true)
		Motion.Kind.MELD:
			# Added kongs only emit a meld after the rob-kong window closes.
			if audible and not event.get("with_technique",false):
				say(id,event.meld_kind)
		Motion.Kind.DISCARD:
			var declared: bool = frame.listening_seats[owner]
			if audible and not leads_to_result and not event.get("with_technique",false):
				if declared and not _listening[owner]:
					say(id,"listen")
				elif not event.get("skip_report",false):
					announce_tiles(id,int(event.get("tile",-1)),int(event.get("companion",{}).get("tile",-1)))
			_listening[owner] = declared
		Motion.Kind.TECHNIQUE:
			if id==WEAVER and event.skill=="river_complement":
				_woven_by = owner
				if audible and not leads_to_result:
					say(id,"weave")
			elif audible and id==DRUMMER and event.skill=="show_chow":
				say(id,"finish_chow" if event.resolved else "lead")
			elif audible and id==UMBRELLA and event.skill=="guard_face":
				if event.resolved:
					say(id,"shelter",_active=="open")
				else:
					say(id,"hang")
			elif audible and id==STORYTELLER and event.skill=="predict_wait" and not event.resolved:
				say(id,"riddle")
			elif audible and id==CHIME and event.skill=="predict_suit" and not leads_to_result:
				if not event.resolved:
					say(id,"tie")
				else:
					var cue := "echo" if frame.techniques[owner].has("earned") else "miss"
					if pending_claim: _pending_suit = cue
					else: _suit_response(cue)

func ready_to_act(view: Dictionary) -> void:
	if not view.has("characters"):
		return
	if not _pending_suit.is_empty() and int(view.get("phase",-1))!=Round.Phase.CLAIM:
		_suit_response(_pending_suit)
		_pending_suit = ""
	_listening = view.listening_seats.duplicate()
	var me := int(view.seat)
	var skill: Dictionary = view.get("technique",{})
	if int(view.characters[me])==WEAVER and _hinted_hand!=int(view.number) and not skill.get("groups",[]).is_empty():
		_hinted_hand = int(view.number)
		say(WEAVER,"thread",_active in ["pick","dealer","opening"])

func result(view: Dictionary) -> void:
	if not view.has("characters") or _settled_hand==int(view.number):
		return
	_settled_hand = int(view.number)
	_pending_suit = ""
	stop()
	_final = view.stage=="finished" and int(view.number)==5 and int(view.total_hands)==5
	var me := int(view.seat)
	var mine := int(view.characters[me])
	var last: Dictionary = view.history.back()
	var winner := int(last.winner)
	var data: Dictionary = view.settlement
	# A player may press Win before the spoken weave line has finished.
	if winner>=0 and winner==_woven_by and winner==int(data.turn):
		say(WEAVER,"woven_win")
		return
	if winner<0:
		say(mine,"draw",true)
		return
	var id := int(view.characters[winner])
	# Only the public, settled bonus proves a correct prediction. Do not use
	# the two signs or the owner's secret choice to infer a reveal.
	var revealed: bool = id==STORYTELLER and data.score.details.has(Characters.RULES[id].bonus_name)
	var cue := ""
	if winner==int(data.turn):
		if revealed:
			cue = "reveal_self"
		elif data.score.details.has("杠上开花"):
			cue = "kong_win"
		else:
			cue = "self_draw"
	elif data.rob_kong:
		cue = "reveal_rob" if revealed else "rob_kong"
	else:
		cue = "reveal_win" if revealed else "win"
	say(id,cue,true)
	if winner!=int(data.turn) and not data.rob_kong and me==int(data.turn):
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
