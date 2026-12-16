# 星火游戏厅 · GitHub 游戏候选清单

2026 年 12 月 16 日 · 初次筛选时游戏库有 552 款。下表保留当时的来源、版本和测试指纹。

**569 款版已收录其中 17 款**，在首页搜索“本次新增”即可查看。包括用户提供的 The Mad Wizard 和下方 9 款 MK1_NES，以及 Annalog、Cybercoaster、Nova the Squirrel、Codemaster、Double Action Blaster Guys、Sir Ababol Remastered 和 Wo Xiang Niao Niao。部分游戏改用源码编译版，实际指纹以 [games.json](../fc/assets/games.json) 为准。剩余 50 款自制游戏和 8 款经典游戏仍待补充。

《拉拉序章》是试玩版。《密码大师》在标题页按空格切换双人，回车确认，2P 用方向键加逗号或句号出题。《双人爆破小队》进入 Play Game 后选 Both，按 K 确认。

**67 款自制游戏**通过项目现有 macOS FCEUmm 内核的基础测试，另列 **8 款经典游戏**供核对。点击游戏名可查看固定版本的 GitHub 文件。指纹列显示去掉卡带头和训练区后，程序与图形数据 SHA-1 的前 10 位。

**筛选方法**　按完整内容指纹去重，再核对名称和已知版本。例如《记忆翻牌屋》《小镇保卫战》在其他库中有不同版本，均已排除。未计入教学样例、已识别的工具和重复合集。

**测试范围**　检测有效画面，对比有无按键的运行结果，重新加载卡带并恢复快照，继续 60 帧后对比画面和内存。未逐一通关、核验双人全流程或在 Windows 复测本批候选。多人标记来自游戏说明。通过测试不代表已获打包分发许可。

## 一、经典 FC 游戏线索 · 8 款

按 [FC_ROMS 中文目录](https://github.com/zdg-kinlon/FC_ROMS) 的中英文名称对比本地标题和别名。以下条目只核对了目录，仍可能存在异名版本。未下载这些商业游戏，未确认再分发授权。

| 游戏 | 目录编号 | 对照名称 |
|---|---|---|
| 热血格斗传说 | [1189](https://github.com/zdg-kinlon/FC_ROMS/blob/ec4aa000413488c3d95f6aeb69adcfd57adb6b7d/README.md?plain=1#L1277) | Nekketsu Kakutou Densetsu |
| 热血冰球部 | [1107](https://github.com/zdg-kinlon/FC_ROMS/blob/ec4aa000413488c3d95f6aeb69adcfd57adb6b7d/README.md?plain=1#L1195) | Ike Ike! Nekketsu Hockey-bu |
| 热血时代剧（热血道中记） | [1020](https://github.com/zdg-kinlon/FC_ROMS/blob/ec4aa000413488c3d95f6aeb69adcfd57adb6b7d/README.md?plain=1#L1108) | Downtown Special |
| 忍者猫 | [1014](https://github.com/zdg-kinlon/FC_ROMS/blob/ec4aa000413488c3d95f6aeb69adcfd57adb6b7d/README.md?plain=1#L1102) | Kyatto Ninden Teyandee |
| 鸟人战队 | [1089](https://github.com/zdg-kinlon/FC_ROMS/blob/ec4aa000413488c3d95f6aeb69adcfd57adb6b7d/README.md?plain=1#L1177) | Choujin Sentai - Jetman |
| 宇宙巡航机2 | [0584](https://github.com/zdg-kinlon/FC_ROMS/blob/ec4aa000413488c3d95f6aeb69adcfd57adb6b7d/README.md?plain=1#L672) | Gradius II |
| 火焰之纹章 · 暗黑龙与光之剑 | [0809](https://github.com/zdg-kinlon/FC_ROMS/blob/ec4aa000413488c3d95f6aeb69adcfd57adb6b7d/README.md?plain=1#L897) | Fire Emblem |
| 火焰之纹章外传 | [1116](https://github.com/zdg-kinlon/FC_ROMS/blob/ec4aa000413488c3d95f6aeb69adcfd57adb6b7d/README.md?plain=1#L1204) | Fire Emblem Gaiden |

## 二、NESDev 社区游戏库 · 17 款

[Homebrew DB](https://github.com/nesdev-org/homebrew-db/tree/master/entries) 提供游戏文件和独立条目。授权栏按各条目的标注填写，空缺项需向作者确认。

| 游戏 | 玩法或说明 | 授权或核对入口 | 内容指纹 |
|---|---|---|---|
| [Annalog](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/annalog/annalog.nes) | 探索遗迹与编程解谜 | [GPL-3.0-or-later](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/annalog/game.json) · [源码](https://github.com/mdsteele/annalog) | `ffd0d036cd` |
| [Cybercoaster](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/cybercoaster/cybercoaster.nes) | 街机 | [CC-BY-4.0](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/cybercoaster/game.json) | `8cbbd70d16` |
| [Irritating Ship](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/irritating-ship/irritating-ship-NESdev-Compo-2022.nes) | 飞船避障 | [待确认](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/irritating-ship/game.json) | `0b0464b00f` |
| [Chessnovice](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_chessnovice/files/chessnovice.nes) | 国际象棋 · 双人 | [待确认](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_chessnovice/game.json) | `7b0b7ef816` |
| [Color Match Combat](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_color-match-combat/files/color-match-combat.nes) | 颜色配对 · 双人对战 | [待确认](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_color-match-combat/game.json) | `227fae7647` |
| [DIG](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_dig/files/dig.nes) | 挖掘收集 | [待确认](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_dig/game.json) | `23232d7f5c` |
| [Enter Password](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_enter-password/files/typing.nes) | 输入模拟 | [待确认](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_enter-password/game.json) | `333bd867c3` |
| [Guild Quest](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_guild-quest/files/guild_quest.nes) | 冒险角色扮演 | [待确认](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_guild-quest/game.json) | `421d152cad` |
| [Heist](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_heist/files/heist.nes) | 塔防动作 · 双人 | [待确认](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_heist/game.json) | `c264441531` |
| [Kart Racer](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_kart-racer/files/kart_racer.nes) | 卡丁车 · 本地多人 | [待确认](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_kart-racer/game.json) | `937d2be0a9` |
| [Quarti](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_quarti/files/quarti.nes) | 节奏 | [待确认](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_quarti/game.json) | `66b9fa567f` |
| [SUDOKU 23](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_sudoku-23/files/sudoku.nes) | 数独 | [待确认](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_sudoku-23/game.json) | `fd320f0bfd` |
| [Super Snake Off](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_super-snake-off/files/SnakeOff.nes) | 贪吃蛇 · 双人对战 | [待确认](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_super-snake-off/game.json) | `a4a5407d22` |
| [Tiny Golf](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_tiny-golf/files/golf.nes) | 迷你高尔夫 · 本地多人 | [待确认](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_tiny-golf/game.json) | `b6f237e83e` |
| [Treasure Hunt](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_treasure-hunt/files/treasurehunt.nes) | 寻宝解谜 · 双人 | [待确认](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/johnybot_treasure-hunt/game.json) | `4d08f47c97` |
| [Nova the Squirrel](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/novathesquirrel/nova.nes) | 松鼠平台冒险 | [GPL-3.0-or-later，素材 CC-BY-NC-SA-4.0](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/novathesquirrel/game.json) · [源码](https://github.com/NovaSquirrel/NovaTheSquirrel) | `100ab290cb` |
| [My DVD Logo Daycare!](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/wrymouth_my-dvd-logo-daycare/files/dvd_logo.nes) | 街机生存 | [待确认](https://github.com/nesdev-org/homebrew-db/blob/7410c2d3e7cebbea4b4c68fd151c76c4aa46791c/entries/wrymouth_my-dvd-logo-daycare/game.json) | `d73f2d4924` |

## 三、独立作者项目 · 2 款

原作者仓库包含源码和游戏文件。From Below 所附许可文本署名为 Doug Fraker，未据此推定覆盖整部游戏。

| 游戏 | 玩法或说明 | 授权或核对入口 | 内容指纹 |
|---|---|---|---|
| [Codemaster](https://github.com/DanielVukelich/Codemaster-NES-homebrew/blob/db5405b2860af7f6238dca13f398c505f4a4529d/Game/ROM/CodeMaster_Main.nes) | 猜密码解谜 | [GPL v3 文本](https://github.com/DanielVukelich/Codemaster-NES-homebrew/blob/db5405b2860af7f6238dca13f398c505f4a4529d/License) | `87bb084abb` |
| [From Below](https://github.com/mhughson/mbh-firstnes/blob/8a8bfcf7e0b395350fd97b3e40430ba8182fcf51/promotion/itch_emulator/roms/from_below_2020_09_16_v_1_0_0.nes) | 方块消除 | [作品说明](https://github.com/mhughson/mbh-firstnes/blob/8a8bfcf7e0b395350fd97b3e40430ba8182fcf51/README.md) · 待确认 | `77c42676db` |

## 四、Mojon Twins · 9 款

[MK1_NES 作者说明](https://github.com/mojontwins/MK1_NES#readme) 分别说明引擎、示例游戏和素材。下列均来自 examples 成品文件，打包前需另核对素材和数字分发条件。

| 游戏 | 玩法或说明 | 授权或核对入口 | 内容指纹 |
|---|---|---|---|
| [Cadàveriön](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/examples/cadaverion.nes) | MK1 示例游戏 | [作者说明](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/README.md) | `fa4ee5c447` |
| [Che-Man](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/examples/che-man.nes) | MK1 示例游戏 | [作者说明](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/README.md) | `59b86d18ed` |
| [Cheril of the Bosque](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/examples/cheril_of_the_bosque.nes) | MK1 示例游戏 | [作者说明](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/README.md) | `cab008b000` |
| [Cheril Perils Classic](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/examples/cheril_perils_classic.nes) | MK1 示例游戏 | [作者说明](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/README.md) | `edd0d9c769` |
| [Cheril the Writer](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/examples/cheril_the_writer.nes) | MK1 示例游戏 | [作者说明](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/README.md) | `1b7a0fbfc7` |
| [D'veel'ng](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/examples/d%27veel%27ng.nes) | MK1 示例游戏 | [作者说明](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/README.md) | `646fe790e9` |
| [Espitene](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/examples/espitene.nes) | MK1 示例游戏 | [作者说明](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/README.md) | `d2994a6507` |
| [Jet Paco](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/examples/jet_paco.nes) | MK1 示例游戏 | [作者说明](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/README.md) | `b7f3ea83ab` |
| [Lala Prologue](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/examples/lala_prologue.nes) | MK1 示例游戏 | [作者说明](https://github.com/mojontwins/MK1_NES/blob/ec3fbccda9d8ca93e993568c03ba20d7d1570fb5/README.md) | `010bc617d7` |

## 五、Retrobrews · 39 款

[Retrobrews 仓库说明](https://github.com/retrobrews/nes-games#readme) 把获准免费分发的范围限定在该项目。下面仅作选品参考，另行打包前需查源项目许可或联系作者。

| 游戏 | 玩法或说明 | 授权或核对入口 | 内容指纹 |
|---|---|---|---|
| [Ambushed](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/ambushed.nes) | 反应挑战 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/ambushed.txt) | `7f094c95d6` |
| [Assimilate](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/assimilate.nes) | 动作 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/assimilate.txt) | `fbe7117270` |
| [Babel Blox](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/babelblox.nes) | 堆叠 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/babelblox.txt) | `393986ac16` |
| [Black Box Challenge](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/blackboxchallenge.nes) | 角色扮演与小游戏 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/blackboxchallenge.txt) | `40deeef787` |
| [Bomb Array](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/bombarray.nes) | 街机 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/bombarray.txt) | `278a3e2014` |
| [CL1K](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/cl1k.nes) | 动作 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/cl1k.txt) | `b975df7f8f` |
| [Double Action Blaster Guys](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/dabg.nes) | 双人同时游玩 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/dabg.txt) | `1de0b966a3` |
| [Debris Dodger](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/debrisdodger.nes) | 太空避障 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/debrisdodger.txt) | `17bd33709e` |
| [Filthy Kitchen](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/filthykitchen.nes) | 平台动作 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/filthykitchen.txt) | `ba8ee139df` |
| [Flappy Block](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/flappyblock.nes) | 飞行避障 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/flappyblock.txt) | `07d6b1d611` |
| [Flappy Jack](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/flappyjack.nes) | 接煎饼 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/flappyjack.txt) | `c8aec1eefd` |
| [For Points](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/forpoints.nes) | 过马路 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/forpoints.txt) | `6fb9b8ab7e` |
| [GSM](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/gsm.nes) | 街机 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/gsm.txt) | `a1df75eeb7` |
| [Invaders Must Die!](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/invaders.nes) | 太空街机 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/invaders.txt) | `893d492892` |
| [LightShields](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/lightshields.nes) | 双人太空对战 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/lightshields.txt) | `899b6e0bac` |
| [Memory](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/memory.nes) | 记忆配对 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/memory.txt) | `68d0453b3f` |
| [Meteor Guard](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/mguard.nes) | 太空街机 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/mguard.txt) | `6e6f3f4595` |
| [Meteor Guard 2](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/mguard2.nes) | 太空街机 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/mguard2.txt) | `90daf78aaa` |
| [Midnight Jogger](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/midnightjogger.nes) | 夜跑避障 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/midnightjogger.txt) | `1d6fdd2dfe` |
| [Mineshaft](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/mineshaft.nes) | 矿井冒险 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/mineshaft.txt) | `3ade23198e` |
| [Mouser II](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/mouser2.nes) | 收集奶酪 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/mouser2.txt) | `fd9baabc77` |
| [Ninja Muncher](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/ninjamuncher.nes) | 街机 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/ninjamuncher.txt) | `a6a38f7639` |
| [Nomolos](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/nomolos.nes) | 平台冒险 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/nomolos.txt) | `e0c3374710` |
| [No Points](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/nopoints.nes) | 驾驶躲避 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/nopoints.txt) | `6cc790df3c` |
| [Obstacle Trek](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/obstacletrek.nes) | 跑酷 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/obstacletrek.txt) | `c56c54b45c` |
| [The Legends of Owlia](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/owlia.nes) | 动作冒险 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/owlia.txt) | `1680c45e7b` |
| [Pegs](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/pegs.nes) | 棋盘解谜 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/pegs.txt) | `241a145641` |
| [Rise of Amondus](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/riseofamondus.nes) | 策略动作 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/riseofamondus.txt) | `de3440242b` |
| [Rock Paper Scissors Lizard Sbock](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/rpsls.nes) | 猜拳变体 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/rpsls.txt) | `c2af4fa411` |
| [Sir Ababol Remastered](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/sir-ababol-remastered.nes) | 平台冒险 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/sir-ababol-remastered.txt) | `d0e77f3933` |
| [That's Whack!](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/thatswhack.nes) | 反应挑战 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/thatswhack.txt) | `e76af30d6a` |
| [The Invasion](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/theinvasion.nes) | 街机 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/theinvasion.txt) | `5c51e6d537` |
| [The Mad Wizard](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/themadwizard.nes) | 冒险解谜 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/themadwizard.txt) | `305627698c` |
| [The One with the Walls](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/theonewiththewalls.nes) | 双人围堵对战 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/theonewiththewalls.txt) | `ca2512544d` |
| [Tic-Tac-Two-P](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/tictactwop.nes) | 双人井字棋 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/tictactwop.txt) | `5589efa03c` |
| [Tic Tac XO](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/tictacxo.nes) | 道具井字棋 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/tictacxo.txt) | `9546aecca2` |
| [Twin Dragons](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/twindragons.nes) | 平台冒险，仓库说明为开发中版本 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/twindragons.txt) | `81c87296c5` |
| [Vigilante Ninja](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/vigilanteninja.nes) | 平台动作 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/vigilanteninja.txt) | `04f929880f` |
| [Wo Xiang Niao Niao](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/wo-xiang-niao-niao.nes) | 街机 | [游戏说明](https://github.com/retrobrews/nes-games/blob/d20061bf9917e8bb8b947d4dba8c59372f5762a0/wo-xiang-niao-niao.txt) | `934c42b304` |

## 暂不计入

《RoboRun-NES》和《Snail Maze》未通过按键差异检查。《Pong 1K》和《Simone Says》未通过画面检测。可能与制式、操作时机或画面较简单有关，暂不判定为不兼容。
