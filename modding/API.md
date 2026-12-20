# 海克斯 API v1

先看 [安装与最小示例](README.md)。本页列出 27 个时机、46 个动作、7 种道具及条件。可以用 [内置规则](../client/game/augments/rules.json) 对照 [官方清单](../docs/官方海克斯.md) 查阅实际组合。字段及枚举区分大小写，未知字段、未知动作、拼错时机或参数越界会使整个包校验失败。

官方卡的规则数组与玩家包的 `effects` 共用 [Spec.compile_rules](../client/game/augments/spec.gd)。缺少时机、动作或条件时，先由项目开发者[扩展共享接口](维护指南.md#扩展共享接口)并验证，再使用新接口编写卡片。玩家包只能使用所安装版本支持的接口。

## 文件格式

每个 JSON 文件最大 64 KiB。最多同时加载 32 个包、128 张扩展卡。每个包 1～32 张。只搜索父目录的直接子文件夹，忽略以点开头的目录和目录链接。文件名、ID、互斥组均用小写英文字母开头，后续可含小写英文字母、数字、下划线或连字符，最长 40 个字符。文件名限制适用于文件名主体。

### mod.json

| 字段 | 必填 | 取值与含义 |
| --- | --- | --- |
| `id` | 是 | 包 ID，不能为 `official`，同时启用的包不能重名 |
| `name` | 是 | 玩家看到的包名，1～40 个字符 |
| `version` | 是 | 版本字符串，1～24 个字符，如 `"1.0.0"` |
| `api_version` | 是 | 整数 `1` |
| `augments` | 是 | 卡片文件路径数组，只能是 `augments/文件名.json` |
| `enabled` | 否 | 布尔值，默认 `true`。`false` 跳过该包 |
| `author`、`description` | 否 | 建议填作者名与包的简短介绍，属于清单内容 |

### augments/文件名.json

| 字段 | 必填 | 取值与含义 |
| --- | --- | --- |
| `id` | 是 | 包内唯一的卡 ID。组合键为 `包ID:卡ID`，无需自己分配数字编号 |
| `title` | 是 | 卡名，1～10 个字符。与官方、同包和其他已加载卡都不能重名 |
| `tier` | 是 | `silver` 白银、`gold` 黄金、`prismatic` 棱彩。决定卡面和参加的品质池，同品质的合法未见卡等概率抽取，详见[选卡概率](README.md#选卡概率) |
| `color` | 否 | 强调色，格式 `#RRGGBB`，默认 `#e7c887` |
| `rule` | 是 | 卡面说明，1～88 个字符，单行，尽量把生效条件、次数和重置时间写清楚 |
| `icon` | 是 | `ink:1` 至 `ink:100`，或 `icons/文件名.png`。后者须为长边不超过 768 像素、最多 1 MiB 的 PNG |
| `group` | 否 | 包内互斥组，同一座位只会获得其中一张。其他包同名组互不影响 |
| `effects` | 是 | 1～12 个效果对象，每个必须有 `on` 和 `action`，其余字段由动作决定 |

路径用正斜杠。禁止跨目录、脚本路径、绝对路径和嵌套子目录。包按 ID 排序，卡片按清单顺序注册。扩展数字 ID 的计算方式为 `100000 + int(SHA256("包ID:卡ID") 的前 7 位十六进制, 16)`。如出现数字 ID 冲突会跳过冲突包。图鉴按目录顺序显示，数字 ID 用于存档与网络消息。

## 牌面与时机

| 牌面 | 数值 |
| --- | --- |
| 一万到九万 | `0`～`8` |
| 一筒到九筒 | `9`～`17` |
| 一条到九条 | `18`～`26` |
| 东、南、西、北、中、发、白 | 依次为 `27`～`33` |
| 本局癞子、本人门风 | 起手的 `tiles` 数组可写 `"wildcard"` 或 `"seat_wind"`，每局按实际牌面解析 |

`suit` 取 `0` 万、`1` 筒、`2` 条。条件 `tile_suit` 另支持 `3` 字。数牌点数为 1～9，字牌没有点数。牌面条件判断实际印刷牌面，癞子替代方案不改变它。花牌独立记录，不能作为起手指定牌。

### 能累计进度的 20 个事件

下表都接受 `add_bonus` 或 `add_counter`。按持有者视角判断条件。同一事件内，按座位已选卡的顺序、再按每张卡的 `effects` 数组顺序处理。上一个效果产生的计数可供下一个效果读取。

| `on` | 触发点 | 牌面或来源 |
| --- | --- | --- |
| `on_acquire` | 第一次携带此卡开始发牌前，每场一次 | 无 |
| `on_round_start` | 每小局开始，已确定庄家、局号、癞子与牌墙，起手赠牌前 | 无 |
| `after_deal` | 起手补花、置换和排序完成，进入变形或换牌操作前 | 无 |
| `before_draw` | 主动摸牌计数已加一，备战席、最后换牌或观星前。庄家首次摸牌也算 | 无 |
| `after_draw` | 实际摸入手牌后，含杠补。被最终换牌截断的摸牌不会再执行普通摸入 | 默认第一张，可逐张 |
| `on_flower` | 自己收下一张花牌，含起手补花 | 无 |
| `on_other_flower` | 他家收下一张花牌 | 摸花者 |
| `on_table_flower` | 任意一家收花，含自己和起手补花。共用同一份触发次数 | 摸花者 |
| `on_listen` | 自己成功报听，先于本次弃牌事件 | 无 |
| `on_other_listen` | 他家成功报听 | 报听者 |
| `on_discard` | 自己成功打牌，包含报听弃牌和摸切 | 默认第一张，可逐张 |
| `on_other_discard` | 他家成功打牌 | 同上，来源为出牌者 |
| `on_discard_claimed` | 自己的弃牌被吃、碰、明杠。点胡不算 | 被取走的牌及取牌者 |
| `on_meld` | 自己完成面子，在对应的吃、碰、杠事件前触发 | 吃进的牌或刻杠牌面 |
| `on_other_meld` | 他家完成面子 | 仅副露类型和副露者 |
| `on_chow` | 成功吃牌 | 吃进的弃牌及出牌者 |
| `on_pung` | 成功碰牌 | 碰进的弃牌及出牌者 |
| `on_kong` | 成功明杠、暗杠或补杠，补摸前。抢杠成功时该补杠不成立 | 开杠牌面 |
| `on_item` | 本座位成功使用任一道具，费用已扣 | 变化后的牌，可用 `own_item` 限定本卡 |
| `on_round_end` | 胡牌或流局结果已确定。累计需使用 `scope: "match"`，从下一局生效 | 无 |

### 计数与结算

| `action` | `on` | 参数和行为 |
| --- | --- | --- |
| `add_bonus` | 上表之一 | 必填 `value`。累计本卡的额外番数，自己胡牌时计入 |
| `add_counter` | 上表之一 | 必填 `name`、`value`。增加一个命名计数，供本卡条件、道具费用和胡牌结算使用 |
| `clear_bonus` | `on_round_end` | 可带 `if`。结算后清空本卡的整场存番，须同时声明 `scope: "match"` 的 `add_bonus`。不影响计数或本局已结算的分数 |
| `collect_lines` | `on_discard` | 按打过的点数连线，双出两张都算。每条线加 `value` 番，合计最多 `max` 番（1～1000）。`lines` 为 1～16 组互不重复的点数组合，如 `[[1,4,7],[2,5,8]]`，每组含 2～9 个不同点数。默认不分花色。可加 `same_suit: true` 按万、筒、条分别记线。字牌不计，弃牌被取走仍保留进度 |
| `add_fan` | `on_win` | 必填 `value`，直接加番 |
| `counter_fan` | `on_win` | 必填 `name`、`value`，每单位剩余计数加 `value` 番，不消耗计数 |
| `suit_fan` | `on_win` | 必填 `suit`、`value`，手牌、胡牌张和副露中每张对应花色的牌加 `value` 番 |
| `multiply_fan` | `on_win` | 必填 `value`，取 2～4 的整数。全部加番结算后再乘，多张卡的倍率依次生效 |

除倍率外，`value` 取 1～100 的整数。`on_chow` 的累计值还可填 `"rank"`，每次按吃进的弃牌点数计算。四种 `on_win` 动作均可带 `if`。系统可能多次试算胡牌，每次对各个癞子替代方案单独套用加番和倍率，不消耗次数或改变计数。

`add_bonus` 和 `add_counter` 共用以下可选参数。

| 参数 | 用法 |
| --- | --- |
| `if` | 先筛选满足所有条件的事件，条件见下表 |
| `per_tile` | 默认 `false`。在 `on_discard`、`on_other_discard`、`after_draw` 设为 `true` 时逐张判断条件、计数和结算 |
| `distinct` | 每小局按一个字段去重。带牌面时可用 `tile` 牌面、`rank` 点数（跳过字牌）、`suit` 花色。表中有来源座位的事件可用 `source`。副露类型事件可用 `meld_kind` |
| `every` | 1～100，默认 1。每满足 N 次触发一次，例如 2 在第 2、4、6 次触发 |
| `limit` | 1～100，每小局最多触发次数。省略则不额外限制 |
| `max` | 1～1000。`add_bonus` 以该卡当前累计番数为上限依据，默认 10000。`add_counter` 以同名计数的余额为依据，默认 1000。已超出上限的数值不会被反向扣减 |
| `scope` | `round` 默认，每小局重置。`match` 在后续小局保留该笔番数或计数余额。触发次数与去重记录始终每局重置 |

计数属于单个座位的单张卡，同名不会跨卡共享。每卡最多 3 个不同名称，每个名称 1～6 个字符。同名 `add_counter` 可以有多个来源，需保持相同 `scope`。引用的名称必须在本卡内有 `add_counter` 声明。计数默认为零。支付后余额可以再次累计。玩家只能查看自己卡片的进度。

先展开逐张事件，再依次检查条件、去重、累计次数、频率与次数上限，最后增加数值。举例见 [拾级而上](advanced/tea_house/augments/steps.json)，重复打出一万与一筒只算同一个点数，五种与九种奖励通过互斥条件分开。

## 带交互或改变规则的动作

有些动作提供一种持续能力，由裁判在固定阶段查询。它们沿用游戏的操作界面、应牌优先级、动画与可见范围。下表没有列出的字段不可使用。

### 起手和局间

| `on` | `action` | 参数和行为 |
| --- | --- | --- |
| `on_opening` | `give_tiles` | `tiles` 填 1～13 个基础牌编号、`"wildcard"` 或 `"seat_wind"`。可选 `animation` 为 `"rise"` |
| `on_opening` | `give_set` | `count` 为 1～4，随机选一种基础牌，给相同的若干张 |
| `on_opening` | `give_pairs` | `count` 为 1～6，随机给若干对，同一批的牌面各不相同。可选 `pattern` 见下文 |
| `on_opening` | `give_suit` | `suit` 指定花色，`count` 为 1～13。可选 `lock: true` 让这些牌只可在吃碰杠后的出牌机会打出，也可用于副露 |
| `after_deal` | `reforge` | 可选 `if` 和 `count`（1～7，默认 7）。起手选择不超过上限的手牌，各自变成另一种随机基础牌 |
| `after_deal` | `exchange` | `numbers` 指定数牌数量，`honors` 指定字牌数量，各 0～5，合计 1～5。生成临时换牌区，可与手牌等量交换 |
| `after_deal` | `prepare` | 变形和换牌全部结束后，每卡每局可选一个操作或跳过。必填 `name`、`kind`，可带 `if` 和 `cost`。支持 `choose`、`sequence`、`wildcard`、`resuit`、`make_pair`、`make_pung`、`copy`、`shift`、`within`。`choose` 可用 `repeat` 连续调整。仅 `resuit` 可指定 `count`（1～4），把最多这些牌换到同一门 |
| `on_round_end` | `carry` | 无参数。结算后从自己手牌与副露中带 5 张到下一局，也可以跳过 |

四种 `give_` 起手赠牌动作都可加 `if`（自选花色连对除外），`pick` 在发牌前单独处理。条件可检查庄家、局号或上一局留下的计数。先处理携带牌和赠牌，再从牌墙补满 13 个起手位。条件赠牌也按可能出现的最大数量预留位置。未触发时正常发牌。变形和开局换牌按座位、持卡顺序排队，都结束后庄家才开始主动摸牌。

`give_pairs` 省略 `pattern` 时沿用原随机赠对。指定后避开本局癞子与自己的置换花色。`natural` 随机选不同牌面，`same_rank` 给三门同点数各一对，要求 `count: 3` 且不能带置换。`consecutive` 在发牌前自选花色，随机起点连给 1～4 对，此形式不接受 `if`，每个座位最多一张且至少保留一门可选。

### 摸牌、应牌与视图

| `on` | `action` | 参数和行为 |
| --- | --- | --- |
| `before_draw` | `bench` | 无参数。提供两个备战席槽位，每次主动摸牌前随机替换其中的牌 |
| `before_draw` | `final_exchange` | `draw` 为 1～100，`count` 为 1～20。第 N 次主动摸牌时展开最多指定张数，取一张后可继续换牌，结束后本局停止主动摸牌 |
| `before_draw` | `reorder` | `count` 为 1～5，可带 `if`、`take_first`。未报听时，允许查看和重排最多该张数的牌墙顶。只有操作者能看预览 |
| `before_draw` | `double_draw` | 无参数。主动连摸两张，分别试胡，否则双张齐打。杠补仍摸一张 |
| `before_draw` | `guided_draw` | 无参数。沿用原生进张候选和牌局中的幸运摸牌权重 |
| `before_draw` | `majority_draw` | `draws` 为 1～100。前 N 次主动摸牌从当前手牌数量最多的类别中取，包含字牌，若牌墙中已无对应牌则额外生成 |
| `before_draw` | `winning_draw` | `draw` 为 1～100。报听后第 N 次主动摸牌从墙中随机取一张不被置换、能自摸的实牌。每局尝试一次，找不到就正常摸。优先于幸运和多数类别，仅影响双摸第一张。与 `final_exchange` 互斥 |
| `on_kong` | `choose_tail` | `count` 为 1～5。成功开杠后从墙尾最多这些牌中选一张补摸。其余次序不变，选花牌正常补花 |
| `on_receive` | `replace_suit` | `suit` 指定花色。起手、变形后和常规摸入时置换该花色，结果避开所有已选的置换花色和癞子 |
| `on_claim` | `self_draw_only` | 可带 `if`。生效时只能自摸，可暗杠，不能应牌和补杠 |
| `on_claim` | `chow_from` | `from` 为 `"across"` 时额外可吃对家，`"any"` 可吃任意一家，`"dealer"` 可吃庄家（本人坐庄则可吃对家）。可选 `limit` 为 1～100，只扣成功的跨位吃牌，吃上家不限 |
| `on_pung` | `choose_wildcard` | 无参数。每小局首次碰牌后，可点选一张手牌变为癞子 |
| `on_discard_claimed`、`after_deal`、`after_draw`、`on_pung`、`on_chow` | `random_wildcard` | 随机选一张自己的手牌变为癞子。可以带 `if`、`every`、`limit`。报听后仅弃牌被吃碰杠时允许这一变化 |
| `before_discard` | `recommend` | 无参数。用内置算法标记建议弃牌 |
| `before_discard` | `withdraw_listen` | `limit` 为每局撤听次数，1～100。自动摸切前可保留新牌、解除听牌，也可继续摸切。再次报听会重新计摸 |
| `before_discard` | `risk` | `mode` 为 `warn` 时提示有无可被点胡的可打牌。`probe` 另须填 `count`（1～14），每次出牌前可查指定种数。`reveal` 标出全部险牌，另可填 `limit`（1～100）允许每局横放对应次数。横放一张险牌后无人能应此张，双出另一张照常应牌。风险仅本人可见，报听后暂停 |
| `on_view` | `reveal` | 无参数。持有者能看其他三家手牌，其他三家能看持有者的手牌。不会公开观星、换牌区和私人计数 |

主动摸牌先累计 `before_draw`，随后轮转备战席，检查最终换牌，再依次进入观星、普通摸牌、花色置换和 `after_draw`。最终换牌生效时会接管这次摸牌。普通摸牌可叠加双摸、数量最多类别与幸运摸牌。抢杠、胡牌、碰杠和吃牌仍由裁判决定，胡牌优先于碰杠，碰杠优先于吃，同优先级按距出牌者的座次决定。

### 出牌技能

`before_discard` 的 `technique` 每局一次，必填 `kind` 和 1～6 字的 `name`。角色与玩家卡共用一个技能位，选卡、刷新和局间替换都会检查互斥。报听或过胡锁手后不能新发动。确认前可取消，校验失败不扣次数。技能独立于道具的冷却和复用。

| `kind` | 附加必填参数 | 效果 |
| --- | --- | --- |
| `river_complement` | 无 | 己方末张弃牌与对手河中同点异门的牌决定第三门目标。将一张同门数牌改成目标。两张弃牌、原牌和目标均排除癞子，手牌与副露合计不超过四张同面牌 |
| `show_chow` | `draws`、`value` | 出牌后亮出一搭，至接下来第 `draws` 次主动摸牌前，可以用这一搭吃任意座位。吃成后胡牌加 `value` 番。与无条件 `self_draw_only` 冲突 |
| `guard_face` | `draws` | 出牌后标记一种余牌，第 `draws` 次主动摸牌起首次打出时不能被点胡。仍可吃碰杠，双出只保护其中第一张，不能同时横放。标记牌离手后失效 |
| `predict_wait` | `value` | 报听时亮出一张真听张和一张同类假听张，按牌面排序，仅本人知道真假。保持本次报听，实际胡到真牌加 `value` 番 |
| `predict_suit` | `value` | 普通出牌时指定一名对手，公开首张数牌的花色和目标。目标下次出牌首张同门，本局胡牌加 `value` 番。不能同时报听或横放 |

`predict_suit` 的操作参数中，`value` 为目标的绝对座位号（0～3，不能选自己），`extra` 为 -1，`tiles` 按出牌先后排列。发动的首张不能是字牌或癞子。弃牌被吃碰杠不撤销标记。目标吃碰后、报听、横放或自动打出的牌都算，依印刷花色判定，字牌判未中。先结算标记再应牌，直接胡该张也可加番，仍须满足起和条件。

可用的单卡示例为 `[{"on":"before_discard","action":"technique","kind":"predict_suit","name":"猜门","value":3}]`。省略 `value` 或传入 `draws` 均会被拒绝。

`draws`、`value` 仅按表填写，均为 1～100 的整数。有加番的技能可用 `bonus_name` 指定结算名称（1～6 字），省略时用技能名。双摸算一次，杠补、补花不计。亮牌不算副露，不能选锁定牌或癞子。下例作为一张卡的 `effects` 可以直接使用。

```json
[{"on":"before_discard","action":"technique","kind":"show_chow","name":"约吃","draws":2,"value":5,"bonus_name":"成约"}]
```

把上例改成 `"draws":0`、省略 `value`、追加第二条 `technique` 都会被拒绝。详见[玩家包正反例和实局测试](../client/tests/augment_technique_test.gd)。

### 道具

`before_discard` 的 `item` 必填 `kind`、`name`、`cooldown`。名称 1～6 个字符。冷却为 1～100，按自己打出的张数递减，双张减 2。可选 `if`、`limit`（每局使用次数，1～100）和 `cost`。费用是从本卡扣减的计数，如 `{"花签":1}`。每个值为 1～1000 的整数。报听后不能主动使用道具。重复查询、取消选择以及裁判拒绝均不扣费。不同卡的道具可以切换，各自冷却。

| `kind` | 玩家操作 |
| --- | --- |
| `wildcard` | 选一张非癞子手牌，变成本局癞子 |
| `copy` | 先选要变的牌，再选另一张复制目标。两张都不能是癞子 |
| `suit` | 选手牌，再选万、筒、条、字之一，随机变成该类中另一张非癞子牌 |
| `shift` | 选数牌再减一或加一，保持花色，不能越过 1 和 9 |
| `resuit` | 选数牌再选另一门，保留点数 |
| `echo` | 选手牌变成自己当前牌河末张的牌面，原牌留在河中。已被取走的牌不可借用 |
| `choice` | `modes` 列 1～4 个不重复的操作，任选一个，预览并确认目标。所有选项共用次数、冷却和费用 |

`shift`、`resuit`、`echo` 要求原、目标牌面不同且均非癞子。下面是一条效果，可直接放入卡片的 `effects` 数组。

```json
{"on":"before_discard","action":"item","kind":"shift","name":"调弦","cooldown":3,"limit":2}
```

### 多选操作

`choice` 和 `prepare` 只选自己的未锁定非癞子手牌。按最终牌面一次性校验，计入副露，不能产生第五张同面牌。除 `wildcard` 外不能改出癞子。改牌不动牌墙或牌河。摸牌后可按新牌自摸，吃碰后仍须出牌。

| 操作 | 效果 |
| --- | --- |
| `shift`、`resuit`、`echo` | 分别加减 1 点、换门、借自己末张，沿用同名道具的选牌规则 |
| `swap`、`balance` | 两张不同门的数牌互换点数，或把 2～3 张数牌的点数总和重新分配。每张保留原花色，点数 1～9 |
| `river_ends`、`river` | 借四家牌河末张之一，或借任意一家牌河现存的任意牌面 |
| `within`、`choose` | 在同类中改一张（万、筒、条、字），或指定任意基础牌 |
| `sequence`、`wildcard` | 把三张改成一副自选顺子，或把一张改成癞子 |
| `added`、`concealed` | 有可补杠的碰牌或手中暗刻时，把另一张改为第四张并立即申请杠。需要处于可开杠的摸牌回合，被抢杠也会消耗道具 |

只含单牌操作的 `choice` 可加 `drawn_only: true`，仅允许改本次主动摸入的牌，或加 `unique_target: true`，同一道具本局不能重复选同一目标牌面。仅当操作全是 `added` 或 `concealed` 且指定了 `limit` 时可设 `cooldown: 0`，这样成功开杠并补摸后能再次申请杠。

下面的效果全桌每收满两张花可换一次门或借一张牌，未使用的每枚印在胡牌时加 3 番。

```json
[
  {"on":"on_table_flower","action":"add_counter","name":"印","value":1,"every":2},
  {"on":"before_discard","action":"item","kind":"choice","name":"落印","modes":["resuit","river_ends"],"cooldown":1,"cost":{"印":1}},
  {"on":"on_win","action":"counter_fan","name":"印","value":3}
]
```

若把上例改为 `"modes":["balance"],"drawn_only":true`，加载会失败，原因是分配点数至少需要两张牌。漏写供费用引用的计数、把 `count` 传给 `risk` 的 `warn` 模式、把 `[1,2,3]` 和 `[3,2,1]` 同时当作两条线也会被拒绝。

## 条件字段

`if` 是对象，所列条件需要同时成立。布尔值写成 `true` 或 `false`，不要加引号。数值比较都使用整数。

| 字段 | 含义和适用范围 |
| --- | --- |
| `wall_lt`、`wall_gte` | 余墙少于、至少指定张数，0～144 |
| `round_gte`、`draw_gte`、`flower_gte` | 小局号、本人主动摸牌次数、本人收花数至少达到该值，0～144 |
| `dealer`、`listening` | 本人是否坐庄、是否已经报听 |
| `counter_gte`、`counter_lt` | 本卡每个指定计数至少达到、严格小于给定阈值。如 `{"台阶":5}`，阈值 1～1000 |
| `tile_suit`、`tile_rank`、`is_wildcard` | 限上表带牌面的事件及 `on_win`。花色 0～3，点数 1～9，是否为癞子用布尔值。胡牌事件使用胡牌张 |
| `meld_kind` | 仅 `on_meld`、`on_other_meld`、`on_kong`。可选 `chow` 吃、`pung` 碰、`kong` 明杠、`added` 补杠、`concealed` 暗杠 |
| `own_item` | 仅 `on_item`，是否为本卡提供的道具 |
| `supplement` | 仅 `after_draw`，这次是否为开杠补摸。普通摸牌遇花后从尾部补花仍属该次普通摸牌 |
| `self_draw`、`kong_draw`、`rob_kong` | 仅 `on_win`。是否自摸、是否杠上开花、是否抢杠胡 |
| `winner`、`draw_game` | 仅 `on_round_end`。本人是否胡牌、是否流局。`winner: false` 也包含流局 |

## 组合限制

- 同一座位不能重复选同一数字 ID 或同一包内同组卡。总起手预留最多 13 张，含 `carry` 预留的 5 张。锁定牌最多 10 张，直接指定 `"wildcard"` 最多两张。
- 同花色的锁定和置换互斥。已经置换的花色不能再置换。无条件的 `self_draw_only` 与依赖吃、碰的效果以及 `chow_from` 互斥。按条件生效的限制只在条件满足时阻止应牌。
- 每个座位只能有一个同类交互。`carry`、`reforge`、`exchange`、`bench`、`final_exchange`、`reorder`、`double_draw`、`guided_draw`、`majority_draw`、`self_draw_only`、`choose_wildcard`、`recommend`、`reveal`、`chow_from`、`risk`、`withdraw_listen`、`choose_tail`、`winning_draw`、`inspect`、`reduce_wait`、`seal_wildcard`、`pass_lock`、`redraft` 和 `extra_reroll` 各自限一张来源卡。
- 同一张卡可重复声明 `add_bonus`、`add_counter`、`add_fan`、`counter_fan`、`suit_fan`、`give_tiles`、`give_set`、`clear_counter`。每种时机的 `prepare` 最多四个，`reduce_wait` 每种目标限一条。其他动作在一张卡里只能出现一次。一张卡的 `exchange` 不能与 `reforge` 或 `final_exchange` 同时使用。
- 跨卡冲突由候选池筛掉，卡内冲突在加载时报告。包作者仍需检查是否有永远达不到的条件，并实测平衡、耗时和说明是否准确。

## 扩展条件与按拆法结算

| 条件 | 用法 |
| --- | --- |
| `fan_any` / `fan_all` | 仅 `on_win`。本桌番名组成的非空、不重复列表。检查当前拆法实际计入的任一项或全部，已被高番包含的项目不计。 |
| `wildcards_lt` / `wildcards_gte` | 仅 `on_win`。比较最终手牌、胡牌张和所有副露中实际印着本局癞子牌面的张数，双摸排除多余牌。 |
| `closed` / `pair_count` | 是否门清（仅暗杠仍门清）。对子种数按手牌恰好出现两次的牌面计算，整数 0～7。 |
| `seat_wind` / `last_winner` | 东南西北为 0～3。上局是否自己胡，首局、上局流局或旧档无记录时均为否。 |
| `higher_scores` / `tier_count` | 开局净分严格高于自己的对手数 0～3。已持有的品质数 1～3，计入本卡。 |
| `draw_lt` / `draw_in` | 主动摸牌次数小于指定数，或当前次数属于序号列表（1～144，最多 12 项）。杠补、补花不递增。 |
| `source_dealer` / `source_offset` | 有来源的事件可判断来源是否为庄家，或相对位置（自己、下家、对家、上家为 0～3）。胡牌来源为放铳或被抢杠者，自摸两条件均不成立。 |
| `tile_kind` / `manual` | 牌面类别 `number`、`wind`、`dragon`、`honor`、`orphan`（幺九及字）。`manual` 仅用于自己的弃牌事件，报听当次为真，锁定后摸切为假。 |
| `meld_in` / `flower_group` | 副露类型列表，成员同 `meld_kind`。收花事件分 `seasons`（春夏秋冬）和 `plants`（梅兰竹菊）。 |

`on_item` 可用 `distinct: "item_card"` 按提供道具的卡去重。`add_counter` 的 `value` 还可以是 `"higher_scores"`。局末用 `clear_counter` 指定同卡的整场计数 `name`，按 `if` 归零。

举例，计入平和与断幺中的一项加 3 番，两项都计入时共加 5 番。先按拆法分别计算加番，再翻倍，自动胡牌取总番最高的一种。

```json
[
  {"on":"on_win","action":"add_fan","value":3,"if":{"fan_any":["平和","断幺"]}},
  {"on":"on_win","action":"add_fan","value":2,"if":{"fan_all":["平和","断幺"]}}
]
```

反例包括 `fan_any: ["平和","平和"]`、弃牌事件判断番型、胡牌事件判断副露类型，以及局末清空每局重置的计数。可运行 `res://tests/augment_conditions_test.gd` 验证玩家包与旧档。

## 发牌前选择与座位规则

- `on_opening` 的 `pick` 允许在发牌前选门（`mode: "suit"`）或选春夏秋冬（`mode: "season"`）。已置换的花色不可选。选择按座位、卡片、当局隔离，选门可附带 `ranks`，指定该门 1～9 中互不重复的起手点数并占用起手位。`give_tiles` 也接受 `"seat_wind"` 表示本人门风。
- `chosen_suit` 按带牌面事件的本次牌面判断。胡牌专用的 `chosen_flush` 检查替代后的所有数牌和副露，至少有一张数牌且同为所选花色。收花事件的 `chosen_flower` 检查实际花牌。三者都接受布尔值，需要同卡对应的 `pick`。
- `on_draft` 的 `preserve_suits` 与任意置换花色互斥。`reforge` 可带 `if` 和 `count`（重换上限 1～7，默认 7）。`chow_from` 的 `from: "dealer"` 允许闲家额外吃庄家、庄家额外吃对家，正常吃上家不消耗次数。
- `reorder` 支持 `if`，可设 `take_first: true` 使自选摸入优先于引导摸牌。遇花照常从牌尾补，报听后跳过排序。二选一叠加双摸时，第二张从未选牌下方取，牌墙只剩一张时照常取尽。指定摸入的时段不能与 `majority_draw` 的强制摸牌时段或 `final_exchange` 开始后的停摸时段重叠。例如前 3 摸强制类别与第 4、8 摸自选可以共存，前 4 摸强制类别则不行。

例如下面的玩家卡起手选门后得到该门的二、五、八，吃到该门加番。

```json
[
  {"on":"on_opening","action":"pick","mode":"suit","ranks":[2,5,8]},
  {"on":"on_chow","action":"add_bonus","value":2,"if":{"chosen_suit":true}}
]
```

选季却填写点数、重复点数、未提供选门却用 `chosen_flush` 都会被拒绝。断线恢复、选择私密性、起手补花和庄家轮转见 `res://tests/augment_opening_api_test.gd`。

## 按操作计费与连续改牌

`choice` 的可用操作新增以下目标。沿用禁止未授权造癞、改锁定牌和凭空造出第五张同面牌的规则。对子和单张按当前手牌统计，副露只参与张数上限检查。

| 操作 | 可选牌面 |
| --- | --- |
| `make_pair` / `make_pung` / `copy` | 一张单牌改成另一张单牌、改成某对的第三张、复制其他手牌的牌面 |
| `orphan` | 重复的幺九字牌改为手中没有的幺九字牌 |
| `wind_dragon` / `wind` | 风牌改成中发白之一、改成自选风牌 |
| `to_suit` | 保持点数改到本卡所选花色，需有选门能力 |
| `river_next` / `river_across` / `river_prev` | 下家、对家、上家牌河仍存在的牌面，不移走弃牌 |

`mode_if` 的键为本卡 `modes` 中的操作，值为附加条件。`mode_cost` 使用同样的键，值为费用映射，不能与公共 `cost` 同时指定。确认时只支付选中的操作。以下例子在东家时开放复制，其他座位仍可花签换门。

```json
[
  {"on":"on_round_start","action":"add_counter","name":"签","value":1},
  {"on":"before_discard","action":"item","kind":"choice","name":"巧变","cooldown":2,"modes":["copy","resuit"],"mode_if":{"copy":{"dealer":true}},"mode_cost":{"resuit":{"签":1}}}
]
```

`prepare` 也支持 `make_pair`、`make_pung`、`copy`、`shift`、`within`。起手 `choose` 可指定 `repeat`（1～4），首次确认时付一次费用，此后不能重复选刚改过的牌，跳过结束剩余操作。`on_pung` 上的 `prepare` 在声明改癞前结算，按符合条件的碰牌次数计算 `every` 和 `limit`，跳过也占一次机会。多个来源依次处理，最后回到出牌。

```json
[{"on":"on_pung","action":"prepare","kind":"make_pung","name":"成刻","every":2,"limit":1}]
```

未定义的费用、引用不存在的模式、碰后设置 `repeat` 都会被拒绝。见 `res://tests/augment_edits_api_test.gd`。

## 查险、冷却与复用

- `before_discard` 上的 `inspect` 指定同卡计数 `name`。每查一种可打牌面扣 1 点，仅向本人展示已查牌是否可被点胡。弃牌清查验记录，未用的计数按原作用域保留。与免费 `risk` 分开。操作 `probed_resuit` 只允许将本次付费查出且当前仍危险的数牌换门。
- `on_item` 上的 `reduce_wait` 指定正整数 `value`。使用其他道具时 `target: "self"` 减少本卡冷却，使用本卡时 `target: "others"` 减少其他道具冷却。不扣至负数，不重置次数，不再触发使用事件。须有带冷却的道具，每种目标限一条。为防两个道具互相充满后无限循环，两次弃牌之间，每件既没有 `limit` 也没有 `unique_target` 的道具最多靠减冷却充满一次。之后仍可减至剩 1 张，实际弃牌照常充能。
- `choice` 道具可以设 `replay: true`，需要提供 `limit` 和一个基础模式，不能设置按模式条件、费用、新摸限定或目标去重。它可重用同局其他卡已使用过的改牌操作，遵守当前牌河、选门、来源、目标去重等限制，但不花原道具次数、费用和冷却。只计为本卡使用。不能重复造癞、开杠或复用类道具。旧式随机换类仍为随机，其对应模式 `roll_suit` 按选中的万、筒、条、字随机落牌。

```json
[
  {"on":"on_other_listen","action":"add_counter","name":"签","value":1,"distinct":"source"},
  {"on":"before_discard","action":"inspect","name":"签"},
  {"on":"before_discard","action":"item","kind":"choice","name":"避险","modes":["probed_resuit"],"cooldown":1,"limit":1}
]
```

没有查牌能力的 `probed_resuit`、不限制次数的复用、无道具的减冷却会被拒绝。见 `res://tests/augment_items_api_test.gd`。

## 起手立约和按座位生效的限制

`after_deal` 的 `pledge` 需要按钮名 `name`，在所有起手换牌和调整完成后、庄家摸牌前，用卡面规则询问本人。可在后续支持的事件中用 `accepted` 布尔条件判断本局是否接受。多张卡按持有顺序各自选择。选择未完成时两种判断都不成立。

`on_claim` 的三个持续动作均可带 `if`。每次判断都会重读本卡条件。

| 动作 | 作用 |
| --- | --- |
| `seal_wildcard` | 只对本人按印刷牌面算牌。听牌、胡牌、推荐、引导摸牌和查险同步，其他座位和桌面癞子标记不变。 |
| `deny_win` | 不可点胡或抢杠胡，仍可照常吃碰杠。 |
| `self_draw_only` | 不可应牌或补杠，仍可暗杠和自摸。 |

`passed_draw_gte` / `passed_draw_lt` 判断最近一次实际弃牌时累计的主动摸牌次数，尚未出牌为 0。可用于第 N 摸自摸和弃牌之间的界限。`choice` 道具的 `warning` 可填 1～24 字，确认前提示使用后果。

```json
[
  {"on":"after_deal","action":"pledge","name":"封印"},
  {"on":"on_claim","action":"seal_wildcard","if":{"accepted":true}},
  {"on":"on_win","action":"add_fan","value":8,"if":{"accepted":true,"wildcards_gte":1}}
]
```

缺少 `pledge` 或发牌前判断 `accepted` 均无效。原生弃牌路线与摸牌分类和算番一致，使用 -1 表示无癞子。见 `res://tests/augment_pledge_api_test.gd`。

## 过胡锁手

`on_claim` 的 `pass_lock` 在本人第一次满足条件且能合法点胡时增加“过胡锁手”选项。抢杠不触发。普通过牌也结束本局这次机会，轮询不消耗。选择锁手按过牌参与应牌仲裁，其他人仍能应牌。本人此后仅能自摸，不能撤听、改牌或开杠。接下来 `draws` 次主动摸牌各取两张，任一张可胡，否则两张均打出，之后恢复单摸摸切。牌墙只剩一张时按实际摸入数处理。

```json
[{"on":"on_claim","action":"pass_lock","draws":3,"if":{"closed":true}}]
```

显式报听用 `listening` 判断。需要同时涵盖过胡锁手时用 `hand_locked`。锁手不会触发报听事件。重复双摸、禁止应牌、定向自摸、最终换牌与本动作互斥，`draws` 不能为零。见 `res://tests/augment_lock_api_test.gd`。

## 选卡与同品质替换

| 时机 | 动作与参数 | 效果 |
| --- | --- | --- |
| `on_draft` | `extra_reroll` | 获得后的下一轮选卡，所有已刷新位置共享一次额外刷新。若无后续轮次，可用 `on_acquire` 配合 `round_gte` 和整场计数设计替代收益。 |
| `on_draft` | `redraft`，`start` 为 4 或 5 | 该局起，每次发牌前可以指定另一张持有卡，查看三张同品质、与其余卡兼容的新候选。确认永久替换，全场一次。放弃后原卡不变，下局仍有机会。 |

```json
[{"on":"on_draft","action":"redraft","start":4}]
```

候选不会包含已经过期的额外刷新能力或再换卡能力。新卡从下一次发牌开始按首次获得处理，不能追溯触发上一局的留牌。未选择换出目标时不下发候选。刷新、换卡和重连不会改变牌墙随机序列。扩展包同样走私有视图和服务端 ID 校验。第三局开始换卡或给额外刷新附加次数均无效。见 `res://tests/augment_draft_api_test.gd`。
