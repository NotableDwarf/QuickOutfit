QuickOutfit = QuickOutfit or {}
QuickOutfit.version = "@VERSION@"
QuickOutfit.maxSlots = 10
QuickOutfit.slots = QuickOutfit.slots or {}
QuickOutfit.currentEquipped = QuickOutfit.currentEquipped or {}
QuickOutfit.equipmentState = QuickOutfit.equipmentState or {}
QuickOutfit.equipmentInfo = QuickOutfit.equipmentInfo or {}
QuickOutfit.currentEquippedReady = false
QuickOutfit.lastItemInfoArgs = nil
QuickOutfit.outfitTagPayload = QuickOutfit.outfitTagPayload or {}
QuickOutfit.tagAssignments = QuickOutfit.tagAssignments or {}
QuickOutfit.basketItemIds = QuickOutfit.basketItemIds or {}
-- Previous resolved instances, rather than a historical count: picking an
-- item back up must re-arm its warning, even if other items remain missing.
QuickOutfit.bagPresenceMax = nil
QuickOutfit.bagPresenceIds = nil
QuickOutfit.refreshGeneration = 0

local function notify(message)
  System.LogAlways("[QuickOutfit] " .. message)
  if Game and Game.ShowNotification then
    local ok, result = pcall(Game.ShowNotification, message)
    if ok and result ~= false then return end
    System.LogAlways("[QuickOutfit] Native notification failed: " .. tostring(result))
  end
  if Game and Game.SendInfoText then
    pcall(Game.SendInfoText, message)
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
  for _, candidates in pairs(classIndex) do
    table.sort(candidates, function(left, right)
      return tostring(left.id) < tostring(right.id)
    end)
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

local function resolveSavedEntry(entry, handles)
  local itemId = getSavedEntryId(entry)
  local savedClassId = getSavedEntryClass(entry)
  if savedClassId == nil then
    return nil, itemId, nil
  end

  local resolvedId = itemId ~= nil
    and QuickOutfit.tagAssignments[itemId .. ":" .. savedClassId] or nil
  if resolvedId ~= nil and handles[resolvedId] ~= nil then
    local liveClassId = getItemClass(handles[resolvedId])
    if savedClassId == liveClassId then
      return handles[resolvedId], resolvedId, resolvedId == itemId and "id" or "class"
    end
    System.LogAlways("[QuickOutfit] Ignored saved WUID class mismatch id="
      .. tostring(itemId)
      .. " savedClass=" .. tostring(savedClassId)
      .. " liveClass=" .. tostring(liveClassId))
  end

  return nil, itemId, nil
end

-- The candidate GFX reads a separate array; native itemInfo is never rewritten.
-- A saved identity shared by several outfits resolves once for all its slots.
function QuickOutfit:RefreshOutfitTags(inventoryHandles)
  -- OnLoad may still expose handles from the previous/loading world. Do not
  -- pin those as permanent fallbacks before a player item-info event arrives.
  local handles = self.currentEquippedReady and (inventoryHandles or getInventoryHandles()) or {}
  local groups, keys, used, tags, exactOwners = {}, {}, {}, {}, {}
  for slot = 1, self.maxSlots do
    local saved = type(self.slots[slot]) == "table" and self.slots[slot] or {}
    for _, entry in ipairs(saved) do
      local savedId, classId = getSavedEntryId(entry), getSavedEntryClass(entry)
      if savedId ~= nil and classId ~= nil then
        local key = savedId .. ":" .. classId
        if groups[key] == nil then
          groups[key] = { id = savedId, class = classId, slots = {} }
          table.insert(keys, key)
        end
        groups[key].slots[slot] = true
      end
    end
  end
  table.sort(keys)
  -- Outfits are alternatives. Different saved identities may use the same
  -- class fallback across outfits, but never twice within a single outfit.
  local function available(itemId, group)
    for slot in pairs(group.slots) do
      if used[itemId] ~= nil and used[itemId][slot] then return false end
    end
    return true
  end
  local function reserve(itemId, group)
    used[itemId] = used[itemId] or {}
    for slot in pairs(group.slots) do used[itemId][slot] = true end
  end
  -- Reserve exact matches globally BEFORE class fallback. Keep assignments for
  -- disappeared items until a game load, so selling never retags another copy.
  for _, key in ipairs(keys) do
    local group = groups[key]
    if handles[group.id] ~= nil and getItemClass(handles[group.id]) == group.class then
      self.tagAssignments[key] = group.id
      exactOwners[group.id] = key
    end
  end
  -- A newly saved exact identity can claim a cached fallback. Reserve all
  -- exact owners first, then keep only non-conflicting cached assignments.
  for itemId, key in pairs(exactOwners) do reserve(itemId, groups[key]) end
  for _, key in ipairs(keys) do
    local assigned = self.tagAssignments[key]
    if assigned ~= nil and exactOwners[assigned] ~= key then
      if not available(assigned, groups[key]) then
        self.tagAssignments[key] = nil
      else
        reserve(assigned, groups[key])
      end
    end
  end
  local classIndex = buildClassIndex(handles)
  for _, key in ipairs(keys) do
    local group = groups[key]
    if self.tagAssignments[key] == nil then
      -- Prefer an unused copy; only share with other outfits when needed.
      for pass = 1, 2 do
        for _, candidate in ipairs(classIndex[group.class] or {}) do
          if available(candidate.id, group) and (pass == 2 or used[candidate.id] == nil) then
            self.tagAssignments[key] = candidate.id
            reserve(candidate.id, group)
            break
          end
        end
        if self.tagAssignments[key] ~= nil then break end
      end
    end
    local itemId = self.tagAssignments[key]
    local inBag = itemId ~= nil and handles[itemId] ~= nil
      and getItemClass(handles[itemId]) == group.class
    if itemId ~= nil and (inBag or self.basketItemIds[itemId] == group.class) then
      tags[itemId] = tags[itemId] or {}
      for slot in pairs(group.slots) do tags[itemId][slot] = true end
    end
  end
  -- Remove assignments for deleted/overwritten saved entries only.
  for key in pairs(self.tagAssignments) do
    if groups[key] == nil then self.tagAssignments[key] = nil end
  end
  local itemIds, payload = {}, {}
  for itemId in pairs(tags) do table.insert(itemIds, itemId) end
  table.sort(itemIds)
  for _, itemId in ipairs(itemIds) do
    local tagText = ""
    for slot = 1, self.maxSlots do
      if tags[itemId][slot] then tagText = tagText .. "[" .. tostring(slot) .. "]" end
    end
    table.insert(payload, itemId)
    table.insert(payload, tagText)
  end
  self.outfitTagPayload = payload
  self.tagPublishStatus = "api-unavailable"
  self.tagPublishCallOk = false
  self.tagPublishResult = nil
  if UIAction ~= nil and UIAction.SetArray ~= nil then
    -- The warning-only package has no custom XML array. A missing UI
    -- instance/binding must not prevent saving or changing outfits.
    local ok, result = pcall(function()
      return UIAction.SetArray("Inventory", -1, "outfitTags", payload)
    end)
    self.tagPublishCallOk = ok
    self.tagPublishResult = result
    if not ok then self.tagPublishStatus = "exception"
    elseif result == false then self.tagPublishStatus = "rejected"
    elseif result == true then self.tagPublishStatus = "accepted"
    else self.tagPublishStatus = "unconfirmed" end
    if (not ok or result == false) and not self.tagChannelWarning then
      self.tagChannelWarning = true
      System.LogAlways("[QuickOutfit] outfitTags channel unavailable: "
        .. self.tagPublishStatus .. " result=" .. tostring(result))
    elseif ok and result == true then
      self.tagChannelWarning = false
    end
  end
end

function QuickOutfit:OnOutfitRefresh()
  self:RefreshOutfitTags()
  if self.tagRefreshPending then return end
  self.tagRefreshPending = true
  local generation = self.refreshGeneration
  -- Native inventory mutations follow the UI event, so sample after it returns.
  Script.SetTimer(100, function()
    if QuickOutfit.refreshGeneration ~= generation then return end
    QuickOutfit.UpdateBagPresence(getInventoryHandles())
  end)
  -- Sale/drop mutations can finish after the first sample. Coalesce another
  -- check without requiring another native item-info event.
  Script.SetTimer(500, function()
    if QuickOutfit.refreshGeneration ~= generation then return end
    QuickOutfit.tagRefreshPending = false
    QuickOutfit.UpdateBagPresence(getInventoryHandles())
  end)
end

function QuickOutfit:OnOutfitBasketMove(eventSystem, eventName, args)
  self:RefreshOutfitTags()
  -- UI event parameters start at zero: FromId, ToId, ItemId, Count.
  local itemId = type(args) == "table" and normalizeWuid(args[2]) or nil
  if itemId ~= nil then
    if normalizeWuid(args[0]) == self.basketInventoryId then
      self.basketItemIds[itemId] = nil
    else
      local handles = getInventoryHandles()
      for index = 1, table.getn(self.outfitTagPayload), 2 do
        if self.outfitTagPayload[index] == itemId and handles[itemId] ~= nil then
          self.basketItemIds[itemId] = getItemClass(handles[itemId])
          self.basketInventoryId = normalizeWuid(args[1])
        end
      end
    end
  end
  self:OnOutfitRefresh()
end

function QuickOutfit:OnOutfitItemRemoved(eventSystem, eventName, args)
  if type(args) == "table" and self.basketInventoryId ~= nil
    and normalizeWuid(args[0]) == self.basketInventoryId then
    -- Native basket removals include completed sales and returns. Checkout
    -- requests alone are insufficient: bargaining can still be cancelled.
    local itemId = normalizeWuid(args[1])
    if itemId ~= nil then self.basketItemIds[itemId] = nil end
  end
  self:OnOutfitRefresh()
end

function QuickOutfit:OnOutfitTradeEnd()
  self.basketItemIds = {}
  self.basketInventoryId = nil
  self:OnOutfitRefresh()

end

-- Counts how many saved outfit items are currently in the player's bag.
-- Instance WUIDs are matched exactly first; when the saved instance is gone
-- (WUIDs change after loading a save) the saved class is matched instead, and
-- every live instance can satisfy at most one distinct entry per outfit.
local function countSavedItemsInBag(handles)
  -- Use one snapshot for both labels and presence. A second native read could
  -- erase the baseline while the caller's snapshot still contains the item.
  QuickOutfit:RefreshOutfitTags(handles)
  local presentCount = 0
  local totalCount = 0
  local missing = {}

  for slot = 1, QuickOutfit.maxSlots do
    local saved = QuickOutfit.slots[slot]
    if type(saved) == "table" then
      for _, entry in ipairs(saved) do
        totalCount = totalCount + 1
        local itemId = getSavedEntryId(entry)
        local classId = getSavedEntryClass(entry)
        local handle, matchId = resolveSavedEntry(entry, handles)

        if handle ~= nil then
          presentCount = presentCount + 1
        else
          table.insert(missing, {
            slot = slot,
            id = itemId,
            class = classId,
          })
        end
      end
    end
  end

  return presentCount, totalCount, missing
end

function QuickOutfit.UpdateBagPresence(handles)
  if not playerIsReady() or not QuickOutfit.currentEquippedReady then
    return
  end

  local presentCount = countSavedItemsInBag(handles)
  local current = {}
  for index = 1, table.getn(QuickOutfit.outfitTagPayload), 2 do
    local itemId = QuickOutfit.outfitTagPayload[index]
    -- Basket items still belong to the player until actually sold.
    current[itemId] = QuickOutfit.outfitTagPayload[index + 1]
  end
  local removedCount, removedSlots, affectedSlots = 0, {}, {}
  if QuickOutfit.bagPresenceMax ~= nil then
    for itemId, labels in pairs(QuickOutfit.bagPresenceIds or {}) do
      if current[itemId] == nil and handles[itemId] == nil
        and QuickOutfit.basketItemIds[itemId] == nil then
        removedCount = removedCount + 1
        table.insert(removedSlots, itemId .. " " .. labels)
        for slot in string.gmatch(labels, "%[(%d+)%]") do affectedSlots[tonumber(slot)] = true end
      end
    end
  end
  QuickOutfit.bagPresenceIds = current
  QuickOutfit.bagPresenceMax = presentCount
  if removedCount > 0 then
    table.sort(removedSlots)
    System.LogAlways("[QuickOutfit] Removed outfit items: " .. table.concat(removedSlots, ", "))
    local message = "Warning: " .. tostring(removedCount)
      .. " outfit item(s) left your inventory (sold, dropped or moved); use qo_list to review"
    local labels = ""
    for slot = 1, QuickOutfit.maxSlots do
      if affectedSlots[slot] then labels = labels .. "[" .. slot .. "]" end
    end
    -- Automatic bag-loss reports stay in the log; only outfit numbers appear in the UI.
    System.LogAlways("[QuickOutfit] " .. message .. "; outfit slots " .. labels)
  end
end

local updateBagPresence = QuickOutfit.UpdateBagPresence

function QuickOutfit.List()
  local handles = getInventoryHandles()
  local presentCount, totalCount, missing = countSavedItemsInBag(handles)
  local slotCount = 0
  for slot = 1, QuickOutfit.maxSlots do
    local saved = QuickOutfit.slots[slot]
    if type(saved) == "table" and table.getn(saved) > 0 then
      slotCount = slotCount + 1
    end
  end

  if totalCount == 0 then
    notify("No outfit items have been saved yet")
    return
  end

  System.LogAlways("[QuickOutfit List] saved outfits=" .. tostring(slotCount)
    .. " items in bag=" .. tostring(presentCount)
    .. " total=" .. tostring(totalCount)
    .. " missing=" .. tostring(table.getn(missing)))
  for slot = 1, QuickOutfit.maxSlots do
    local saved = QuickOutfit.slots[slot]
    if type(saved) == "table" then
      for index, entry in ipairs(saved) do
        System.LogAlways("[QuickOutfit List] slot[" .. tostring(slot)
          .. "][" .. tostring(index) .. "] id=" .. tostring(getSavedEntryId(entry))
          .. " class=" .. tostring(getSavedEntryClass(entry)))
      end
    end
  end
  for _, entry in ipairs(missing) do
    System.LogAlways("[QuickOutfit List] missing slot=" .. tostring(entry.slot)
      .. " id=" .. tostring(entry.id)
      .. " class=" .. tostring(entry.class))
  end
  notify("Outfit items in bag: " .. tostring(presentCount) .. "/" .. tostring(totalCount)
    .. " (" .. tostring(slotCount) .. " outfit(s), "
    .. tostring(table.getn(missing)) .. " missing)")
end

function QuickOutfit:OnInventoryItems(eventSystem, eventName, args)
  -- Classify OnItemInfoAll by WUID overlap, never by event order.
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

  if overlapCount > 0 or QuickOutfit.lastItemInfoArgs == nil then
    QuickOutfit.lastItemInfoArgs = args
  end
  if overlapCount > 0 then
    updateBagPresence(inventoryHandles)
  end
  self:RefreshOutfitTags()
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
  UIAction.RegisterEventSystemListener(
    QuickOutfit, "Inventory", "OnItemBetweenBasket", "OnOutfitBasketMove")
  for _, eventName in ipairs({"OnItemMove", "OnDropItem", "ShoppingCheckout"}) do
    UIAction.RegisterEventSystemListener(
      QuickOutfit, "Inventory", eventName, "OnOutfitRefresh")
  end
  UIAction.RegisterEventSystemListener(
    QuickOutfit, "InventoryActions", "OnItemAdded", "OnOutfitRefresh")
  UIAction.RegisterEventSystemListener(
    QuickOutfit, "InventoryActions", "OnItemRemoved", "OnOutfitItemRemoved")
  UIAction.RegisterEventSystemListener(
    QuickOutfit, "MenuEvents", "OnCloseInventory", "OnOutfitTradeEnd")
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
  if slot == nil or slot ~= math.floor(slot) or slot < 1 or slot > QuickOutfit.maxSlots then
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
    local entry = handles[itemId] ~= nil and makeSavedEntry(itemId, handles) or nil
    if entry ~= nil then
      table.insert(saved, entry)
    end
  end
  QuickOutfit.slots[slot] = saved
  QuickOutfit.bagPresenceMax = nil
  updateBagPresence(getInventoryHandles())
  QuickOutfit:RefreshOutfitTags()
  notify("Outfit " .. slot .. " saved (" .. tostring(table.getn(saved)) .. " items)")
end

function QuickOutfit.Clean(slot)
  slot = validateSlot(slot)
  if slot == nil then return end
  QuickOutfit.slots[slot] = nil
  -- Intentional record deletion is not an item leaving the inventory.
  QuickOutfit.bagPresenceMax = nil
  updateBagPresence(getInventoryHandles())
  notify("Outfit " .. slot .. " cleared")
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

  QuickOutfit:RefreshOutfitTags()
  local handles = getInventoryHandles()
  local liveClasses = buildClassIndex(handles)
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
    local handle, itemId, matchMode = resolveSavedEntry(storedId, handles)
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
        .. " class=" .. tostring(getSavedEntryClass(storedId))
        .. " liveClassCopies=" .. tostring(table.getn(liveClasses[getSavedEntryClass(storedId)] or {}))
        .. " assigned=" .. tostring(QuickOutfit.tagAssignments[
          tostring(getSavedEntryId(storedId)) .. ":" .. tostring(getSavedEntryClass(storedId))]))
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
  QuickOutfit:RefreshOutfitTags()
end

function QuickOutfit.Tag()
  local args = QuickOutfit.lastItemInfoArgs
  if type(args) ~= "table" then
    notify("Open the player inventory once before running qo_tag")
    return
  end

  local handles = getInventoryHandles()
  System.LogAlways("[QuickOutfit Tag] version=" .. QuickOutfit.version)
  QuickOutfit:RefreshOutfitTags()
  System.LogAlways("[QuickOutfit Tag] outfitTags="
    .. table.concat(QuickOutfit.outfitTagPayload, ","))
  System.LogAlways("[QuickOutfit Tag] uiArrayWriteStatus=" .. QuickOutfit.tagPublishStatus
    .. " callOk=" .. tostring(QuickOutfit.tagPublishCallOk)
    .. " result=" .. tostring(QuickOutfit.tagPublishResult))
  if UIAction ~= nil and UIAction.GetVariable ~= nil then
    for _, name in ipairs({"InventoryTab", "qoHookState"}) do
      local ok, state = pcall(UIAction.GetVariable, "Inventory", 0, name)
      System.LogAlways("[QuickOutfit Tag] uiVariable=" .. name
        .. " instance=0 callOk=" .. tostring(ok)
        .. " valueType=" .. type(state) .. " value=" .. tostring(state))
    end
  end
  if UIAction ~= nil and UIAction.GetArray ~= nil then
    for _, instance in ipairs({-1, 0}) do
      for _, name in ipairs({"itemInfo", "outfitTags"}) do
        local ok, values = pcall(UIAction.GetArray, "Inventory", instance, name)
        local valid = ok and type(values) == "table"
        System.LogAlways("[QuickOutfit Tag] uiArray=" .. name
          .. " instance=" .. tostring(instance) .. " callOk=" .. tostring(ok)
          .. " readOk=" .. tostring(valid) .. " valueType=" .. type(values)
          .. " elements=" .. (valid and tostring(table.getn(values)) or "unavailable"))
        if valid and name == "outfitTags" then
          local sample = {}
          for index = 1, math.min(table.getn(values), 6) do
            table.insert(sample, tostring(values[index]))
          end
          System.LogAlways("[QuickOutfit Tag] uiArraySample=" .. table.concat(sample, ","))
        elseif not valid then
          System.LogAlways("[QuickOutfit Tag] uiArrayResult=" .. tostring(values))
        end
      end
    end
  end
  System.LogAlways("[QuickOutfit Tag] itemInfoCaptured="
    .. tostring(type(QuickOutfit.lastItemInfoArgs) == "table"))

  local cursor = 1
  local index = 0
  while args[cursor] ~= nil and index < 5 do
    local itemId = normalizeWuid(args[cursor])
    local armorSlotCount = tonumber(args[cursor + 16])
    if itemId == nil or armorSlotCount == nil or armorSlotCount < 0 then
      System.LogAlways("[QuickOutfit Tag] invalid record at index " .. tostring(cursor))
      break
    end

    local recordClass = nil
    if handles[itemId] ~= nil then
      recordClass = getItemClass(handles[itemId])
    end
    System.LogAlways("[QuickOutfit Tag] record[" .. tostring(index) .. "]"
      .. " wuid=" .. tostring(itemId)
      .. " enable=" .. tostring(args[cursor + 1])
      .. " tooltip=" .. tostring(args[cursor + 2])
      .. " name=" .. tostring(args[cursor + 3])
      .. " flags=" .. tostring(args[cursor + 6])
      .. " category=" .. tostring(args[cursor + 7])
      .. " innerId=" .. tostring(args[cursor + 9])
      .. " icon=" .. tostring(args[cursor + 10])
      .. " count=" .. tostring(args[cursor + 11])
      .. " armorSlots=" .. tostring(armorSlotCount)
      .. " handleClass=" .. tostring(recordClass))

    cursor = cursor + 18 + armorSlotCount
    index = index + 1
  end
  if QuickOutfit.tagPublishStatus == "accepted" then
    notify("Outfit tags refreshed; debug data written to kcd.log")
  else
    notify("Outfit tag refresh " .. QuickOutfit.tagPublishStatus .. "; debug data written to kcd.log")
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
  System.LogAlways("[QuickOutfit Debug] itemInfoCaptured="
    .. tostring(type(QuickOutfit.lastItemInfoArgs) == "table"))
  local presentCount, totalCount, missingBag = countSavedItemsInBag(handles)
  System.LogAlways("[QuickOutfit Debug] outfitItemsInBag=" .. tostring(presentCount)
    .. "/" .. tostring(totalCount)
    .. " missing=" .. tostring(table.getn(missingBag))
    .. " presenceMax=" .. tostring(QuickOutfit.bagPresenceMax))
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
    QuickOutfit.lastItemInfoArgs = nil
    QuickOutfit.bagPresenceMax = nil
    QuickOutfit.bagPresenceIds = nil
    QuickOutfit.refreshGeneration = QuickOutfit.refreshGeneration + 1
    QuickOutfit.tagRefreshPending = false
    QuickOutfit.tagAssignments = {}
    QuickOutfit.basketItemIds = {}
    QuickOutfit.basketInventoryId = nil
    QuickOutfit.outfitTagPayload = {}
    QuickOutfit:RefreshOutfitTags()
    QuickOutfit:OnOutfitRefresh()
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
System.AddCCommand("qo_clean_1", "QuickOutfit.Clean(1)", "Clear outfit slot 1")
System.AddCCommand("qo_clean_2", "QuickOutfit.Clean(2)", "Clear outfit slot 2")
System.AddCCommand("qo_clean_3", "QuickOutfit.Clean(3)", "Clear outfit slot 3")
System.AddCCommand("qo_clean_4", "QuickOutfit.Clean(4)", "Clear outfit slot 4")
System.AddCCommand("qo_clean_5", "QuickOutfit.Clean(5)", "Clear outfit slot 5")
System.AddCCommand("qo_clean_6", "QuickOutfit.Clean(6)", "Clear outfit slot 6")
System.AddCCommand("qo_clean_7", "QuickOutfit.Clean(7)", "Clear outfit slot 7")
System.AddCCommand("qo_clean_8", "QuickOutfit.Clean(8)", "Clear outfit slot 8")
System.AddCCommand("qo_clean_9", "QuickOutfit.Clean(9)", "Clear outfit slot 9")
System.AddCCommand("qo_clean_10", "QuickOutfit.Clean(10)", "Clear outfit slot 10")
System.AddCCommand("qo_debug", "QuickOutfit.Debug()", "Write Quick Outfit state to kcd.log")
System.AddCCommand("qo_list", "QuickOutfit.List()", "Show which saved outfit items are still in the bag")
System.AddCCommand("qo_tag", "QuickOutfit.Tag()", "Refresh outfit labels and write UI debug data to kcd.log")

QuickOutfit.TryInstallSaveHooks()
QuickOutfit.TryInstallUIListeners()
System.LogAlways("[QuickOutfit] Loaded v" .. QuickOutfit.version .. " warningUI=disabled")
