# 海克斯 Mod 开发与安装

| 你想做什么 | 从这里开始 |
| --- | --- |
| 看现有卡片 | 在首页打开「海克斯图鉴」，或查看 [28 张官方卡清单](官方海克斯.md) |
| 打包前换图、改名、调整品质 | 在项目根目录双击 [海克斯管理.cmd](../海克斯管理.cmd)，见 [项目内维护](#项目内维护) |
| 用已有能力做一张新卡 | 复制 [竹林小课](examples/bamboo_school)，或照着下方的最小示例写两个 JSON 文件 |
| 设计计数、道具消耗、跨局保存或去重 | 看 [茶楼手记](advanced/tea_house) 和 [API v1 参考](API.md) |
| 在引擎里添加新能力 | 看 [规则层开发与验证](维护指南.md) |

游戏内的图鉴只读。可以筛选品质、查看扩展来源或翻页，不能保存、导入图片、改名或修改规则。运行时加载的玩家包只能新增卡片，不能覆盖官方卡片。游戏只解释支持的 JSON 动作并读取声明的 PNG，不执行包里的脚本、动态库或 PCK。

## 安装与试玩

1. 启动一次游戏，再完全退出。在 Windows 文件资源管理器地址栏粘贴 `%APPDATA%\Godot\app_userdata\竹间 · 四人麻将\mods`。这是默认的 `user://mods`。
2. 解压扩展，把带有 `mod.json` 的**整个文件夹**放进 `mods`。例如复制本仓库的 [bamboo_school](examples/bamboo_school)，最后应当能打开 `mods\bamboo_school\mod.json`。可以同时放多个包。
3. 重新打开游戏，进入「海克斯图鉴 → 扩展」。安装该示例后应在同一页看到 5 张卡。点击任意一张放大，卡下会标注「竹林小课 · 1.0.0」。左右方向键在列表中翻页，在放大时切换卡片。按 Esc 返回列表。
4. 用「测试海克斯」直接选卡试玩，扩展位于内置卡之后。测试桌不写本地积分。新开的「人机对战(海克斯)」也会把已加载的卡加入候选池，五局结束仍按本地规则记录积分和战绩。标准场不受影响。
5. 要停用某个包，先结束使用该包的对局，退出游戏后移走包文件夹，或在该包的 `mod.json` 把 `enabled` 设为 `false`。再次启动生效。

游戏每次启动只扫描一次。切回菜单不会重新加载。可以用环境变量 `MAHJONG_MODS` 指定另一个**包含多个包的父目录**，它会替代默认目录。Android 客户端使用应用自己的 `user://mods`，目前没有面向玩家的文件导入界面。项目管理工具仅在源码工程里运行。

在 Windows 上从仓库根目录执行以下 PowerShell 命令，可以临时试用示例，不必复制文件。关闭这个 PowerShell 窗口即可结束临时配置。

```powershell
$env:MAHJONG_MODS = (Resolve-Path .\modding\examples).Path
.\启动游戏.cmd
```

把 `examples` 换成 `advanced` 可试用 3 张带计数器的进阶卡。两组示例都不会随客户端自动启用。

## 写第一张卡

新建以下目录。文件使用 UTF-8 编码，不要把隐藏的 `.txt` 扩展名一起保存。

```text
mods/
└── spring/
    ├── mod.json
    └── augments/
        └── breeze.json
```

在 `spring/mod.json` 中列出要加载的卡片，数组顺序就是包内展示顺序。

```json
{
  "id": "spring",
  "name": "春日牌谱",
  "version": "1.0.0",
  "api_version": 1,
  "augments": ["augments/breeze.json"]
}
```

将以下内容保存到 `spring/augments/breeze.json`。起手的两个东风占用原本 13 张中的两个位置。胡牌时如果是自摸，再加 3 番。

```json
{
  "id": "breeze",
  "title": "东风徐来",
  "tier": "silver",
  "icon": "ink:28",
  "color": "#8fd7bf",
  "rule": "起手自带一对东风，自摸额外加 3 番。",
  "effects": [
    {"on": "on_opening", "action": "give_tiles", "tiles": [27, 27]},
    {"on": "on_win", "action": "add_fan", "value": 3, "if": {"self_draw": true}}
  ]
}
```

`rule` 是给玩家看的说明，真正的效果由 `effects` 执行。修改任一项时要核对另一项。要用自己的图片，添加 `spring/icons/breeze.png`，将 `icon` 改为 `"icons/breeze.png"`。建议使用 720 × 480 横图，主体放在中间，便于牌桌小图裁切。PNG 长边最多 768 像素，文件最多 1 MiB。

包 ID 与卡片 ID 共同组成稳定标识 `spring:breeze`。发布后请保留这两个 ID。分发时保留包目录结构，给出版本号与校验结果。修改内容后递增 `version`，保存旧版供尚未结束的对局继续使用。

## 校验与排错

在安装有 Godot 4.7.2 的开发机上，从仓库根目录运行。若 `godot` 不在 PATH，可在 PowerShell 将 `godot` 换成 `& $env:GODOT`，并先把 `GODOT` 指向 Godot 可执行文件。

```powershell
godot --headless --path client --import
godot --headless --path client --script ../tools/check_mods.gd -- "$PWD\modding\examples"
godot --headless --path client --script ../tools/check_mods.gd -- "$PWD\modding\advanced"
```

最后一个参数改为自己的 `mods` 绝对路径即可检查全部包。省略时优先使用 `MAHJONG_MODS`，否则使用默认目录。输出包括包名、版本、每张卡的数字 ID、触发时机以及规则集 SHA-256。退出码 0 表示通过，1 表示目录不存在或有错误。

| 现象 | 检查方法 |
| --- | --- |
| 图鉴里没有扩展 | 检查目录层级、是否已解压、是否完整重启、环境变量是否指向其他目录、`enabled` 是否关闭 |
| 只少一个包 | 「扩展」页下方会显示首个问题。运行校验命令查看完整列表。一张卡不合法会跳过整个包 |
| 卡片出现但效果与说明不同 | 核对 `effects`、事件、数牌编号和 `if`。界面不会根据描述推断规则 |
| 旧对局里选不到新卡 | 旧的纯官方存档保持官方候选池。先完成原对局再开新场 |
| 无法续局或加入扩展房 | 恢复开局时同一套包与游戏版本，核对完整校验值后重启。失败时本地原存档保留 |
| 找不到扩展房按钮 | 确认本机成功加载至少一张扩展卡，服务端已更新并声明支持 API v1 |

## 联机

- 服务端管理员将经过审核的包放在 `engine.py` 同级的 `mods` 目录。源码部署为 `server/mods`，Linux 发行包为 `mahjong-server/mods`。也可在启动服务前设置 `MAHJONG_MODS` 为绝对路径。重启服务后才会读取新内容。
- 每位玩家都要安装相同的全部启用包，并使用相同的游戏版本。服务端不会接收玩家上传的规则，也不会向其他客户端分发文件。管理员应在开房前确认所有包校验通过。
- 点击「创建扩展房 · 不计积分」。服务端裁判维护选卡、合法行动、私有状态、重连和结算。房内照常显示得失，正常打完或房主提前结束均不改账号积分。选「创建房间」仍使用纯官方卡池和原积分规则。
- 纯官方旧存档和旧房间按原规则继续。扩展房与本地扩展存档会固定开始时的规则集。包版本、卡面、规则、PNG 或启用包集合有变化，都有可能使校验值改变。不要在未结束的对局中替换这些内容。

## 项目内维护

**只有源码工程里的 [海克斯管理.cmd](../海克斯管理.cmd) 可以修改官方卡面。** 它先调用 Godot 导入项目，再单独运行 [编辑工具](../tools/augment_editor.gd)。Windows 和 Android 导出仅包含运行游戏需要的数据和素材。

1. 按编号、英文键、名字或说明检索，或按稀有度筛选。在左侧选择一张卡。
2. 改名称、稀有度、强调色和说明。可选择 28 幅水墨插画之一，或将 PNG、WebP 拖进窗口。项目图片长边最多 4096 像素，推荐横向 3∶2。右侧实时预览卡面。
3. 可以连续编辑多张，星号标识未保存项。「还原当前卡」恢复上次保存的内容。按 Ctrl+S 或「保存全部」写入 [卡面目录](../client/game/augments/catalog.json)，同时更新 [官方清单](官方海克斯.md)。新图写入 `client/assets/augments/custom/`，不会将本机图片路径写入项目。
4. 重启源码游戏或重新导入项目，检查图鉴、选卡、鼠标悬浮和手机查看列表。提交目录、清单及新增图片和对应的 `.import`，再按 [打包说明](../README.md#一键打包-windows-版) 导出。已经发布的版本不会因修改工程文件自动改变。

工具不改数字 ID、英文键、效果、账号或存档。强调色用于牌桌提示和边框，稀有度决定卡面样式。实际触发效果见 [内置规则](../client/game/augments/rules.json)。若保存期间外部改动导致清单未同步，检查文件后可用 `godot --headless --path client --script ../tools/augment_editor.gd -- --write-list` 重新生成。只核对时使用 `--check-list`。
