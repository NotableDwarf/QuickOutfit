@{
  Id = 'standard'
  DisplayNameEn = 'Standard'
  DisplayNameZh = '标准按键'
  HotkeysEn = @(
    '  F6         Equip Outfit 1',
    '  F7         Equip Outfit 2',
    '  F8         Equip Outfit 3',
    '  F9         Equip Outfit 4',
    '  F10        Equip Outfit 5'
  )
  HotkeysZh = @(
    '  F6         穿戴套装 1',
    '  F7         穿戴套装 2',
    '  F8         穿戴套装 3',
    '  F9         穿戴套装 4',
    '  F10        穿戴套装 5'
  )
  ExpectedActions = @{
    qo_load_1 = 'f6'
    qo_load_2 = 'f7'
    qo_load_3 = 'f8'
    qo_load_4 = 'f9'
    qo_load_5 = 'f10'
  }
}
