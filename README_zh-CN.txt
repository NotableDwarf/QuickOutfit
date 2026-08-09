Quick Outfit 1.1.0 - 天国：拯救 一键换装

按键：
  F6         穿戴套装 1
  F7         穿戴套装 2
  F8         穿戴套装 3

套装槽位 4–10 可通过下方控制台备用命令使用，不绑定快捷键。

保存套装请按 “~” 键输入控制台命令：
  qo_save_1  保存当前穿戴到套装 1
  qo_save_2  保存当前穿戴到套装 2
  qo_save_3  保存当前穿戴到套装 3
  qo_save_4 … qo_save_10  保存当前穿戴到套装 4–10

安装：
  解压下载的文件，并将 zzz_QuickOutfit 文件夹复制到游戏的 Mods 文件夹。

说明：
  1. 每次读档后先打开一次背包，让 Mod 读取当前装备状态；之后即可使用快捷键加载之前保存的套装。
  2. 套装会记录具体物品实例 ID 和物品 class；读档后若实例 ID 改变，会尝试按 class 找回同类物品。
  3. 已丢弃、售出或移到马匹/箱子里的物品会被跳过，并显示缺失数量。
  4. 换装会卸下当前穿戴，再装备目标套装；不会创建、复制或删除物品。
  5. 本 Mod 的按键配置 defaultProfile.xml 中保留了 F5(Quick Save)，在 Quick Save Mod 先于本 mod 加载时，两个 mod 都可以正常工作 （如果 Quick Save Mod 在本 mod 之后加载，会覆盖 defaultProfile.xml，导致本 mod 的按键配置失效）。
  6. 其他同样替换 defaultProfile.xml 的 Mod 也可能产生按键配置冲突。

控制台备用命令：
  qo_save_1 / qo_save_2 / qo_save_3
  qo_load_1 / qo_load_2 / qo_load_3
  qo_load_4 / qo_load_5 / qo_load_6 / qo_load_7 / qo_load_8 / qo_load_9 / qo_load_10
  qo_debug（将当前识别到的装备状态写入 kcd.log）， 如果你发现了漏洞，你应该运行这个命令，并在反馈时附上 kcd.log。
