extends SceneTree

# Use the real draft schedule, including hands without a flower card. Check
# every receipt against the flowers that actually left the shared wall.
const State = preload("res://game/match_state.gd")
const Cards = State.Cards
const Id = Cards.Id
const Effects = State.Round.Effects
var seed_number := 0
var used := {}
var seen_cards := {}
var totals := {"hands":0,"seasons":0,"plants":0,"both":0,"either":0,
	"twins":0,"pouches":0,"blooms":0,"bloom_seasons":0,"bloom_plants":0,
	"sequences":0,"jokers":0,"retained_fan":0}
var failures := 0

func _initialize() -> void:
	var count := 12
	var start := 47000
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--count="): count = int(arg.trim_prefix("--count="))
		if arg.begins_with("--seed="): start = int(arg.trim_prefix("--seed="))
	if count<1:
		printerr("FAIL: expected a positive --count")
		quit(1)
		return
	for i in count:
		seed_number = start+i
		var state := State.new()
		state.viewers = []
		state.game.rng.seed = seed_number
		state.game.hand_finished.connect(_result.bind(state.game))
		state.game.augment_triggered.connect(_used)
		state.draft()
		var outcome := state.run_bots([0,1,2,3])
		check(not outcome.has("error") and state.history.size()==5 and state.stage=="finished","complete match")
		if failures: break
		if (i+1)%100==0: print("Completed ",i+1," matches")
	print("Flower playtest ",JSON.stringify(totals)," ",seen_cards.size()," cards, ",failures," failures.")
	quit(int(failures>0))

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: --seed=%d hand=%d %s"%[seed_number,totals.hands,message])

func _used(owner: int, id: int, _caption: String, _before: Array, after: Array) -> void:
	if id in [Id.SEASON_POUCH,Id.FULL_BLOOM]:
		var key := [owner,id,after.size()]
		check(not used.has(key),"repeated flower reward "+str(key))
		used[key] = true

func _seasons(tiles: Array) -> int:
	return tiles.filter(func(t): return t<38).size()

func _result(g: State.Round) -> void:
	var all := []
	for flowers in g.flowers: all.append_array(flowers)
	for face in range(34,42):
		check(all.count(face)+g.wall.count(face)==1,"missing or duplicated flower "+str(face))
	var seasons := _seasons(all)>=3
	var plants := all.size()-_seasons(all)>=3
	totals.hands += 1
	totals.seasons += int(seasons)
	totals.plants += int(plants)
	totals.both += int(seasons and plants)
	totals.either += int(seasons or plants)
	for seat in 4:
		var p: Dictionary = g.powers[seat]
		var own: Array = g.flowers[seat]
		for id in g.cards_for(seat):
			seen_cards[id] = true
			var expected := 0
			match id:
				Id.TWIN_BLOSSOMS:
					totals.twins += 1
					expected = 6*(int(_seasons(own)>=2)+int(own.size()-_seasons(own)>=2))
					check(Effects.bonus_for(p,id)==expected,"personal flower groups")
				Id.SEASON_POUCH:
					totals.pouches += 1
					var choice: int = p.picks[id]
					var claimed := Effects.counter(p,id,"锦囊")+int(used.has([seat,id,1]))
					var converted := Effects.bonus_for(p,id)-8*int(choice in own)
					check(converted in [0,6] and claimed+int(converted==6)==int(choice in all),"one selected flower, item or lock bonus")
					expected = converted+8*int(choice in own)
				Id.FULL_BLOOM:
					totals.blooms += 1
					totals.bloom_seasons += int(seasons)
					totals.bloom_plants += int(plants)
					var seq := int(used.has([seat,id,3]))
					var joker := int(used.has([seat,id,1]))
					check(seq+Effects.counter(p,id,"四季")==int(seasons),"sequence charge")
					check(joker+Effects.counter(p,id,"四君子")==int(plants),"joker charge")
					totals.sequences += seq
					totals.jokers += joker
					expected = (int(seasons)+int(plants)-seq-joker)*10
					if g.winner==seat: totals.retained_fan += expected
				_:
					continue
			if g.winner==seat:
				check(g.winning_score.details.get(Cards.CARDS[id].title,0)==expected,"settled flower bonus "+str(id))
	used.clear()
