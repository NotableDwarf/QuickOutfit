Quick Outfit 1.1.0 - Kingdom Come: Deliverance One-Click Outfit Switching

Hotkeys:
  F6         Equip Outfit 1
  F7         Equip Outfit 2
  F8         Equip Outfit 3

Outfit slots 4-10 are available through the console fallback commands below and do not have hotkeys.

To save an outfit, open the console with the "~" key and enter:
  qo_save_1  Save current equipment to Outfit 1
  qo_save_2  Save current equipment to Outfit 2
  qo_save_3  Save current equipment to Outfit 3
  qo_save_4 ... qo_save_10  Save current equipment to Outfit 4-10

Installation:
  Unzip the file you downloaded and copy the zzz_QuickOutfit folder into the game's Mods folder.

Notes:
  1. After loading a save, open the inventory once so the mod can read the current equipment state; then you can use the hotkeys.
  2. Outfits store the specific item instance ID and the item class; if an instance ID changes after loading, the mod will try to recover a matching item by class.
  3. Items that were dropped, sold, or moved to a horse/chest will be skipped, and the missing count will be shown.
  4. Switching outfits will unequip the current gear first, then equip the target outfit; it will not create, duplicate, or delete items.
  5. This mod's defaultProfile.xml keeps the F5 Quick Save binding. If Quick Save Mod loads before this mod, both mods can work normally. If Quick Save Mod loads after this mod, it will overwrite defaultProfile.xml and disable this mod's key configuration.
  6. Other mods that also replace defaultProfile.xml may cause keybinding conflicts.

Console fallback commands:
  qo_save_1 / qo_save_2 / qo_save_3
  qo_load_1 / qo_load_2 / qo_load_3
  qo_load_4 / qo_load_5 / qo_load_6 / qo_load_7 / qo_load_8 / qo_load_9 / qo_load_10
  qo_debug (writes the currently recognized equipment state to kcd.log), if you find bugs, you should run this cmd and attach the log file when you feedback. 
