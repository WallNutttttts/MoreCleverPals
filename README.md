# MoreCleverPals

《幻兽帕鲁》Steam Windows 版的据点管理与合作联机辅助模组。适用于单人游戏和合作模式房主，提供简体中文和英文界面。项目保留游戏原有的饥饿速度、单次食物消耗规则、生产速度及搬运容量。

[Steam 创意工坊](https://steamcommunity.com/sharedfiles/filedetails/?id=3863349983) · [GitHub 发布记录](https://github.com/WallNutttttts/MoreCleverPals/releases) · [配置说明](docs/menu.md) · [房主工具](docs/invite.md) · [功能与风险审查](docs/review-0.0.6.md) · [English](#english)

## 版本与适用范围

| 渠道 | 版本 | 功能与状态 |
| --- | --- | --- |
| [Steam 创意工坊](https://steamcommunity.com/sharedfiles/filedetails/?id=3863349983) | 0.0.4 | 进食管理、14 类设施分批搬运、科技筛选、坐标显示。此版本不含邀请码分享。 |
| [GitHub 预览包](https://github.com/WallNutttttts/MoreCleverPals/releases/tag/v0.0.5) | 0.0.5 | 增加合作邀请码分享。原版下载包使用较长口令和 GitHub 令牌。 |
| 本仓库主分支 | 0.0.6 候选版 | 新增六位房间口令、配置文件和可选的 GitHub CLI 登录方式。修正进食、搬运、界面和房间状态处理。尚未发布为工坊版本。 |

安装时请仅保留一份 MoreCleverPals。当前版本未适配专用服务器。合作模式的管理设置由房主执行，加入其他世界的玩家无法通过本模组调整房主的据点。

## 功能与默认值

| 功能 | 默认设置 | 说明 |
| --- | --- | --- |
| 据点进食 | 50% 开始，90% 结束 | 进食结束值须高于开始值。仍需在饲料箱中提供食物。 |
| 玩家及队伍进食 | 各 90% | 分别使用装备的饲料袋。设为 50% 时，该项沿用游戏默认行为。食物按整份消耗。 |
| [分批搬运](docs/transport.md) | 每类 100 件 | 支持 14 类设施，范围为 1 至 9,999 件。各建筑独立计数。1 表示取消该类限制。 |
| 科技筛选 | 开启 | 只显示并管理房主已解锁的设施。隐藏的配置值会保留。 |
| [地图坐标](docs/coordinates.md) | 开启 | 在版本号下方显示地图 X、Y 坐标，世界树区域可能有换算误差。 |
| [合作邀请码](docs/invite.md) | 关闭，每 3 分钟更新 | 可调 1 至 60 分钟。需要独立的房主工具和公开数据仓库。换码后提前更新。 |

起搬量应在设施容量以内。举例而言，两座伐木场各有 50 件库存时，均未达到 100 件的起搬量。野外矿点、地面掉落物和已经开始的运输任务不受限制。部分设施曾在低于阈值时显示派工通知，尚未确认是否实际提前取货。

## 安装与设置

1. 在 Steam 订阅并启用 [UE4SS 4.0](https://steamcommunity.com/workshop/filedetails/?id=3625223587) 和 [DarnMenu](https://steamcommunity.com/workshop/filedetails/?id=3769456391)。
2. 选择工坊版本或本地测试包。安装本地包时，退出游戏并移出旧的同名包，将压缩包中的数字目录解压至 Steam 库的 `steamapps/workshop/content/1623730/`。
3. 在主菜单的模组管理中启用 MoreCleverPals，按提示重启。若启用 Smart Pal Feeding，本模组会跳过据点进食管理。
4. 进入世界，打开 **Esc → Darn Mod Options → MoreCleverPals**。选择 Apply 后返回游戏，设置通常在 1 至 2 秒内生效。更改语言或解锁新科技后，请重新打开菜单。

若检测到 TransportThreshold、AntiStickTransport、PalWorkPrioritizer 或 TransportGate 已启用，模组会跳过搬运管理。请仅启用一种搬运管理方案。

## 合作邀请码

房主按[配置指南](docs/invite.md)设置独立的数据仓库。在桌面工具中选择「开始分享」后，保持工具运行。访客通过房主提供的完整链接打开[访客页](https://wallnutttttts.github.io/MoreCleverPals/)，输入房间口令并复制邀请码。访客无需注册 GitHub 或安装程序。

六位口令仅适合临时游戏房间。公开仓库保留加密历史和提交时间，本机临时文件可能短暂包含明文邀请码。停止分享或网页过期不会撤销已获取的游戏邀请码。请将房间口令与账号密码分开使用，切勿将 GitHub 令牌提供给访客。

## English

MoreCleverPals provides configurable feeding, batch hauling, an unlock filter and map coordinates for Palworld single-player and co-op hosts on Steam for Windows. Both [UE4SS 4.0](https://steamcommunity.com/workshop/filedetails/?id=3625223587) and [DarnMenu](https://steamcommunity.com/workshop/filedetails/?id=3769456391) are required. Enable one copy of the mod, restart the game and open **Esc → Darn Mod Options → MoreCleverPals**. Select English and Apply, then resume play and reopen the menu.

The [Workshop edition](https://steamcommunity.com/sharedfiles/filedetails/?id=3863349983&l=english) is 0.0.4. Base Pals eat from 50% to 90% fullness. The player and party each default to 90% with a stocked feed bag. Fourteen facility types have independent hauling thresholds, initially 100 items per building. A threshold of 1 removes the restriction. Dedicated servers are unsupported.

The [0.0.5 preview](https://github.com/WallNutttttts/MoreCleverPals/releases/tag/v0.0.5) adds optional invite sharing. The 0.0.6 candidate in this branch adds six-digit PINs, saved settings and optional GitHub CLI sign-in. See [host setup and privacy](docs/invite.md#english). Guests use a link and a separate room PIN. Encrypted history and timestamps are public. In-game validation of the candidate is pending.

## 开发与许可

- [构建与测试](docs/release.md) · [实机检查](docs/acceptance.md) · [开发日志](DEVELOPMENT_LOG.md) · [随身饲料袋](docs/feedbag.md)
- `src/` 包含游戏端 Lua 和模组元数据，`host/` 为 Windows 房主工具，`web/` 为静态访客页。前置模组需单独安装。
- 自 0.0.6 起，本项目自有内容采用 [MIT + NO CLAUDE License（MITNC-1.0）](LICENSE)。这是附带使用限制的源码可用许可。此前以 MIT 发布的副本保留原许可，第三方组件适用各自的许可。
- Project-owned material from 0.0.6 uses [MITNC-1.0](LICENSE), a source-available license. Previously distributed MIT copies and third-party components retain their respective licenses.

design by wallNutttttts and GPT-6.3 Astra Ultra
