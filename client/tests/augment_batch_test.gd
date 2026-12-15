extends SceneTree

# Acceptance tests for the ten families. The extension tests use unrelated
# player IDs, while these fixtures intentionally verify the published cards.
const Cards = preload("res://game/augments.gd")
const Id = Cards.Id
const Round = preload("res://game/round.gd")
const Fx = Round.Effects
const Edits = Round.Edits
const Decisions = Round.Decisions
const WAIT := [0,1,2,3,4,5,9,10,11,18,19,20,27]
var failures := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",label)

func _initialize() -> void:
	_groups()
	_pairs()
	_ranks()
	_rivers()
	_flowers()
	_chows()
	_kongs()
	_listen()
	_risks()
	_lines()
	_match_resources()
	print("30 official cards / %d checks: %d failures."%[checks,failures])
	quit(int(failures>0))

func _game(cards: Array) -> Round:
	var g := Round.new()
	g.augment_pools[0] = cards
	g.augment = cards[0]
	g.wildcard = 33
	g.rng.seed = 79
	g.hands[0] = [0,1,2,9,11,13,22,26,27,28,29,30,31,32]
	g.wall = [31,32,2,3,4,5,6,7,8]
	g.drawn = 32
	g.phase = Round.Phase.DISCARD
	return g

func _edit(g: Round, card: int, mode: int, indices: Array, faces: Array) -> bool:
	var opening := g.phase==Round.Phase.PREPARE
	var data := Edits.context(g,0,card,opening)
	if data.is_empty():
		return false
	var option := Edits.targets(data,mode,indices).find(faces)
	return Decisions.act(g,0,"prepare" if opening else "item",mode,option,indices,card)

func _fan(g: Round, base := 0, self_draw := true) -> int:
	var result := {"fan":base,"details":{},"patterns":[]}
	Fx.score(g,0,result,g.hands[0],g.drawn,self_draw,g.wall.size())
	return result.fan

func _groups() -> void:
	check(Id.DOUBLE_JOY==29 and Id.WINTER_FRIENDS==58,"append-only official IDs")
	for start in range(Id.DOUBLE_JOY,Id.WINTER_FRIENDS+1,3):
		for i in 3:
			check(Cards.CARDS[start+i].tier==i,"silver, gold, prismatic %d"%start)
			for j in 3:
				check(not Cards.can_add([start+i],start+j),"family is exclusive in both directions")
			check(Cards.can_add([start+i],Id.OPEN_HAND),"eligible in other families")
	for id in [Id.MIXED_DISH,Id.REACH_ACROSS,Id.BANQUET,Id.FOURTH_TILE]:
		check(not Cards.can_add([Id.SOLO],id) and not Cards.can_add([id],Id.SOLO),"self draw only conflicts")
	for suit in Cards.REPLACED_SUITS:
		check(not Cards.can_add([Id.TRIPLE_JOY],suit) and not Cards.can_add([suit],Id.TRIPLE_JOY),"needs all suits")
	check(Cards.can_add([Id.SOLO],Id.FORKED_KONG),"concealed option remains")
	check(not Cards.can_add([Id.RIGHT_ON_TIME],Id.LAST_DANCE) and not Cards.can_add([Id.LAST_DANCE],Id.RIGHT_ON_TIME),"guaranteed draw needs active draws")
	check(Cards.can_add([Id.LINKED_PAIRS],Id.PATH) and not Cards.can_add([Id.LINKED_PAIRS,Id.PATH],Id.ONES),"reserve thirteen opening slots")

func _pairs() -> void:
	for card in [Id.DOUBLE_JOY,Id.TRIPLE_JOY,Id.LINKED_PAIRS]:
		var g := _game([card] if card==Id.TRIPLE_JOY else [card,Id.SWAP_CHARACTERS])
		var gifts := []
		g.augment_triggered.connect(func(seat,id,_caption,_old,values):
			if id==card and seat==0:
				gifts.append_array(values))
		for seed_value in range(1,37):
			g.rng.seed = seed_value
			gifts.clear()
			g.start_hand()
			if card==Id.LINKED_PAIRS:
				check(not Decisions.act(g,0,"choose_suit",0) and Decisions.act(g,0,"choose_suit",2),"exclude replaced suit")
			var slots: int = Cards.CARDS[card].slots
			check(gifts.size()==slots and not gifts.has(g.wildcard) and gifts.all(func(f):return gifts.count(f)==2),"distinct natural pairs")
			check(g.hands[0].size()==13+int(g.dealer==0) and g.wall.size()+g.flowers.reduce(func(n,row):return n+row.size(),0)==91+slots,"external gifts occupy seats")
			for i in range(0,slots,2):
				if card==Id.TRIPLE_JOY:
					check(gifts[i]==gifts[0]+9*(i/2),"three suits, same rank")
				else:
					check(gifts[i]>=9,"no replaced suit")
				if card==Id.LINKED_PAIRS:
					check(gifts[i]/9==2 and gifts[i]==gifts[0]+i/2,"four consecutive pairs")
	var combo := _game([Id.LINKED_PAIRS,Id.CHARACTERS])
	combo.start_hand()
	check(Decisions.act(combo,0,"choose_suit",0) and combo.hands[0].filter(func(f):return f<9).size()>=13 and combo.locked_tiles.size()==5,"all thirteen gifts, only five locked")

func _ranks() -> void:
	var g := _game([Id.ONE_STEP])
	g.hands[0] = [0,7,8,27,33]
	g.drawn = 8
	check(not _edit(g,Id.ONE_STEP,0,[0],[-1]) and not _edit(g,Id.ONE_STEP,0,[2],[9]),"no wrapping between suits")
	check(not _edit(g,Id.ONE_STEP,0,[3],[28]) and _edit(g,Id.ONE_STEP,0,[2],[7]),"shift a number only")
	check(g.drawn==7 and g.item_wait(0,Id.ONE_STEP)==-1,"one shift per hand")
	g = _game([Id.GRAFT])
	check(not _edit(g,Id.GRAFT,1,[0,1],[1,0]),"same suit cannot swap ranks")
	check(_edit(g,Id.GRAFT,1,[0,7],[8,18]) and g.item_wait(0,Id.GRAFT)==4,"swap one and nine across suits")
	g = _game([Id.ABACUS])
	g.hands[0] = [0,13,26]
	g.drawn = 26
	check(not _edit(g,Id.ABACUS,1,[0,1,2],[3,14,23]),"preserve total")
	check(_edit(g,Id.ABACUS,1,[0,1,2],[3,13,23]) and g.hands[0]==[3,13,23],"1+5+9 becomes 4+5+6")
	g = _game([Id.GRAFT])
	g.hands[0] = [0,8,17]
	g.melds[0] = [{"kind":"pung","tiles":[8,8,8]}]
	check(not _edit(g,Id.GRAFT,1,[0,2],[8,9]),"count melds toward the four-copy limit")
	g.melds[0].clear()
	g.wildcard = 9
	check(not _edit(g,Id.GRAFT,1,[0,2],[8,9]) and g.item_wait(0,Id.GRAFT)==0,"cannot create joker or spend rejected attempt")
	g = _game([Id.ONE_STEP])
	g.hands[0] = [0,1,2,3,4,5,9,10,11,18,19,21,27,27]
	g.drawn = 21
	check(not g.can_self_win() and _edit(g,Id.ONE_STEP,0,[11],[20]) and g.can_self_win(),"edit a draw into a legal self win")
	g = _game([Id.ONE_STEP])
	g.drawn = -1
	g.meld_discard = true
	check(_edit(g,Id.ONE_STEP,0,[0],[1]) and not g.can_self_win(),"a post-claim edit never creates a draw")

func _rivers() -> void:
	var g := _game([Id.SECOND_THOUGHT])
	g.rivers[0] = [5,23]
	g.rivers[3] = [4]
	check(not _edit(g,Id.SECOND_THOUGHT,0,[0],[5]) and not _edit(g,Id.SECOND_THOUGHT,0,[0],[4]),"own last only")
	check(_edit(g,Id.SECOND_THOUGHT,0,[0],[23]) and g.rivers[0]==[5,23],"borrow, never remove")
	g = _game([Id.GO_WITH_FLOW])
	g.rivers = [[5,23],[3],[3],[31,32]]
	var data := Edits.context(g,0,Id.GO_WITH_FLOW)
	check(Edits.targets(data,0,[0])==[[23],[3],[32]],"deduplicate four current ends")
	g.rivers[3].pop_back()
	check(not _edit(g,Id.GO_WITH_FLOW,0,[0],[32]) and _edit(g,Id.GO_WITH_FLOW,0,[0],[31]),"claimed end unavailable")
	check(g.item_wait(0,Id.GO_WITH_FLOW)==5,"river recharge")
	g = _game([Id.MANY_RIVERS,Id.HEROIC])
	g.rivers[2] = [8,10,27]
	g.hands[0] = WAIT.duplicate()
	g.wall = [3,4,5,6,7,12,13,14]
	g._draw(0)
	check(not _edit(g,Id.MANY_RIVERS,0,[0],[8]),"old tile cannot be exchanged")
	check(_edit(g,Id.MANY_RIVERS,0,[g.hands[0].rfind(14)],[8]) and g.double_draws==[8,13],"first draw remains identifiable")
	check(not _edit(g,Id.MANY_RIVERS,0,[g.hands[0].rfind(13)],[10]) and g.discard_pair([8,13]),"at most one per double pickup")
	g._draw(0)
	var fresh := [g.hands[0].rfind(g.drawn)]
	check(not _edit(g,Id.MANY_RIVERS,0,fresh,[8]) and _edit(g,Id.MANY_RIVERS,0,fresh,[10]),"distinct targets throughout hand")
	check(g.item_wait(0,Id.MANY_RIVERS)==-1,"two uses per hand")
	g = _game([Id.MANY_RIVERS,Id.LAST_DANCE])
	g.active_draws = 7
	g.rivers[2] = [8]
	g._draw(0)
	check(g.exchange_pick(0) and g.finish_exchange() and Edits.context(g,0,Id.MANY_RIVERS).is_empty(),"final exchange is not a pickup")

func _flowers() -> void:
	for card in [Id.FLOWER_RED,Id.FLOWER_OFFERING,Id.FLOWER_RAIN]:
		var g := _game([card])
		g.wall = [35,29,34]
		g._draw(0)
		check(g.flowers[0]==[34,35] and g.drawn==29,"chain of replacement flowers")
		check(_fan(g)=={Id.FLOWER_RED:4,Id.FLOWER_OFFERING:8,Id.FLOWER_RAIN:6}[card],"each initial flower counted")
		for seat in [1,2,2,3,0,0]:
			Fx.flower(g,seat)
		check(_fan(g)=={Id.FLOWER_RED:6,Id.FLOWER_OFFERING:8,Id.FLOWER_RAIN:18}[card],"personal and table caps")
		if card==Id.FLOWER_RED:
			continue
		if card==Id.FLOWER_OFFERING:
			check(_edit(g,card,0,[0],[9]) and _fan(g)==4,"one resuit costs four potential fan")
		else:
			check(_edit(g,card,1,[g.hands[0].find(27)],[31]) and _fan(g)==12,"east can become red dragon")
		check(not _edit(g,card,0,[0],[18]) and g.item_wait(0,card)==1,"one token per discard")
		for seed_value in range(1,7):
			g.rng.seed = seed_value
			g.start_hand()
			var n: int = g.flowers[0].size()
			var all: int = g.flowers.reduce(func(total,row): return total+row.size(),0)
			check(_fan(g)=={Id.FLOWER_RED:2*mini(3,n),Id.FLOWER_OFFERING:4*mini(2,n),Id.FLOWER_RAIN:6*mini(3,all/2)}[card],"deal flowers count and reset each hand")

func _chows() -> void:
	var g := _game([Id.MIXED_DISH])
	g.turn = 3
	g.offered = 2
	Fx.meld(g,0,{"kind":"pung","tiles":[7,7,7]})
	check(_fan(g)==0,"pung on its own")
	Fx.meld(g,0,{"kind":"chow","tiles":[0,1,2]})
	Fx.meld(g,0,{"kind":"chow","tiles":[0,1,2]})
	check(_fan(g)==6,"both melds pay once")
	g = _game([Id.REACH_ACROSS])
	var e := Cards.trait_for(Id.REACH_ACROSS,"chow_from")
	for seat in [2,3,2,1,1]:
		var uses := Fx.spent(g.powers[0],Id.REACH_ACROSS,e)
		g.turn = seat
		g.phase = Round.Phase.DISCARD
		g.hands[seat] = [2]
		g.hands[0] = [0,1]
		g.hands[3] = [0,1] if seat==2 and uses==0 and g.melds[3].is_empty() else g.hands[3]
		check(g.discard(2),"opponent offers third tile")
		var take := {"kind":"chow","first":0}
		check(g.claims(0).has(take)==(seat==3 or uses<2),"natural chows always remain")
		if seat==2 and g.melds[3].is_empty():
			g.resolve({0:take,3:take})
			check(g.turn==3 and Fx.spent(g.powers[0],Id.REACH_ACROSS,e)==0,"losing priority spends nothing")
		elif uses<2:
			g.resolve({0:take})
			check(g.turn==0 and Fx.spent(g.powers[0],Id.REACH_ACROSS,e)==uses+int(seat!=3),"pay only on successful cross-seat chow")
	g = _game([Id.BANQUET,Id.GLUTTON])
	for seat in [3,3,2,1]:
		g.turn = seat
		g.offered = 2
		Fx.meld(g,0,{"kind":"chow","tiles":[0,1,2]})
	check(_fan(g)==24 and Fx.bonus_for(g.powers[0],Id.BANQUET)==12,"distinct opponents plus all four printed ranks")

func _kongs() -> void:
	for card in [Id.KONG_GLORY,Id.FOURTH_TILE]:
		var g := _game([card])
		for kind in ["kong","added","concealed"]:
			Fx.meld(g,0,{"kind":kind,"tiles":[4,4,4,4]})
		check(_fan(g)==8,"all successful kongs share cap")
	var g := _game([Id.FOURTH_TILE])
	g.hands[0] = [3,4,5,7,8,9,10,11,14,18,32]
	g.melds[0] = [{"kind":"pung","tiles":[27,27,27]}]
	g.hands[1] = WAIT.duplicate()
	check(_edit(g,Id.FOURTH_TILE,0,[0],[27]) and g.rob_kong,"forced added kong can be robbed")
	g.resolve({1:{"kind":"win"}})
	check(g.winner==1 and g.powers[0].bonus==0 and g.melds[0][0].kind=="pung" and g.wall.size()==9,"robbed kong earns nothing")
	g = _game([Id.FORKED_KONG,Id.SOLO])
	g.hands[0] = [3,3,3,4,4,4,8,9,10,11,14,18,30,32]
	g.wall = []
	check(not _edit(g,Id.FORKED_KONG,1,[13],[3]),"no creation when wall empty")
	g.wall = [32,28,31,34,7,9,12]
	check(_edit(g,Id.FORKED_KONG,1,[13],[3]) and g.phase==Round.Phase.SUPPLEMENT,"concealed creation enters supplement picker")
	check(Decisions.act(g,0,"supplement",2) and g.drawn==31 and g.wall==[32,28,34,7,9,12] and g.kong_draw,"only chosen tail tile removed")
	check(g.item_wait(0,Id.FORKED_KONG)==0,"can complete another kong after a supplement")
	check(_edit(g,Id.FORKED_KONG,1,[g.hands[0].rfind(31)],[4]) and Decisions.view(g,0).tail==[32,28,34],"second kong before next discard")
	check(g.item_wait(0,Id.FORKED_KONG)==-1,"both applications spent")
	check(Decisions.act(g,0,"supplement",2) and g.flowers[0]==[34] and g.drawn==32 and not g.kong_draw,"flower replaces from tail and cancels kong flag")
	g = _game([Id.FORKED_KONG])
	g.hands[0] = [3,3,3,3]
	g.drawn = 3
	check(g.declare_kong({"kind":"concealed","tile":3}) and Decisions.view(g,0).tail==[31,32,2],"natural kong also selects tail")
	g = _game([Id.FOURTH_TILE])
	g.melds[0] = [{"kind":"pung","tiles":[6,6,6]}]
	check(_edit(g,Id.FOURTH_TILE,0,[0],[6]),"prepare a real added kong")
	g.resolve({})
	check(g.melds[0][0].kind=="added" and _fan(g)==4 and g.item_wait(0,Id.FOURTH_TILE)==-1,"successful added kong gets fan, uses charge")

func _listen() -> void:
	for card in [Id.PROMISE,Id.RECONSIDER]:
		var g := _game([card])
		g.hands[0] = WAIT+[29]
		g.drawn = 29
		g.wall = [27,31,28]
		var amount := 4 if card==Id.PROMISE else 6
		check(_fan(g)==0 and g.declare_listen(0,[29]),"ready shape alone does not earn fan")
		g.rob_kong = true
		check(_fan(g,0,false)==amount and _fan(g)==amount,"listening also pays for robbed kong")
		g._draw(0)
		if card==Id.RECONSIDER:
			check(Decisions.act(g,0,"withdraw") and _fan(g)==0 and g.declare_listen(0,[28]),"withdraw resets bonus and permits redeclaration")
			g._draw(0)
		check(not Decisions.act(g,0,"withdraw") and _fan(g)==amount,"one withdrawal at most")
	var g := _game([Id.RIGHT_ON_TIME,Id.HEROIC,Id.GROWTH])
	g.hands[0] = WAIT.duplicate()
	g.wall = [27,31,30,28]
	g.powers[0].listening = true
	g.powers[0].listen_draw = 4
	g.active_draws = 6
	g._draw(0)
	check(g.double_draws.size()==2 and g.double_draws[0]==27 and g.can_self_win() and g.wall.size()==2,"third pickup takes winning physical tile first")
	g = _game([Id.RIGHT_ON_TIME,Id.SWAP_CHARACTERS])
	g.hands[0] = WAIT.slice(0,-1)+[7]
	g.wall = [7,31,30,28]
	g.powers[0].listening = true
	g.powers[0].listen_draw = 0
	g.active_draws = 2
	g._draw(0)
	check(g.drawn==28 and g.wall.has(7) and g.discard_pickup(),"never select an outgoing suit")
	g.wall = [33,31]
	g._draw(0)
	check(g.drawn==31 and g.wall==[33],"no retry after unsuccessful search")

func _risks() -> void:
	var g := _game([Id.ALARM])
	g.hands[1] = WAIT.duplicate()
	var risk := Decisions.risk(g,0)
	check(risk.warning and risk.danger.is_empty() and risk.remaining==0 and risk.guard==0,"warning alone")
	g.powers[1].augment = Id.SOLO
	check(not Decisions.risk(g,0).warning,"no risk from a self-draw-only seat")
	g.powers[1].augment = 0
	g.locked_tiles = [27]
	check(not Decisions.risk(g,0).warning,"only playable copies count")
	g = _game([Id.TEST_WATERS])
	g.hands[1] = WAIT.duplicate()
	check(Decisions.act(g,0,"probe",28) and not Decisions.act(g,0,"probe",28) and Decisions.act(g,0,"probe",27),"two distinct probes")
	risk = Decisions.risk(g,0)
	check(risk.remaining==0 and risk.danger==[27] and not Decisions.act(g,0,"probe",30),"probe cap")
	check(g.discard(28) and g.powers[0].probes.is_empty(),"probe budget resets on discard")
	g = _game([Id.EMPTY_CITY,Id.HEROIC,Id.NINE_GRID])
	g.hands[1] = WAIT.duplicate()
	g.hands[2] = [1,1]
	g.double_draws = [31,32]
	check(Decisions.risk(g,0).danger==[27] and not Decisions.act(g,0,"guard",0,-1,[1,27]),"can only guard a dangerous first tile")
	check(Decisions.act(g,0,"guard",0,-1,[27,1]) and g.offered==1 and not g.claims(1).has({"kind":"win"}),"only the second tile is offered")
	check(g.claims(1).has({"kind":"chow","first":0}) and g.claims(2).has({"kind":"pung"}),"other half of double discard remains available")
	g.resolve({1:{"kind":"win","tile":27},2:{"kind":"pung"}})
	check(g.turn==2 and g.rivers[0]==[27] and g.powers[0].guarded==[0],"unprotected tile removed, sideways tile stays")
	g.phase = Round.Phase.DISCARD
	g.turn = 0
	check(Decisions.risk(g,0).guard==0 and Decisions.view(g,0).collections[0].marks==[1],"claimed rank counted and guard spent")

func _lines() -> void:
	var g := _game([Id.FAIR_WIND])
	Fx.discard(g,[8,6],false)
	Fx.discard(g,[16],false)
	check(_fan(g)==0,"same-suit line cannot use another suit")
	Fx.discard(g,[7,5],false)
	check(_fan(g)==4,"unordered overlapping runs pay only once")
	g = _game([Id.THREE_ROADS])
	for tile in [0,12,24,1,13,25,2,14,26,27,33,1,4,7]:
		Fx.discard(g,[tile],false)
	check(_fan(g)==15,"three columns across suits, no duplicate or honor points")
	g = _game([Id.NINE_GRID,Id.HEROIC,Id.ASCENSION])
	for tile in [0,24,19,3,11]:
		Fx.discard(g,[tile],false)
	check(_fan(g,8)==40,"proposal example, multiplier follows two line bonuses")
	Fx.discard(g,[13],false)
	check(_fan(g,8)==52,"diagonal crossing counted")
	Fx.discard(g,[5,7],false)
	Fx.discard(g,[8],false)
	check(_fan(g,8)==76 and Fx.bonus_for(g.powers[0],Id.NINE_GRID)==30,"all eight lines hit five-line cap")
	g.start_hand()
	check(Decisions.view(g,0).collections[0].marks.is_empty() and _fan(g)==0,"next hand has a blank grid")

func _match_resources() -> void:
	var g := _game([Id.SAVINGS])
	for i in 5:
		g.start_hand()
		check(_fan(g)==[2,6,10,10,0][i],"bank carries, caps and clears")
		if i==3:
			g.hands[0] = WAIT+[27]
			g.drawn = 27
			g.turn = 0
			g.wildcard = 33
			check(g.self_win() and g.winning_score.details.get("存点本钱")==10,"cash out before clearing")
		else:
			g.winner = -1 if i==0 else 1
			Fx.finish(g)
	g = _game([Id.COMEBACK,Id.REFORGE,Id.GRAB_BAG])
	for i in 3:
		g.start_hand()
		check(g.phase==Round.Phase.REFORGE and g.reforge([]) and g.phase==Round.Phase.EXCHANGE and g.finish_exchange(),"ordinary exchanges always go first")
		check(g.phase==Round.Phase.PREPARE and Fx.counter(g.powers[0],Id.COMEBACK,"转运签")==mini(2,1+i),"non-winning hands store up to two")
		if i==2:
			g.hands[0] = WAIT.duplicate()
			g.wildcard = 33
			check(not _edit(g,Id.COMEBACK,0,[0],[33]) and _edit(g,Id.COMEBACK,0,[0],[31]),"spend one to choose a non-joker")
			check(Fx.counter(g.powers[0],Id.COMEBACK,"转运签")==1 and g.phase!=Round.Phase.PREPARE,"only one token per deal")
		else:
			check(Decisions.act(g,0,"skip_prepare"),"keep token for future")
		g.winner = -1
		Fx.finish(g)
	g = _game([Id.WINTER_FRIENDS])
	for i in 4:
		g.start_hand()
		if i==3:
			check(g.phase==Round.Phase.DISCARD,"all three tokens exhausted")
			break
		g.hands[0] = WAIT.duplicate()
		g.wildcard = 33
		var data := Edits.context(g,0,Id.WINTER_FRIENDS,true)
		check(data.modes.size()==3-i,"unused options persist")
		var source: Array = [[0,1,6,7],[0,1,2],[0]][i]
		var result: Array = [[18,19,18,19],[12,13,14],[33]][i]
		check(_edit(g,Id.WINTER_FRIENDS,0,source,result) and g._contains_tiles(g.hands[0],result),"open "+["松","竹","梅"][i])
		check(g.phase==Round.Phase.DISCARD and Fx.counter(g.powers[0],Id.WINTER_FRIENDS,["松","竹","梅"][i])==0,"consume once per match")
		Fx.finish(g)
