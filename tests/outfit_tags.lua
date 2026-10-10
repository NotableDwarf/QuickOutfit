-- Run with Lua 5.1, passing the source filename as arg[1]. No game required.
local inventory, classes, timers, published, equipped = {}, {}, {}, {}, {}
local logs, publishResult, publishThrows = {}, true, false
local notices, commands = {}, {}
System = { LogAlways = function(message) table.insert(logs, message) end,
  AddCCommand = function(name, expression) commands[name] = expression end }
Game = { ShowNotification = function(message) table.insert(notices, message) end,
  SendInfoText = function() error("primary notification bypassed") end }
Script = { SetTimer = function(_, callback) table.insert(timers, callback) end }
Player = {}
g_localActor = { actor = {
  EquipInventoryItem = function(_, handle) table.insert(equipped, handle) end,
  UnequipInventoryItem = function() end,
}, inventory = {
  GetInventoryTable = function() return inventory end,
} }
ItemManager = { GetItem = function(id) return { class = classes[id] } end }
UIAction = {
  RegisterEventSystemListener = function() end,
  SetArray = function(element, instance, name, payload)
    assert(element == "Inventory" and instance == -1)
    assert(name == "outfitTags", "custom warning UI must not be published")
    if publishThrows then error("UI unavailable") end
    published = payload
    return publishResult
  end,
}
dofile(arg[1])
assert(type(QuickOutfit.RefreshOutfitTags) == "function", "missing outfit tag generator")
assert(commands.qo_tag == "QuickOutfit.Tag()", "missing refresh/debug command")
local c = "11111111-1111-1111-1111-111111111111"
local d = "22222222-2222-2222-2222-222222222222"
local function id(n) return string.format("w%016x", n) end
local function entry(n, class) return { id = id(n), class = class or c } end
local function reset(items, slots)
  inventory, classes, timers = {}, {}, {}
  for _, n in ipairs(items) do
    inventory[#inventory + 1] = id(n)
    classes[id(n)] = c
  end
  QuickOutfit.slots = slots
  QuickOutfit.tagAssignments = {}
  QuickOutfit.bagPresenceMax = nil
  QuickOutfit.bagPresenceIds = nil
  QuickOutfit.basketItemIds = {}
  QuickOutfit.basketInventoryId = nil
  QuickOutfit.tagRefreshPending = false
  QuickOutfit.currentEquipped = {}
  QuickOutfit.currentEquippedReady = true
  equipped = {}
  logs, notices = {}, {}
end
local function expect(expected)
  QuickOutfit:RefreshOutfitTags()
  assert(table.concat(published, "|") == expected,
    "expected " .. expected .. "; got " .. table.concat(published, "|"))
end
local function drain()
  while #timers > 0 do table.remove(timers, 1)() end
end
local function capturePlayerInfo(n)
  local args = {[0] = id(100)}
  for i = 1, 18 do args[i] = 0 end
  args[1], args[7], args[17] = id(n), 0, 0
  QuickOutfit:OnInventoryItemInfo("InventoryActions", "OnItemInfoAll", args)
end

reset({1, 2}, { [10] = {entry(1)}, [2] = {entry(1)}, [1] = {entry(1), entry(1)} })
expect(id(1) .. "|[1][2][10]")
-- Reserve ALL exact instances before allocating any fallback.
reset({2, 1}, { [1] = {entry(99)}, [2] = {entry(1)} })
expect(id(1) .. "|[2]|" .. id(2) .. "|[1]")
-- Shared saved identities reuse one fallback across slots; distinct identities
-- consume different instances, independent of inventory traversal order.
reset({3, 1, 2}, { [1] = {entry(99), entry(98)}, [2] = {entry(99)} })
expect(id(1) .. "|[1]|" .. id(2) .. "|[1][2]")
reset({1, 2}, { [1] = {entry(1)} })
classes[id(1)] = d
expect(id(2) .. "|[1]")
-- A saved exact instance returning from storage takes priority over a fallback.
reset({2}, { [1] = {entry(1)} })
expect(id(2) .. "|[1]")
inventory = {id(2), id(1)}; classes[id(1)] = c
QuickOutfit.slots[2] = {entry(99)}
expect(id(1) .. "|[1]|" .. id(2) .. "|[2]")
-- Re-saving one outfit must not steal the shared item from another outfit.
reset({1, 2}, { [1] = {entry(99)} })
expect(id(1) .. "|[1]")
QuickOutfit.currentEquipped = {id(1)}
QuickOutfit.Save(2)
expect(id(1) .. "|[1][2]")
-- Old WUIDs from different saves can share one live class across outfits.
reset({1}, {[1] = {entry(98)}, [2] = {entry(99)}, [3] = {entry(1)}})
expect(id(1) .. "|[1][2][3]")
for slot = 1, 3 do
  equipped = {}
  QuickOutfit.Load(slot)
  assert(#equipped == 1 and equipped[1] == id(1), "cross-outfit fallback reported a missing item")
end
-- Two distinct entries within one outfit still require two live copies.
reset({1}, {[1] = {entry(98), entry(99)}})
expect(id(1) .. "|[1]")
QuickOutfit.Load(1)
assert(#equipped == 1, "one physical item equipped twice within an outfit")
reset({1}, { [1] = {id(1), {id = "bad", class = c}} })
expect("")
reset({1}, { [1] = {entry(1)} })
expect(id(1) .. "|[1]")
-- A sold/dropped mapped instance must not transfer its tag to another copy.
inventory = {id(2)}; classes[id(2)] = c
expect("")
reset({1}, { [1] = {entry(1)} })
expect(id(1) .. "|[1]")
QuickOutfit:OnOutfitBasketMove("Inventory", "OnItemBetweenBasket", {
  [0] = id(100), [1] = id(200), [2] = id(1), [3] = 1,
})
inventory = {}
drain()
expect(id(1) .. "|[1]")
QuickOutfit:OnOutfitRefresh("Inventory", "ShoppingCheckout", {})
drain()
expect(id(1) .. "|[1]")
QuickOutfit:OnOutfitItemRemoved("InventoryActions", "OnItemRemoved", {
  [0] = id(200), [1] = id(1),
})
drain()
expect("")
-- Returning one item must not change the basket identity for remaining items.
reset({1, 2}, { [1] = {entry(1), entry(2)} })
for _, n in ipairs({1, 2}) do
  QuickOutfit:OnOutfitBasketMove("Inventory", "OnItemBetweenBasket", {
    [0] = id(100), [1] = id(200), [2] = id(n), [3] = 1,
  })
end
QuickOutfit:OnOutfitBasketMove("Inventory", "OnItemBetweenBasket", {
  [0] = id(200), [1] = id(100), [2] = id(1), [3] = 1,
})
assert(QuickOutfit.basketInventoryId == id(200), "return replaced basket identity")
assert(QuickOutfit.basketItemIds[id(1)] == nil, "return retained basket item")
inventory = {id(1)}
QuickOutfit:OnOutfitItemRemoved("InventoryActions", "OnItemRemoved", {
  [0] = id(200), [1] = id(2),
})
drain()
expect(id(1) .. "|[1]")
-- A container's item-info event may trigger refresh, but cannot provide tags.
reset({1}, { [1] = {entry(1)}, [2] = {entry(3, d)} })
classes[id(3)] = d
local args = {[0] = id(100)}
for i = 1, 18 do args[i] = 0 end
args[1], args[7], args[17] = id(3), 1, 0
QuickOutfit:OnInventoryItemInfo("InventoryActions", "OnItemInfoAll", args)
expect(id(1) .. "|[1]")
assert(not QuickOutfit.equipmentState[id(3)], "container replaced equipment cache")
-- Saving and loading a game clear transient instance assignments and basket.
Player.OnLoad(Player, {quickOutfitSlots = {[3] = {entry(99)}}})
drain()
expect("")
assert(next(QuickOutfit.tagAssignments) == nil, "allocated from handles during loading")
-- Replace a transient loading-world handle before the first real UI event.
inventory = {id(2)}; classes[id(2)] = c
capturePlayerInfo(2)
expect(id(2) .. "|[3]")
inventory = {id(1)}
QuickOutfit.tagAssignments = {}
capturePlayerInfo(1)
expect(id(1) .. "|[3]")
QuickOutfit.slots = {}
expect("")
-- Equip the same unique instances as the tag resolver, even when a fallback
-- precedes an exact entry of the same class in the stored outfit.
reset({1, 2}, {[1] = {entry(99), entry(1)}})
expect(id(1) .. "|[1]|" .. id(2) .. "|[1]")
QuickOutfit.Load(1)
assert(#equipped == 2 and equipped[1] ~= equipped[2], "Load reused one instance twice")
assert(equipped[1] == id(2) and equipped[2] == id(1), "equip and tag allocation disagree")
-- Automatic loss detection must never call either native screen-message API.
local function lossCount()
  assert(#notices == 0, "automatic bag loss displayed a screen notification")
  local count = 0
  for _, message in ipairs(logs) do
    if message:find("[QuickOutfit] Removed outfit items:", 1, true) then count = count + 1 end
  end
  return count
end
-- A shared item is logged once, re-arms on pickup, and unrelated missing items
-- do not suppress the next drop. A count alone cannot detect these cases.
reset({1, 2}, {[1] = {entry(1), entry(2)}, [2] = {entry(1)}})
QuickOutfit:OnOutfitRefresh(); drain()
inventory = {id(2)}
QuickOutfit:OnOutfitRefresh(); drain()
assert(lossCount() == 1, "shared item loss report missing or duplicated")
QuickOutfit:OnOutfitRefresh(); drain()
assert(lossCount() == 1, "repeated refresh duplicated loss report")
inventory = {id(1), id(2)}
QuickOutfit:OnOutfitRefresh(); drain()
inventory = {id(2)}
QuickOutfit:OnOutfitRefresh(); drain()
assert(lossCount() == 2, "pickup did not re-arm loss report")
inventory = {id(1)}
QuickOutfit:OnOutfitRefresh(); drain()
assert(lossCount() == 3, "equal total presence hid another lost item")
-- Each further loss records a log report again. Closing the panel
-- must not replay a duplicate or require custom UI state.
inventory = {}
QuickOutfit:OnOutfitRefresh(); drain()
assert(lossCount() == 4)
QuickOutfit:OnOutfitTradeEnd(); drain()
assert(lossCount() == 4, "close replay duplicated a loss log")
-- A pre-mutation snapshot must not erase the baseline after a later native
-- read sees the removal. The next consistent snapshot must still be logged.
reset({1}, {[1] = {entry(1)}})
expect(id(1) .. "|[1]")
local beforeMutation = {[id(1)] = id(1)}
QuickOutfit.UpdateBagPresence(beforeMutation)
inventory = {}
QuickOutfit.UpdateBagPresence(beforeMutation)
assert(lossCount() == 0 and QuickOutfit.bagPresenceIds[id(1)], "mixed snapshots erased the baseline")
QuickOutfit.UpdateBagPresence({})
assert(lossCount() == 1, "loss after a transient stale snapshot was missed")
-- A mutation that finishes after the 100ms sample is caught by the follow-up.
reset({1}, {[1] = {entry(1)}})
QuickOutfit:OnOutfitRefresh(); drain()
QuickOutfit:OnOutfitRefresh()
table.remove(timers, 1)() -- early sample, item still present
inventory = {}
drain()
assert(lossCount() == 1, "late native removal was missed")
-- Basket selection is not a completed sale; the actual basket removal is logged.
reset({1}, {[1] = {entry(1)}})
QuickOutfit:OnOutfitRefresh(); drain()
QuickOutfit:OnOutfitBasketMove("Inventory", "OnItemBetweenBasket", {
  [0] = id(100), [1] = id(200), [2] = id(1), [3] = 1,
})
inventory = {}; drain()
assert(lossCount() == 0, "putting an item in a basket logged a loss before selling")
QuickOutfit:OnOutfitItemRemoved("InventoryActions", "OnItemRemoved", {[0] = id(200), [1] = id(1)})
drain()
assert(lossCount() == 1, "completed sale did not record a loss")
-- In-flight callbacks from another loaded world cannot alter the baseline.
reset({1}, {[1] = {entry(1)}})
QuickOutfit:OnOutfitRefresh()
local oldSample = timers[1]
Player.OnLoad(Player, {quickOutfitSlots = QuickOutfit.slots})
oldSample()
assert(QuickOutfit.bagPresenceMax == nil, "stale callback changed a new world's baseline")
drain()
-- A live fallback superseded by a returned exact copy is not a lost item.
reset({2}, {[1] = {entry(1)}})
QuickOutfit:OnOutfitRefresh(); drain()
inventory = {id(1), id(2)}; classes[id(1)] = c
QuickOutfit:OnOutfitRefresh(); drain()
assert(lossCount() == 0, "reassignment falsely logged a loss about an item still in the bag")
-- Cleaning removes only its record/label, persists in saves, and neither
-- equips nor warns. Remaining shared outfit labels survive.
reset({1}, {[1] = {entry(1)}, [10] = {entry(1)}})
QuickOutfit:OnOutfitRefresh(); drain()
assert(commands.qo_clean_10 == "QuickOutfit.Clean(10)")
QuickOutfit.Clean(1)
expect(id(1) .. "|[10]")
assert(QuickOutfit.slots[1] == nil and #equipped == 0 and #notices == 1)
local save = {}
Player.OnSave(Player, save)
assert(save.quickOutfitSlots[1] == nil and #save.quickOutfitSlots[10] == 1)
Player.OnLoad(Player, save); drain()
expect("")
capturePlayerInfo(1)
expect(id(1) .. "|[10]")
QuickOutfit.Clean(10)
expect("")
for slot = 1, 10 do assert(commands["qo_clean_" .. slot]) end
QuickOutfit.slots[1] = {entry(1)}
for _, slot in ipairs({0, 11, 1.5, "bad"}) do QuickOutfit.Clean(slot) end
assert(QuickOutfit.slots[1] ~= nil, "invalid clean slot changed records")
-- A stale equipped cache cannot save a dropped item without its class.
reset({1}, {})
QuickOutfit.currentEquipped = {id(1), id(2)}
QuickOutfit.Save(1)
assert(#QuickOutfit.slots[1] == 1 and QuickOutfit.slots[1][1].class == c)
-- Native false is a failure even though pcall succeeds; nil is unconfirmed.
for _, result in ipairs({false, true}) do
  publishResult = result
  QuickOutfit:RefreshOutfitTags()
  assert(QuickOutfit.tagPublishCallOk == true)
  assert(QuickOutfit.tagPublishResult == result)
  assert(QuickOutfit.tagPublishStatus == (result and "accepted" or "rejected"))
end
publishResult = nil
QuickOutfit:RefreshOutfitTags()
assert(QuickOutfit.tagPublishStatus == "unconfirmed")
publishThrows = true
QuickOutfit:RefreshOutfitTags()
assert(QuickOutfit.tagPublishStatus == "exception" and not QuickOutfit.tagPublishCallOk)
publishThrows, publishResult = false, true
-- Test the real diagnostic against unavailable, empty and populated arrays.
QuickOutfit.lastItemInfoArgs = {}
UIAction.GetVariable = function(_, instance, name)
  assert(instance == 0)
  return name == "InventoryTab" and 0 or false
end
local getterCalls = {}
UIAction.GetArray = function(_, instance, name)
  assert(instance == -1 or instance == 0)
  getterCalls[instance .. ":" .. name] = true
  if name == "itemInfo" then return {} end
  if instance == -1 then return false end
  return {id(1), "[1]"}
end
logs = {}
QuickOutfit.Tag()
local output = table.concat(logs, "\n")
assert(output:find("uiArray=outfitTags instance=-1 callOk=true readOk=false valueType=boolean elements=unavailable", 1, true))
assert(output:find("uiArray=itemInfo instance=0 callOk=true readOk=true valueType=table elements=0", 1, true))
assert(output:find("uiArray=outfitTags instance=0 callOk=true readOk=true valueType=table elements=2", 1, true))
for _, instance in ipairs({-1, 0}) do
  for _, name in ipairs({"itemInfo", "outfitTags"}) do assert(getterCalls[instance .. ":" .. name]) end
end
UIAction.GetArray = function() error("UI read exception") end
logs = {}
QuickOutfit.Tag()
assert(table.concat(logs, "\n"):find("callOk=false readOk=false", 1, true))
UIAction.SetArray = nil
QuickOutfit:RefreshOutfitTags()
assert(QuickOutfit.tagPublishStatus == "api-unavailable")
-- A rejected/throwing primary native API must not abort the caller or prevent
-- the other native text API from being used; nil success must not duplicate.
local primaryNotify = Game.ShowNotification
local beforeNotices = #notices
Game.SendInfoText = function(message) table.insert(notices, message) end
Game.ShowNotification = function() return false end
QuickOutfit.Clean(0)
assert(#notices == beforeNotices + 1)
Game.ShowNotification = function() error("native notification unavailable") end
QuickOutfit.Clean(0)
assert(#notices == beforeNotices + 2)
Game.ShowNotification = primaryNotify
QuickOutfit.Clean(0)
assert(#notices == beforeNotices + 3, "nil native success duplicated the fallback")
print("Outfit tag behavior passed (" .. _VERSION .. ")")
