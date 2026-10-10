[b][size=4]Description[/size][/b]
Quick Outfit Presets @VERSION@ lets you save and switch equipment presets in Kingdom Come: Deliverance. It provides ten preset slots and displays the corresponding slot numbers after item names in the inventory.

Two hotkey variants are available. Install [b]only one[/b] Quick Outfit variant at a time: both use the same console commands and save data.

[b][size=4]Hotkeys - Standard[/size][/b]
F6        Equip Outfit 1
F7        Equip Outfit 2
F8        Equip Outfit 3
F9        Equip Outfit 4
F10      Equip Outfit 5

[b][size=4]Hotkeys - Save Hotkeys[/size][/b]
F6        Equip Outfit 1
F7        Equip Outfit 2
F8        Equip Outfit 3
F9        Save Outfit 1
F10      Save Outfit 2
F11      Save Outfit 3

Outfit slots without a listed hotkey remain available through the console commands below.

[b][size=4]Console Commands[/size][/b]
Open the console with the "~" key and use the following commands:

  qo_save_1 ... qo_save_10    Save current equipment to Outfit 1-10
  qo_load_1 ... qo_load_10    Switch to Outfit 1-10
  qo_clean_1 ... qo_clean_10  Immediately clear the selected outfit's records and labels
  qo_debug                    Write recognized equipment state to kcd.log
  qo_list                     Check which saved outfit items remain in the inventory and report missing items
  qo_tag                      Refresh outfit labels and write UI diagnostic logs

[b][size=4]Installation[/size][/b]
Unzip the selected package and copy its zzz_QuickOutfit folder into the game's Mods folder.

[b][size=4]Notes[/size][/b]
  1. After loading a save, open the player inventory once before saving or switching outfits.
  2. Items sold, dropped, or moved to a horse or container are skipped; the missing item count is shown after switching.
  3. Switching first unequips current gear, then equips the items saved in the preset. It never creates, duplicates, or deletes items. Due to limitations in how the mod works, switching may equip a different item of the same type with a different durability level.
  4. This mod's defaultProfile.xml preserves F5 for the Quick Save Mod. Quick Save must load before Quick Outfit; otherwise, it may overwrite this mod's key configuration. When the game loads mods alphabetically by folder name, zzz_QuickOutfit usually loads later. Other mods that replace defaultProfile.xml may also cause keybinding conflicts.
  5. On some laptops, F1-F12 are multimedia keys. If the game does not receive the function key, hold Fn while pressing the corresponding function key.
  6. When reporting a problem, run qo_debug and submit an Issue on [url=[url=https://github.com/BernardYan2357/QuickOutfit]GitHub[/url] with the kcd.log attached.
  7. After saving an outfit, its items show slot numbers such as [1] or [2] after their names. If an item belongs to multiple outfits, the labels are combined as [1][2]. Labels appear in the player inventory, selling page, selling basket, merchant repair list, and repair-kit item selection dialog. Horse inventories, ordinary containers, and shop purchase lists do not show labels. Labels are visual reminders only and do not prevent dropping or selling items.
  8. Version 2.0.0 adds UI elements and may conflict with other mods that modify Inventory.gfx or its XML files. If you encounter a conflict, download version 1.1.1.

Enjoying my mods? Creating mods takes a lot of time and care. If you want, you can support my work on [url=https://app.unifans.io/c/colorlessgreen]UniFans[/url].

The source code of this mod is available on [url=https://github.com/BernardYan2357/QuickOutfit]GitHub[/url]. Welcome Issue and Pull Request.

[b][size=4]描述[/size][/b]
Quick Outfit Presets 可在《天国：拯救》中保存并切换装备预设，提供十个预设装备槽位，并在物品栏物品名称后显示对应的槽位编号。

提供两个按键变体安装包。同一时间[b]只能安装一个[/b] Quick Outfit 变体：它们使用相同的控制台命令和存档数据。

[b][size=4]快捷键 - Standard[/size][/b]
F6        Equip Outfit 1
F7        Equip Outfit 2
F8        Equip Outfit 3
F9        Equip Outfit 4
F10      Equip Outfit 5

[b][size=4]快捷键 - Save Hotkeys[/size][/b]
F6        Equip Outfit 1
F7        Equip Outfit 2
F8        Equip Outfit 3
F9        Save Outfit 1
F10      Save Outfit 2
F11      Save Outfit 3

未列出快捷键的套装槽位仍可通过下方控制台命令使用。

[b][size=4]控制台命令[/size][/b]
按 “~” 键打开控制台。使用以下命令：

  qo_save_1 ... qo_save_10    保存当前穿戴到套装 1-10
  qo_load_1 ... qo_load_10    换装到套装 1-10
  qo_clean_1 ... qo_clean_10  立即清空指定套装的记录和编号
  qo_debug                    将已识别的装备状态写入 kcd.log
  qo_list                     统计各套装物品是否还在背包中，并输出缺失清单
  qo_tag                      刷新 UI 编号并输出诊断日志

[b][size=4]安装[/size][/b]
解压所选安装包，将其中的 zzz_QuickOutfit 文件夹复制到游戏 Mods 文件夹。

[b][size=4]说明[/size][/b]
  1. 每次读档后，请先打开一次玩家背包，再保存或切换套装。
  2. 已售出、丢弃或移至马匹、容器的物品会被跳过；切换后会显示缺失物品数量。
  3. 换装会先卸下当前装备，再穿上预设中保存的装备，不会创建、复制或删除物品。注意，由于模组的实现机制限制，换装时可能会穿戴同种类的不同耐久度物品。
  4. 本 Mod 的 defaultProfile.xml 保留 F5 用于 Qucik Save Mod。Quick Save 必须先于 Quick Outfit 加载，否则可能覆盖本 Mod 的按键配置。游戏按 Mod 文件夹字母顺序加载时，zzz_QuickOutfit 通常会在较后加载。其他替换 defaultProfile.xml 的 Mod 也可能造成按键冲突。
  5. 部分笔记本将 F1-F12 设为多媒体键；若游戏没有收到功能键信号，请按住 Fn 再按对应 Function 键。
  6. 反馈问题时，请运行 qo_debug，在 [url=https://github.com/BernardYan2357/QuickOutfit]GitHub[/url] 上提 Issue 并附上 kcd.log。
  7. 保存套装后，属于该套装的物品名称后显示 [1]、[2] 等槽位编号；同一物品属于多套装时合并为 [1][2]。支持玩家背包、交易出售页、出售购物篮、商人修理列表和维修包选装备弹窗；马匹、普通容器和商店购买物品不显示。标签只作提示，不拦截丢弃或出售。
  8. 2.0.0 版本由于添加了UI元素，可能与其他修改 Inventory.gfx 或对应 XML 的 Mod 冲突。冲突时请下载 1.1.1 版本。

喜欢我做的 Mod 吗？每一个 Mod 背后都花了不少时间和心血。如果你愿意，可以在 [url=https://afdian.com/a/muyun2357]爱发电[/url] 上支持我继续创作更多内容，非常感谢！

Mod 的源代码可在 [url=https://github.com/BernardYan2357/QuickOutfit]GitHub[/url] 上获取。欢迎提交 Issue 或 Pull Request。