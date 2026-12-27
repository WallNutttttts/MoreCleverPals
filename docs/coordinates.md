# 地图坐标 | Map coordinates

自 0.0.3 起，模组在左上角版本号下方显示地图坐标，例如 `X: -260    Y: -369`。可在 **Esc → Darn Mod Options → MoreCleverPals → 常规 → 显示坐标** 中关闭。配置键为 `ShowCoordinates=true`，旧版配置没有该字段时默认开启，保留现有参数。

Toggle **General → Show coordinates** to show or hide your local map X and Y. The readout is on by default. The extra line is independent of the game's version label.

## 取值与显示

- [Coordinates.lua](../src/Scripts/Coordinates.lua) 从当前本地玩家控制器获取角色，读取 `K2_GetActorLocation()`，不修改角色，也不把位置写入配置或日志。
- 坐标顺序为地图上的横轴、纵轴。主图按 `(世界 Y - 158000) / 459`、`(世界 X + 123888) / 459` 取最近整数。世界树地图范围超出主图北缘的部分按 `(世界 Y + 647509) / 1334`、`(世界 X + 517733) / 1334` 换算。参数参考 [PalMap 地图校准数据](https://github.com/voidpossum/PalMap/blob/af430c078675083b59408a00efb9c4bd911db5d4/app/app.js#L39-L78)。世界树边界、特殊副本和游戏取整的差异仍需用游戏地图校验。
- 优先在 [WBP_PalDebugInfo_C 的 RevisionText](https://github.com/renellc/palworld-mods/blob/cbbf84fbabf9ba17d69f3f2c4e036e8b8a407282/Mods/shared/types/WBP_PalDebugInfo.lua) 所在画布创建单独的文本。按左上固定锚点和版本号布局计算位置。无法读取布局时使用左上角偏移 (4, 24)，缺少版本画布时尝试主界面画布。文字带阴影，鼠标可穿透。
- [UE4SS 游戏线程计时器](https://docs.ue4ss.com/v4.0.0/lua-api/global-functions/delayedactions.html) 每 200 毫秒刷新已创建的控件，仅当整数坐标变化时更新文字。旧计时器兼容路径每秒刷新一次。切换世界时隐藏本模组的文字，释放旧引用。暂停显示不影响进食、搬运。
- 日志中 `Coordinates: attached to WBP_PalDebugInfo_C` 或 `Coordinates: attached to WBP_PalOverallUILayout_C` 代表已挂载。若显示 `waiting for HUD canvas`，约 5 秒后自动重试。日志不能证明文字实际可见或与地图完全对齐。

## 验证

`python tools/test.py tests/coordinates_spec.lua` 用模拟控件和位置检查坐标转换、定点布局、拉伸布局回退、切换显示、重生和换图。实机检查见[清单](acceptance.md)。
