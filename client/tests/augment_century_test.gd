extends "res://tests/fixtures/augment_cases.gd"

const Id = Cards.Id
const Examples = preload("res://game/fan_examples.gd")
const WAIT := [0,1,2,9,10,11,18,19,20,27,31,31,31]
var covered := {}

func _initialize() -> void:
	check(Cards.official_ids.size()==100 and Id.WINTER_FRIENDS==58 and Id.STAR_SWAP==100,"append-only 100 cards")
	for id in range(59,101):
		check(Cards.CARDS[id].tier==(id-59)%3 and Cards.CARDS[id].icon=="ink:"+str(id),"tier and icon "+str(id))
	_patterns()
	_win_checks()
	_suits_and_winds()
	_closed_and_natural()
	_melds()
	_timing_and_seats()
	_opponents_and_items()
	_economy()
	_flowers()
	_draft()
	for id in range(59,101):
		check(covered.has(id),"missing fixture for "+Cards.CARDS[id].title)
	finish("Official cards 59–100 and combinations")

func _game(ids: Array) -> Round:
	var owned := []
	for id in ids:
		check(Cards.can_add(owned,id),"legal combination "+str(ids))
		owned.append(id)
		covered[id] = true
	var g := with_cards(ids)
	g.hands[0] = range(14)
	g.drawn = 13
	g.wildcard = 33
	g.wall = range(30)
	g.phase = Round.Phase.DISCARD
	return g

func _edit(g: Round, id: int, kind: String, indices: Array, faces: Array) -> bool:
	var prep := g.phase==Round.Phase.PREPARE
	var data := Edits.context(g,0,id,prep)
	if data.is_empty(): return false
	data = Edits.normalize(JSON.parse_string(JSON.stringify(data)))
	for mode in data.modes.size():
		if data.modes[mode].kind==kind:
			var target := Edits.targets(data,mode,indices).find(faces)
			return Decisions.act(g,0,"prepare" if prep else "item",mode,target,indices,id)
	return false

func _amount(g: Round, id: int, self_draw := true, details := {}) -> int:
	var result := {"fan":3,"details":details.duplicate(),"patterns":[]}
	Effects.score(g,0,result,g.hands[0],g.drawn,self_draw,g.wall.size())
	return result.details.get(Cards.CARDS[id].title,0)

func _pattern(id: int, name: String, amount: int) -> void:
	var g := _game([id])
	var row: Dictionary = Examples.catalog().filter(func(r): return r.name==name)[0]
	var ex: Dictionary = row.example
	g.hands[0] = ex.hand
	g.melds[0] = ex.melds
	g.drawn = ex.hand[ex.win]
	g.wildcard = -1
	var score := g._score(0)
	check(score.details.get(Cards.CARDS[id].title)==amount,"%s · %s · %s"%[id,name,score.details])

func _patterns() -> void:
	_pattern(Id.MAGPIE_PAIRS,"七对",12)
	_pattern(Id.MAGPIE_PAIRS,"连七对",12)
	_pattern(Id.LANTERN_MARKET,"五门齐",8)
	_pattern(Id.LANTERN_MARKET,"三色三同顺",8)
	_pattern(Id.LANTERN_MARKET,"三色三步高",8)
	_pattern(Id.SOARING_DRAGON,"清龙",18)
	_pattern(Id.WIND_CHIME,"门风刻",4)
	_pattern(Id.DRAGON_SCHOLAR,"箭刻",6)
	_pattern(Id.DRAGON_SCHOLAR,"双箭刻",6)
	_pattern(Id.LION_PYRAMID,"碰碰和",12)
	_pattern(Id.LION_PYRAMID,"四暗刻",12)
	var g := _game([Id.LIGHT_BRIDGE,Id.FIRST_STRIKE,Id.ASCENSION])
	g.wall = [1]
	g.hands[0] = [1,2,3,3,4,5,11,12,13,13,13,23,24,25]
	g.drawn = 25
	var score := g._score(0)
	check(score.details.get("轻舟过桥")==8 and score.details.get("先声夺人")==8 and score.fan==score.details["飞升 ×2"]*2,"dual bonus stacked before multiplier")
	check(_amount(g,Id.LIGHT_BRIDGE,true,{"断幺":2})==5,"single fan")
	g = _game([Id.MAGPIE_PAIRS])
	g.hands[0] = [0,0,1,1,2,2,3,3,4,4,5,6,7,8]
	check(_edit(g,Id.MAGPIE_PAIRS,"make_pair",[10],[6]) and g.hands[0].count(6)==2 and g.item_wait(0,Id.MAGPIE_PAIRS)==-1,"fifth exact pair")
	g = _game([Id.ORPHAN_INN])
	g.start_hand()
	check(g._contains_tiles(g.hands[0],[0,8,9,17,18,26]),"guaranteed terminals")
	g.wildcard = 12
	g.hands[0] = [0,0,1,8,9,17,18,26,27,28,29,30,31,32]
	check(not _edit(g,Id.ORPHAN_INN,"orphan",[0],[1]) and _edit(g,Id.ORPHAN_INN,"orphan",[0],[33]),"orphan target")
	for removed in Cards.REPLACED_SUITS:
		check(not Cards.can_add([removed],Id.ORPHAN_INN) and not Cards.can_add([Id.LANTERN_MARKET],removed),"three-suit requirements")

func _win_checks() -> void:
	var g := _game([Id.LIGHT_BRIDGE,Id.MAGPIE_PAIRS,Id.FIRST_STRIKE])
	g.hands[0] = [0,1,2,3,4,5,6,7,8,9,33,33,33,33]
	g.drawn = 33
	g.flowers[0] = [34,35,36]
	var check_score := g._score(0,-1,Round.ScoreMode.CHECK)
	var best := g._score(0)
	var options := g.wildcard_win_options(0)
	check(g.can_self_win() and not check_score.has("options") and not check_score.details.has("先声夺人"),"availability skips divisions and card scoring")
	check(options.size()>1 and options[0].fan==best.fan and best.details.get("先声夺人")==8,"full scoring retains all divisions, bonuses and best score")
	check(g.can_self_win(best.fan) and not g.can_self_win(best.fan+1),"bot minimum uses complete score")
	g.drawn = 30
	check(not g.can_self_win(),"reject absent winning tile")
	g.hands[0] = [0,1,2,3,4,5,6,7,8,9,33,33,33]
	g.phase = Round.Phase.CLAIM
	g.turn = 1
	g.offered = 33
	g.rivers[1] = [33]
	check(g.claims(0)[0].kind=="win" and g.wildcard_win_options(0)[0].fan==g._score(0,33).fan,"discard availability and full claim score")
	g.hands[0] = [0,0,0,0,1,2,3,4,5,6,33,33,33]
	g.offered = 0
	g.rivers[1] = [0]
	check(not g.claims(0).any(func(choice): return choice.kind=="win") and g._score(0,0).is_empty(),"fifth natural tile cannot win even with jokers and flowers")

func _suits_and_winds() -> void:
	var g := _game([Id.DEEP_INK,Id.SOARING_DRAGON,Id.SWAP_BAMBOO])
	g.start_hand()
	check(Decisions.act(g,0,"choose_suit",0) and Decisions.act(g,0,"choose_suit",1),"separate suit choices")
	check(g._contains_tiles(g.hands[0],[9,12,15]),"selected gifts")
	g.wildcard = 33
	g.hands[0] = [0,1,2,2,3,4,5,6,7,8,8,8,9,10]
	check(_edit(g,Id.DEEP_INK,"to_suit",[12],[0]),"resuit keeps rank")
	for face in [1,10,11,12]: Effects.emit(g,0,"on_chow",{"tile":face,"source":3})
	check(Effects.counter(g.powers[0],Id.SOARING_DRAGON,"龙鳞")==2,"only selected suit earns up to two")
	check(_edit(g,Id.SOARING_DRAGON,"to_suit",[0],[9]),"paid resuit")
	g.hands[0] = [0,1,2,2,3,4,3,4,5,6,7,8,3,3]
	g.drawn = 3
	check(g._score(0).details.get("一砚浓墨")==8,"selected pure suit")
	g.hands[0] = g.hands[0].map(func(n): return n+9)
	g.drawn = 12
	check(not g._score(0).details.has("一砚浓墨"),"different pure suit")
	g = _game([Id.WIND_CHIME,Id.DRAGON_SCHOLAR,Id.FOUR_WINDS])
	g.start_hand()
	check(g._contains_tiles(g.hands[0],[27,27,27,28,29,30]),"seat pair plus winds")
	g.wildcard = 20
	check(_edit(g,Id.DRAGON_SCHOLAR,"wind_dragon",[g.hands[0].find(30)],[31]),"wind becomes dragon")
	g._set_item_wait(0,Id.DRAGON_SCHOLAR,0)
	check(not _edit(g,Id.DRAGON_SCHOLAR,"wind_dragon",[g.hands[0].find(28)],[31]),"dragon cannot repeat")
	for kind in ["pung","added"]: Effects.meld(g,0,{"kind":kind,"tiles":[27,27,27]})
	check(Effects.counter(g.powers[0],Id.FOUR_WINDS,"风信")==1,"added kong no duplicate credit")
	Effects.meld(g,0,{"kind":"concealed","tiles":[29,29,29,29]})
	check(Effects.counter(g.powers[0],Id.FOUR_WINDS,"风信")==2,"second wind")

func _closed_and_natural() -> void:
	var g := _game([Id.QUIET_RAIN,Id.MOON_CUP,Id.SNOWBOUND])
	check(_amount(g,Id.QUIET_RAIN)==6 and _amount(g,Id.QUIET_RAIN,false)==4,"closed draw and ron")
	g.wall = [5,6,7,8]
	g.hands[0] = WAIT.duplicate()
	g.active_draws = 3
	g._draw(0)
	check(g.wall_preview()==[8,7] and g.confirm_stargaze([1,0]) and g.drawn==7,"fourth draw")
	g.discard(7)
	g.turn = 3
	g.offered = 27
	g.rivers[3] = [27]
	g.resolve({0:{"kind":"pass_lock"}})
	check(g.pass_locked(0) and g.double_draws==[8,6] and not g.may_claim_win(0),"pass locks and draws two")
	g = _game([Id.CLEAR_SPRING,Id.LET_GO,Id.FLAWLESS_JADE])
	g.start_hand()
	check(Decisions.act(g,0,"pledge",1) and g.scoring_wildcard(0)==-1,"natural pledge")
	g.wildcard = 27
	g.hands[0] = WAIT+[27]
	g.drawn = 27
	var result := g._score(0)
	check(result.details.get("白璧无瑕")==26 and not result.details.has("清泉见底") and not result.details.has("舍得"),"two natural printed jokers")
	check(g.discard(27) and Effects.counter(g.powers[0],Id.LET_GO,"余韵")==2,"first manual joker")
	g.hands[0].erase(27)
	check(_amount(g,Id.CLEAR_SPRING)==6 and _amount(g,Id.LET_GO)==8 and _amount(g,Id.FLAWLESS_JADE)==10,"natural stack")
	g.melds[0] = [{"kind":"pung","tiles":[27,27,27]}]
	check(_amount(g,Id.CLEAR_SPRING)==0 and _amount(g,Id.LET_GO)==0 and _amount(g,Id.FLAWLESS_JADE)==26,"printed jokers in melds and cap")

func _melds() -> void:
	var g := _game([Id.QUICK_PUNG,Id.JADE_BAIT,Id.LION_PYRAMID])
	g.start_hand()
	check(g.hands[0].filter(func(f): return g.hands[0].count(f)>=2).size()>=4,"two random pairs")
	g.wildcard = 33
	g.hands[0] = [0,0,1,1,2,2,3,3,4,5,6,7,8]
	for i in 4:
		g.phase = Round.Phase.CLAIM
		g.turn = 3
		g.offered = i
		g.rivers[3].append(i)
		g.resolve({0:{"kind":"pung"}})
		if i==0:
			check(_edit(g,Id.JADE_BAIT,"make_pair",[6],[5]),"first single pair")
		if i==1:
			check(Decisions.act(g,0,"skip_prepare") and _edit(g,Id.LION_PYRAMID,"make_pung",[6],[5]),"second offered independently")
		check(g.phase==Round.Phase.DISCARD and g.discard(g.hands[0].back()),"discard after pung "+str(i))
	check(_amount(g,Id.QUICK_PUNG)==9,"pung bonus cap")
	check(not Cards.can_add([Id.SOLO],Id.QUICK_PUNG),"permanent self only cannot rely on pung")

func _timing_and_seats() -> void:
	var g := _game([Id.FIRST_STRIKE,Id.LAST_STAND,Id.ALL_IN])
	g.start_hand()
	check(Decisions.act(g,0,"pledge",1),"deadline opt-in")
	g.active_draws = 5
	check(_amount(g,Id.FIRST_STRIKE)==8 and _amount(g,Id.ALL_IN)==24,"fifth active draw")
	check(Effects.progress(g,0)[str(Id.FIRST_STRIKE)].contains("5 / 5") and not Decisions.view(g,0).has("claim_notice"),"last eligible early draw")
	g.active_draws = 6
	check(_amount(g,Id.FIRST_STRIKE)==0 and Effects.progress(g,0)[str(Id.FIRST_STRIKE)].contains("已过第 5 摸"),"sixth active draw")
	g.active_draws = 8
	check(_amount(g,Id.ALL_IN)==24 and g.discard(g.drawn) and _amount(g,Id.ALL_IN)==8 and not g.may_claim_win(0) and not g.claims_blocked(0),"eighth discard")
	g.phase = Round.Phase.DISCARD
	g.wildcard = 33
	g.hands[0] = range(14)
	g.wall.resize(24)
	check(_edit(g,Id.LAST_STAND,"choose",[0],[26]) and g.claims_blocked(0),"late switch")
	check(Decisions.view(g,0).claim_notice.contains("仅可自摸"),"stronger restriction takes priority")
	g = _game([Id.HOST,Id.WELCOME_GUEST,Id.TURNING_SEASONS])
	for wind in [0,3,2,1]:
		g.start_hand()
		if wind==0:
			check(g.reforge_limit()==3 and g.reforge([]) and g.phase==Round.Phase.PREPARE,"dealer reforge before sequence")
			g.wildcard = 33
			g.hands[0] = range(13)
			check(_edit(g,Id.TURNING_SEASONS,"sequence",[0,1,2],[13,14,15]),"east sequence")
		else:
			g.turn = 0
			g.wildcard = 33
			g.hands[0] = range(14)
			var kind: String = ["","resuit","copy","wildcard"][wind]
			check(Edits.context(g,0,Id.TURNING_SEASONS).modes[0].kind==kind and _edit(g,Id.TURNING_SEASONS,kind,[0],[[0],[9],[1],[33]][wind]),"seat mode "+kind)
			g.turn = g.dealer
			check(_amount(g,Id.HOST,false)==6 and g.Actions.may_chow(g,0),"dealer discard")
			g.rob_kong = true
			check(_amount(g,Id.HOST,false)==0,"no rob kong")
			Effects.meld(g,0,{"kind":"chow","tiles":[0,1,2]})
			check(_amount(g,Id.WELCOME_GUEST)==(8 if wind==1 else 0),"free chow bonus only south")

func _opponents_and_items() -> void:
	var g := _game([Id.FISHERMAN,Id.WIND_SCOUT,Id.COURTESY])
	g.hands[1] = WAIT.duplicate()
	g.hands[1][9] = 7
	g.rivers[1] = [18,28]
	for who in [1,1,2,3]:
		Effects.others(g,who,"on_other_meld",{"meld_kind":"added" if who==3 else "chow"})
		Effects.others(g,who,"on_other_listen")
		Effects.emit(g,0,"on_discard_claimed",{"tile":5,"source":who})
	check(_amount(g,Id.FISHERMAN)==4 and Decisions.risk(g,0).charges==3 and Effects.counter(g.powers[0],Id.COURTESY,"下家")==1,"different opponents and kinds")
	check(Decisions.act(g,0,"probe",7,-1,[],Id.WIND_SCOUT) and _edit(g,Id.WIND_SCOUT,"probed_resuit",[7],[16]),"only inspected risk")
	check(_edit(g,Id.COURTESY,"river_next",[0],[28]) and g.rivers[1]==[18,28],"borrow existing face")
	g = _game([Id.PRACTICE,Id.LINKED_RINGS,Id.TREASURE_ORB])
	check(_edit(g,Id.LINKED_RINGS,"resuit",[0],[18]) and g.item_wait(0,Id.LINKED_RINGS)==6,"start cooldown")
	check(_edit(g,Id.PRACTICE,"shift",[0],[2]) and g.item_wait(0,Id.LINKED_RINGS)==4,"discount")
	check(_edit(g,Id.TREASURE_ORB,"shift",[0],[1]) and g.item_wait(0,Id.LINKED_RINGS)==2,"repeat even when original spent")
	check(_amount(g,Id.PRACTICE)==9 and g.item_wait(0,Id.PRACTICE)==-1 and g.item_wait(0,Id.TREASURE_ORB)==-1,"count each provider once")

func _economy() -> void:
	var g := _game([Id.STEADY_STEPS,Id.AGED_WINE,Id.MONEY_TREE])
	for i in 5:
		g.start_hand()
		check(_amount(g,Id.STEADY_STEPS)==mini(8,2*(i+1)),"match bonus cap")
		g.wildcard = 33
		g.hands[0] = range(13)
		if i<=2:
			var data := Edits.context(g,0,Id.AGED_WINE,true)
			check(data.modes[0].kind==["resuit","choose","wildcard"][i],"wine age "+str(i))
			if i==2:
				check(_edit(g,Id.AGED_WINE,"wildcard",[0],[33]),"uncork once")
			else:
				check(Decisions.act(g,0,"skip_prepare"),"age wine")
		check(g.effect_card==Id.MONEY_TREE and Effects.counter(g.powers[0],Id.MONEY_TREE,"铜钱")==[3,4,6,3,1][i],"interest after spending "+str(i))
		if i==2:
			check(_edit(g,Id.MONEY_TREE,"wildcard",[0],[33]),"four coins")
		elif i==3:
			check(_edit(g,Id.MONEY_TREE,"sequence",[0,1,2],[18,19,20]),"two coins")
		else:
			check(Decisions.act(g,0,"skip_prepare"),"bank coins")
		Effects.finish(g)
	g = _game([Id.HOT_STREAK,Id.UPSTREAM,Id.PHOENIX])
	g.number = 1
	g.winner = 0
	g.scores = [0,1,2,0]
	for i in 4:
		g.start_hand()
		check(_amount(g,Id.HOT_STREAK)==(8 if i==0 else 2),"prior winner before acquiring and draw reset")
		check(Effects.counter(g.powers[0],Id.UPSTREAM,"逆流")==2,"strictly ahead only")
		if i==2:
			g.wildcard = 33
			g.hands[0] = range(13)
			check(g.phase==Round.Phase.PREPARE and _edit(g,Id.PHOENIX,"choose",[0],[22]) and _edit(g,Id.PHOENIX,"choose",[0],[23]),"two independent changes")
			check(Effects.counter(g.powers[0],Id.PHOENIX,"凤羽")==0,"charge spent")
		else:
			check(g.reforge_limit()==2 and g.reforge([]),"ordinary reforge "+str(i))
		Effects.finish(g)
	g.opening_scores = [1,1,0,0]
	check(_amount(g,Id.UPSTREAM)==4,"tie for top")

func _flowers() -> void:
	var g := _game([Id.TWIN_BLOSSOMS,Id.SEASON_POUCH,Id.FULL_BLOOM])
	g.start_hand()
	g.wall = g.wall.filter(func(t): return t<34)
	check(Decisions.act(g,0,"choose_suit",35),"choose summer")
	for tile in range(34,42):
		var seat := 1 if tile in [36,40] else 0
		g.flowers[seat].append(tile)
		Effects.flower(g,seat)
	check(_amount(g,Id.TWIN_BLOSSOMS)==12 and _amount(g,Id.SEASON_POUCH)==8 and _amount(g,Id.FULL_BLOOM)==20,"flower rewards capped per set")
	check(Effects.counter(g.powers[0],Id.SEASON_POUCH,"锦囊")==1,"selected flower token")
	g.hands[0] = range(14)
	g.wildcard = 33
	check(_edit(g,Id.FULL_BLOOM,"sequence",[0,1,2],[16,17,18])==false,"no cross-suit sequence")
	check(_edit(g,Id.FULL_BLOOM,"sequence",[0,1,2],[19,20,21]) and _amount(g,Id.FULL_BLOOM)==10,"retained token only")
	g = _game([Id.SEASON_POUCH])
	g.start_hand()
	g.wall = g.wall.filter(func(t): return t<34)
	Decisions.act(g,0,"choose_suit",35)
	g.powers[0].listening = true
	g.flowers[0].append(35)
	Effects.flower(g,0)
	check(_amount(g,Id.SEASON_POUCH)==14 and Effects.counter(g.powers[0],Id.SEASON_POUCH,"锦囊")==0,"own flower and locked conversion")

func _draft() -> void:
	var g := _game([Id.KEEN_EYE,Id.ECLECTIC,Id.STAR_SWAP])
	g.number = 2
	g.start_hand()
	check(g.reforge_limit()==2 and g.reforge([]),"third pick fallback")
	check(_amount(g,Id.ECLECTIC)==10 and g.item_wait(0,Id.ECLECTIC)==0 and g.item_wait(0,Id.STAR_SWAP)==0,"three distinct tiers")
	var state := MatchState.Draft.initial(g)
	MatchState.Draft.between(g,Cards.official_ids,state,5)
	check(MatchState.Draft.trade_view(state,0).choices==[Id.KEEN_EYE,Id.ECLECTIC],"other two may leave")
	check(MatchState.Draft.trade_card(g,state,0,"redraft",Id.KEEN_EYE),"choose outgoing")
	var choices: Array = MatchState.Draft.trade_view(state,0).choices
	check(choices.size()==3 and MatchState.Draft.trade_card(g,state,0,"replace",choices[0]),"replace once")
	g = _game([Id.ECLECTIC])
	g.start_hand()
	check(_amount(g,Id.ECLECTIC)==4 and g.item_wait(0,Id.ECLECTIC)==-2,"one tier")
	g.augment_pools[0].append(Id.KEEN_EYE)
	g.start_hand()
	check(_amount(g,Id.ECLECTIC)==0 and g.item_wait(0,Id.ECLECTIC)==0,"two tiers")
	state = MatchState.Draft.initial(g)
	MatchState.Draft.deal(g,Cards.official_ids,true,state)
	check(state.extra[0]==1,"second pick extra reroll")
