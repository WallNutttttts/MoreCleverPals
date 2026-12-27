# 游戏内设置 | In-game settings

MoreCleverPals 0.0.6 依赖 UE4SSExperimentalPW 和 A New Darn 的 [DarnMenu](https://steamcommunity.com/workshop/filedetails/?id=3769456391)。需要单独安装并启用这两个依赖。发行包不包含第三方模组。

1. 进入世界后，打开 **Esc → Darn Mod Options → MoreCleverPals**。菜单内标题为 **Mod Options**。
2. 设置各项数值，选择 **Apply**，返回游戏约一秒。要切换语言，在 **语言 / Language** 选择简体中文或 English，应用后回到游戏，再次打开 Esc 菜单。语言仅影响本页。
3. 据点开始值必须小于停止值。若不满足，即使菜单提示已保存，MoreCleverPals 也会拒绝这次更改并恢复上次有效设置。回到游戏后重开菜单即可核对。

| 设置 | 范围 | 默认值 |
|---|---|---|
| [邀请码分享](invite.md) → 允许读取邀请码 | 开 / 关 | 关 |
| 邀请码分享 → 在线状态更新间隔 | 1–60 分钟 | 3 分钟 |
| 常规 → [显示坐标](coordinates.md) | 开 / 关 | 开 |
| 据点开始 / 停止进食 | 1–99% / 2–100% | 50% / 90% |
| 玩家 / 队伍帕鲁食袋目标 | 分别 50–100%，50 保留游戏原有行为 | 90% / 90% |
| 常规 → 仅管理已解锁设施 | 开 / 关 | 开 |
| [分批搬运](transport.md) → 每类设施起搬数量 | 1–9999 件，1 取消限制 | 各 100 件 |

新学会一项科技后，返回游戏两秒，再重新打开整个 Esc 菜单。筛选开启期间，隐藏项不参与搬运限制，也不会被恢复默认覆盖。若科技读取异常，可暂时关闭筛选。

总开关、据点进食、随身食袋和搬运默认开启，详细日志默认关闭。总开关关闭后仍可使用设置页。搬运按每座设施单独计数。起搬数量控制何时开始搬运，每趟负重由游戏决定。

### 同步与排查

以下文件均位于 `UE4SS/Mods/shared/`。每次启动以 `MoreCleverPals.ini` 为准，接受菜单更改后同步回该文件。手动编辑 INI 时保留全部字段并用 UTF-8 保存。连续两次轮询读到相同内容后生效，通常需要一到两秒。建议一次只使用一种设置方式。若菜单与 INI 同时更改不同字段，模组尝试合并有效更改。同一字段发生冲突时，优先采用 INI 中的有效值。

- `MoreCleverPals_user.lua` 是 DarnMenu 的保存目标。MoreCleverPals 仅读取已知字段的标量值，不执行该文件。手动调整时请编辑主配置文件。
- `DarnMenu_schema_MoreCleverPals.lua` 定义本页，切换本页语言时自动重建。`DarnMenu_schema_index.lua` 由各模组共享，请勿整份删除。列表中若出现无法辨认的嵌套表或表达式，MoreCleverPals 会保留原文件，记录警告。
- 若找不到页面，核实 DarnMenu 和 MoreCleverPals 是否启用，查看 `UE4SS.log` 的 `[MoreCleverPals]` 记录。已加载的脚本约每 30 秒检查一次注册信息，可以补登记缺失的页面。首次安装或启用依赖仍需按游戏提示重启。若脚本已运行但菜单同步失败，可用 INI 调整。

### English

Under **General → Show coordinates**, toggle the X/Y line below the version number. Existing configurations default to on.

Install and enable UE4SSExperimentalPW, [DarnMenu](https://steamcommunity.com/workshop/filedetails/?id=3769456391) and MoreCleverPals. In a world, open **Esc → Darn Mod Options → MoreCleverPals**. Select **语言 / Language → English**, click **Apply**, resume play for a second, then reopen Esc. Only this page changes language.

Base meals default to 50% → 90%. Keep the start below the stop or the entire edit is rejected. Player and party targets default to 90% each. Set either to 50% for normal game behavior. Each of the 14 site types has a separate minimum of 100 items by default. General → Unlocked sites only hides and skips locked sites. Reopen Esc after about two seconds of play. Set a hauling threshold to 1 to remove its limit.

`UE4SS/Mods/shared/MoreCleverPals.ini` is the source of truth. Apply writes back to it. If this mod is running but the menu fails, edit the complete UTF-8 INI and resume play for two seconds. Keep the shared schema index intact. Check `UE4SS.log` for `[MoreCleverPals]` warnings.

### 开发验证 | Verification

以 [Steam 工坊 DarnMenu](https://steamcommunity.com/workshop/filedetails/?id=3769456391) 1.8.11 随附的 `DarnMenu_API.md`、`DarnMenu_TUTORIAL.md`、`DarnMenu_schema_example.lua` 为接口依据。页面按其独立文件方式登记，无需再安装 DarnToasts。`schemaVersion` 是页面格式的整数修订号，与模组版本相互独立。

从 MoreCleverPals 项目根目录运行以下命令。第二项仅在已安装并信任 DarnMenu 时运行，将示意路径替换为它的实际 Scripts 文件夹。

```powershell
python tools/test.py tests/menu_spec.lua
$env:MORECLEVERPALS_DARN_SCRIPTS = 'X:\SteamLibrary\steamapps\workshop\content\1623730\3769456391\Scripts'
python tools/test.py tests/menu_darnmenu.lua
```

两项离线验证已通过。第二项调用作者原始 `schemas.lua` 和 `writers.lua`，在临时目录检查最多 28 个控件、解锁筛选、隐藏值保留、上下限、双向保存、语言切换、起止冲突回滚和共享索引修复。新增设施的游戏内效果仍需实机验证。

Both offline tests passed. The second exercises the original DarnMenu schema reader and settings writer against temporary files. In-game rendering, pause timing and gameplay effects still need a live test.
