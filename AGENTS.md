# KCD1 Mod 开发知识

适用 KCD 1.9.8。区分游戏实测、原版源码事实和本地测试；编译或打包成功不代表游戏内显示成功。

## 工作边界

- 需求有歧义时先确认，不擅自改变范围。
- 游戏目录可只读检查；未经用户明确许可，不改游戏本体、Mods、配置或存档。成品写入仓库 build/。
- 保留用户未提交的修改。优先检查游戏目录 kcd.log 的 Mod、PAK、Lua 和 UI 日志。
- 不把 KCD2 API 或静态数据库字段当作 KCD1 实时状态。

## 打包与加载

- 结构：<ModFolder>/mod.manifest 和 Data/*.pak；PAK 是 ZIP，内部路径从 Scripts/、Libs/ 开始。
- 启动脚本放 Scripts/Startup/；System.AddCCommand 注册控制台命令。
- 快捷键在 Libs/Config/defaultProfile.xml，使用 consoleCmd="1"；同基础键的普通动作需 noModifiers="1"。
- 替换 defaultProfile.xml 的 Mod 会冲突；文件夹按字母序加载，zzz_ 用于后加载。
- standard、save_hotkey 均包含 Inventory.gfx、UIElements/Inventory.xml、UIActions/IGM_Inventory.xml。
- -WarningOnly 是历史参数名：输出 build/recovery/<variant>/，排除 Inventory UI 覆盖；当前仍无自动屏幕告警。

## Lua 物品与保存

- g_localActor.inventory:GetInventoryTable() 返回物品实例 userdata；GetCount() 返回背包元素数。
- ItemManager.GetItem 的实测字段为 id、class、amount、health、entity，不含实时 is_equipped。
- FindItem(classGuid) 返回某个同类实例；HasItem(instanceWuid) 检查实例是否在背包。
- EquipInventoryItem / UnequipInventoryItem 接受当前实例 userdata；换装不得创建、复制或删除物品。
- Lua WUID 的 userdata: 0200... 与 UI 的 w0200... 统一为小写 w + 16 位十六进制；装备前映射回当前 userdata。
- 保存结构保持 {id, class}。WUID 跨读档可能失效，精确命中也必须校验 class。
- 包装 Player.OnSave / OnLoad 时先调用原函数；Player 未就绪时用 Script.SetTimer 延迟安装。
- 读档清空装备缓存、临时分配和交易篮，等玩家 OnItemInfoAll 后再分配；旧定时回调必须失效。
- qo_clean_1 至 qo_clean_10 立即清除指定槽位和编号，下次正常游戏存档持久化，不改实物或穿戴。

## 原版背包事件

- OnGetInventoryItems 输出 Array/InventoryIdx 后，FlowGraph 才写 Inventory:items；事后 GetArray 可能读到空表。
- UIAction.RegisterEventSystemListener 的回调用冒号方法，签名为 self,eventSystem,eventName,args。
- OnGetInventoryItems / OnItemInfoAll 的 args[0] 是 InventoryIdx，物品记录从 1 开始。
- 用记录 WUID 与玩家 GetInventoryTable 的交集识别玩家组；马匹/容器事件不能覆盖玩家装备缓存。
- OnItemInfoAll 每条记录：WUID 在 cursor，name 在 +3，flags 在 +6，内部 id 在 +9，armorSlotCount 在 +16。
- 下一条偏移为 18 + armorSlotCount；flags 最低位 E_IF_IsEquipped=1 才表示穿戴，enable 不是穿戴状态。
- weapon2weapon_preset.xml 的 is_equipped 是静态预设。读档后先打开一次玩家背包才能可靠保存当前穿戴。

## 套装实例分配

- 编号、换装和缺失清单共用分配；先保留全部精确 WUID，再按 WUID 升序进行 class 回退。
- 单个套装内不同保存身份不能复用同一实例；不同套装可共享，同一保存身份跨套装统一分配。
- 回退优先空闲副本，再跨套装共享；已分配实例离包后，本次读档内不自动转标给另一同类物品。
- 原精确实例返回时优先于回退。标签槽位升序、去重；合并物品行显示全部实例的标签并集。
- OnItemBetweenBasket 参数为 0=FromId、1=ToId、2=ItemId、3=Count；暂入篮保留编号，结账请求不等于售出。
- 离包检测与标签使用同一份快照；移动后 100ms/500ms 复查。只写日志，保留 qo_list，禁止恢复自动屏幕告警。

## UI 开发过程与结论

- 纯 Lua 回写 Inventory:itemInfo 实测能读回但不重绘：原版已快照进 provider。不要重复尝试该路径。
- itemInfo 的 name 是 @ui_nm_... 本地化 key，内部 id 不是 class；直接追加文字会破坏名称翻译。
- 早期新数组写入失败；显式创建 Flash Array 后，Lua→XML→GFX 通道通过。固定标记 POC 随后验证行绘制。
- 用户已确认实际编号和英语显示；切换语言会重建 Inventory.gfx 并清空数组，手动 qo_tag 后恢复，自动同步尚未实现。
- 自定义告警条及原生离包通知均按用户要求移除；保存、换装、清空和主动查询的命令反馈保留。

## GFX 实现约束

- Inventory.gfx 为 CFX/zlib SWF；用 JPEXS/FFDec 26.3.0 查看 ActionScript，保留 CFX 版本和舞台头。
- prepare_inventory_ui.py 从 GameData.pak 校验并提取原始资源、生成 XML；OutfitTags.as.inc 是标签逻辑源。
- patch_inventory_renderer.py 只编译追加方法：原版根 DoAction 前创建数组，后安装原型挂接。
- 全部 1935 个原版顶层标签须逐字节保留。不得重编译原版类、覆盖根动作或 root.onEnterFrame。
- Inventory:outfitTags 映射 m_FG_OutfitTags；Lua SetArray("Inventory",-1,"outfitTags",payload) 广播扁平 [wuid,"[1][2]",...]。
- Flash 成员必须显式 new Array()；XML 声明本身不会创建它。无标签主动推空数组，避免旧编号残留。
- 包装 setData 时先执行原版，再用独立 noTranslate 字段画编号，继承名字体/颜色；不改名称本地化 key。
- 行按 data.slots 查询，缺失时用 itemId；每 150ms 轮询数组。清除编号时恢复名称宽度，长名称仍需实测。
- InventoryItemRenderer 和 ApplyItemRenderer 均可延迟初始化；已有行也需挂接，避免重复包装。
- 玩家背包 mode=0/tab=0；出售 mode=6/tab=1；出售篮 tab=2/type=3。马匹、容器及购买物品不显示。
- 商人修理 mode=11/tab=0，复用 InventoryItemRenderer；原版修理行保留 itemId/slots 且不合并。
- 维修包弹窗另用 ApplyDialog/ApplyItemRenderer；仅 m_Application.GetInventoryId()==m_PlayerInventoryIdx 的目标显示编号。

## 调试与验证

- 先核对已启用 Mod、实际安装 PAK 与源码，再查 Lua 版本、标签 payload、原生数组和 qoHookState。
- pcall 成功仅表示没抛异常；GetArray 返回 false 是失败，不是空数组。SetArray 区分 true/false/nil/异常。
- 新通道失败时对照原版 InventoryTab/itemInfo；gfx_uiaction_log 可辅助诊断。不要猜测未证实的实例 ID。
- 固定标记隔离通道/绘制问题，实际编号再检查匹配/页面过滤；固定 [QO5:A=...] 不得进入正式包。
- qo_tag 刷新编号并输出 UI 诊断；切换语言后保持背包打开执行。qo_debug 查装备，qo_list 查缺失。
- 缺失日志中的 liveClassCopies/assigned 用于区分实物不存在和缓存分配问题；日志有离包不等于提示可见。
- Java shim 挂起时直接指定 JDK；FFDec AppData 日志锁报错不等于编译失败，以产物和退出状态验证。

```powershell
python tools/prepare_inventory_ui.py 'D:/Program Files/steam/steamapps/common/KingdomComeDeliverance/Data/GameData.pak'
python tools/patch_inventory_renderer.py --java 'C:/Program Files/Java/jdk-25/bin/java.exe'
./build.ps1 standard
./tests/verify.ps1 -Variant standard
./build.ps1 save_hotkey
./tests/verify.ps1 -Variant save_hotkey
```

- verify.ps1 检查包内容并运行 Lua 5.1、渲染器及 GFX 字节验证；文档改动无需重建游戏包。
- 游戏内另验读档、多套装、重复 class、长名称、交易及两种修理界面；交易/修理显示仍待用户验收。
- 原版依据：Scripts.pak 查 Lua，GameData.pak 查 UI/FlowGraph，Tables.pak 查静态 schema。
