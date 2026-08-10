@{
  Id = 'save_hotkey'
  DisplayNameEn = 'Save Hotkeys'
  DisplayNameZh = '保存快捷键'
  HotkeysEn = @(
    '  F6         Equip Outfit 1',
    '  F7         Equip Outfit 2',
    '  F8         Equip Outfit 3',
    '  F9         Save Outfit 1',
    '  F10        Save Outfit 2',
    '  F11        Save Outfit 3'
  )
  HotkeysZh = @(
    '  F6         穿戴套装 1',
    '  F7         穿戴套装 2',
    '  F8         穿戴套装 3',
    '  F9         保存套装 1',
    '  F10        保存套装 2',
    '  F11        保存套装 3'
  )
  ExpectedActions = @{
    qo_load_1 = 'f6'
    qo_load_2 = 'f7'
    qo_load_3 = 'f8'
    qo_save_1 = 'f9'
    qo_save_2 = 'f10'
    qo_save_3 = 'f11'
  }
}
