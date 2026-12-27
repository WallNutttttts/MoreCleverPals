# 按设施设定起搬量

单人或联机房主使用。14 类设施默认值各为 100 件，允许 1 到 9999 的整数。设为 1 时由游戏自行调度。若阈值超过设施容量，该设施将无法达到起搬条件。

| 设施 | 配置键 | 建筑 ID | 产物 |
| --- | --- | --- | --- |
| [伐木场](https://paldb.cc/cn/Logging_Site) | `LoggingMin` | `StationDeforest2` | `Wood` |
| [采石场](https://paldb.cc/cn/Stone_Pit) | `StoneMin` | `StonePit` | `Stone` |
| [金属采矿场](https://paldb.cc/cn/Ore_Mining_Site) | `OreMin` | `CopperPit` | `CopperOre` |
| [金属采矿场Ⅱ](https://paldb.cc/cn/Ore_Mining_Site_II) | `Ore2Min` | `CopperPit_2` | `CopperOre` |
| [石炭采矿场](https://paldb.cc/cn/Coal_Mine) | `CoalMin` | `CoalPit` | `Coal` |
| [伐木场Ⅱ](https://paldb.cc/cn/Logging_Site_II) | `Logging2Min` | `StationDeforest3` | `Wood_Fine` |
| [硫磺采矿场](https://paldb.cc/cn/Sulfur_Mine) | `SulfurMin` | `SulfurPit` | `Sulfur` |
| [原油提炼机](https://paldb.cc/cn/Crude_Oil_Extractor) | `OilMin` | `OilPump` | `CrudeOil` |
| [高压型原油提炼机](https://paldb.cc/cn/High-Pressure_Crude_Oil_Extractor) | `HighPressureOilMin` | `OilPump02` | `CrudeOil` |
| [纯水晶采矿场](https://paldb.cc/cn/Pure_Quartz_Quarry) | `QuartzMin` | `QuartzPit` | `Quartz` |
| [六棱晶矿采矿场](https://paldb.cc/cn/Hexolite_Quartz_Quarry) | `HexoliteMin` | `CrystalPit` | `RainbowCrystal` |
| [珊瑚采矿场](https://paldb.cc/cn/Coralum_Quarry) | `CoralumMin` | `ManganesePit_2` | `ManganeseOre` |
| [烈阳金属采矿场](https://paldb.cc/cn/Soralite_Quarry) | `SoraliteMin` | `SkyIslandOrePit` | `SkyIslandOre` |
| [古代文明物质生成器](https://paldb.cc/cn/Ancient_Material_Synthesizer) | `SynthesizerMin` | `AncientMultiProduct` | 当前容器的单一物品 |

## 科技与可见性

[SiteAccess.lua](../src/Scripts/SiteAccess.lua) 默认每两秒查询本地角色的 [IsUnlockBuildObject](https://github.com/localcc/PalworldModdingKit/blob/e6632458b97af0083eb81715775651b08104ef6a/Source/Pal/Public/PalTechnologyData.h#L98-L119)，建筑查询不可用时按[科技 ID](https://docs.palworldgame.com/settings-and-operation/technologyids/)尝试 IsUnlockRecipeTechnology。未按玩家等级推算。切换世界或角色会清空旧结果。同一角色的临时查询失败保留最近状态，没有信息时隐藏并沿用游戏的搬运规则。详细日志里可查 `SiteAccess: unlocked` 和查询异常。关闭 `UnlockedOnly` 可显示并管理全部设施。

[可切换产物的生成器](https://github.com/localcc/PalworldModdingKit/blob/e6632458b97af0083eb81715775651b08104ef6a/Source/Pal/Public/PalMapObjectMultiProductModel.h) 以容器实际物品为准。同种多堆合并，不同种类混放时暂不拦截，换产物后重新起批。新增项在模拟环境测试，需分别核对实机 ID、可见性和出货。

## 批次

两座伐木场各有 50 件时都会继续等待。单座设施达到 100 件后允许派工，由游戏决定每次搬运量和执行任务的帕鲁。库存降到 99 件后仍可继续搬完这一批。中途新增的产物不增加这一批的目标件数。计数依据每次观察到的库存减少量，包括手动取出的数量。生产和取出同时发生或事件遗漏时，该批次的持续时间可能延长。库存清空后重新累计。运行时更改阈值将按当前库存重新判断。

## 实现及边界

[Transport.lua](../src/Scripts/Transport.lua) 通过房主的工作索引和注册通知寻找 `TakeOut`，核对据点与设施实例 ID，读取设施产物数量。每秒复核已知设施，每约 30 秒重新扫描工作索引。索引不可用时尝试按工作类型查找。对象失效、无有效拥有者或无法读取产量时，不再限制对应工作。

模块临时把普通或自由分派的 `AssignableFixedType` 改为 `Cannot`，放行、停用和地图切换前恢复原值。其他系统改变该字段时让出控制权。不主动取消已有任务，不修改搬运量、箱子、地面掉落或存档文件。已接单的帕鲁可能仍然去取货。

### 派工处理

 0.0.1 已识别伐木场和采石场取出任务，但两类设施均在库存 1/100 时收到过派工通知。自 0.0.2 起，模组同时检查工作分派和供货数量。

- [HaulGate.lua](../src/Scripts/HaulGate.lua) 在同一据点绑定搬运管理器和设施容器。读档时查找空设施，新建时按登记事件补充。每 30 秒重新核对。
- 在搬运管理器处理本次容器变更的前后，用成对回调临时将已有 PublicOutput 改为 CannotTransport 并恢复。核对枚举名后才写入。运行中检测到其他值时放弃覆盖，不调整数组长度。
- 供货表按据点与来源实例或工作 ID 匹配，仅将匹配该设施产物的未预约供货量暂时设为零。库存和已预约部分不参与写入。满额后允许原生更新。调整阈值或停用模块后，脚本会通知管理器按当前库存及预约重新计算供货量。容器更换时重新关联并按槽位恢复临时设置。停用后若同一世界内连续重试 5 次仍未恢复，请依照警告重新载入世界。
- 详细日志每 30 秒输出 linked、slots、offers，分别表示关联到搬运管理器的设施数、使用临时槽位标记的次数、拦截已有供货的次数。后两个计数取决于游戏路径，无需同时有值。若出现 Transport/dispatch、Transport/supply- 或两个次数长时间都为零且仍提前出发，记录对应日志与实际行为。

参考 [容器槽位属性](https://github.com/localcc/PalworldModdingKit/blob/e6632458b97af0083eb81715775651b08104ef6a/Source/Pal/Public/EPalMapObjectItemContainerSlotAttribute.h)、[搬运管理器](https://github.com/localcc/PalworldModdingKit/blob/e6632458b97af0083eb81715775651b08104ef6a/Source/Pal/Public/PalBaseCampModuleTransportItemDirector.h)、[供货表结构](https://github.com/localcc/PalworldModdingKit/blob/e6632458b97af0083eb81715775651b08104ef6a/Source/Pal/Public/PalBaseCampModuleTransportItemTarget.h)。头文件能证明字段存在，实机行为须另测。

## 实机复测

1. 开启 `Debug=true`，用空闲搬运帕鲁、可放入物品的箱子和两座设施试验。临时把两项设为 10 和 20。
2. 日志内确认有 `Transport: matched`、对应的 `HOLD` 和 `RELEASE`。分别观察低于阈值、刚达到阈值和搬走部分后的行为。核对日志和画面，日志只代表脚本决定。
3. 在等待时下调阈值，随后关闭 `TransportEnabled`，确认可恢复原版派工。重进地图再测一次。
4. 若输出 `Transport/dispatch`，表示限制期间观察到分配通知。若持续低于阈值仍派工、一直找不到工作或到量后无人取货，先禁用搬运模块并留存日志。检查原版设施的搬运开关、箱子容量和其他搬运模组。

## 扩展与依据

在 [Config.lua](../src/Scripts/Config.lua) 的 C.sites 登记设置键、建筑 ID、产物、科技及中英文名称，配置、菜单与搬运共用同一份清单。新版本需补旧 INI 兼容和测试。

接口参考为公开的 [工作基类](https://github.com/localcc/PalworldModdingKit/blob/e6632458b97af0083eb81715775651b08104ef6a/Source/Pal/Public/PalWorkBase.h)、[分派类型](https://github.com/localcc/PalworldModdingKit/blob/e6632458b97af0083eb81715775651b08104ef6a/Source/Pal/Public/EPalWorkAssignableFixedType.h)、[搬运方向](https://github.com/localcc/PalworldModdingKit/blob/e6632458b97af0083eb81715775651b08104ef6a/Source/Pal/Public/EPalWorkTransportItemType.h)、[生产设施](https://github.com/localcc/PalworldModdingKit/blob/e6632458b97af0083eb81715775651b08104ef6a/Source/Pal/Public/PalMapObjectProductItemModel.h) 和 UE4SS 4 的 [RegisterHook](https://docs.ue4ss.com/v4.0.0/lua-api/global-functions/registerhook.html) 与 [TMap](https://docs.ue4ss.com/v4.0.0/lua-api/classes/tmap.html)。
