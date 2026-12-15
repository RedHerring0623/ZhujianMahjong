# 竹间麻将项目约定

本文件适用于整个仓库。玩法细节、番表、开服和打包步骤见 [README.md](README.md)。

## 修改游戏规则

- 本地、人机和联机共用 `client/game/round.gd`。牌墙、摸打、应牌和海克斯触发写在规则层。界面负责收集操作和展示结果，联机请求由服务端裁判校验。
- 新开的联机对局共五局。前三局开局各选一张加入该座位的已选池，五局的生效张数依次为 **1、2、3、3、3**。按卡面区分整场持有的能力和每局重置的备战席、冷却、加番。除卡面另有说明，生成的牌来自牌墙外。起手赠牌仍占 13 张起手牌的名额。
- 改动胡牌或结算时，同时核对国标番型、癞子替代和海克斯加番。算番入口在 `client/game/scoring.gd`，原生扩展在 `client/native/`。[本桌番表](docs/国标81番.md)记录了采用的番值。

## 开发海克斯

- **所有新增或修改的海克斯效果都通过共享扩展接口实现，官方卡与玩家 Mod 遵循同一规则。** 先读 [开发指南](modding/维护指南.md) 和 [接口参考](modding/API.md)。已有接口能表达效果时，组合事件、动作和条件，交给 `Spec.compile_rules()` 校验。
- **缺少能力时，先实现并验证通用接口，再用该接口开发卡片。** 在 `client/game/augments/spec.gd` 定义参数与校验，在共享规则层实现，补充接口文档、正反例和玩家包复用验证。禁止在规则、界面、人机或联机裁判中按卡名、卡号或专属键写效果特例。
- 官方卡在 `client/game/augments.gd` 的 `Id` 末尾登记新编号，保留已有编号和键。在 `client/game/augments/catalog.json` 写卡面，在同目录 `rules.json` 按键写效果数组。玩家包使用相同的 `effects` 数组。游戏内图鉴只读，项目管理工具只维护卡面和清单。
- 查询能力用 `ability(seat, action)` 或 `has_ability(seat, action)`。可叠加的效果通过事件遍历，避免只取第一张。核对具体卡片归属用 `has_card(seat, card)`，枚举用 `cards_for(seat)`。

## 修改联机和牌桌

- `server/match.gd` 负责选卡、行动仲裁、存档和各座位的视图。增加对局状态时，一起检查 `save()`、`restore()` 和旧存档的默认值。公开牌面、明牌能力、私有手牌及牌墙预览按观察者座位区分，动画事件也遵循相同的可见范围。
- 一个请求可以推进多个人机动作。服务端记录各步事件，`client/ui/online_board.gd` 按顺序回放，并复用本地牌桌的 `client/ui/table_motion.gd` 动画。重复轮询同一版本应保留当前选择和播放进度。
- 联机交互用真实 JSON 回包验证。Godot 解码后的数字可能是浮点数，做枚举成员判断或按牌面查找前要统一类型。涉及摸打或海克斯动效时，用“一名玩家加三个人机”检查从玩家出牌到再次摸牌的完整过程。
- 房主权限和积分入账由 `server/service.py` 校验。房主提前结束时，只结算已经完成的小局，所有人回到原房间。重复或过期的请求不能重复记分。

## 运行与验证

Windows 本地调试使用 `启动游戏.cmd`。联机地址由 `client/override.cfg` 中的 `[online]` / `server_url` 指定，该文件由 Git 忽略。

使用 Godot 4.7.2，从仓库根目录运行。首次导入用 `godot --headless --path client --import`，随后按改动选择对应测试。

| 改动范围 | 验证命令 |
| --- | --- |
| 摸打、应牌、整局流程 | `godot --headless --path client --script res://tests/round_test.gd` |
| 番型、癞子和计分 | `godot --headless --path client --script res://tests/scoring_test.gd` |
| 本地牌桌操作和动画 | `godot --headless --path client --script res://tests/table_test.gd` |
| 新增官方卡或共享接口 | `godot --headless --path client --script res://tests/augment_registry_test.gd` 和 `godot --headless --path client --script res://tests/augment_pack_parity_test.gd`，另见 [扩展包、状态与卡面验证](modding/维护指南.md#提交前验证) |
| 海克斯规则和交互 | `godot --headless --path client --script res://tests/augment_test.gd` |
| 联机海克斯组合、回放和重连 | `godot --headless --path client --script ../server/test_augments.gd` |
| 房间权限、三人机、五局结算 | `python server/test_online.py`，用环境变量 `GODOT` 指定可执行文件。测试使用临时数据库。 |

## 交付与提交

- 发布 Windows 客户端用 `一键打包.cmd`。发布 Linux 服务端在 Linux x86_64 下运行 `python3 packaging/build_linux.py`。联机协议变动涉及两端时，交付时说明客户端、服务端各自的更新要求以及远端部署状态。
- 修改完成并通过相关验证后，自动提交本次任务的改动到本地 Git。提交前检查暂存区，保留其他工作的改动。本机配置、构建缓存、发布包和服务端运行数据遵循 [.gitignore](.gitignore)。
