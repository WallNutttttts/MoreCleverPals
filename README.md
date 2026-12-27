# MoreCleverPals · 0.0.5

[下载预览版 / Downloads](https://github.com/WallNutttttts/MoreCleverPals/releases/tag/v0.0.5) · [房主设置](docs/invite.md) · [访客页](https://wallnutttttts.github.io/MoreCleverPals/) · [English](#english-quick-start)

<img align="right" src="src/thumbnail.png" width="142" alt="MoreCleverPals mascot">

《幻兽帕鲁》Steam Windows 合作房主和单机玩家用的双语模组。让帕鲁吃饱再开工，攒够一批再搬运。**0.0.5 新增可选的合作邀请码分享**。重开世界换了邀请码，朋友仍能用收藏的链接查看。此功能正在预览，游戏内取码还需合作房主实测。Steam 0.0.4 不包含邀请码功能。

## 朋友怎么加入

打开房主发来的完整网址，输入房间口令，点「复制邀请码」。无需安装工具或登录 GitHub。访客只需要口令和链接。

## 房主怎么开通

1. [下载模组和 Windows 工具](https://github.com/WallNutttttts/MoreCleverPals/releases/tag/v0.0.5)。启用 UE4SS 4.0、DarnMenu 和一个 MoreCleverPals 0.0.5，重启并进入世界。
2. [新建公开数据仓库](https://github.com/new?name=pal-room)，初始化 README。[创建精细粒度令牌](https://github.com/settings/personal-access-tokens/new)，只授权该仓库读写 Contents。**不要把令牌发给任何人。**
3. 解压工具，打开 `MoreCleverPalsHost.exe`，填 `用户名/仓库名` 和令牌，保留随机口令。游戏中打开 **Esc → Darn Mod Options → MoreCleverPals → 邀请码分享**，允许读取邀请码。工具里点「开始分享」并保持运行。
4. 等待已加密上传，把固定链接和口令分开发给朋友。换码会提前更新，默认每 3 分钟同步，可调 1–60 分钟。正常停止会通知下线。断线超过有效期，访客页自动隐藏旧码。

[完整安装与隐私说明](docs/invite.md) · 仅在授权并运行工具时读码，本机短暂使用明文交接。公开数据仓库保留加密历史与更新时间。令牌只留在工具中，访客用口令在浏览器本地解密。其他功能无需联网或使用工具。

## 进食、搬运与坐标

**0.0.4 新增 12 类设施**　[14 类设施清单](docs/transport.md)涵盖两级金属采矿场、伐木场Ⅱ、后期矿场、两种提炼机和古代文明物质生成器。默认只显示和管理房主已解锁的设施。需要设置队友建造的设施时，在常规中关闭「仅管理已解锁设施」。解锁后返回世界约两秒，重新打开整个 Esc 菜单。

**[地图坐标](docs/coordinates.md)**　左上角版本号下显示一行 `X: -260    Y: -369`。在「常规 → 显示坐标」切换。

**吃饱再开工，攒够再搬运。** [Steam 创意工坊公开版](https://steamcommunity.com/sharedfiles/filedetails/?id=3863349983) 适用于《幻兽帕鲁》Steam Windows 单机玩家和合作房主，支持中文和英文。

**0.0.2 实测**　在游戏 1.1.1.106792 中，伐木场和采石场都能攒够 100 件后放行。批次切换时曾有一次伐木场在 59/100 时收到派工通知，日志无法确认是否实际取货。详见[开发日志](DEVELOPMENT_LOG.md)。

| 设置 | 默认值 | 可调范围 |
| --- | --- | --- |
| 显示地图坐标 | 开 | 开 / 关 |
| 据点帕鲁开始吃饭 | 50% | 1–99% |
| 据点帕鲁停止进食 | 90% | 2–100%，须高于开始值 |
| 玩家自动进食目标 | 90% | 50–100% |
| 随身帕鲁自动进食目标 | 90% | 50–100% |
| 仅管理已解锁设施 | 开 | 开 / 关 |
| 各类设施起搬量 | 每类 100 件 | 1–9999 件 |


据点饱食上限为 480 的佩克龙，默认到 240 开吃，目标为 432。随身饲料袋每份食物照常扣除，最后一口可能超过目标。玩家或随身帕鲁设为 50 即交回原版。食物不够时无法补足。模组不改饥饿速度、负重、产量和工作速度。

每座设施都有自己的库存和批次。比如把伐木场设为 100，任意两座各存 50 都要等。某座达到 100 后，搬运帕鲁可以分多趟完成这一批。设为 1 取消该类限制。请把起搬量设在设施实际容量以内。树木、野外矿点和地面掉落不受控制。

## 本地使用

1. 必须订阅并启用 [UE4SS 4.0](https://steamcommunity.com/workshop/filedetails/?id=3625223587) 和 [DarnMenu](https://steamcommunity.com/workshop/filedetails/?id=3769456391)。安装包不包含这两个模组。
2. 订阅 [MoreCleverPals](https://steamcommunity.com/sharedfiles/filedetails/?id=3863349983)。本地开发包使用独立的 `2004404690` 目录。已安装本地包的玩家若改用工坊版，请先退出游戏并将本地包移出加载目录，以免加载两份同名模组。
3. 下次启动时在游戏主菜单的「模组管理」中停用 Smart Pal Feeding，再勾选两个前置及 MoreCleverPals，按游戏提示重启。订阅和启用是两个步骤。检测到 SmartPalFeeding 启用时，本模组会跳过据点进食。
4. 进入世界按 **Esc → Darn Mod Options → MoreCleverPals**。在「语言 / Language」选简体中文或 English。点 **Apply** 后返回游戏，约一秒后应用。切换语言后重新打开菜单。
5. 首次进入可按[实机检查清单](docs/acceptance.md)用小数量确认效果。要暂停某个功能，可关闭对应开关，或用总开关暂停全部功能。

**热更新范围**　菜单数值和开关在游戏运行中刷新。首次安装、依赖启停和 Lua 代码更新需要按游戏提示重启。手动编辑 `Palworld\Mods\NativeMods\UE4SS\Mods\shared\MoreCleverPals.ini`，请用 UTF-8 保存全部字段，回到游戏后通常 1–2 秒生效。示例为 `dist/MoreCleverPals.example.ini`。无效设置保留上次有效值，冷启动遇到坏配置则暂停，先修复 INI 即可。

**范围及限制**　设施与据点逻辑运行在本地房主的世界。随身进食只处理本人和本人队伍。未适配专用服务器和加入他人世界的访客。搬运只约束新派工，已经接单的帕鲁可能照常送货。使用饲料袋时，可按实机检查清单核对第一次进食与食物消耗。

## English quick start

**[Get the 0.0.5 preview](https://github.com/WallNutttttts/MoreCleverPals/releases/tag/v0.0.5)** for opt-in co-op invites. [Host setup and privacy](docs/invite.md#english) · [Guest page](https://wallnutttttts.github.io/MoreCleverPals/). Install just one copy. The host opens the Windows helper, supplies a dedicated public data repository and a fine-grained GitHub token, enables invite sharing in game and clicks Start sharing. Only the host needs the token. Friends use the same link and a separate passphrase. The default refresh interval is three minutes. The helper and page have passed offline integration tests. Live game capture is pending.

The [0.0.4 Workshop release](https://steamcommunity.com/sharedfiles/filedetails/?id=3863349983&l=english) includes independent thresholds for 14 facility types and a coordinate display. General → Unlocked sites only follows the host’s building unlocks. Resume play for two seconds and reopen Esc after a change. Toggle General → Show coordinates to show or hide the map readout.

Install and enable [UE4SS 4.0](https://steamcommunity.com/workshop/filedetails/?id=3625223587) and [DarnMenu](https://steamcommunity.com/workshop/filedetails/?id=3769456391). Subscribe to [MoreCleverPals](https://steamcommunity.com/sharedfiles/filedetails/?id=3863349983). Keep only one copy if you have a local test build. Disable Smart Pal Feeding, enable MoreCleverPals and restart when prompted. In your world open **Esc → Darn Mod Options → MoreCleverPals → Language**, choose English, apply, resume play briefly and reopen the menu.

Base meals default to 50% → 90%. Player and party feed bag targets default to 90% each. Set either to 50% for normal behavior. All hauling minimums default to 100 items per site. Set one to 1 for unrestricted hauling. Version 0.0.2 moves the hauling check to the source. Both sites released batches at 100 in live testing. One logging site received a dispatch notification at 59/100 during a batch transition. Actual pickup was unconfirmed. This release targets Windows Steam single-player and co-op hosts.

## 项目导航

- [开发日志](DEVELOPMENT_LOG.md) · [实机检查](docs/acceptance.md) · [打包与发布](docs/release.md)
- [菜单及手动配置](docs/menu.md) · [随身饲料袋](docs/feedbag.md) · [搬运和扩展](docs/transport.md)
- [中文工坊文案](workshop/zh-CN.txt) · [English Workshop copy](workshop/en.txt)
- `src/` 是游戏端，`host/` 是可选的房主工具，`web/` 是纯静态访客页。项目代码按 [MIT](LICENSE) 开源。前置模组不随包分发。

## 从源码运行 / Development

Windows x64, Python 3.11, Node.js 24. Use a clean virtual environment.

```powershell
python -m pip install -r host/build-requirements.txt "lupa==2.9"
python -B tests/host_test.py
python -B tests/build_update_test.py
node --test tests/web*.mjs
python tools/build.py
python tools/build_host.py
python host/MoreCleverPalsHost.py
```

To host the page yourself, serve the contents of `web/` over HTTPS and update `PAGES` in `host/share.py` before building. GitHub Pages serves the root of the `gh-pages` branch here. No personal settings, API keys or room data belong in the source repository.

design by wallNutttttts and GPT-6.3 Astra Ultra
