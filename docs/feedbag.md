# 随身饲料袋 | Feed bag

`PlayerStop` 控制玩家，`PartyStop` 控制同行帕鲁。50 表示交给游戏原有逻辑，51–100 表示将该百分比设为进食目标。两项可以分别设置。帕鲁以自己的饱食上限计算，例如佩克龙的上限为 480 时，90% 对应 432。每次吃一整份，最后一次可能超过目标。

`PlayerStop` and `PartyStop` are independent targets for the host and their party. Set either to 50 for vanilla behavior. From 51 to 100 the mod requests whole extra servings until the selected target is met. A final serving can overshoot.

## 实现与限制

- 单机或合作房主的本地角色和随身队伍。仅读取已解锁的饲料袋槽位，优先使用首个有物品的格子。空袋、未解锁、角色死亡、食物无法使用时跳过。普通背包、据点饲料箱和队友背包不在处理范围内。
- 每秒检查一次。首次检测到饱食度 ≤50% 时，优先等待游戏处理。若原生进食在两次检查之间完成，尝试根据前一读数 ≤51%、饱食度上升和食袋总量减少推断这一餐已开始。这个信号不等于原生进食事件，快速切换或手动进食可能导致漏判或误判。启用时已经高于 50% 的角色不会立即补满。
- 通过游戏的 `CanUseItemToCharacter` 和 `RequestUseToCharacter` 请求使用食物。每次检查全队最多请求一份，轮流处理。等待饱食度实际增加后才会继续。连续五次检查未见增加会暂停该对象本轮的额外进食并输出一次 `FeedBag no-ack`。若读取短暂中断，保留待确认状态。模组不直接改写饱食值、食物数量或饥饿倍率。
- 两次检查之间可能已再次消耗饱食度。如果食物标称恢复量足以达到目标，且确认饱食度确实增加，允许下次读数比目标低一个百分点。目标为 100% 时，若预计本份食物足以达到上限且饱食度已有增加，则结束本轮进食，避免反复请求。
- `FeedBagEnabled=false` 关闭整项。数值变更在下一次检查生效。已经提交给原生逻辑的使用请求不能撤回。退出世界时丢弃进食记录。
- 据点模块单独设置 `FullStomachPalStartEatFood`。尚未通过游戏验证该设置是否也会影响游戏原有的饲料袋首次进食时机。本模块使用固定的 50% 启动判断。

Host only. The scheduler polls once per second, uses unlocked feed bag slots only and leaves item use to the game. Meals are inferred from hunger and inventory changes, so a first serving between polls can be missed. An unanswered request pauses extra servings for that meal. No hunger multipliers or inventory counts are written directly.

## 验证状态

离线测试使用 Lua 模拟角色、食袋和游戏请求。运行 `python tools/test.py tests/feedbag_spec.lua`。原生接口在当前游戏版本中的实际表现仍需确认。建议使用独立的单人存档进行以下验证。

1. 将据点开始值设为 50%，玩家目标设为 90%，同行设为 80%。食袋里只放一种食物并记下数量。观察各对象从半饱开始，食物数量每份减少一，达到各自目标后停止。
2. 将两项轮流改为 50%，验证另一项仍可工作。途中下调目标，验证超过新目标后不再请求。取空食袋，确认普通背包数量不变。
3. 将据点开始值改成 60%，观察原生随身食袋首次进食时机是否变化。如有变化，恢复 50% 并记录游戏版本和调试日志。
4. 切换存档或更换同行帕鲁，验证没有沿用上一餐。以访客身份进入联机世界，确认没有新的额外进食请求。

## 接口依据

下列公开声明用于核对函数名与参数。没有对游戏运行结果作保证。

- [玩家食袋格数](https://github.com/localcc/PalworldModdingKit/blob/e6632458b97af0083eb81715775651b08104ef6a/Source/Pal/Public/PalPlayerInventoryData.h) 与 [食袋容器 ID](https://github.com/localcc/PalworldModdingKit/blob/e6632458b97af0083eb81715775651b08104ef6a/Source/Pal/Public/PalPlayerDataInventoryInfo.h)
- [角色与队伍定位](https://github.com/localcc/PalworldModdingKit/blob/e6632458b97af0083eb81715775651b08104ef6a/Source/Pal/Public/PalUtility.h) 与 [队伍槽位](https://github.com/localcc/PalworldModdingKit/blob/e6632458b97af0083eb81715775651b08104ef6a/Source/Pal/Public/PalOtomoHolderComponentBase.h)
- [角色饱食值和 ID](https://github.com/localcc/PalworldModdingKit/blob/e6632458b97af0083eb81715775651b08104ef6a/Source/Pal/Public/PalIndividualCharacterParameter.h) 与 [物品使用请求](https://github.com/localcc/PalworldModdingKit/blob/e6632458b97af0083eb81715775651b08104ef6a/Source/Pal/Public/PalItemSlot.h)
- [UE4SS 4.0.0 Lua UObject 参数处理](https://github.com/UE4SS-RE/RE-UE4SS/blob/v4.0.0/UE4SS/src/LuaType/LuaUObject.cpp)
