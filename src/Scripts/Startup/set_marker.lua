--[[
  Set Marker - Kingdom Come: Deliverance (1)

  Marks the pieces of Quick Outfit sets in Henry's inventory: "Name (S1,2)".
  Purpose: set pieces should not leave Henry's inventory by mistake (selling, chest, horse).
  So only Henry's inventory is marked, in every window that shows it (inventory, shop,
  chest, horse). Items elsewhere are not marked.

  How it works:
  - IGM_Inventory.xml handles InventoryActions:OnItemInfoAll like this: the array goes to
    Inventory:itemInfo (UI:Variable:Array), then Inventory:FillItemInfoAll(InventoryId).
  - This script listens to the same event, copies the records, changes the name field of
    set pieces and repeats both steps a moment later (Script.SetTimer), so it runs after
    the UI action.
  - Records as in ItemInfo.LoadFromArray (Quick Outfit 1.1.1): [+0] id, [+3] name,
    [+4] condition (0..1), [+6] flags (bit 0 = equipped), [+16] armor slot count,
    record length 18 + slots. args[0] = inventory id.
  - One piece per saved set entry, never all pieces of a class:
    1. the saved WUID, if it still is an item of the saved class,
    2. otherwise one piece of the saved class: equipped first, then best condition.
    WUIDs change when a save is loaded, so after loading step 2 is the normal case.
  - Stacks: identical pieces arrive as single records (amount 1 each), the window stacks
    them. If the chosen piece is not equipped, all unequipped pieces of its class with the
    same condition are marked, so the whole stack shows the tag (rings, necklaces).
  - The first OnItemInfoAll of a window holds the whole inventory, later ones only the
    changed records (picked up item). The choice is made over all known pieces of Henry's
    inventory (M.pieces), only the records of the current array are renamed.
  - ItemManager.GetItem needs the handle from GetInventoryTable(), not the "w..." text
    (Quick Outfit getInventoryHandles).
  - The name is a localization key ("@ui_nm_..."). Default: tag after the key, so the
    string still starts with "@". sm_prefix 1 puts the tag in front instead (test).

  Console: sm_enable 0|1, sm_prefix 0|1, sm_delay <ms>
  Log lines: [SetMarker]
]]

SetMarker = SetMarker or {}
local M = SetMarker

M.version = "0.5"
M.enabled = (M.enabled == nil) and true or M.enabled
M.prefix = M.prefix or false
M.delay = M.delay or 10
M.logged = M.logged or 0

local function log(fmt, ...)
  System.LogAlways("[SetMarker] " .. string.format(fmt, ...))
end

-- "userdata: 0200000000013053" and "w0200000000013053" -> "w0200000000013053"
local function normalizeWuid(value)
  if value == nil then
    return nil
  end
  local text = string.lower(tostring(value))
  local hex = string.match(text, "^w(%x+)$") or string.match(text, "userdata:%s*(%x+)")
  if hex == nil or string.len(hex) ~= 16 then
    return nil
  end
  return "w" .. hex
end

local function normalizeClass(value)
  if value == nil then
    return nil
  end
  return string.match(string.lower(tostring(value)),
    "(%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x)")
end

local function addHandle(handles, candidate)
  local id = normalizeWuid(candidate)
  if id ~= nil and handles[id] == nil then
    handles[id] = candidate
  end
end

-- "w..." -> handle usable with ItemManager.GetItem, for Henry's inventory
local function inventoryHandles()
  local handles = {}
  if player == nil or player.inventory == nil then
    return handles
  end
  local ok, items = pcall(function() return player.inventory:GetInventoryTable() end)
  if not ok or type(items) ~= "table" then
    return handles
  end
  for key, entry in pairs(items) do
    addHandle(handles, key)
    if type(entry) == "table" then
      addHandle(handles, entry.id)
    else
      addHandle(handles, entry)
    end
  end
  return handles
end

local function henryInventoryId()
  if player == nil or player.inventory == nil then
    return nil
  end
  local ok, id = pcall(function() return player.inventory:GetId() end)
  if ok then
    return normalizeWuid(id)
  end
  return nil
end

local function itemClass(handles, id)
  local handle = id and handles[id]
  if ItemManager == nil or ItemManager.GetItem == nil or handle == nil then
    return nil
  end
  local ok, item = pcall(ItemManager.GetItem, handle)
  if ok and type(item) == "table" then
    return normalizeClass(item.class)
  end
  return nil
end

local function addTag(index, key, slot)
  index[key] = index[key] or {}
  for _, s in ipairs(index[key]) do
    if s == slot then
      return
    end
  end
  table.insert(index[key], slot)
end

-- equipped first, then best condition
local function better(a, b)
  if a.equipped ~= b.equipped then
    return a.equipped
  end
  return a.condition > b.condition
end

-- The game sends the whole inventory when a window opens, later only the changed records
-- (e.g. one picked up necklace). So the pieces are kept in M.pieces and updated.
-- Returns byId[wuid] -> piece, byClass[class] -> { best piece first }, positions[wuid] -> cursor
local function updatePieces(array, handles)
  M.pieces = M.pieces or {}
  local positions = {}
  local cursor = 1
  while array[cursor] ~= nil do
    local id = normalizeWuid(array[cursor])
    positions[id] = cursor
    M.pieces[id] = {
      id = id,
      equipped = (tonumber(array[cursor + 6]) or 0) % 2 == 1,
      condition = tonumber(array[cursor + 4]) or 0,
      class = itemClass(handles, id),
    }
    cursor = cursor + 18 + tonumber(array[cursor + 16])
  end
  -- pieces that left Henry's inventory (only if the inventory table could be read)
  if next(handles) ~= nil then
    for id in pairs(M.pieces) do
      if handles[id] == nil then
        M.pieces[id] = nil
      end
    end
  end
  local byClass = {}
  for _, piece in pairs(M.pieces) do
    if piece.class ~= nil then
      byClass[piece.class] = byClass[piece.class] or {}
      table.insert(byClass[piece.class], piece)
    end
  end
  for _, list in pairs(byClass) do
    table.sort(list, better)
  end
  return M.pieces, byClass, positions
end

-- The chosen piece is not equipped: tag its whole stack (same class, unequipped, same condition)
local function tagStack(tags, byClass, piece, slot)
  if piece.equipped or piece.class == nil then
    return
  end
  for _, other in ipairs(byClass[piece.class] or {}) do
    if not other.equipped and other.condition == piece.condition then
      addTag(tags, other.id, slot)
    end
  end
end

-- tags[wuid] -> { slot numbers }; one piece (or its stack) per saved entry
local function pickSetPieces(byId, byClass)
  local tags = {}
  local stats = { entries = 0, viaId = 0, viaClass = 0, missing = 0 }
  for slot, saved in pairs(QuickOutfit.slots) do
    if type(saved) == "table" then
      local taken = {}
      local open = {}
      -- 1. saved WUID still valid
      for _, entry in ipairs(saved) do
        if type(entry) == "table" then
          stats.entries = stats.entries + 1
          local piece = byId[normalizeWuid(entry.id)]
          local savedClass = normalizeClass(entry.class)
          if piece ~= nil and (savedClass == nil or piece.class == savedClass) then
            taken[piece.id] = true
            addTag(tags, piece.id, tostring(slot))
            tagStack(tags, byClass, piece, tostring(slot))
            stats.viaId = stats.viaId + 1
          elseif savedClass ~= nil then
            table.insert(open, savedClass)
          else
            stats.missing = stats.missing + 1
          end
        end
      end
      -- 2. best free piece of the saved class
      for _, class in ipairs(open) do
        local found = nil
        for _, piece in ipairs(byClass[class] or {}) do
          if not taken[piece.id] then
            found = piece
            break
          end
        end
        if found ~= nil then
          taken[found.id] = true
          addTag(tags, found.id, tostring(slot))
          tagStack(tags, byClass, found, tostring(slot))
          stats.viaClass = stats.viaClass + 1
          if M.logged < 20 and table.getn(byClass[class]) > 1 then
            log("S%s class %s: %d pieces, picked %s equipped=%s condition=%s", tostring(slot), class,
              table.getn(byClass[class]), found.id, tostring(found.equipped), tostring(found.condition))
          end
        else
          stats.missing = stats.missing + 1
        end
      end
    end
  end
  return tags, stats
end

local function tagText(slots)
  table.sort(slots, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0) end)
  return "S" .. table.concat(slots, ",")
end

local function apply(inventoryId, array, marked)
  local okSet, errSet = pcall(UIAction.SetArray, "Inventory", 0, "itemInfo", array)
  local okCall, errCall = pcall(UIAction.CallFunction, "Inventory", 0, "FillItemInfoAll", inventoryId)
  if M.logged < 20 or not okSet or not okCall then
    M.logged = M.logged + 1
    log("inv=%s marked=%d SetArray=%s%s FillItemInfoAll=%s%s", tostring(inventoryId), marked,
      tostring(okSet), okSet and "" or (" " .. tostring(errSet)),
      tostring(okCall), okCall and "" or (" " .. tostring(errCall)))
  end
end

function M:OnItemInfo(system, eventName, args)
  if not self.enabled or type(args) ~= "table" then
    return
  end
  -- only Henry's inventory: set pieces elsewhere are already out of it
  local inventory = normalizeWuid(args[0])
  if inventory == nil or inventory ~= henryInventoryId() then
    return
  end
  if QuickOutfit == nil or type(QuickOutfit.slots) ~= "table" or next(QuickOutfit.slots) == nil then
    log("inv=%s no Quick Outfit sets found, nothing changed", inventory)
    return
  end

  -- args[1..] is the array of the UI action, args[0] the inventory id
  local array = {}
  local cursor = 1
  while args[cursor] ~= nil do
    local slots = tonumber(args[cursor + 16])
    if normalizeWuid(args[cursor]) == nil or slots == nil or slots < 0 then
      log("inv=%s invalid record at index %d, nothing changed", inventory, cursor)
      return
    end
    cursor = cursor + 18 + slots
  end
  for i = 1, cursor - 1 do
    array[i] = args[i]
  end

  local byId, byClass, positions = updatePieces(array, inventoryHandles())
  local tags, stats = pickSetPieces(byId, byClass)
  local marked, picked, records = 0, 0, 0
  for _ in pairs(positions) do
    records = records + 1
  end
  for id, slots in pairs(tags) do
    picked = picked + 1
    if positions[id] ~= nil then
      local at = positions[id] + 3
      local name = tostring(array[at])
      local tag = tagText(slots)
      if self.prefix then
        array[at] = tag .. " " .. name
      else
        array[at] = name .. " (" .. tag .. ")"
      end
      marked = marked + 1
    end
  end
  if M.logged < 20 then
    log("inv=%s records=%d set entries=%d set pieces=%d marked here=%d (wuid %d, class %d) not in inventory %d",
      inventory, records, stats.entries, picked, marked, stats.viaId, stats.viaClass, stats.missing)
  end
  if marked == 0 then
    return
  end

  local inventoryId = args[0]
  Script.SetTimer(self.delay, function() apply(inventoryId, array, marked) end)
end

function M:SetEnabled(value)
  self.enabled = tostring(value) ~= "0"
  log("marking %s", self.enabled and "on" or "off")
end

function M:SetPrefix(value)
  self.prefix = tostring(value) == "1"
  self.logged = 0
  log("tag %s the name", self.prefix and "before" or "after")
end

function M:SetDelay(value)
  self.delay = tonumber(value) or self.delay
  log("delay %d ms", self.delay)
end

function M.InstallListeners()
  if UIAction == nil or UIAction.RegisterEventSystemListener == nil then
    return false
  end
  if M.listenersInstalled then
    return true
  end
  UIAction.RegisterEventSystemListener(M, "InventoryActions", "OnItemInfoAll", "OnItemInfo")
  M.listenersInstalled = true
  log("UI listener installed")
  return true
end

function M.TryInstallListeners()
  if not M.InstallListeners() then
    Script.SetTimer(1000, M.TryInstallListeners)
  end
end

System.AddCCommand("sm_enable", "SetMarker:SetEnabled(%1)", "sm_enable 1|0: mark Quick Outfit set pieces")
System.AddCCommand("sm_prefix", "SetMarker:SetPrefix(%1)", "sm_prefix 1|0: tag before (1) or after (0) the name")
System.AddCCommand("sm_delay", "SetMarker:SetDelay(%1)", "sm_delay <ms>: wait before refilling the window")

M.TryInstallListeners()
log("v%s loaded", M.version)
