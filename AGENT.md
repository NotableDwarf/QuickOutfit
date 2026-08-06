# KCD1 Mod 开发知识

本文记录本仓库已经通过本地游戏 1.9.8、原版资源、日志或公开文档验证的事实。不要把 KCD2 API 或数据库字段直接当成 KCD1 的运行时状态。

## 本地环境与只读边界

- 游戏目录：`D:\Program Files\steam\steamapps\common\KingdomComeDeliverance`。该目录及其内容可在无需用户指令的情况下自由读取。
- 未经用户明确许可，不得写入、删除或以其他方式修改游戏目录下的任何内容，包括游戏本体、`Mods`、配置和存档；成品只写入本仓库 `build/`。
- 当前版本为 1.9.8。`whdlversions.txt` 的构建字符串不能代替日志中的 Mod 版本判定。
- 优先检查 `kcd.log`：它会明确记录 Mod 启用/禁用、PAK 打开、Lua 初始化和脚本日志。

## Mod 打包和加载

- 标准结构：`<ModFolder>/mod.manifest` 与 `<ModFolder>/Data/*.pak`。
- `.pak` 是 ZIP 容器；路径必须从 `Scripts/`、`Libs/` 等数据根开始，不能多包一层目录。
- 启动 Lua 放在 `Scripts/Startup/*.lua`。已由本机 Quicksave Mod 和 Quick Outfit 日志验证。
- `System.AddCCommand(name, luaExpression, help)` 注册控制台命令。
- 快捷键通过 `Libs/Config/defaultProfile.xml` 的 default actionmap 和 `consoleCmd="1"` 动作绑定。
- 组合键写法为 `keyboard="shift f6"`。若同一个基础键还绑定普通动作，普通动作必须加 `noModifiers="1"`；否则按 Shift+F6 时普通 F6 会抢先触发，组合键命令可能不执行。实际测试中 Shift+F6 保存仍有不触发报告；当前方案不再默认绑定保存热键，只保留 `qo_save_1/2/3` 控制台命令。
- 多个 Mod 替换 `defaultProfile.xml` 会冲突。本机无 `mod_order.txt` 时按 Mod 文件夹名称字母序加载，因此 `zzz_` 用于让合并后的配置后加载。
- 不要写 `<kcd_version>1.9.6*</kcd_version>` 并假定通配。KCD1 1.9.8 会将其判为不支持并禁用整个 Mod。兼容多个补丁版本时可不写 `<supports>`。

## 已验证的 Lua 物品 API

- `g_localActor.inventory:GetInventoryTable()` 返回数组式 Lua 表；值是物品实例 WUID（Lua 类型 `userdata`）。本地存档实测 139 项。
- `g_localActor.inventory:GetCount()` 返回背包元素数。
- `ItemManager.GetItem(instanceWuid)` 返回表，实测字段只有 `id`、`class`、`amount`、`health`、`entity`。不要假定它含实时 `is_equipped`。
- `inventory:FindItem(classGuid)` 返回某个匹配物品实例。
- `inventory:HasItem(instanceWuid)` 检查实例是否仍在该背包。
- `actor:EquipInventoryItem(instanceWuid)` 和 `actor:UnequipInventoryItem(instanceWuid)` 接受实例 WUID。原版 `player.lua` 和 `Crime.lua` 均有调用。
- `ItemManager.CreateItem`、`inventory:AddItem`、`DeleteItem` 会改变物品数量；换装功能不应调用这些接口。
- WUID 在 Lua 背包 API 中是 `userdata: 0200...`，在 UI 数组中是 `w0200...` 字符串。可去掉类型前缀并统一为小写 `w` + 16 位十六进制字符串，再通过当前 `GetInventoryTable()` 建立字符串到 userdata 的映射；装备时必须重新解析为当前背包中的 userdata。
- WUID 不能作为跨读档的唯一长期身份。实测读档后已保存预设可能出现若干甚至全部 WUID 不在当前背包句柄表中，日志会显示 `item(s) missing`。保存套装时必须同时记录 `ItemManager.GetItem(instanceWuid).class`；加载时 WUID 命中也必须校验 class 一致，失败后按 class 在当前背包中找同类物品作为 fallback。只保存 WUID 的旧格式预设应视为无效，开发阶段不要保留这种兼容技术债。

## 装备状态的重要陷阱

- `Libs/Tables/item/weapon2weapon_preset.xml` 的 `is_equipped` 是“武器预设条目是否默认装备”的数据库字段，不是玩家背包实例的实时装备状态。
- `ItemManager.GetItem()` 的实测返回表没有 `is_equipped`。通过它扫描当前套装会得到 0 件。
- 原版背包 UI 使用 `Libs/UI/UIActions/IGM_Inventory.xml` 的 `UI:Functions:InventoryAction:GetInventoryItems` 填充 `Inventory:items` 数组，并通过 `TryItem(Equip, ItemId, Preview)` 处理试穿/装备。
- `UIAction.GetArray(elementName, instanceID, arrayName)` 返回 UI XML 中定义的数组。对本项目应检查 `UIAction.GetArray("Inventory", -1, "items")`、`itemInfo` 和 `itemInfoEx`；数组通常需要先打开背包并完成填充。
- 原版 FlowGraph 已验证的准确数据流：`InventoryActions:OnGetInventoryItems` 事件输出 `Array` 与 `InventoryIdx`，随后才由 `UI:Variable:Array` 写入 `Inventory:items`。事后调用 `UIAction.GetArray` 可能只得到空表。
- 应优先使用 `UIAction.RegisterEventSystemListener(table, "InventoryActions", "OnGetInventoryItems", callbackName)` 在事件发生时读取 `argTable`。KCD1 实测会把接收表作为隐式第一个参数，因此应以冒号方法定义：`function Table:Callback(eventSystem, eventName, argTable)`。
- 原版 `Inventory.gfx` 是 `CFX`（zlib 压缩 SWF）；解压为 `FWS` 后可用 JPEXS 查看 ActionScript。原版 `ItemInfo.LoadFromArray` 已验证 `OnItemInfoAll` 的动态记录格式：记录首位是物品实例 WUID，随后依次为 enable、tooltip、name、health、weight、flags、category、price、内部 id、icon、count、stat、两个保留字段、stolenPlace、armorSlotCount、N 个 armorSlot、applyCategoryFlag。下一条记录偏移为 `18 + armorSlotCount`。
- `flags` 位掩码中的 `E_IF_IsEquipped = 1` 才是实时装备状态，必须用最低位判断；第二字段的布尔值是 enable，不是 equipped。另有 `E_IF_InInventory = 16`、`E_IF_IsInHand = 8` 等位。
- `OnGetInventoryItems` / `OnItemInfoAll` 的 `argTable[0]` 是 InventoryIdx，正整数索引从 1 开始。玩家和马匹会各触发一组事件；可用记录 WUID 与 `g_localActor.inventory:GetInventoryTable()` 的交集识别玩家组，不能默认第二组仍是玩家。
- UI 数组只在背包刷新时产生。因此读档后至少打开一次玩家背包，才能可靠保存或卸下当前套装；马匹/容器事件不能覆盖玩家装备缓存。

## 保存与生命周期

- `Player.OnSave(save)` / `Player.OnLoad(saved)` 可包装并向玩家存档表加入 Mod 数据，但必须先调用原函数。
- 启动脚本可能早于 `Player` 表就绪；可用 `Script.SetTimer` 延迟安装 hook。
- 每个存档应拥有独立套装数据。物品被出售、丢弃或转移后，加载时应跳过并提示缺失数，不能自动复制物品。

## 调试顺序

1. 查日志是否出现 `[Mod] '<name>' ... enabled` 和对应 PAK opened。
2. 查启动日志版本，例如 `[QuickOutfit] Loaded vX.Y.Z`。
3. 控制台命令 Unknown 表示 Lua 未加载；命令可运行但行为错误才进入 API/数据诊断。
4. 输出 `type(value)` 与 `tostring(value)`；KCD 的 WUID 会显示为 `userdata: 02...`。
5. 对表做有限深度/数量的 dump，避免一次写入整个 100+ 物品背包。
6. 验证 UI 数据时，先打开背包，再读取 `Inventory` 数组。

## 资料来源与适用范围

- 本地 `Data/Scripts.pak`：原版 Lua 调用的首要事实来源。
- 本地 `Data/GameData.pak`：UIElements、UIActions 和 FlowGraph 定义。
- 本地 `Data/Tables.pak`：数据库 schema 与静态表；不要混同运行时实例数据。
- 本机 Quicksave Mod：启动脚本、完整 `defaultProfile.xml` 和控制台快捷键范例。
- [KCD Coding Guide](https://github.com/benjaminfoo/KCD-Coding-Guide)：PAK、Lua、控制台与 SDK 概览。
- [Warhorse ScriptBind 文档镜像](https://tkhquang.github.io/KCD2Tools/script_bind/script_bind_2025_01_14/idx.html)：用于确认继承接口签名；它来自 KCD2 工具，必须在 KCD1 二进制/日志中再次验证。
- [Nexus Cheat](https://www.nexusmods.com/kingdomcomedeliverance/mods/106)：控制台/物品修改类 Mod；可用于寻找命令注册和物品操作范式。
- [Nexus Inventoried](https://www.nexusmods.com/kingdomcomedeliverance/mods/797)、[Better Sorted Inventory](https://www.nexusmods.com/kingdomcomedeliverance/mods/806)、[Categorized Sorted Inventory](https://www.nexusmods.com/kingdomcomedeliverance/mods/2203)：背包/UI/物品表类 Mod。排序功能通常不等于读取实时装备状态。
- [Nexus How-to Lua](https://www.nexusmods.com/kingdomcomedeliverance/mods/1344)：Lua Mod 教程入口。

Nexus 页面可能对自动访问返回 403；若无法合法读取文件内容，只能将搜索摘要当作发现线索，不能声称已经审阅其源码。
