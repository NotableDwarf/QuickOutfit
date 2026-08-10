QuickOutfit = QuickOutfit or {}
QuickOutfit.version = "@VERSION@"
QuickOutfit.maxSlots = 10
QuickOutfit.slots = QuickOutfit.slots or {}
QuickOutfit.currentEquipped = QuickOutfit.currentEquipped or {}
QuickOutfit.equipmentState = QuickOutfit.equipmentState or {}
QuickOutfit.equipmentInfo = QuickOutfit.equipmentInfo or {}
QuickOutfit.currentEquippedReady = false

local function notify(message)
  System.LogAlways("[QuickOutfit] " .. message)
  if Game and Game.ShowNotification then
    Game.ShowNotification(message)
  end
end

local function playerIsReady()
  return g_localActor ~= nil
    and g_localActor.actor ~= nil
    and g_localActor.inventory ~= nil
end

local function normalizeWuid(value)
  if value == nil then
    return nil
  end

  local text = string.lower(tostring(value))
  local hex = string.match(text, "^w(%x+)$")
    or string.match(text, "userdata:%s*(%x+)")
  if hex == nil or string.len(hex) ~= 16 then
    return nil
  end
  return "w" .. hex
end

local function addHandle(handles, candidate)
  local id = normalizeWuid(candidate)
  if id ~= nil and handles[id] == nil then
    handles[id] = candidate
  end
end

local function normalizeClass(value)
  if value == nil then
    return nil
  end

  local text = string.lower(tostring(value))
  local class = string.match(text, "(%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x)")
  return class
end

local function getItemClass(handle)
  if ItemManager == nil or ItemManager.GetItem == nil or handle == nil then
    return nil
  end

  local ok, item = pcall(ItemManager.GetItem, handle)
  if not ok or type(item) ~= "table" then
    return nil
  end
  return normalizeClass(item.class)
end

local function getInventoryHandles()
  local handles = {}
  if not playerIsReady() then
    return handles
  end

  local inventoryItems = g_localActor.inventory:GetInventoryTable()
  if type(inventoryItems) ~= "table" then
    return handles
  end

  for key, entry in pairs(inventoryItems) do
    addHandle(handles, key)
    if type(entry) == "table" then
      addHandle(handles, entry.id)
      addHandle(handles, entry.itemId)
      addHandle(handles, entry.item_id)
      addHandle(handles, entry.wuid)
      addHandle(handles, entry.item)
    else
      addHandle(handles, entry)
    end
  end
  return handles
end

local function buildClassIndex(handles)
  local classIndex = {}
  for itemId, handle in pairs(handles or {}) do
    local classId = getItemClass(handle)
    if classId ~= nil then
      if classIndex[classId] == nil then
        classIndex[classId] = {}
      end
      table.insert(classIndex[classId], {
        id = itemId,
        handle = handle,
      })
    end
  end
  return classIndex
end

local function countTable(values)
  local count = 0
  for _ in pairs(values or {}) do
    count = count + 1
  end
  return count
end

-- Mirrors ItemInfo.LoadFromArray in the original Inventory.gfx.
local function parseItemInfoArray(args, inventoryHandles)
  local states = {}
  local cursor = 1
  local recordCount = 0
  local overlapCount = 0

  while type(args) == "table" and args[cursor] ~= nil do
    local itemId = normalizeWuid(args[cursor])
    local flags = tonumber(args[cursor + 6])
    local armorSlotCount = tonumber(args[cursor + 16])
    if itemId == nil or flags == nil or armorSlotCount == nil or armorSlotCount < 0 then
      return nil, 0, 0, "invalid item-info record at index " .. tostring(cursor)
    end

    recordCount = recordCount + 1
    if inventoryHandles[itemId] ~= nil then
      overlapCount = overlapCount + 1
      states[itemId] = flags % 2 == 1
    end

    cursor = cursor + 18 + armorSlotCount
  end

  return states, recordCount, overlapCount, nil
end

local function rebuildEquippedList()
  local equipped = {}
  for itemId, isEquipped in pairs(QuickOutfit.equipmentState) do
    if isEquipped then
      table.insert(equipped, itemId)
    end
  end
  QuickOutfit.currentEquipped = equipped
end

local function makeSavedEntry(itemId, handles)
  local normalizedId = normalizeWuid(itemId)
  if normalizedId == nil then
    return nil
  end

  local handle = handles[normalizedId]
  local classId = nil
  if handle ~= nil then
    classId = getItemClass(handle)
  end

  return {
    id = normalizedId,
    class = classId,
  }
end

local function getSavedEntryId(entry)
  if type(entry) == "table" then
    return normalizeWuid(entry.id or entry.itemId or entry.wuid)
  end
  return normalizeWuid(entry)
end

local function getSavedEntryClass(entry)
  if type(entry) == "table" then
    return normalizeClass(entry.class or entry.classId or entry.itemClass)
  end
  return nil
end

local function consumeFirstClassHandle(classIndex, classId)
  local candidates = classIndex[classId]
  if type(candidates) ~= "table" or table.getn(candidates) == 0 then
    return nil, nil
  end

  local candidate = table.remove(candidates, 1)
  if type(candidate) ~= "table" then
    return nil, nil
  end
  return candidate.handle, candidate.id
end

local function consumeClassHandleById(classIndex, classId, itemId)
  local candidates = classIndex[classId]
  if type(candidates) ~= "table" or itemId == nil then
    return
  end

  for index, candidate in ipairs(candidates) do
    if type(candidate) == "table" and candidate.id == itemId then
      table.remove(candidates, index)
      return
    end
  end
end

local function resolveSavedEntry(entry, handles, classIndex)
  local itemId = getSavedEntryId(entry)
  local savedClassId = getSavedEntryClass(entry)
  if savedClassId == nil then
    return nil, itemId, nil
  end

  if itemId ~= nil and handles[itemId] ~= nil then
    local liveClassId = getItemClass(handles[itemId])
    if savedClassId == liveClassId then
      consumeClassHandleById(classIndex, savedClassId, itemId)
      return handles[itemId], itemId, "id"
    end
    System.LogAlways("[QuickOutfit] Ignored saved WUID class mismatch id="
      .. tostring(itemId)
      .. " savedClass=" .. tostring(savedClassId)
      .. " liveClass=" .. tostring(liveClassId))
  end

  local classId = savedClassId
  if classId ~= nil then
    local handle, resolvedId = consumeFirstClassHandle(classIndex, classId)
    if handle ~= nil then
      return handle, resolvedId, "class"
    end
  end

  return nil, itemId, nil
end

function QuickOutfit:OnInventoryItems(eventSystem, eventName, args)
  -- The first OnGetInventoryItems event belongs to the player and the second
  -- may belong to a horse/container. OnItemInfoAll is classified by WUID overlap.
  QuickOutfit.lastInventoryItems = args
end

function QuickOutfit:OnInventoryItemInfo(eventSystem, eventName, args)
  local inventoryHandles = getInventoryHandles()
  local states, recordCount, overlapCount, errorMessage =
    parseItemInfoArray(args, inventoryHandles)

  if errorMessage ~= nil then
    System.LogAlways("[QuickOutfit] Ignored malformed Inventory itemInfo: " .. errorMessage)
    return
  end

  -- Horse/container item records do not overlap the player's inventory table.
  if overlapCount > 0 then
    if overlapCount == countTable(inventoryHandles) then
      QuickOutfit.equipmentState = {}
    end
    for itemId, isEquipped in pairs(states) do
      QuickOutfit.equipmentState[itemId] = isEquipped
    end
    rebuildEquippedList()
    QuickOutfit.currentEquippedReady = true
    System.LogAlways("[QuickOutfit] Player equipment captured: "
      .. tostring(table.getn(QuickOutfit.currentEquipped)) .. " equipped / "
      .. tostring(recordCount) .. " records")
  end
end

function QuickOutfit.InstallUIListeners()
  if UIAction == nil or UIAction.RegisterEventSystemListener == nil then
    return false
  end
  if QuickOutfit.uiListenersInstalled then
    return true
  end

  UIAction.RegisterEventSystemListener(
    QuickOutfit, "InventoryActions", "OnGetInventoryItems", "OnInventoryItems")
  UIAction.RegisterEventSystemListener(
    QuickOutfit, "InventoryActions", "OnItemInfoAll", "OnInventoryItemInfo")
  QuickOutfit.uiListenersInstalled = true
  System.LogAlways("[QuickOutfit] Inventory UI listeners installed")
  return true
end

function QuickOutfit.TryInstallUIListeners()
  if not QuickOutfit.InstallUIListeners() then
    Script.SetTimer(1000, QuickOutfit.TryInstallUIListeners)
  end
end

local function validateSlot(slot)
  slot = tonumber(slot)
  if slot == nil or slot < 1 or slot > QuickOutfit.maxSlots then
    notify("Outfit slot must be between 1 and " .. tostring(QuickOutfit.maxSlots))
    return nil
  end
  return slot
end

function QuickOutfit.Save(slot)
  slot = validateSlot(slot)
  if slot == nil then
    return
  end
  if not QuickOutfit.currentEquippedReady then
    notify("Open the player inventory once before saving an outfit")
    return
  end

  local saved = {}
  local handles = getInventoryHandles()
  for _, itemId in ipairs(QuickOutfit.currentEquipped) do
    local entry = makeSavedEntry(itemId, handles)
    if entry ~= nil then
      table.insert(saved, entry)
    end
  end
  QuickOutfit.slots[slot] = saved
  notify("Outfit " .. slot .. " saved (" .. tostring(table.getn(saved)) .. " items)")
end

function QuickOutfit.Load(slot)
  slot = validateSlot(slot)
  if slot == nil then
    return
  end
  if not playerIsReady() then
    notify("Cannot equip outfit: player is not ready")
    return
  end
  if not QuickOutfit.currentEquippedReady then
    notify("Open the player inventory once before changing outfits")
    return
  end

  local saved = QuickOutfit.slots[slot]
  if type(saved) ~= "table" or table.getn(saved) == 0 then
    notify("Outfit " .. slot .. " is empty")
    return
  end

  local handles = getInventoryHandles()
  local classIndex = buildClassIndex(handles)
  for _, itemId in ipairs(QuickOutfit.currentEquipped) do
    local handle = handles[normalizeWuid(itemId)]
    if handle ~= nil then
      g_localActor.actor:UnequipInventoryItem(handle)
    end
  end

  local equipped = {}
  local missingCount = 0
  local classFallbackCount = 0
  for _, storedId in ipairs(saved) do
    local handle, itemId, matchMode = resolveSavedEntry(storedId, handles, classIndex)
    if handle ~= nil then
      g_localActor.actor:EquipInventoryItem(handle)
      table.insert(equipped, itemId)
      if matchMode == "class" then
        classFallbackCount = classFallbackCount + 1
      end
    else
      missingCount = missingCount + 1
      System.LogAlways("[QuickOutfit] Missing saved item id="
        .. tostring(getSavedEntryId(storedId))
        .. " class=" .. tostring(getSavedEntryClass(storedId)))
    end
  end

  QuickOutfit.currentEquipped = equipped
  QuickOutfit.equipmentState = {}
  for _, itemId in ipairs(equipped) do
    QuickOutfit.equipmentState[itemId] = true
  end
  QuickOutfit.currentEquippedReady = true
  if missingCount > 0 then
    notify("Outfit " .. slot .. " equipped; " .. tostring(missingCount) .. " item(s) missing")
  else
    notify("Outfit " .. slot .. " equipped (" .. tostring(table.getn(equipped)) .. " items)")
  end
  if classFallbackCount > 0 then
    System.LogAlways("[QuickOutfit] Resolved "
      .. tostring(classFallbackCount) .. " saved item(s) by class fallback")
  end
end

function QuickOutfit.Debug()
  local handles = getInventoryHandles()
  local classCount = 0
  local classIndex = buildClassIndex(handles)
  for _ in pairs(classIndex) do
    classCount = classCount + 1
  end
  System.LogAlways("[QuickOutfit Debug] version=" .. QuickOutfit.version)
  System.LogAlways("[QuickOutfit Debug] inventoryHandles=" .. tostring(countTable(handles)))
  System.LogAlways("[QuickOutfit Debug] inventoryClasses=" .. tostring(classCount))
  System.LogAlways("[QuickOutfit Debug] equipmentReady="
    .. tostring(QuickOutfit.currentEquippedReady)
    .. " equipped=" .. tostring(table.getn(QuickOutfit.currentEquipped)))
  for index, itemId in ipairs(QuickOutfit.currentEquipped) do
    System.LogAlways("[QuickOutfit Debug] equipped[" .. tostring(index) .. "]="
      .. tostring(itemId)
      .. " class=" .. tostring(getItemClass(handles[normalizeWuid(itemId)])))
  end
  for slotIndex = 1, QuickOutfit.maxSlots do
    local saved = QuickOutfit.slots[slotIndex]
    local savedCount = 0
    if type(saved) == "table" then
      savedCount = table.getn(saved)
    end
    System.LogAlways("[QuickOutfit Debug] slot[" .. tostring(slotIndex) .. "]="
      .. tostring(savedCount) .. " saved item(s)")
    if type(saved) == "table" then
      for index, entry in ipairs(saved) do
        System.LogAlways("[QuickOutfit Debug] slot[" .. tostring(slotIndex)
          .. "][" .. tostring(index) .. "] id=" .. tostring(getSavedEntryId(entry))
          .. " class=" .. tostring(getSavedEntryClass(entry)))
      end
    end
  end
  notify("Quick Outfit debug written to kcd.log")
end

function QuickOutfit.InstallSaveHooks()
  if Player == nil or Player.__quickOutfitHooksInstalled then
    return Player ~= nil
  end

  local originalOnSave = Player.OnSave
  Player.OnSave = function(self, save)
    if originalOnSave then
      originalOnSave(self, save)
    end
    save.quickOutfitSlots = QuickOutfit.slots
  end

  local originalOnLoad = Player.OnLoad
  Player.OnLoad = function(self, saved)
    if originalOnLoad then
      originalOnLoad(self, saved)
    end
    if saved and type(saved.quickOutfitSlots) == "table" then
      QuickOutfit.slots = saved.quickOutfitSlots
    else
      QuickOutfit.slots = {}
    end
    QuickOutfit.currentEquipped = {}
    QuickOutfit.equipmentState = {}
    QuickOutfit.equipmentInfo = {}
    QuickOutfit.currentEquippedReady = false
  end

  Player.__quickOutfitHooksInstalled = true
  return true
end

function QuickOutfit.TryInstallSaveHooks()
  if not QuickOutfit.InstallSaveHooks() then
    Script.SetTimer(1000, QuickOutfit.TryInstallSaveHooks)
  end
end

System.AddCCommand("qo_save_1", "QuickOutfit.Save(1)", "Save equipped items to outfit slot 1")
System.AddCCommand("qo_save_2", "QuickOutfit.Save(2)", "Save equipped items to outfit slot 2")
System.AddCCommand("qo_save_3", "QuickOutfit.Save(3)", "Save equipped items to outfit slot 3")
System.AddCCommand("qo_save_4", "QuickOutfit.Save(4)", "Save equipped items to outfit slot 4")
System.AddCCommand("qo_save_5", "QuickOutfit.Save(5)", "Save equipped items to outfit slot 5")
System.AddCCommand("qo_save_6", "QuickOutfit.Save(6)", "Save equipped items to outfit slot 6")
System.AddCCommand("qo_save_7", "QuickOutfit.Save(7)", "Save equipped items to outfit slot 7")
System.AddCCommand("qo_save_8", "QuickOutfit.Save(8)", "Save equipped items to outfit slot 8")
System.AddCCommand("qo_save_9", "QuickOutfit.Save(9)", "Save equipped items to outfit slot 9")
System.AddCCommand("qo_save_10", "QuickOutfit.Save(10)", "Save equipped items to outfit slot 10")
System.AddCCommand("qo_load_1", "QuickOutfit.Load(1)", "Equip outfit slot 1")
System.AddCCommand("qo_load_2", "QuickOutfit.Load(2)", "Equip outfit slot 2")
System.AddCCommand("qo_load_3", "QuickOutfit.Load(3)", "Equip outfit slot 3")
System.AddCCommand("qo_load_4", "QuickOutfit.Load(4)", "Equip outfit slot 4")
System.AddCCommand("qo_load_5", "QuickOutfit.Load(5)", "Equip outfit slot 5")
System.AddCCommand("qo_load_6", "QuickOutfit.Load(6)", "Equip outfit slot 6")
System.AddCCommand("qo_load_7", "QuickOutfit.Load(7)", "Equip outfit slot 7")
System.AddCCommand("qo_load_8", "QuickOutfit.Load(8)", "Equip outfit slot 8")
System.AddCCommand("qo_load_9", "QuickOutfit.Load(9)", "Equip outfit slot 9")
System.AddCCommand("qo_load_10", "QuickOutfit.Load(10)", "Equip outfit slot 10")
System.AddCCommand("qo_debug", "QuickOutfit.Debug()", "Write Quick Outfit state to kcd.log")

QuickOutfit.TryInstallSaveHooks()
QuickOutfit.TryInstallUIListeners()
System.LogAlways("[QuickOutfit] Loaded v" .. QuickOutfit.version)
