-- SupplyMail
-- WoW Forever client 1.60.1.70938, Interface 16001.
--
-- Mail API this addon actually calls (present on Forever interface 16001):
--   SendMail(recipient, subject [, body])
--     One letter. Restricted: it has to run inside a real click.
--     Another SendMail in that click is ignored until MAIL_SEND_SUCCESS
--     or MAIL_FAILED, and those events are not a click, so the next
--     letter waits for the next click.
--   ClickSendMailItemButton(index)
--     Puts the cursor item in attachment slot index (1 .. ATTACHMENTS_MAX_SEND).
--   SetSendMailMoney(0) and SetSendMailCOD(0)
--     Clear money. Never called with an amount above 0.
--   ClearSendMail, GetSendMailMoney, GetSendMailCOD, HasSendMailItem
--   C_Container.GetContainerItemInfo / PickupContainerItem / GetContainerNumSlots
--   C_Item.GetItemInfoInstant for class and subclass
--   C_Mail.IsCommandPending
--
-- C_Mail exists and does not send. It has CanCheckInbox,
-- GetCraftingOrderMailInfo, HasInboxMoney, IsCommandPending, SetOpeningAll.
-- SetOpeningAll, TakeInboxItem, and CheckInbox are not called.
-- UseContainerItem is called only while the send page is already open.
-- C_SecureTransfer.SendMail is the game's own stranger-confirm button.
-- This addon does not call it.
-- TradeSkillMaster's working send on this client follows the mainline bag
-- click: C_Container.UseContainerItem while the send page is already open.
-- That attaches the stack. It does not click the Blizzard mail frame.
-- If the send page is not open, UseContainerItem would use a scroll, so
-- SupplyMail does not call it. It picks the stack up and calls
-- ClickSendMailItemButton() with no slot index, which is the other call
-- TSM and Postal use. The bag count can stay unchanged. The cursor matters.
-- SetSendMailShowing, MailFrameTab_OnClick, and clicks on the Blizzard mail
-- frame are not used. Those calls returned "only allowed by Blizzard UI".

local CLASS_CONSUMABLE = 0
local CLASS_CONTAINER = 1
local CLASS_WEAPON = 2
local CLASS_ARMOR = 4
local CLASS_TRADE = 7
local CLASS_ENHANCE = 8
local CLASS_RECIPE = 9
local CLASS_QUEST = 12
local CLASS_MISC = 15

local ROLES = {
  { key = "chef", label = "Chef" },
  { key = "metal", label = "Metal" },
  { key = "tailor", label = "Tailor" },
  { key = "sage", label = "Sage" },
  { key = "enchanter", label = "Enchanter" },
}

-- One color per role. The package bar and the bag-slot outline use the same value.
local ROLE_COLOR = {
  chef = { 0.95, 0.42, 0.18 },
  metal = { 0.30, 0.62, 0.95 },
  tailor = { 0.25, 0.78, 0.48 },
  sage = { 0.95, 0.78, 0.28 },
  enchanter = { 0.70, 0.42, 0.95 },
  mining = { 0.55, 0.55, 0.58 },
  herbalism = { 0.30, 0.75, 0.35 },
  skinning = { 0.72, 0.55, 0.32 },
  alchemy = { 0.20, 0.75, 0.70 },
  blacksmithing = { 0.75, 0.45, 0.28 },
  enchanting = { 0.62, 0.40, 0.90 },
  engineering = { 0.85, 0.65, 0.20 },
  leatherworking = { 0.55, 0.38, 0.22 },
  tailoring = { 0.85, 0.45, 0.70 },
  cooking = { 0.90, 0.35, 0.22 },
  firstaid = { 0.80, 0.82, 0.88 },
}

local PROFESSIONS = {
  { key = "mining", label = "Mining" },
  { key = "herbalism", label = "Herbalism" },
  { key = "skinning", label = "Skinning" },
  { key = "alchemy", label = "Alchemy" },
  { key = "blacksmithing", label = "Blacksmithing" },
  { key = "enchanting", label = "Enchanting" },
  { key = "engineering", label = "Engineering" },
  { key = "leatherworking", label = "Leatherworking" },
  { key = "tailoring", label = "Tailoring" },
  { key = "cooking", label = "Cooking" },
  { key = "firstaid", label = "First Aid" },
}

local function ItemNodes(names)
  local nodes = {}
  local i
  for i = 1, #names do
    nodes[i] = { name = names[i] }
  end
  return nodes
end

local function Group(name, names)
  return { name = name, children = ItemNodes(names) }
end

-- One directory. The paste boxes start from these names, and the directory
-- tab shows the same tree. A line in a paste box matches when the item name
-- contains it, so the full name is specific and a shorter line is a fragment.
local CATALOG = {
  { key = "chef", name = "Default meat and fish", children = {
    Group("Raw meat", {
      "Chunk of Boar Meat",
      "Stringy Wolf Meat",
      "Meaty Bat Wing",
      "Bear Flank",
      "Lion Meat",
      "Raptor Flesh",
      "Tiger Meat",
      "Mystery Meat",
      "Lean Wolf Flank",
      "Buzzard Wing",
      "Crawler Meat",
      "Tender Crab Meat",
      "Clam Meat",
      "Tangy Clam Meat",
      "Zesty Clam Meat",
      "Giant Clam Meat",
      "Gooey Spider Leg",
      "Crocolisk Meat",
      "Tough Condor Meat",
      "Red Wolf Meat",
      "Turtle Meat",
      "Heavy Kodo Meat",
      "Tender Wolf Meat",
      "White Spider Meat",
      "Sandworm Meat",
    }),
    Group("Raw fish", {
      "Raw Brilliant Smallfish",
      "Raw Longjaw Mud Snapper",
      "Raw Bristle Whisker Catfish",
      "Raw Loch Frenzy",
      "Raw Rainbow Fin Albacore",
      "Raw Rockscale Cod",
      "Raw Mithril Head Trout",
      "Raw Sagefish",
      "Raw Greater Sagefish",
      "Raw Spotted Yellowtail",
      "Raw Glossy Mightfish",
      "Raw Summer Bass",
      "Raw Redgill",
      "Raw Nightfin Snapper",
      "Raw Sunscale Salmon",
      "Raw Whitescale Salmon",
      "Deviate Fish",
      "Oily Blackmouth",
      "Firefin Snapper",
      "Stonescale Eel",
      "Darkshore Grouper",
      "Raw Slitherskin Mackerel",
      "Large Raw Mightfish",
      "Winter Squid",
      "Lightning Eel",
    }),
  }},
  { key = "metal", name = "Default ores and ingots", children = {
    Group("Ores", {
      "Copper Ore",
      "Tin Ore",
      "Silver Ore",
      "Iron Ore",
      "Gold Ore",
      "Mithril Ore",
      "Truesilver Ore",
      "Thorium Ore",
      "Dark Iron Ore",
    }),
    Group("Ingots", {
      "Copper Bar",
      "Tin Bar",
      "Bronze Bar",
      "Silver Bar",
      "Iron Bar",
      "Steel Bar",
      "Gold Bar",
      "Mithril Bar",
      "Truesilver Bar",
      "Thorium Bar",
      "Dark Iron Bar",
      "Arcanite Bar",
    }),
  }},
  { key = "tailor", name = "Default cloth and leather", children = {
    Group("Cloth", {
      "Linen Cloth",
      "Wool Cloth",
      "Silk Cloth",
      "Mageweave Cloth",
      "Runecloth",
      "Felcloth",
      "Mooncloth",
    }),
    Group("Bolts", {
      "Bolt of Linen Cloth",
      "Bolt of Woolen Cloth",
      "Bolt of Silk Cloth",
      "Bolt of Mageweave",
      "Bolt of Runecloth",
    }),
    Group("Leather", {
      "Light Leather",
      "Medium Leather",
      "Heavy Leather",
      "Thick Leather",
      "Rugged Leather",
    }),
    Group("Hides and skins", {
      "Light Hide",
      "Medium Hide",
      "Heavy Hide",
      "Thick Hide",
      "Rugged Hide",
      "Cured Light Hide",
      "Cured Medium Hide",
      "Cured Heavy Hide",
      "Cured Thick Hide",
      "Cured Rugged Hide",
      "Devilsaur Leather",
      "Warbear Leather",
      "Core Leather",
      "Shadowcat Hide",
      "Thick Wolfhide",
      "Black Dragonscale",
      "Blue Dragonscale",
      "Green Dragonscale",
      "Red Dragonscale",
      "Worn Dragonscale",
      "Green Whelp Scale",
      "Red Whelp Scale",
      "Black Whelp Scale",
      "Scorpid Scale",
      "Turtle Scale",
      "Slimy Murloc Scale",
      "Thick Murloc Scale",
    }),
  }},
  { key = "sage", name = "Default scrolls", children = {
    Group("Scrolls", {
      "Scroll of Agility",
      "Scroll of Agility II",
      "Scroll of Agility III",
      "Scroll of Agility IV",
      "Scroll of Intellect",
      "Scroll of Intellect II",
      "Scroll of Intellect III",
      "Scroll of Intellect IV",
      "Scroll of Protection",
      "Scroll of Protection II",
      "Scroll of Protection III",
      "Scroll of Protection IV",
      "Scroll of Spirit",
      "Scroll of Spirit II",
      "Scroll of Spirit III",
      "Scroll of Spirit IV",
      "Scroll of Stamina",
      "Scroll of Stamina II",
      "Scroll of Stamina III",
      "Scroll of Stamina IV",
      "Scroll of Strength",
      "Scroll of Strength II",
      "Scroll of Strength III",
      "Scroll of Strength IV",
    }),
  }},
  { key = "enchanter", name = "Default enchanting", children = {
    Group("Dust", {
      "Strange Dust",
      "Soul Dust",
      "Vision Dust",
      "Dream Dust",
      "Illusion Dust",
    }),
    Group("Essences", {
      "Lesser Magic Essence",
      "Greater Magic Essence",
      "Lesser Astral Essence",
      "Greater Astral Essence",
      "Lesser Mystic Essence",
      "Greater Mystic Essence",
      "Lesser Nether Essence",
      "Greater Nether Essence",
      "Lesser Eternal Essence",
      "Greater Eternal Essence",
    }),
    Group("Shards and crystals", {
      "Small Glimmering Shard",
      "Large Glimmering Shard",
      "Small Glowing Shard",
      "Large Glowing Shard",
      "Small Radiant Shard",
      "Large Radiant Shard",
      "Small Brilliant Shard",
      "Large Brilliant Shard",
      "Nexus Crystal",
    }),
    Group("Rods", {
      "Runed Copper Rod",
      "Runed Silver Rod",
      "Runed Golden Rod",
      "Runed Truesilver Rod",
    }),
  }},
}

local function SetBranchChecked(node, on)
  node.checked = on and true or false
  local kids = node.children
  if not kids then return end
  local i
  for i = 1, #kids do
    SetBranchChecked(kids[i], on)
  end
end

local function BubbleChecked(node)
  local kids = node.children
  if not kids then
    return node.checked and true or false
  end
  local all = true
  local i
  for i = 1, #kids do
    if not BubbleChecked(kids[i]) then all = false end
  end
  node.checked = all and true or false
  return node.checked
end

local function ToggleAt(roots, node, on)
  SetBranchChecked(node, on)
  local i
  for i = 1, #roots do
    BubbleChecked(roots[i])
  end
end

local function AppendChecked(node, out, seen)
  local kids = node.children
  if kids then
    local i
    for i = 1, #kids do
      AppendChecked(kids[i], out, seen)
    end
    return
  end
  if node.checked and node.name and not seen[node.name] then
    seen[node.name] = true
    out[#out + 1] = node.name
  end
end

local function CheckedText(roots)
  local out = {}
  local seen = {}
  local i
  for i = 1, #roots do
    AppendChecked(roots[i], out, seen)
  end
  return table.concat(out, "\n")
end

local function CollectItems(node, out)
  local kids = node.children
  if not kids then
    if node.name then out[#out + 1] = node.name end
    return
  end
  local i
  for i = 1, #kids do
    CollectItems(kids[i], out)
  end
end

local function StarterText(key)
  local i
  for i = 1, #CATALOG do
    if CATALOG[i].key == key then
      local names = {}
      CollectItems(CATALOG[i], names)
      return table.concat(names, "\n")
    end
  end
  return ""
end

local function CloneTree(nodes)
  local out = {}
  local i
  for i = 1, #nodes do
    local src = nodes[i]
    local copy = { name = src.name, key = src.key, checked = false, open = false }
    if src.children then
      copy.children = CloneTree(src.children)
    end
    out[i] = copy
  end
  return out
end

local COOKED_WORDS = {
  "roasted", "smoked", "cooked", "grilled", "baked", "fried", "charred",
  "boiled", "steamed", "stew", "soup", "kabob", "kebab", "chowder", "gumbo",
  "chili", "delight", "surprise", "omelet", "omelette", "cake", "biscuit",
  "bread", "juice", "steak", "fillet", "filet", "poached", "chops", "bisque",
  "crispy", "scorcho", "skewer", "jerky", "sausage", "curry", "broth",
  "basted", "pie",
}

local CHEF_WORDS = {
  "meat", "flesh", "flank", "ribs", "fish", "snapper", "salmon", "grouper", "squid",
  "lobster", "blackmouth", "albacore", "nightfin", "redgill", "mightfish",
  "mackerel", "yellowtail", "trout", "sagefish", "sunscale", "whitescale",
  "rockscale", "firefin", "eel",
}

local frame
local ui = {}
local db
local booted = false
local boxesFilled = false
local wantShow = false
local uiLock = false
local mailFlag = false
local MailboxOpen
local inflight
local confirmOpen = false
local sending = false
local lastSent
local statusUntil = 0
local held = {}
local subclassEightLabel
local acc = 0
local kitArm = false

local Refresh
local Status

local function IsSecret(value)
  if not issecretvalue then return false end
  return issecretvalue(value) and true or false
end

local function Plain(value)
  if IsSecret(value) then return nil end
  return value
end

local function Trim(text)
  if type(text) ~= "string" then return "" end
  text = string.gsub(text, "^%s+", "")
  text = string.gsub(text, "%s+$", "")
  return text
end

local function Lower(text)
  text = Plain(text)
  if type(text) ~= "string" then return "" end
  return string.lower(text)
end

local function NormLabel(text)
  text = Lower(text)
  text = string.gsub(text, "%s*%b()", "")
  text = string.gsub(text, "^%s+", "")
  text = string.gsub(text, "%s+$", "")
  return text
end

local function HasWord(hay, word)
  if hay == "" or word == "" then return false end
  return string.find(hay, "%f[%a]" .. word .. "%f[%A]") ~= nil
end

local function NameFromLink(link)
  link = Plain(link)
  if type(link) ~= "string" then return "" end
  local name = string.match(link, "%[(.-)%]")
  if type(name) ~= "string" then return "" end
  return name
end

local function NormalizeKitList(kit)
  if type(kit) ~= "table" then return {} end
  local clean = {}
  local i
  for i = 1, #kit do
    local row = kit[i]
    local id, name
    if type(row) == "number" then
      id = row
      name = ""
    elseif type(row) == "string" then
      name = Trim(row)
    elseif type(row) == "table" then
      id = tonumber(row.id)
      if type(row.name) == "string" then name = Trim(row.name) else name = "" end
    end
    if id and id < 1 then id = nil end
    if id or (name and name ~= "") then
      if not name or name == "" then name = "Item " .. tostring(id) end
      clean[#clean + 1] = { id = id, name = name }
    end
  end
  return clean
end

local function EnsureDB()
  if type(SupplyMailDB) ~= "table" then
    SupplyMailDB = {}
  end
  db = SupplyMailDB
  if type(db.names) ~= "table" then db.names = {} end
  if type(db.extras) ~= "table" then db.extras = {} end
  if type(db.lists) ~= "table" then db.lists = {} end
  local i
  for i = 1, #ROLES do
    local key = ROLES[i].key
    if type(db.names[key]) ~= "string" then db.names[key] = "" end
    if type(db.extras[key]) ~= "string" then db.extras[key] = "" end
    if type(db.lists[key]) ~= "string" then
      local migrated = ""
      if type(db.extras[key]) == "string" then
        migrated = string.gsub(db.extras[key], ",", "\n")
      end
      if Trim(migrated) ~= "" then
        db.lists[key] = migrated
      else
        db.lists[key] = StarterText(key)
      end
    end
  end
  if db.enchanterGear ~= true then
    local current = db.lists.enchanter
    if type(current) == "string" and current == StarterText("enchanter") then
      db.lists.enchanter = ""
    end
    db.enchanterGear = true
  end
  if db.mode ~= "custom" and db.mode ~= "profession" then db.mode = "custom" end
  if type(db.profNames) ~= "table" then db.profNames = {} end
  for i = 1, #PROFESSIONS do
    local pkey = PROFESSIONS[i].key
    if type(db.profNames[pkey]) ~= "string" then db.profNames[pkey] = "" end
  end
  db.kit = NormalizeKitList(db.kit)
end

local function CurrentMode()
  if db and db.mode == "profession" then return "profession" end
  return "custom"
end

local function ActiveRoles()
  if CurrentMode() == "profession" then return PROFESSIONS end
  return ROLES
end

local function RecipientName(key)
  if CurrentMode() == "profession" then
    if type(db.profNames) ~= "table" then return "" end
    return Trim(db.profNames[key] or "")
  end
  return Trim((db.names and db.names[key]) or "")
end

local function PlayerName()
  if not UnitName then return "" end
  local ok, name = pcall(UnitName, "player")
  if not ok or type(name) ~= "string" then return "" end
  return name
end

-- DataStore keys are account.realm.name. The realm can be blank (Default..Name)
-- and the name can contain spaces. The name is everything after the second dot.
local function CharacterName(token)
  if type(token) ~= "string" then return "" end
  token = Trim(token)
  if token == "" then return "" end
  local rest = string.match(token, "^[^.]*%.[^.]*%.(.+)$")
  if rest and Trim(rest) ~= "" then token = Trim(rest) end
  local short = string.match(token, "^([^%-]+)")
  if short and Trim(short) ~= "" then token = Trim(short) end
  return token
end

local function IsSelf(name)
  local typed = string.lower(CharacterName(name))
  if typed == "" then return false end
  local mine = {}
  if type(DataStore) == "table" then
    if type(DataStore.ThisChar) == "string" then mine[#mine + 1] = DataStore.ThisChar end
    if type(DataStore.ThisCharKey) == "string" then mine[#mine + 1] = DataStore.ThisCharKey end
  end
  mine[#mine + 1] = PlayerName()
  local i
  for i = 1, #mine do
    local me = string.lower(CharacterName(mine[i]))
    if me ~= "" and me == typed then return true end
  end
  return false
end

local function TradegoodsEight()
  if subclassEightLabel ~= nil then return subclassEightLabel end
  subclassEightLabel = ""
  if C_Item and C_Item.GetItemSubClassInfo then
    local ok, name = pcall(C_Item.GetItemSubClassInfo, CLASS_TRADE, 8)
    if ok then
      subclassEightLabel = NormLabel(name)
    end
  end
  return subclassEightLabel
end

local function IsCookedName(name)
  local i
  for i = 1, #COOKED_WORDS do
    if HasWord(name, COOKED_WORDS[i]) then return true end
  end
  return false
end

local function IsChefMaterialName(name)
  if string.sub(name, 1, 4) == "raw " then return true end
  local i
  for i = 1, #CHEF_WORDS do
    if HasWord(name, CHEF_WORDS[i]) then return true end
  end
  if string.find(name, "spider leg", 1, true) then return true end
  if string.find(name, "bat wing", 1, true) then return true end
  if string.find(name, "buzzard wing", 1, true) then return true end
  if string.find(name, "loch frenzy", 1, true) then return true end
  if string.find(name, "deviate fish", 1, true) then return true end
  return false
end

local function IsGear(item)
  if item.classID == CLASS_WEAPON or item.classID == CLASS_ARMOR then
    return true
  end
  local loc = item.equipLoc or ""
  if loc == "" or loc == "invtype_non_equip" or loc == "invtype_ammo" or loc == "invtype_quiver" or loc == "invtype_bag" then
    return false
  end
  if string.sub(loc, 1, 8) == "invtype_" then
    return true
  end
  return false
end

local function IsRecipeName(name)
  if string.find(name, "formula:", 1, true) then return true end
  if string.find(name, "pattern:", 1, true) then return true end
  if string.find(name, "schematic:", 1, true) then return true end
  if string.find(name, "plans:", 1, true) then return true end
  if string.find(name, "recipe:", 1, true) then return true end
  if string.find(name, "manual:", 1, true) then return true end
  return false
end

local function IsFoodItem(item)
  if item.classID ~= CLASS_CONSUMABLE then return false end
  if item.subID == 5 then return true end
  if item.subLabel == "food & drink" or item.subLabel == "food and drink" then
    return true
  end
  return false
end

local function IsChef(item)
  local name = item.lname
  local label = item.subLabel
  if item.classID == CLASS_TRADE and label == "meat" then
    return true
  end
  if item.classID == CLASS_TRADE and item.subID == 8 and TradegoodsEight() == "meat" then
    return true
  end
  local cooking = item.classID == CLASS_TRADE and (label == "cooking" or (item.subID == 8 and TradegoodsEight() == "cooking"))
  if cooking then
    if IsCookedName(name) then return false end
    return IsChefMaterialName(name)
  end
  if IsFoodItem(item) then
    if IsCookedName(name) then return false end
    if string.sub(name, 1, 4) == "raw " then return true end
    if HasWord(name, "meat") or HasWord(name, "flesh") or HasWord(name, "flank") then
      return true
    end
    return false
  end
  if item.classID == CLASS_TRADE and item.subID == 8 then
    if IsCookedName(name) then return false end
    return IsChefMaterialName(name)
  end
  return false
end

local function IsMetal(item)
  if item.classID ~= CLASS_TRADE then return false end
  local metal = item.subID == 7 or string.find(item.subLabel, "metal", 1, true) ~= nil
  if not metal then return false end
  local name = item.lname
  if HasWord(name, "stone") or HasWord(name, "gem") or HasWord(name, "powder") then
    return false
  end
  if string.find(name, "grinding", 1, true) or string.find(name, "sharpening", 1, true) or string.find(name, "weightstone", 1, true) then
    return false
  end
  if HasWord(name, "ore") or HasWord(name, "bar") or HasWord(name, "ingot") then
    return true
  end
  if string.find(name, "smelted", 1, true) then return true end
  return false
end

local function IsTailor(item)
  if item.classID ~= CLASS_TRADE then return false end
  if item.subID == 5 or item.subID == 6 then return true end
  if item.subLabel == "cloth" or item.subLabel == "leather" then return true end
  local name = item.lname
  if HasWord(name, "cloth") or HasWord(name, "leather") or HasWord(name, "hide") or HasWord(name, "pelt") then
    return true
  end
  if string.find(name, "bolt of", 1, true) then return true end
  return false
end

local function IsSage(item)
  local name = item.lname
  if string.find(name, "enchant", 1, true) or string.find(name, "vellum", 1, true) then
    return false
  end
  if item.classID == CLASS_CONSUMABLE and (item.subID == 4 or item.subLabel == "scroll") then
    return true
  end
  if item.subLabel == "scroll" and item.classID ~= CLASS_RECIPE then
    return true
  end
  if HasWord(name, "scroll") and (item.classID == CLASS_CONSUMABLE or item.classID == CLASS_MISC or item.classID == CLASS_ENHANCE) then
    return true
  end
  return false
end

local function IsDisenchantable(item)
  local quality = tonumber(item.quality)
  if not quality or quality < 2 or quality > 4 then return false end
  if item.classID ~= CLASS_WEAPON and item.classID ~= CLASS_ARMOR then return false end
  local loc = item.equipLoc or ""
  if loc == "invtype_body" or loc == "invtype_tabard" or loc == "invtype_bag" or loc == "invtype_ammo" or loc == "invtype_quiver" or loc == "invtype_non_equip" then
    return false
  end
  return true
end

local function IsEnchanter(item)
  return IsDisenchantable(item)
end

local function ParseExtra(text)
  local ids = {}
  local names = {}
  if type(text) ~= "string" then
    return { ids = ids, names = names }
  end
  local token
  for token in string.gmatch(text, "[^,;\n]+") do
    token = Trim(token)
    if token ~= "" then
      if string.match(token, "^%d+$") then
        local id = tonumber(token)
        if id and id > 0 then ids[id] = true end
      else
        names[#names + 1] = string.lower(token)
      end
    end
  end
  return { ids = ids, names = names }
end

local function ExtraHit(item, extra)
  if item.itemID and extra.ids[item.itemID] then return true end
  if item.lname == "" then return false end
  local i
  for i = 1, #extra.names do
    local want = extra.names[i]
    if want ~= "" and (item.lname == want or (string.len(want) >= 3 and string.find(item.lname, want, 1, true))) then
      return true
    end
  end
  return false
end

local function MatchExtra(item, extras)
  if not extras then return nil end
  local i
  for i = 1, #ROLES do
    local extra = extras[ROLES[i].key]
    if extra and ExtraHit(item, extra) then
      return ROLES[i].key
    end
  end
  return nil
end

local function Classify(item, extras)
  local extraRole = MatchExtra(item, extras)
  if extraRole then return extraRole end
  if item.quest then return nil end
  if IsDisenchantable(item) then return "enchanter" end
  if IsGear(item) then return nil end
  if item.classID == CLASS_RECIPE or IsRecipeName(item.lname) then return nil end
  if item.classID == CLASS_QUEST or item.classID == CLASS_CONTAINER then return nil end
  if string.find(item.lname, "conjured", 1, true) then return nil end
  if IsEnchanter(item) then return "enchanter" end
  if IsSage(item) then return "sage" end
  if IsTailor(item) then return "tailor" end
  if IsMetal(item) then return "metal" end
  if IsChef(item) then return "chef" end
  return nil
end

local function BuildExtras()
  local extras = {}
  local i
  for i = 1, #ROLES do
    local key = ROLES[i].key
    extras[key] = ParseExtra(db.lists[key])
  end
  return extras
end

local function SlotHeld(bag, slot, itemID)
  local row = held[bag .. ":" .. slot]
  if not row then return false end
  if GetTime and GetTime() > row.untilAt then
    held[bag .. ":" .. slot] = nil
    return false
  end
  if itemID and row.itemID and itemID ~= row.itemID then
    return false
  end
  return true
end

local function HoldSlots(slots)
  local untilAt = 6
  if GetTime then untilAt = GetTime() + 6 end
  local i
  for i = 1, #slots do
    local slot = slots[i]
    held[slot.bag .. ":" .. slot.slot] = { itemID = slot.itemID, untilAt = untilAt }
  end
end

local function ClearHeld()
  held = {}
end

local function EachBagSlot(fn)
  if not C_Container or not C_Container.GetContainerNumSlots then return end
  local bag
  for bag = 0, 5 do
    local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
    n = ok and tonumber(Plain(n)) or 0
    if n and n > 0 then
      local slot
      for slot = 1, n do
        fn(bag, slot)
      end
    end
  end
end

local function LinkQuality(link)
  if type(link) ~= "string" then return nil end
  local color = string.match(link, "|c(%x%x%x%x%x%x%x%x)")
  if not color then return nil end
  color = string.lower(color)
  if color == "ff9d9d9d" then return 0 end
  if color == "ffffffff" then return 1 end
  if color == "ff1eff00" then return 2 end
  if color == "ff0070dd" then return 3 end
  if color == "ffa335ee" then return 4 end
  return nil
end

local function ItemQuality(itemID, info)
  local quality = info and tonumber(Plain(info.quality))
  if quality then return quality end
  if itemID and C_Item and C_Item.GetItemQualityByID then
    local ok, value = pcall(C_Item.GetItemQualityByID, itemID)
    if ok then
      value = tonumber(Plain(value))
      if value then return value end
    end
  end
  if itemID and GetItemInfo then
    local ok, _, _, value = pcall(GetItemInfo, itemID)
    if ok then
      value = tonumber(Plain(value))
      if value then return value end
    end
  end
  local link = info and Plain(info.hyperlink)
  return LinkQuality(link)
end

local function ReadSlot(bag, slot)
  local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
  if not ok or type(info) ~= "table" then return nil end
  -- Missing or true means do not mail. Only a real false is tradeable.
  if Plain(info.isBound) ~= false then return nil end
  if Plain(info.isLocked) == true then return nil end

  local itemID = tonumber(Plain(info.itemID))
  if not itemID and info.hyperlink then
    local link = Plain(info.hyperlink)
    if type(link) == "string" then
      itemID = tonumber(string.match(link, "item:(%d+)"))
    end
  end

  local name = Plain(info.itemName)
  if type(name) ~= "string" then name = "" end
  if name == "" then name = NameFromLink(info.hyperlink) end

  local classID, subID
  local subLabel, equipLoc = "", ""
  if itemID and C_Item and C_Item.GetItemInfoInstant then
    local iok, _, _, itemSubType, itemEquipLoc, _, cID, sID = pcall(C_Item.GetItemInfoInstant, itemID)
    if iok then
      classID = tonumber(Plain(cID))
      subID = tonumber(Plain(sID))
      subLabel = NormLabel(itemSubType)
      equipLoc = Lower(itemEquipLoc)
    end
  end
  if name == "" and itemID and C_Item and C_Item.GetItemNameByID then
    local nok, fetched = pcall(C_Item.GetItemNameByID, itemID)
    if nok then
      fetched = Plain(fetched)
      if type(fetched) == "string" then name = fetched end
    end
  end
  if name == "" and not classID then return nil end
  if name == "" then name = "Item " .. tostring(itemID) end

  local count = tonumber(Plain(info.stackCount)) or 1
  if count < 1 then count = 1 end

  local quest = false
  if C_Container.GetContainerItemQuestInfo then
    local qok, questInfo = pcall(C_Container.GetContainerItemQuestInfo, bag, slot)
    if qok and type(questInfo) == "table" and Plain(questInfo.isQuestItem) == true then
      quest = true
    end
  end

  local lname = Lower(name)
  if string.find(lname, "conjured", 1, true) then return nil end

  return {
    bag = bag,
    slot = slot,
    itemID = itemID,
    name = name,
    lname = lname,
    count = count,
    classID = classID,
    subID = subID,
    subLabel = subLabel,
    equipLoc = equipLoc,
    quality = ItemQuality(itemID, info),
    quest = quest,
  }
end

local function FindKit(kit, id, name)
  local lname = string.lower(name or "")
  local i
  for i = 1, #kit do
    local row = kit[i]
    if type(row) == "table" then
      if id and row.id == id then return i end
      if lname ~= "" and type(row.name) == "string" and string.lower(row.name) == lname then
        return i
      end
    end
  end
end

local function AddToKit(kit, id, name)
  name = Trim(name or "")
  id = tonumber(id)
  if id and id < 1 then id = nil end
  if not id and name == "" then return "empty" end
  local index = FindKit(kit, id, name)
  if index then
    local row = kit[index]
    local changed = false
    if id and not row.id then
      row.id = id
      changed = true
    end
    if name ~= "" and (type(row.name) ~= "string" or row.name == "" or string.match(row.name, "^Item %d+$")) then
      row.name = name
      changed = true
    end
    if changed then return "updated" end
    return "already"
  end
  kit[#kit + 1] = { id = id, name = name }
  return "added"
end

local function KitIndex(kit)
  local ids = {}
  local names = {}
  if type(kit) ~= "table" then return ids, names end
  local i
  for i = 1, #kit do
    local row = kit[i]
    if type(row) == "table" then
      if type(row.id) == "number" and row.id > 0 then ids[row.id] = true end
      if type(row.name) == "string" and row.name ~= "" then
        names[string.lower(row.name)] = true
      end
    end
  end
  return ids, names
end

-- A kit entry is one exact item. An id matches that item. A name matches
-- the whole item name, not a fragment, so "fish" does not reserve every fish.
local function IsKitItem(item, ids, names)
  if item.itemID and ids[item.itemID] then return true end
  if item.lname ~= "" and names[item.lname] then return true end
  return false
end

local function ProfessionFor(item)
  if item.quest then return nil end
  if item.classID == CLASS_RECIPE or IsRecipeName(item.lname) then return nil end
  if item.classID == CLASS_QUEST or item.classID == CLASS_CONTAINER then return nil end
  if string.find(item.lname, "conjured", 1, true) then return nil end
  if IsDisenchantable(item) then return "enchanting" end
  local name = item.lname
  local trade = item.classID == CLASS_TRADE
  if trade and (item.subID == 9 or item.subLabel == "herb") then return "herbalism" end
  if trade and (item.subID == 7 or string.find(item.subLabel, "metal", 1, true) ~= nil) then
    if HasWord(name, "bar") or HasWord(name, "ingot") or string.find(name, "smelted", 1, true) or string.find(name, "flux", 1, true) or string.find(name, "grinding", 1, true) or string.find(name, "sharpening", 1, true) or string.find(name, "weightstone", 1, true) then
      return "blacksmithing"
    end
    return "mining"
  end
  if trade and (item.subID == 6 or item.subLabel == "leather") then
    if string.find(name, "cured", 1, true) then return "leatherworking" end
    if string.find(name, "armor kit", 1, true) then return nil end
    return "skinning"
  end
  if trade and (item.subID == 12 or item.subLabel == "enchanting" or string.find(name, "vellum", 1, true)) then
    return "enchanting"
  end
  if trade and (item.subID == 1 or item.subID == 2 or item.subID == 3 or item.subLabel == "parts" or item.subLabel == "explosives" or item.subLabel == "devices") then
    return "engineering"
  end
  if string.find(name, "spice", 1, true) or IsChef(item) then return "cooking" end
  if trade and (item.subID == 5 or item.subLabel == "cloth") then
    if string.find(name, "bolt", 1, true) then return "tailoring" end
    if string.find(name, "cloth", 1, true) then return "firstaid" end
  end
  if trade and (item.subID == 10 or string.find(item.subLabel, "elemental", 1, true) or string.find(name, "vial", 1, true) or string.find(name, "oil", 1, true)) then
    return "alchemy"
  end
  return nil
end

local function RoleFor(item, extras, kitIds, kitNames)
  if IsKitItem(item, kitIds, kitNames) then return nil end
  if CurrentMode() == "profession" then return ProfessionFor(item) end
  return Classify(item, extras)
end

local paintExtras
local paintIds
local paintNames
local paintAt = 0

local function PaintContext()
  if not booted then return nil end
  local now = GetTime and GetTime() or 0
  if paintExtras and now - paintAt < 0.2 then
    return paintExtras, paintIds, paintNames
  end
  EnsureDB()
  paintExtras = BuildExtras()
  paintIds, paintNames = KitIndex(db.kit)
  paintAt = now
  return paintExtras, paintIds, paintNames
end

local function ButtonBagSlot(button)
  if type(button) ~= "table" then return nil end
  local bag, slot
  if button.GetBagID then
    local ok, value = pcall(button.GetBagID, button)
    if ok then bag = tonumber(Plain(value)) end
  end
  if button.GetID then
    local ok, value = pcall(button.GetID, button)
    if ok then slot = tonumber(Plain(value)) end
  end
  if not bag and button.GetParent then
    local ok, parent = pcall(button.GetParent, button)
    if ok and type(parent) == "table" and parent.GetID then
      local pok, value = pcall(parent.GetID, parent)
      if pok then bag = tonumber(Plain(value)) end
    end
  end
  if not bag or not slot then return nil end
  if bag < 0 or slot < 1 then return nil end
  return bag, slot
end

local function HideEdges(button)
  local edges = button.supplyMailEdge
  if not edges then return end
  local i
  for i = 1, #edges do
    if edges[i].Hide then edges[i]:Hide() end
  end
end

local function EnsureEdges(button)
  if button.supplyMailEdge then return button.supplyMailEdge end
  if not button.CreateTexture then return nil end
  local function edge()
    local tex = button:CreateTexture(nil, "OVERLAY", nil, 7)
    if not tex then return nil end
    if tex.SetColorTexture then
      tex:SetColorTexture(1, 1, 1, 0.95)
    elseif tex.SetTexture then
      tex:SetTexture("Interface\\Buttons\\WHITE8X8")
    end
    return tex
  end
  local top = edge()
  local bottom = edge()
  local left = edge()
  local right = edge()
  if not top or not bottom or not left or not right then return nil end
  top:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", button, "TOPRIGHT", 0, 0)
  top:SetHeight(3)
  bottom:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
  bottom:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
  bottom:SetHeight(3)
  left:SetPoint("TOPLEFT", button, "TOPLEFT", 0, -3)
  left:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 3)
  left:SetWidth(3)
  right:SetPoint("TOPRIGHT", button, "TOPRIGHT", 0, -3)
  right:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 3)
  right:SetWidth(3)
  button.supplyMailEdge = { top, bottom, left, right }
  return button.supplyMailEdge
end

local function ApplyBagColor(button, color)
  if not color then
    HideEdges(button)
    return
  end
  local edges = EnsureEdges(button)
  if not edges then return end
  local i
  for i = 1, #edges do
    local tex = edges[i]
    if tex.SetVertexColor then tex:SetVertexColor(color[1], color[2], color[3]) end
    if tex.Show then tex:Show() end
  end
end

local function PaintButton(button, extras, kitIds, kitNames)
  if type(button) ~= "table" then return end
  if not MailboxOpen() then
    HideEdges(button)
    return
  end
  if not extras then
    extras, kitIds, kitNames = PaintContext()
  end
  if not extras then return end
  local bag, slot = ButtonBagSlot(button)
  if not bag then
    HideEdges(button)
    return
  end
  local item = ReadSlot(bag, slot)
  local role = item and RoleFor(item, extras, kitIds, kitNames) or nil
  ApplyBagColor(button, role and ROLE_COLOR[role] or nil)
end

local function EachBagButton(fn)
  local n, b
  for n = 1, 13 do
    for b = 1, 36 do
      local button = _G["ContainerFrame" .. n .. "Item" .. b]
      if button then fn(button) end
    end
    local frame = _G["ContainerFrame" .. n]
    if type(frame) == "table" and type(frame.Items) == "table" then
      local i
      for i = 1, #frame.Items do
        if frame.Items[i] then fn(frame.Items[i]) end
      end
    end
  end
  local combined = ContainerFrameCombinedBags
  if type(combined) == "table" and type(combined.Items) == "table" then
    local i
    for i = 1, #combined.Items do
      if combined.Items[i] then fn(combined.Items[i]) end
    end
  end
  if type(combined) == "table" and type(combined.EnumerateValidItems) == "function" then
    local ok, iter, state, control = pcall(combined.EnumerateValidItems, combined)
    if ok and type(iter) == "function" then
      local guard = 0
      while guard < 240 do
        guard = guard + 1
        local nok, idx, button = pcall(iter, state, control)
        if not nok or idx == nil then break end
        control = idx
        if type(button) == "table" then fn(button) end
      end
    end
  end
end

local function ClearBagColors()
  EachBagButton(function(button)
    if type(button) == "table" then HideEdges(button) end
  end)
end

local function PaintBags()
  if not MailboxOpen() then
    ClearBagColors()
    return
  end
  local extras, kitIds, kitNames = PaintContext()
  if not extras then return end
  EachBagButton(function(button)
    pcall(PaintButton, button, extras, kitIds, kitNames)
  end)
end

local function HookBagPaint()
  if type(hooksecurefunc) ~= "function" then return end
  if type(ContainerFrame_Update) == "function" then
    pcall(hooksecurefunc, "ContainerFrame_Update", function()
      PaintBags()
    end)
  end
  if type(ContainerFrameItemButtonMixin) == "table" and type(ContainerFrameItemButtonMixin.Update) == "function" then
    pcall(hooksecurefunc, ContainerFrameItemButtonMixin, "Update", function(button)
      PaintButton(button)
    end)
  end
end

local function Aggregate(slots)
  local order = {}
  local map = {}
  local i
  for i = 1, #slots do
    local slot = slots[i]
    local key = slot.itemID or slot.name
    local row = map[key]
    if not row then
      row = { name = slot.name, count = 0, itemID = slot.itemID }
      map[key] = row
      order[#order + 1] = row
    end
    row.count = row.count + slot.count
  end
  return order
end

local function Scan()
  EnsureDB()
  local extras = BuildExtras()
  local kitIds, kitNames = KitIndex(db.kit)
  local grouped = {}
  local stats = {}
  local i
  local roles = ActiveRoles()
  for i = 1, #roles do
    local key = roles[i].key
    stats[key] = { items = 0, stacks = 0, name = RecipientName(key) }
  end

  EachBagSlot(function(bag, slot)
    local item = ReadSlot(bag, slot)
    if not item then return end
    if SlotHeld(bag, slot, item.itemID) then return end
    local role = RoleFor(item, extras, kitIds, kitNames)
    if not role then return end
    local stat = stats[role]
    if not stat then return end
    stat.items = stat.items + item.count
    stat.stacks = stat.stacks + 1
    local bucket = grouped[role]
    if not bucket then
      bucket = { slots = {} }
      grouped[role] = bucket
    end
    bucket.slots[#bucket.slots + 1] = {
      bag = bag,
      slot = slot,
      count = item.count,
      name = item.name,
      itemID = item.itemID,
    }
  end)

  local packages = {}
  for i = 1, #roles do
    local role = roles[i]
    local bucket = grouped[role.key]
    local recipient = stats[role.key].name
    if bucket and #bucket.slots > 0 then
      table.sort(bucket.slots, function(a, b)
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
      end)
      local itemTotal = 0
      local s
      for s = 1, #bucket.slots do
        itemTotal = itemTotal + bucket.slots[s].count
      end
      packages[#packages + 1] = {
        key = role.key,
        label = role.label,
        recipient = recipient,
        slots = bucket.slots,
        items = Aggregate(bucket.slots),
        stackTotal = #bucket.slots,
        itemTotal = itemTotal,
      }
    end
  end
  local others = {}
  local mine = {}
  for i = 1, #packages do
    if IsSelf(packages[i].recipient) then
      mine[#mine + 1] = packages[i]
    else
      others[#others + 1] = packages[i]
    end
  end
  for i = 1, #mine do
    others[#others + 1] = mine[i]
  end
  return others, stats
end

local function Summary(stats)
  local parts = {}
  local roles = ActiveRoles()
  local i
  for i = 1, #roles do
    local role = roles[i]
    local stat = stats[role.key]
    if stat.name == "" then
      if stat.items > 0 then
        parts[#parts + 1] = role.label .. " " .. tostring(stat.items) .. " (no name)"
      else
        parts[#parts + 1] = role.label .. " skip"
      end
    elseif IsSelf(stat.name) then
      parts[#parts + 1] = role.label .. " is you"
    else
      parts[#parts + 1] = role.label .. " " .. tostring(stat.items)
    end
  end
  return "Still to send: " .. table.concat(parts, ", ")
end

local function ItemLine(items)
  local parts = {}
  local i
  for i = 1, #items do
    parts[#parts + 1] = items[i].name .. " x" .. tostring(items[i].count)
  end
  return table.concat(parts, ", ")
end

local function MaxAttachments()
  local n = ATTACHMENTS_MAX_SEND
  if type(n) ~= "number" then n = 12 end
  n = math.floor(n)
  if n < 1 then n = 1 end
  return n
end

local function MailInteractionType()
  if Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.MailInfo then
    return Enum.PlayerInteractionType.MailInfo
  end
  return 17
end

function MailboxOpen()
  if C_PlayerInteractionManager and C_PlayerInteractionManager.IsInteractingWithNpcOfType then
    local ok, on = pcall(C_PlayerInteractionManager.IsInteractingWithNpcOfType, MailInteractionType())
    if ok and Plain(on) == true then return true end
    if ok and Plain(on) == false then return false end
  end
  if MailFrame and MailFrame.IsShown and MailFrame:IsShown() then
    return true
  end
  return mailFlag
end

local function MailBusy()
  if not C_Mail or not C_Mail.IsCommandPending then return false end
  local ok, pending = pcall(C_Mail.IsCommandPending)
  if not ok then return false end
  return Plain(pending) == true
end

local function Truthy(value)
  if IsSecret(value) then return nil end
  if value == true or value == 1 then return true end
  if value == false or value == nil or value == 0 then return false end
  return value and true or false
end

local function CursorHolding()
  if GetCursorInfo then
    local ok, kind = pcall(GetCursorInfo)
    if ok and not IsSecret(kind) then
      if kind == "item" then return true end
      if kind == nil or kind == "clear" then return false end
    end
  end
  if not CursorHasItem then return false end
  local ok, has = pcall(CursorHasItem)
  if not ok then return false end
  return Truthy(has) == true
end

local function FreeBagSlots()
  if C_Container and C_Container.CalculateTotalNumberOfFreeBagSlots then
    local ok, n = pcall(C_Container.CalculateTotalNumberOfFreeBagSlots)
    if ok then
      n = tonumber(Plain(n))
      if n then return n end
    end
  end
  local free = 0
  if not C_Container or not C_Container.GetContainerNumFreeSlots then return 0 end
  local bag
  for bag = 0, 5 do
    local ok, n = pcall(C_Container.GetContainerNumFreeSlots, bag)
    if ok then
      n = tonumber(Plain(n))
      if n and n > 0 then free = free + n end
    end
  end
  return free
end

local function PutCursorInFreeSlot()
  if not CursorHolding() then return true end
  if not C_Container or not C_Container.GetContainerFreeSlots or not C_Container.PickupContainerItem then
    return false
  end
  local bag
  for bag = 0, 5 do
    local ok, free = pcall(C_Container.GetContainerFreeSlots, bag)
    if ok and type(free) == "table" then
      local i
      for i = 1, #free do
        local slot = free[i]
        if type(slot) == "number" then
          pcall(C_Container.PickupContainerItem, bag, slot)
          if not CursorHolding() then return true end
        end
      end
    end
  end
  return not CursorHolding()
end

-- A bag stack is one attachment. SplitContainerItem is never called.
-- If the client picked up only part of a stack, put that part back.
-- The same slot is tried first. One empty bag slot is the fallback.
-- ClearCursor and DeleteCursorItem are never called.
local function ReturnCursor(bag, slot)
  if not CursorHolding() then return true end
  if bag and slot and C_Container and C_Container.PickupContainerItem then
    pcall(C_Container.PickupContainerItem, bag, slot)
    if not CursorHolding() then return true end
  end
  if FreeBagSlots() < 1 then
    return false
  end
  return PutCursorInFreeSlot()
end

local function SlotCount(bag, slot)
  if not C_Container or not C_Container.GetContainerItemInfo then return 0 end
  local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
  if not ok or type(info) ~= "table" then return 0 end
  local id = tonumber(Plain(info.itemID))
  local count = tonumber(Plain(info.stackCount)) or 0
  if not id or count < 1 then return 0 end
  return count
end

local function SlotItemID(bag, slot)
  if not C_Container or not C_Container.GetContainerItemInfo then return nil end
  local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
  if not ok or type(info) ~= "table" then return nil end
  return tonumber(Plain(info.itemID))
end

local function FindLiveStack(itemID, name)
  local found
  EachBagSlot(function(bag, slot)
    if found then return end
    local id = SlotItemID(bag, slot)
    if itemID and id == itemID then
      found = { bag = bag, slot = slot }
      return
    end
    if not itemID and name and id then
      local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
      local itemName = ok and type(info) == "table" and Plain(info.itemName) or nil
      if type(itemName) == "string" and itemName == name then
        found = { bag = bag, slot = slot }
      end
    end
  end)
  return found
end

local function Trace(line)
  if type(SupplyMailTrace) ~= "table" then SupplyMailTrace = {} end
  SupplyMailTrace[#SupplyMailTrace + 1] = line
  if #SupplyMailTrace > 60 then table.remove(SupplyMailTrace, 1) end
end

local function DebugReport()
  local lines = {}
  lines[#lines + 1] = "SupplyMail 1.10.14 alt names"
  if type(BuildAltDebug) == "function" then
    lines[#lines + 1] = BuildAltDebug()
  else
    lines[#lines + 1] = "alt lookup has not run"
  end
  return table.concat(lines, "\n")
end

local function ShowDebug()
  local text = DebugReport()
  if type(CopyToClipboard) == "function" then
    pcall(CopyToClipboard, text)
  end
  if ui.debugBox then
    ui.debugBox:SetText(text)
    if ui.debugPanel then ui.debugPanel:Show() end
    ui.debugBox:Show()
    ui.debugBox:SetFocus()
    ui.debugBox:HighlightText()
  end
  if print then print("|cffd7b56dSupplyMail|r debug ready. Ctrl+C, then paste it back.") end
  Status("Debug text is selected. Press Ctrl+C and paste it back.", true)
end

local function Blocked(err)
  if type(err) ~= "string" then return false end
  local low = string.lower(err)
  if string.find(low, "blizzard", 1, true) then return true end
  if string.find(low, "protected", 1, true) then return true end
  if string.find(low, "forbidden", 1, true) then return true end
  if string.find(low, "insecure", 1, true) then return true end
  return false
end

local function MailSlotFilled(index)
  if GetSendMailItem then
    local ok, name = pcall(GetSendMailItem, index)
    if ok then
      name = Plain(name)
      if type(name) == "string" and name ~= "" then return true end
      if name == nil and IsSecret then
        -- A secret name still means a slot is occupied.
      end
    end
  end
  if HasSendMailItem then
    local ok, has = pcall(HasSendMailItem, index)
    if ok then
      local flag = Truthy(has)
      if flag ~= nil then return flag end
    end
  end
  return nil
end

local function SendPageOpen()
  if SendMailFrame and SendMailFrame.IsShown then
    local ok, shown = pcall(SendMailFrame.IsShown, SendMailFrame)
    if ok and shown then return true end
  end
  return false
end

local function FilledCount()
  local n = 0
  local i
  local maxA = MaxAttachments()
  for i = 1, maxA do
    if MailSlotFilled(i) then n = n + 1 end
  end
  return n
end

local function PlaceCursorOnMail(index)
  -- No index first. That is the call TSM and Postal use for the cursor stack.
  local clicked, clickErr = pcall(ClickSendMailItemButton)
  Trace("ClickSendMailItemButton " .. tostring(clicked) .. " " .. tostring(clickErr))
  if CursorHolding() and index then
    local clicked2, err2 = pcall(ClickSendMailItemButton, index)
    Trace("ClickSendMailItemButton " .. tostring(index) .. " " .. tostring(clicked2) .. " " .. tostring(err2))
    if not clicked2 and Blocked(err2) then
      return false, "blocked"
    end
  end
  if not clicked and Blocked(clickErr) then
    return false, "blocked"
  end
  return true
end

local function AttachOne(bag, slot, index)
  local before = SlotCount(bag, slot)
  if before < 1 then return false, "empty" end
  local filledBefore = FilledCount()

  -- Mainline bag click, which is the path TSM's mailing rides. Only when the
  -- send page is already open, because otherwise this would use a scroll.
  if SendPageOpen() and C_Container and C_Container.UseContainerItem then
    local ok, err = pcall(C_Container.UseContainerItem, bag, slot)
    Trace("UseContainerItem " .. tostring(bag) .. ":" .. tostring(slot) .. " " .. tostring(ok) .. " " .. tostring(err))
    if not ok and Blocked(err) then
      if CursorHolding() then ReturnCursor(bag, slot) end
      return false, "blocked"
    end
    if FilledCount() > filledBefore and not CursorHolding() then
      Trace("attached by UseContainerItem")
      return true
    end
  end

  if not CursorHolding() then
    local pok, perr = pcall(C_Container.PickupContainerItem, bag, slot)
    local afterPickup = SlotCount(bag, slot)
    local cursorKind = "unknown"
    if GetCursorInfo then
      local cok, kind = pcall(GetCursorInfo)
      if cok then cursorKind = tostring(kind) else cursorKind = "error " .. tostring(kind) end
    end
    Trace("pickup " .. tostring(pok) .. " " .. tostring(perr) .. " count " .. tostring(before) .. "->" .. tostring(afterPickup) .. " cursor " .. cursorKind)
    if not pok then
      if CursorHolding() then ReturnCursor(bag, slot) end
      if Blocked(perr) then return false, "blocked" end
      return false, "pickup"
    end
    if CursorHolding() and afterPickup > 0 and afterPickup < before then
      ReturnCursor(bag, slot)
      Trace("split refused bag " .. tostring(bag) .. " slot " .. tostring(slot))
      return false, "split"
    end
    if not CursorHolding() and afterPickup >= before then
      return false, "pickup"
    end
    if CursorHolding() and afterPickup >= before then
      Trace("bag count stale, cursor has the stack")
    end
  end

  local placed, why = PlaceCursorOnMail(index)
  if not placed then
    ReturnCursor(bag, slot)
    return false, why or "blocked"
  end
  if CursorHolding() then
    ReturnCursor(bag, slot)
    Trace("attach failed slot " .. tostring(index) .. " cursor still holding")
    return false, "attach"
  end
  if FilledCount() > filledBefore or MailSlotFilled(index) ~= false then
    Trace("attached slot " .. tostring(index))
    return true
  end
  ReturnCursor(bag, slot)
  return false, "attach"
end

local function CopperOf(fn)
  if not fn then return 0 end
  local ok, value = pcall(fn)
  if not ok then return 0 end
  value = tonumber(Plain(value))
  if not value or value < 0 then return 0 end
  return value
end

local function ClearComposition()
  if ClearSendMail then pcall(ClearSendMail) end
  if SetSendMailMoney then pcall(SetSendMailMoney, 0) end
  if SetSendMailCOD then pcall(SetSendMailCOD, 0) end
end

local function SendingText(package, stacks, mode)
  local text = "Handed " .. package.label .. " to " .. package.recipient .. " (" .. tostring(stacks) .. " stacks). This click sends one letter."
  local rest = package.stackTotal - stacks
  if rest < 0 then rest = 0 end
  if rest > 0 then
    text = text .. " " .. package.label .. " still has " .. tostring(rest) .. " stacks."
  end
  if mode == "all" then
    text = text .. " Click Approve all again for whatever is still listed."
  elseif rest > 0 then
    text = text .. " Click Send on that row again. Other packages were left alone."
  else
    text = text .. " Other packages were left alone."
  end
  return text
end

local pendingCredit = nil

local function SnapshotAttached(package, attached)
  local map = {}
  local i
  for i = 1, #attached do
    local slot = attached[i]
    local id = slot.itemID or slot.name
    local row = map[id]
    if not row then
      row = {
        name = slot.name,
        count = 0,
        label = package.label,
        recipient = package.recipient,
      }
      map[id] = row
    end
    row.count = row.count + (slot.count or 0)
  end
  return map
end

local function SendOne(package, mode)
  if sending or inflight or MailBusy() then
    Status("The mailbox is still finishing a letter. Click again when it is free.", true)
    return
  end
  sending = true
  if not MailboxOpen() then
    sending = false
    Status("Open a mailbox first. Nothing was sent.", true)
    return
  end
  if CursorHolding() then
    sending = false
    Status("Your cursor is holding an item. Put it in a bag first. Nothing was sent.", true)
    return
  end
  if not package or not package.slots or #package.slots < 1 then
    sending = false
    Status("That package is empty. Nothing was sent.", true)
    return
  end
  if package.recipient == "" or IsSelf(package.recipient) then
    sending = false
    Status("That role has no one else to receive it. Nothing was sent.", true)
    return
  end
  if not SendMail or not ClickSendMailItemButton or not C_Container or not C_Container.PickupContainerItem then
    sending = false
    Status("This client is missing a mail function SupplyMail needs. Nothing was sent.", true)
    return
  end

  Trace("send " .. tostring(package.label) .. " to " .. tostring(package.recipient) .. " stacks " .. tostring(#package.slots))
  if package.slots[1] then
    local first = package.slots[1]
    Trace("first " .. tostring(first.name) .. " id " .. tostring(first.itemID) .. " bag " .. tostring(first.bag) .. " slot " .. tostring(first.slot))
  end
  ClearComposition()

  local maxA = MaxAttachments()
  local attached = {}
  local failReason, failName
  local i
  for i = 1, #package.slots do
    if #attached >= maxA then break end
    local slot = package.slots[i]
    local bag, slotIndex = slot.bag, slot.slot
    if SlotItemID(bag, slotIndex) ~= slot.itemID then
      local live = FindLiveStack(slot.itemID, slot.name)
      if live then
        bag, slotIndex = live.bag, live.slot
      end
    end
    if SlotHeld(bag, slotIndex, slot.itemID) then
      -- listed on the package, already in the letter being built
    else
    local placed, reason = AttachOne(bag, slotIndex, #attached + 1)
    if placed then
      attached[#attached + 1] = { bag = bag, slot = slotIndex, itemID = slot.itemID, name = slot.name, count = slot.count }
    elseif reason == "stuck" then
      ClearComposition()
      sending = false
      Status("An item is on your cursor and could not go back into a bag. It was not deleted, and the letter was not sent.", true)
      return
    elseif reason == "blocked" then
      failReason = "blocked"
      failName = slot.name
      break
    elseif not failReason then
      failReason = reason
      failName = slot.name
    end
    end
  end

  if #attached < 1 then
    if CursorHolding() then ReturnCursor(nil, nil) end
    ClearComposition()
    sending = false
    local why = "The mailbox did not take the stack."
    if failReason == "blocked" then
      why = "That call is reserved for the Blizzard mail window, so it was stopped."
    elseif failReason == "pickup" then
      why = "The stack could not be picked out of the bag."
    elseif failReason == "empty" then
      why = "That stack was already gone."
    elseif failReason == "split" then
      why = "The stack would have been split, so it was left in the bag."
    end
    local which = failName or "that item"
    Status("Could not attach " .. which .. ". " .. why .. " Nothing was sent.", true)
    ShowDebug()
    Refresh()
    return
  end

  if SetSendMailMoney then pcall(SetSendMailMoney, 0) end
  if SetSendMailCOD then pcall(SetSendMailCOD, 0) end
  if CopperOf(GetSendMailMoney) > 0 or CopperOf(GetSendMailCOD) > 0 then
    ClearComposition()
    sending = false
    Status("Refused to send because the letter still had money on it. No gold was attached.", true)
    return
  end

  local subject = package.label
  if subject == nil or subject == "" then subject = "Supply" end

  inflight = {
    label = package.label,
    recipient = package.recipient,
    stacks = #attached,
    at = GetTime and GetTime() or 0,
    mode = mode,
  }
  HoldSlots(attached)
  pendingCredit = SnapshotAttached(package, attached)

  -- One SendMail. A second call in this click is ignored by the client.
  local ok, err = pcall(SendMail, package.recipient, subject)
  sending = false
  if not ok then
    pendingCredit = nil
    inflight = nil
    ClearHeld()
    ClearComposition()
    Trace("SendMail ERROR " .. tostring(err))
    Status("The mailbox rejected the letter. Nothing else was sent.", true)
    ShowDebug()
    Refresh()
    return
  end
  Trace("SendMail " .. package.recipient .. " " .. subject .. " stacks " .. tostring(#attached))

  Status(SendingText(package, #attached, mode))
  -- inflight is set, so this redraws the list and leaves the status above.
  Refresh()
end

local function FindPackage(packages, key)
  local i
  for i = 1, #packages do
    if packages[i].key == key then return packages[i] end
  end
  return nil
end

local bagTotals = nil
local priorTotals = nil
local awaitMail = false
local awaitMailAt = 0
local sessionSent = {}
local sessionOrder = {}

local function TotalsFromPackages(packages)
  local map = {}
  local i
  for i = 1, #packages do
    local package = packages[i]
    local s
    for s = 1, #package.slots do
      local slot = package.slots[s]
      local id = slot.itemID or slot.name
      local row = map[id]
      if not row then
        row = {
          name = slot.name,
          count = 0,
          label = package.label,
          recipient = package.recipient,
        }
        map[id] = row
      end
      row.count = row.count + slot.count
    end
  end
  return map
end

local function CreditSent(before, after)
  if not before then return false end
  local any = false
  local id
  for id, prev in pairs(before) do
    local now = 0
    if after and after[id] then now = after[id].count end
    local n = prev.count - now
    if n > 0 then
      any = true
      local key = prev.label .. "\0" .. (prev.recipient or "") .. "\0" .. prev.name
      local row = sessionSent[key]
      if not row then
        row = { label = prev.label, recipient = prev.recipient, name = prev.name, count = 0 }
        sessionSent[key] = row
        sessionOrder[#sessionOrder + 1] = key
      end
      row.count = row.count + n
    end
  end
  return any
end

local function SessionLine()
  if #sessionOrder < 1 then
    return "Sent this session: nothing yet."
  end
  local parts = {}
  local i
  for i = 1, #sessionOrder do
    local row = sessionSent[sessionOrder[i]]
    parts[#parts + 1] = row.label .. " to " .. tostring(row.recipient) .. " " .. row.name .. " x" .. tostring(row.count)
  end
  local text = "Sent this session: " .. table.concat(parts, ", ")
  if string.len(text) > 220 then
    text = string.sub(text, 1, 217) .. "..."
  end
  return text
end

local function NoteBags(packages)
  local totals = TotalsFromPackages(packages)
  if awaitMail and bagTotals then
    if CreditSent(bagTotals, totals) then
      awaitMail = false
    end
  end
  priorTotals = bagTotals
  bagTotals = totals
end

local function CreditSnapshot(map)
  if type(map) ~= "table" then return end
  local id
  for id, prev in pairs(map) do
    if prev.count and prev.count > 0 then
      local key = prev.label .. "\0" .. (prev.recipient or "") .. "\0" .. prev.name
      local row = sessionSent[key]
      if not row then
        row = { label = prev.label, recipient = prev.recipient, name = prev.name, count = 0 }
        sessionSent[key] = row
        sessionOrder[#sessionOrder + 1] = key
      end
      row.count = row.count + prev.count
    end
  end
end

local function NoteMailSent()
  if pendingCredit then
    CreditSnapshot(pendingCredit)
    pendingCredit = nil
    awaitMail = false
    return
  end
  awaitMail = true
  awaitMailAt = GetTime and GetTime() or 0
  if priorTotals and bagTotals and CreditSent(priorTotals, bagTotals) then
    awaitMail = false
  end
end

local function SendRole(key)
  if not booted then return end
  local packages = Scan()
  local package = FindPackage(packages, key)
  if not package then
    Status("Nothing left for that role.")
    return
  end
  SendOne(package, "one")
end

local function ApproveAll()
  if not booted then return end
  local packages = Scan()
  if #packages < 1 then
    Status("Nothing left to mail.")
    return
  end
  -- One letter per click. The client ignores a second SendMail until the first finishes.
  SendOne(packages[1], "all")
end

local function IdleText(packages)
  local lead = ""
  if lastSent and GetTime and GetTime() - lastSent.at < 30 then
    lead = "Last letter was " .. lastSent.label .. " to " .. lastSent.recipient .. " (" .. tostring(lastSent.stacks) .. " stacks). "
  end
  if not MailboxOpen() then
    if #packages < 1 then
      return "Mailbox is closed. The list is what would still be mailed."
    end
    return "Mailbox is closed. " .. tostring(#packages) .. " packages are still listed. Open a mailbox, then click Send."
  end
  if #packages < 1 then
    if #sessionOrder > 0 then
      return "Nothing is left to mail. " .. SessionLine()
    end
    return "Nothing to mail. Set a name on a role that has matching items."
  end
  return tostring(#packages) .. " packages still to mail. Send mails that package. Approve all mails the first one."
end

local function RunChecks()
  local function Item(name, classID, subID, subLabel, equipLoc, quality)
    return {
      name = name,
      lname = string.lower(name),
      itemID = 1,
      classID = classID,
      subID = subID,
      subLabel = subLabel or "",
      equipLoc = equipLoc or "",
      quality = quality,
      quest = false,
    }
  end
  local function Expect(name, classID, subID, subLabel, role, equipLoc, quality)
    local got = Classify(Item(name, classID, subID, subLabel, equipLoc, quality), nil)
    if got ~= role then
      error(name .. " classified as " .. tostring(got) .. ", expected " .. tostring(role))
    end
  end

  local trade, food, armor, recipe, weapon, container = 7, 0, 4, 9, 2, 1
  Expect("Chunk of Boar Meat", trade, 8, "meat", "chef")
  Expect("Roasted Boar Meat", trade, 8, "meat", "chef")
  Expect("Chunk of Boar Meat", trade, 8, "cooking", "chef")
  Expect("Boar Ribs", trade, 8, "cooking", "chef")
  Expect("Mild Spices", trade, 8, "cooking", nil)
  Expect("Hot Lion Chops", trade, 8, "cooking", nil)
  Expect("Bear Flank", trade, 8, "cooking", "chef")
  Expect("Gooey Spider Leg", trade, 8, "cooking", "chef")
  Expect("Deviate Fish", trade, 8, "cooking", "chef")
  Expect("Raw Brilliant Smallfish", trade, 8, "cooking", "chef")
  Expect("Brilliant Smallfish", food, 5, "food & drink", nil)
  Expect("Roasted Boar Meat", food, 5, "food & drink", nil)
  Expect("Crispy Bat Wing", food, 5, "food & drink", nil)
  Expect("Raw Brilliant Smallfish", food, 5, "food & drink", "chef")
  Expect("Chunk of Boar Meat", food, 5, "food & drink", "chef")
  Expect("Copper Ore", trade, 7, "metal & stone", "metal")
  Expect("Gold Bar", trade, 7, "metal & stone", "metal")
  Expect("Enchanted Thorium Bar", trade, 7, "metal & stone", "metal")
  Expect("Solid Stone", trade, 7, "metal & stone", nil)
  Expect("Dense Grinding Stone", trade, 7, "metal & stone", nil)
  Expect("Linen Cloth", trade, 5, "cloth", "tailor")
  Expect("Bolt of Mageweave", trade, 5, "cloth", "tailor")
  Expect("Runecloth", trade, 5, "cloth", "tailor")
  Expect("Black Dragonscale", trade, 6, "leather", "tailor")
  Expect("Devilsaur Leather", trade, 6, "leather", "tailor")
  Expect("Medium Hide", trade, 6, "leather", "tailor")
  Expect("Primal Bat Leather", trade, 11, "other", "tailor")
  Expect("Runecloth Bag", container, 0, "bag", nil)
  Expect("Leather Armor", armor, 2, "leather", nil)
  Expect("Scroll of Intellect", food, 4, "scroll", "sage")
  Expect("Scroll of Strength", food, 4, "scroll", "sage")
  Expect("Scroll of Enchant Chest - Minor Health", food, 4, "scroll", nil)
  Expect("Strange Dust", trade, 12, "enchanting", nil)
  Expect("Nexus Crystal", trade, 12, "enchanting", nil)
  Expect("Runed Copper Rod", trade, 12, "enchanting", nil)
  Expect("Greater Eternal Essence", trade, 12, "enchanting", nil)
  Expect("Formula: Enchant Bracer - Minor Health", recipe, 8, "enchanting", nil)
  Expect("Pattern: Runecloth Bag", trade, 5, "cloth", nil)
  Expect("Enchanted Battlehammer", weapon, 7, "one-handed swords", nil)
  Expect("Green Sword", weapon, 7, "one-handed swords", "enchanter", "invtype_weapon", 2)
  Expect("Blue Robe", armor, 1, "cloth", "enchanter", "invtype_robe", 3)
  Expect("Epic Ring", armor, 0, "miscellaneous", "enchanter", "invtype_finger", 4)
  Expect("White Sword", weapon, 7, "one-handed swords", nil, "invtype_weapon", 1)
  Expect("Gray Dagger", weapon, 15, "daggers", nil, "invtype_weapon", 0)
  Expect("Green Shirt", armor, 1, "cloth", nil, "invtype_body", 2)
  Expect("Green Tabard", armor, 0, "miscellaneous", nil, "invtype_tabard", 2)
  Expect("Conjured Sourdough", food, 5, "food & drink", nil)
  Expect("Weapon Vellum", trade, 11, "other", nil)

  local custom = Item("Forever Rib", 15, 0, "junk")
  custom.itemID = 4242
  local extras = {
    chef = { ids = { [4242] = true }, names = {} },
    metal = { ids = {}, names = {} },
    tailor = { ids = {}, names = {} },
    sage = { ids = {}, names = {} },
    enchanter = { ids = {}, names = {} },
  }
  if Classify(custom, extras) ~= "chef" then error("extra id") end
  extras.chef.ids = {}
  extras.chef.names = { "forever rib" }
  if Classify(custom, extras) ~= "chef" then error("extra name") end

  local gear = Item("Custom Plate", 4, 4, "plate")
  gear.itemID = 7
  extras.metal.ids = { [7] = true }
  if Classify(gear, extras) ~= "metal" then error("extra should override gear") end

  local stock = {}
  if AddToKit(stock, 6289, "Raw Brilliant Smallfish") ~= "added" then error("kit add") end
  if AddToKit(stock, 6289, "Raw Brilliant Smallfish") ~= "already" then error("kit duplicate") end
  if #stock ~= 1 then error("kit duplicate grew") end
  local namedOnly = {}
  AddToKit(namedOnly, nil, "Raw Brilliant Smallfish")
  if AddToKit(namedOnly, 6289, "Raw Brilliant Smallfish") ~= "updated" then error("kit learns id") end
  if #namedOnly ~= 1 or namedOnly[1].id ~= 6289 then error("kit merge") end

  local ids, names = KitIndex(stock)
  local fish = Item("Raw Brilliant Smallfish", trade, 8, "cooking")
  fish.itemID = 6289
  local otherFish = Item("Raw Longjaw Mud Snapper", trade, 8, "cooking")
  otherFish.itemID = 6291
  if not IsKitItem(fish, ids, names) then error("kit id should reserve") end
  if IsKitItem(otherFish, ids, names) then error("other fish is not the kit item") end
  if Classify(fish, nil) ~= "chef" then error("fish would otherwise be chef") end
  local fishExtra = { chef = { ids = { [6289] = true }, names = {} } }
  if Classify(fish, fishExtra) ~= "chef" then error("extra would include the fish") end
  if RoleFor(fish, fishExtra, ids, names) ~= nil then error("kit blocks every role") end
  if RoleFor(otherFish, nil, ids, names) ~= "chef" then error("unreserved fish still mails") end

  local broad = {}
  AddToKit(broad, nil, "fish")
  local broadIds, broadNames = KitIndex(broad)
  if IsKitItem(fish, broadIds, broadNames) then error("kit name is the whole name") end
  local literal = Item("Fish", trade, 8, "cooking")
  literal.itemID = 1
  if not IsKitItem(literal, broadIds, broadNames) then error("exact kit name") end

  local cleaned = NormalizeKitList({ 6308, "  Deviate Fish  ", { id = 2840, name = "Copper Bar" }, "", {} })
  if #cleaned ~= 3 then error("kit normalize") end
  if cleaned[1].id ~= 6308 or cleaned[2].name ~= "Deviate Fish" or cleaned[3].id ~= 2840 then
    error("kit normalize fields")
  end

  local pasted = { tailor = { ids = {}, names = { "copper bar" } } }
  local bar = Item("Copper Bar", trade, 7, "metal & stone")
  bar.itemID = 2840
  if Classify(bar, nil) ~= "metal" then error("bar is metal by class") end
  if Classify(bar, pasted) ~= "tailor" then error("pasted name wins") end
  local reservedIds, reservedNames = KitIndex({ { id = 2840, name = "Copper Bar" } })
  if RoleFor(bar, pasted, reservedIds, reservedNames) ~= nil then error("kit blocks a pasted name") end

  local tree = {
    { name = "Metal", children = {
      { name = "Ores", children = {
        { name = "Copper Ore" },
        { name = "Tin Ore" },
      }},
      { name = "Ingots", children = {
        { name = "Copper Bar" },
      }},
    }},
  }
  ToggleAt(tree, tree[1], true)
  if not tree[1].children[1].children[2].checked then error("parent checks the branch") end
  if not string.find(CheckedText(tree), "Tin Ore", 1, true) then error("checked name is copied") end
  ToggleAt(tree, tree[1].children[1].children[2], false)
  if tree[1].checked then error("parent clears when one child is cleared") end
  if not tree[1].children[1].children[1].checked then error("sibling stays checked") end
  local copied = CheckedText(tree)
  if string.find(copied, "Tin Ore", 1, true) then error("unchecked name is not copied") end
  if not string.find(copied, "Copper Ore", 1, true) then error("other checked name stays") end
  if not string.find(copied, "Copper Bar", 1, true) then error("other branch stays") end
  if string.find(StarterText("chef"), "Chunk of Boar Meat", 1, true) == nil then error("starter meat") end
  if string.find(StarterText("chef"), "Raw Brilliant Smallfish", 1, true) == nil then error("starter fish") end
  if string.find(StarterText("metal"), "Copper Ore", 1, true) == nil then error("starter ore") end
  if string.find(StarterText("enchanter"), "Strange Dust", 1, true) == nil then error("starter dust") end
  local function ExpectProf(name, classID, subID, subLabel, role, equipLoc, quality)
    local item = Item(name, classID, subID, subLabel, equipLoc, quality)
    local got = ProfessionFor(item)
    if got ~= role then
      error(name .. " profession " .. tostring(got) .. ", expected " .. tostring(role))
    end
  end
  ExpectProf("Copper Ore", trade, 7, "metal & stone", "mining")
  ExpectProf("Solid Stone", trade, 7, "metal & stone", "mining")
  ExpectProf("Copper Bar", trade, 7, "metal & stone", "blacksmithing")
  ExpectProf("Dense Grinding Stone", trade, 7, "metal & stone", "blacksmithing")
  ExpectProf("Peacebloom", trade, 9, "herb", "herbalism")
  ExpectProf("Light Leather", trade, 6, "leather", "skinning")
  ExpectProf("Cured Rugged Hide", trade, 6, "leather", "leatherworking")
  ExpectProf("Linen Cloth", trade, 5, "cloth", "firstaid")
  ExpectProf("Runecloth", trade, 5, "cloth", "firstaid")
  ExpectProf("Bolt of Mageweave", trade, 5, "cloth", "tailoring")
  ExpectProf("Strange Dust", trade, 12, "enchanting", "enchanting")
  ExpectProf("Green Sword", weapon, 7, "one-handed swords", "enchanting", "invtype_weapon", 2)
  ExpectProf("White Sword", weapon, 7, "one-handed swords", nil, "invtype_weapon", 1)
  ExpectProf("Rough Blasting Powder", trade, 2, "explosives", "engineering")
  ExpectProf("Bronze Tube", trade, 1, "parts", "engineering")
  ExpectProf("Empty Vial", trade, 11, "other", "alchemy")
  ExpectProf("Elemental Fire", trade, 10, "elemental", "alchemy")
  ExpectProf("Blackmouth Oil", trade, 11, "other", "alchemy")
  ExpectProf("Lion Meat", trade, 8, "meat", "cooking")
  ExpectProf("Boar Ribs", trade, 8, "cooking", "cooking")
  ExpectProf("Raw Brilliant Smallfish", trade, 8, "cooking", "cooking")
  ExpectProf("Mild Spices", trade, 8, "cooking", "cooking")
  ExpectProf("Roasted Boar Meat", trade, 8, "cooking", nil)
  if CharacterName("Default.Forever.Ayk Kim") ~= "Ayk Kim" then error("name after account.realm") end
  if CharacterName("Default..Ayk Kim") ~= "Ayk Kim" then error("blank realm key") end
  if CharacterName("Ayk Kim-Forever") ~= "Ayk Kim" then error("realm suffix") end
  if CharacterName("Ayk Kim") ~= "Ayk Kim" then error("plain name") end
end

if not CreateFrame then
  RunChecks()
  return
end

local function MakeEdit(parent, width)
  local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  box:SetAutoFocus(false)
  box:SetSize(width, 18)
  box:SetFontObject(GameFontHighlightSmall)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  return box
end

local function Clip(widget)
  if widget and widget.SetClipsChildren then
    widget:SetClipsChildren(true)
  end
end

local function LineCount(text)
  if type(text) ~= "string" or text == "" then return 1 end
  local count = 1
  local startAt = 1
  while true do
    local found = string.find(text, "\n", startAt, true)
    if not found then break end
    count = count + 1
    startAt = found + 1
  end
  return count
end

local function MakePaste(parent, height)
  local clip = CreateFrame("ScrollFrame", nil, parent)
  clip:SetHeight(height)
  Clip(clip)
  local bg = clip:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.02, 0.02, 0.02, 0.75)
  local edit = CreateFrame("EditBox", nil, clip)
  edit:SetMultiLine(true)
  edit:SetAutoFocus(false)
  edit:SetFontObject(GameFontHighlightSmall)
  edit:SetMaxLetters(8000)
  edit:SetTextInsets(4, 4, 2, 2)
  edit:SetWidth(200)
  edit:SetHeight(height)
  edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  clip:SetScrollChild(edit)
  local function Reflow()
    local width = clip:GetWidth()
    if not width or width < 20 then width = 200 end
    edit:SetWidth(width - 8)
    local full = math.max(height, LineCount(edit:GetText()) * 14 + 6)
    edit:SetHeight(full)
    local maxScroll = full - clip:GetHeight()
    if maxScroll < 0 then maxScroll = 0 end
    if clip:GetVerticalScroll() > maxScroll then
      clip:SetVerticalScroll(maxScroll)
    end
  end
  edit.Reflow = Reflow
  edit.clip = clip
  clip:EnableMouseWheel(true)
  clip:SetScript("OnMouseWheel", function(self, delta)
    local maxScroll = edit:GetHeight() - self:GetHeight()
    if maxScroll < 0 then maxScroll = 0 end
    if maxScroll <= 0 then return end
    local nextScroll = self:GetVerticalScroll() - (delta * 14)
    if nextScroll < 0 then nextScroll = 0 end
    if nextScroll > maxScroll then nextScroll = maxScroll end
    self:SetVerticalScroll(nextScroll)
  end)
  clip:SetScript("OnSizeChanged", function()
    Reflow()
  end)
  return edit
end

local function Tip(widget, text)
  widget:SetScript("OnEnter", function()
    GameTooltip:SetOwner(widget, "ANCHOR_RIGHT")
    GameTooltip:SetText(text, 1, 0.95, 0.8, 1, true)
    GameTooltip:Show()
  end)
  widget:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
end

-- Altoholic lists this account through DataStore. ThisAccount is "Default".
-- Character keys are account.realm.name. GetCharacters(realm, account)
-- defaults to this realm and ThisAccount. The Summary tab walks realms
-- and calls GetCharacters(realm, ThisAccount).
local altCache = {}
local altsReady = false

local function RequestAccountAlts()
  local raw = {}
  local function show(value)
    if value == nil then return "nil" end
    return "[" .. tostring(value) .. "]"
  end
  if type(DataStore) == "table" then
    raw[#raw + 1] = "ThisAccount " .. show(DataStore.ThisAccount)
    raw[#raw + 1] = "ThisRealm " .. show(DataStore.ThisRealm)
    raw[#raw + 1] = "ThisChar " .. show(DataStore.ThisChar)
    raw[#raw + 1] = "ThisCharKey " .. show(DataStore.ThisCharKey)
  else
    raw[#raw + 1] = "DataStore not used for the roster"
  end
  raw[#raw + 1] = "UnitName " .. show(PlayerName())
  raw[#raw + 1] = "logged-in " .. show(PlayerName())
  local flag = 128
  if Enum and Enum.AutoCompleteEntryFlag and Enum.AutoCompleteEntryFlag.AccountCharacter then
    flag = Enum.AutoCompleteEntryFlag.AccountCharacter
  end
  raw[#raw + 1] = "C_AutoComplete.GetAutoCompleteResults includeFlags=" .. tostring(flag)
  if not C_AutoComplete or type(C_AutoComplete.GetAutoCompleteResults) ~= "function" then
    raw[#raw + 1] = "GetAutoCompleteResults missing"
    ui.altRaw = raw
    return
  end
  local set = {}
  local function take(map, label)
    if type(map) ~= "table" then
      raw[#raw + 1] = label .. " not a table " .. show(map)
      return false
    end
    local count = 0
    local i
    for i = 1, #map do
      count = count + 1
      local row = map[i]
      local token = row
      if type(row) == "table" then token = row.name end
      local alt = CharacterName(token)
      if alt ~= "" then set[alt] = true end
      raw[#raw + 1] = label .. " name=" .. show(token) .. " used=" .. show(alt)
    end
    if count == 0 then
      local name, key
      for name, key in pairs(map) do
        if type(name) ~= "number" then
          count = count + 1
          local alt = CharacterName(name)
          if alt == "" and type(key) == "table" then alt = CharacterName(key.name) end
          if alt ~= "" then set[alt] = true end
          raw[#raw + 1] = label .. " key=" .. show(name) .. " used=" .. show(alt)
        end
      end
    end
    if count == 0 then raw[#raw + 1] = label .. " empty" end
    return true
  end
  local saw = false
  local ok, results = pcall(C_AutoComplete.GetAutoCompleteResults, "", 200, 0, true, flag, 0)
  raw[#raw + 1] = "GetAutoCompleteResults prefix=[] ok=" .. tostring(ok)
  if ok and take(results, "alt") then saw = true end
  if not ok then raw[#raw + 1] = "GetAutoCompleteResults error " .. show(results) end
  local alphabet = "abcdefghijklmnopqrstuvwxyz"
  local n
  for n = 1, string.len(alphabet) do
    local prefix = string.sub(alphabet, n, n)
    local pok, more = pcall(C_AutoComplete.GetAutoCompleteResults, prefix, 50, 1, false, flag, 0)
    if pok and type(more) == "table" and #more > 0 then
      raw[#raw + 1] = "GetAutoCompleteResults prefix=" .. show(prefix) .. " count=" .. tostring(#more)
      if take(more, "alt") then saw = true end
    elseif not pok then
      raw[#raw + 1] = "GetAutoCompleteResults prefix=" .. show(prefix) .. " error " .. show(more)
    end
  end
  if not saw then
    ui.altRaw = raw
    return
  end
  local names = {}
  for name in pairs(set) do
    names[#names + 1] = name
  end
  table.sort(names)
  altCache = names
  altsReady = true
  if db then db.alts = names end
  ui.altRaw = raw
  if RefreshAltFields then RefreshAltFields() end
end

local function AccountAlts()
  if not altsReady then RequestAccountAlts() end
  return altCache
end

local function AltMatch(text, alts)
  local typed = string.lower(CharacterName(text or ""))
  if typed == "" then return nil, true end
  local hits = {}
  local seen = {}
  local i
  for i = 1, #alts do
    local alt = CharacterName(alts[i])
    local low = string.lower(alt)
    if low ~= "" and not seen[low] then
      if low == typed or string.sub(low, 1, string.len(typed)) == typed then
        seen[low] = true
        hits[#hits + 1] = alt
      end
    end
  end
  local exact = false
  for i = 1, #hits do
    if string.lower(hits[i]) == typed then exact = true end
  end
  if #hits == 1 and not exact then
    return hits[1], false
  end
  if not exact and C_AutoComplete and type(C_AutoComplete.IsRecognizedName) == "function" then
    local flag = 128
    if Enum and Enum.AutoCompleteEntryFlag and Enum.AutoCompleteEntryFlag.AccountCharacter then
      flag = Enum.AutoCompleteEntryFlag.AccountCharacter
    end
    local ok, yes = pcall(C_AutoComplete.IsRecognizedName, CharacterName(text or ""), flag, 0)
    if ok and yes == true then exact = true end
  end
  return nil, exact
end

function BuildAltDebug()
  RequestAccountAlts()
  if type(ui.altRaw) ~= "table" then ui.altRaw = {} end
  local lines = {}
  local i
  for i = 1, #ui.altRaw do
    lines[#lines + 1] = ui.altRaw[i]
  end
  lines[#lines + 1] = "altsReady " .. tostring(altsReady) .. " count " .. tostring(#altCache)
  for i = 1, #altCache do
    lines[#lines + 1] = " alt [" .. altCache[i] .. "]"
  end
  local function one(kind, key, saved, box)
    local shown = saved or ""
    if box and box.GetText then
      local ok, text = pcall(box.GetText, box)
      if ok and type(text) == "string" then shown = text end
    end
    local norm = CharacterName(shown)
    local exact = false
    if altsReady then
      local _, isExact = AltMatch(shown, altCache)
      exact = isExact and true or false
    end
    local warn = "no"
    if Trim(shown) ~= "" and altsReady and not exact then warn = "YES" end
    if not altsReady and Trim(shown) ~= "" then warn = "list-not-ready" end
    lines[#lines + 1] = kind .. " " .. key .. " box=[" .. shown .. "] norm=[" .. norm .. "] exact=" .. tostring(exact) .. " self=" .. tostring(IsSelf(shown)) .. " warn=" .. warn
  end
  if db and db.names then
    for i = 1, #ROLES do
      local key = ROLES[i].key
      local box = ui and ui.roles and ui.roles[key] and ui.roles[key].name
      one("custom", key, db.names[key], box)
    end
  end
  if db and db.profNames then
    for i = 1, #PROFESSIONS do
      local key = PROFESSIONS[i].key
      local box = ui and ui.profs and ui.profs[key] and ui.profs[key].name
      one("profession", key, db.profNames[key], box)
    end
  end
  lines[#lines + 1] = "mode " .. tostring(db and db.mode)
  return table.concat(lines, "\n")
end

local function ShowAltWarning(box, text)
  if not box or not box.altWarn then return end
  if box.altWarn.SetText then box.altWarn:SetText("!") end
  if IsSelf(text) then
    box.altWarn:Hide()
    if box.SetTextColor then box:SetTextColor(1, 1, 1) end
    return
  end
  if not altsReady then
    box.altWarn:Hide()
    if box.SetTextColor then box:SetTextColor(1, 1, 1) end
    return
  end
  local _, exact = AltMatch(text, AccountAlts())
  if Trim(text or "") == "" or exact then
    box.altWarn:Hide()
    if box.SetTextColor then box:SetTextColor(1, 1, 1) end
  else
    box.altWarn:Show()
    if box.SetTextColor then box:SetTextColor(1, 0.35, 0.3) end
  end
end

function RefreshAltFields()
  if not ui then return end
  local function paint(row, value)
    if row and row.name and row.name.altWarn then
      ShowAltWarning(row.name, value or "")
    end
  end
  local i
  if ui.roles then
    for i = 1, #ROLES do
      local key = ROLES[i].key
      paint(ui.roles[key], db and db.names and db.names[key])
    end
  end
  if ui.profs then
    for i = 1, #PROFESSIONS do
      local key = PROFESSIONS[i].key
      paint(ui.profs[key], db and db.profNames and db.profNames[key])
    end
  end
end

local function BindBox(box, bucket, key)
  local isName = bucket == "names" or bucket == "profNames"
  if isName and not box.altWarn and box.GetParent then
    local parent = box:GetParent()
    if parent and parent.CreateFontString then
      local warn = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
      warn:SetPoint("RIGHT", box, "RIGHT", -4, 0)
      warn:SetText("!")
      warn:SetTextColor(1, 0.35, 0.3)
      warn:Hide()
      box.altWarn = warn
    end
    Tip(box, "Names from this account fill in as you type. A name that is not an alt stays, and this field shows !.")
  end
  box:SetScript("OnEditFocusGained", function()
    RequestAccountAlts()
  end)
  box:SetScript("OnTextChanged", function(self)
    if self.Reflow then self:Reflow() end
    if uiLock then return end
    EnsureDB()
    local text = self:GetText() or ""
    if isName and not self.filling then
      local completed = AltMatch(text, AccountAlts())
      if completed then
        self.filling = true
        uiLock = true
        self:SetText(completed)
        if self.HighlightText then
          pcall(self.HighlightText, self, string.len(text) + 1, string.len(completed))
        end
        uiLock = false
        self.filling = false
        text = completed
      end
    end
    db[bucket][key] = Trim(text)
    if isName then ShowAltWarning(self, text) end
    Refresh()
    if ui.pushSettings then ui.pushSettings() end
  end)
  box:SetScript("OnEditFocusLost", function(self)
    if uiLock then return end
    local text = Trim(self:GetText())
    if isName and not self.filling then
      local completed = AltMatch(text, AccountAlts())
      if completed then
        text = completed
        uiLock = true
        self:SetText(text)
        uiLock = false
      end
    end
    EnsureDB()
    db[bucket][key] = text
    if self:GetText() ~= text then
      uiLock = true
      self:SetText(text)
      uiLock = false
    end
    if isName then ShowAltWarning(self, text) end
    Refresh()
    if ui.pushSettings then ui.pushSettings() end
  end)
end

local function FillBoxes()
  uiLock = true
  local i
  for i = 1, #ROLES do
    local key = ROLES[i].key
    local row = ui.roles[key]
    row.name:SetText(db.names[key])
    row.paste:SetText(db.lists[key] or "")
    if row.paste.Reflow then row.paste:Reflow() end
  end
  if ui.profs then
    for i = 1, #PROFESSIONS do
      local key = PROFESSIONS[i].key
      local row = ui.profs[key]
      if row and row.name then
        row.name:SetText(db.profNames[key] or "")
        if row.name.altWarn then ShowAltWarning(row.name, db.profNames[key] or "") end
      end
    end
  end
  for i = 1, #ROLES do
    local key = ROLES[i].key
    local row = ui.roles[key]
    if row and row.name and row.name.altWarn then
      ShowAltWarning(row.name, db.names[key] or "")
    end
  end
  if ui.showMode then ui.showMode() end
  uiLock = false
  if ui.pushSettings then ui.pushSettings() end
end

local function DefaultTitle(key)
  local i
  for i = 1, #CATALOG do
    if CATALOG[i].key == key then return CATALOG[i].name end
  end
  return "Default list"
end

local function ApplyDefault(key)
  EnsureDB()
  local text = StarterText(key)
  db.lists[key] = text
  local row = ui.roles and ui.roles[key]
  if row and row.paste then
    uiLock = true
    row.paste:SetText(text)
    uiLock = false
    if row.paste.Reflow then row.paste:Reflow() end
  end
  Status("Replaced that box with " .. DefaultTitle(key) .. ".")
  Refresh()
end

local function Wheel(scroll, delta)
  if not scroll then return end
  local child = scroll:GetScrollChild()
  local maxScroll = 0
  if child then
    maxScroll = math.max(0, child:GetHeight() - scroll:GetHeight())
  end
  local nextScroll = scroll:GetVerticalScroll() - (delta * 22)
  if nextScroll < 0 then nextScroll = 0 end
  if nextScroll > maxScroll then nextScroll = maxScroll end
  scroll:SetVerticalScroll(nextScroll)
end

local function OnWheel(_, delta)
  Wheel(ui.scroll, delta)
end

local function LookupNameByID(id)
  if not id or not C_Item or not C_Item.GetItemNameByID then return nil end
  local ok, name = pcall(C_Item.GetItemNameByID, id)
  if not ok then return nil end
  name = Plain(name)
  if type(name) ~= "string" or name == "" then return nil end
  return name
end

local function LookupIDByName(name)
  if not name or name == "" or not C_Item or not C_Item.GetItemInfoInstant then return nil end
  local ok, itemID = pcall(C_Item.GetItemInfoInstant, name)
  if not ok then return nil end
  itemID = tonumber(Plain(itemID))
  if itemID and itemID > 0 then return itemID end
  return nil
end

local function KitLabel(entry)
  local name = entry.name
  if entry.id and (type(name) ~= "string" or name == "" or string.match(name, "^Item %d+$")) then
    local looked = LookupNameByID(entry.id)
    if looked then
      entry.name = looked
      name = looked
    end
  end
  if type(name) ~= "string" then name = "" end
  if entry.id and name ~= "" then
    return name .. " (" .. tostring(entry.id) .. ")"
  end
  if name ~= "" then return name end
  if entry.id then return "Item " .. tostring(entry.id) end
  return "Item"
end

local function DrawKit()
  if not ui.kitHeader then return end
  EnsureDB()
  local n = #db.kit
  if n == 0 then
    ui.kitHeader:SetText("Kit — nothing reserved")
  else
    ui.kitHeader:SetText("Kit — " .. tostring(n) .. " reserved, never mailed")
  end
  local show = n
  if show > 60 then show = 60 end
  local i
  for i = 1, show do
    local row = ui.kitRows[i]
    if not row and ui.ensureKitRow then
      row = ui.ensureKitRow(i)
    end
    local entry = db.kit[i]
    if row and entry then
      row.index = i
      row.text:SetText(KitLabel(entry))
      row:Show()
    end
  end
  local made = ui.kitRowsMade or 0
  for i = show + 1, made do
    if ui.kitRows[i] then ui.kitRows[i]:Hide() end
  end
  if ui.kitEmpty then
    if n < 1 then ui.kitEmpty:Show() else ui.kitEmpty:Hide() end
  end
  if ui.kitChild then
    ui.kitChild:SetHeight(math.max(n, 1) * 22)
  end
  if ui.bagButton then
    if kitArm then ui.bagButton:SetText("Cancel") else ui.bagButton:SetText("From bag") end
  end
end

local ROLE_ICON = {
  chef = "Interface\\Icons\\INV_Misc_Food_15",
  metal = "Interface\\Icons\\Trade_Mining",
  tailor = "Interface\\Icons\\Trade_Tailoring",
  sage = "Interface\\Icons\\INV_Scroll_03",
  enchanter = "Interface\\Icons\\Trade_Engraving",
  mining = "Interface\\Icons\\Trade_Mining",
  herbalism = "Interface\\Icons\\Trade_Herbalism",
  skinning = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01",
  alchemy = "Interface\\Icons\\Trade_Alchemy",
  blacksmithing = "Interface\\Icons\\Trade_BlackSmithing",
  enchanting = "Interface\\Icons\\Trade_Engraving",
  engineering = "Interface\\Icons\\Trade_Engineering",
  leatherworking = "Interface\\Icons\\Trade_Leatherworking",
  tailoring = "Interface\\Icons\\Trade_Tailoring",
  cooking = "Interface\\Icons\\INV_Misc_Food_15",
  firstaid = "Interface\\Icons\\INV_Misc_Bandage_15",
}

local function ItemIcon(itemID)
  if itemID and C_Item and C_Item.GetItemIconByID then
    local ok, icon = pcall(C_Item.GetItemIconByID, itemID)
    if ok and icon and not IsSecret(icon) then return icon end
  end
  return "Interface\\MailFrame\\Mail-Icon"
end

local function Draw(packages, stats)
  if not ui.summary then return end
  DrawKit()
  ui.summary:SetText(Summary(stats))
  ui.limit:SetText(SessionLine())
  local open = MailboxOpen()
  local busy = inflight ~= nil or sending
  local y = 0
  local i
  for i = 1, #ui.rows do
    local row = ui.rows[i]
    local package = packages[i]
    if package then
      row.roleKey = package.key
      local who = package.recipient or ""
      if who == "" then
        row.title:SetText(package.label .. " (no name)")
      else
        row.title:SetText(package.label .. " to " .. who)
      end
      local color = ROLE_COLOR[package.key]
      if row.accent and color and row.accent.SetColorTexture then
        row.accent:SetColorTexture(color[1], color[2], color[3], 1)
      end
      if row.who then
        row.who:SetTexture(ROLE_ICON[package.key] or "Interface\\Icons\\INV_Misc_QuestionMark")
      end
      if row.whoSlot and color and row.whoSlot.SetVertexColor then
        row.whoSlot:SetVertexColor(color[1], color[2], color[3])
      end
      local text = ItemLine(package.items)
      row.items:SetWordWrap(true)
      row.items:SetText(text)
      local lines = 1
      if string.len(text) > 46 then
        lines = math.floor((string.len(text) - 1) / 46) + 1
      end
      local textH = lines * 14
      row.items:SetHeight(textH)
      local rowH = 64 + textH
      row:SetHeight(rowH)
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", 0, -y)
      y = y + rowH + 4
      local icons = row.icons
      local n = #package.items
      if n > 12 then n = 12 end
      local iconIndex
      for iconIndex = 1, n do
        local holder = icons[iconIndex]
        local item = package.items[iconIndex]
        holder:Show()
        holder.tex:SetTexture(ItemIcon(item.itemID))
        if holder.border and color and holder.border.SetVertexColor then
          holder.border:SetVertexColor(color[1], color[2], color[3])
        end
        if item.count and item.count > 1 then
          holder.count:SetText(tostring(item.count))
        else
          holder.count:SetText("")
        end
      end
      for iconIndex = n + 1, #icons do
        icons[iconIndex]:Hide()
      end
      row:Show()
      local canSend = open and not busy and who ~= "" and not IsSelf(who)
      if canSend then
        row.button:Enable()
      else
        row.button:Disable()
      end
    else
      row.roleKey = nil
      row:Hide()
    end
  end
  if y < 1 then y = 80 end
  ui.child:SetHeight(y)
  if #packages < 1 then
    ui.empty:Show()
  else
    ui.empty:Hide()
  end
  if open and not busy and #packages > 0 then
    ui.approve:Enable()
  else
    ui.approve:Disable()
  end
end

Status = function(text, sticky)
  if sticky then
    statusUntil = (GetTime and GetTime() or 0) + 6
  else
    statusUntil = 0
  end
  if ui.status then
    ui.status:SetText(text or "")
    if sticky then
      ui.status:SetTextColor(1, 0.55, 0.4)
    else
      ui.status:SetTextColor(0.95, 0.9, 0.78)
    end
  end
end

Refresh = function()
  if sending or not booted then return end
  local packages, stats = Scan()
  NoteBags(packages)
  Draw(packages, stats)
  PaintBags()
  if inflight then return end
  if GetTime and GetTime() < statusUntil then return end
  Status(IdleText(packages))
end

local function TrackEscape()
  if not UISpecialFrames then return end
  local i
  for i = 1, #UISpecialFrames do
    if UISpecialFrames[i] == "SupplyMailFrame" then return end
  end
  UISpecialFrames[#UISpecialFrames + 1] = "SupplyMailFrame"
end

local function AddKitFromText()
  EnsureDB()
  local text = ""
  if ui.kitBox then text = Trim(ui.kitBox:GetText() or "") end
  local id, name
  if string.match(text, "^%d+$") then
    id = tonumber(text)
    name = LookupNameByID(id) or ""
  else
    name = text
    id = LookupIDByName(text)
    if id then
      local looked = LookupNameByID(id)
      if looked and looked ~= "" then name = looked end
    end
  end
  local result = AddToKit(db.kit, id, name)
  if result == "empty" then
    Status("Type an item name or an item id.", true)
    return
  end
  if ui.kitBox then
    uiLock = true
    ui.kitBox:SetText("")
    uiLock = false
  end
  local label = name
  if label == "" then label = "Item " .. tostring(id) end
  if result == "already" then
    Status(label .. " is already on the kit.")
  else
    Status("Reserved " .. label .. ". It is left out of every package.")
  end
  Refresh()
  if ui.pushSettings then ui.pushSettings() end
end

local function RemoveKitAt(index)
  EnsureDB()
  if type(index) ~= "number" or not db.kit[index] then return end
  local row = db.kit[index]
  local label = row.name
  if type(label) ~= "string" or label == "" then
    label = "Item " .. tostring(row.id or "")
  end
  table.remove(db.kit, index)
  Status("Removed " .. label .. " from the kit.")
  Refresh()
  if ui.pushSettings then ui.pushSettings() end
end

local function ToggleBagPick()
  EnsureDB()
  if kitArm then
    kitArm = false
    Status("Bag pick cancelled.")
    DrawKit()
    return
  end
  if CursorHolding() then
    Status("Put down the item on your cursor, then use From bag.", true)
    return
  end
  kitArm = true
  Status("Click an item in your bags. It stays in the bag and is reserved.")
  DrawKit()
end

local function BagSlotFromButton(button)
  if type(button) ~= "table" then return nil, nil end
  local bag, slot
  if button.GetBagID then
    local ok, value = pcall(button.GetBagID, button)
    if ok then bag = tonumber(value) end
  end
  if not bag and type(button.bagID) == "number" then bag = button.bagID end
  if button.GetID then
    local ok, value = pcall(button.GetID, button)
    if ok then slot = tonumber(value) end
  end
  if not bag and button.GetParent then
    local ok, parent = pcall(button.GetParent, button)
    if ok and type(parent) == "table" and parent.GetID then
      local pok, value = pcall(parent.GetID, parent)
      if pok then bag = tonumber(value) end
    end
  end
  if bag and slot and slot >= 1 then return bag, slot end
  return nil, nil
end

local function IdentityFromSlot(bag, slot)
  if not bag or not slot or not C_Container or not C_Container.GetContainerItemInfo then
    return nil, ""
  end
  local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
  if not ok or type(info) ~= "table" then return nil, "" end
  local itemID = tonumber(Plain(info.itemID))
  local name = Plain(info.itemName)
  if type(name) ~= "string" then name = "" end
  if name == "" then name = NameFromLink(info.hyperlink) end
  if name == "" and itemID then
    local looked = LookupNameByID(itemID)
    if looked then name = looked end
  end
  return itemID, name
end

local function IdentityFromCursor()
  if not GetCursorInfo then return nil, "" end
  local ok, kind, a, b = pcall(GetCursorInfo)
  if not ok or kind ~= "item" then return nil, "" end
  local id = tonumber(Plain(a))
  local name = ""
  if type(b) == "string" then name = NameFromLink(b) end
  if name == "" and type(a) == "string" then name = NameFromLink(a) end
  if name == "" and id then
    local looked = LookupNameByID(id)
    if looked then name = looked end
  end
  return id, name
end

local function OnBagButton(button, mouseButton)
  if not kitArm then return end
  if mouseButton and mouseButton ~= "LeftButton" then return end
  kitArm = false
  EnsureDB()
  local bag, slot = BagSlotFromButton(button)
  local id, name = IdentityFromCursor()
  local fromCursor = (id and id > 0) or (name and name ~= "")
  if not fromCursor and bag and slot then
    id, name = IdentityFromSlot(bag, slot)
  end
  if fromCursor and bag and slot and CursorHolding() and C_Container and C_Container.PickupContainerItem then
    pcall(C_Container.PickupContainerItem, bag, slot)
  end
  if (not id or id < 1) and (not name or name == "") then
    Status("That bag click was not an item. Use From bag and click the item again.", true)
    DrawKit()
    return
  end
  local result = AddToKit(db.kit, id, name)
  local label = name
  if not label or label == "" then label = "Item " .. tostring(id) end
  if result == "already" then
    Status(label .. " is already on the kit.")
  else
    Status("Reserved " .. label .. ". It is left out of every package.")
  end
  Refresh()
end

local function WatchBagClicks()
  if type(hooksecurefunc) ~= "function" then return end
  local function hook(button, mouseButton)
    local ok, err = pcall(OnBagButton, button, mouseButton)
    if not ok then
      kitArm = false
      print("|cffff8080SupplyMail|r bag click: " .. tostring(err))
    end
  end
  if type(ContainerFrameItemButton_OnClick) == "function" then
    pcall(hooksecurefunc, "ContainerFrameItemButton_OnClick", hook)
  end
  if type(ContainerFrameItemButtonMixin) == "table" and type(ContainerFrameItemButtonMixin.OnClick) == "function" then
    pcall(hooksecurefunc, ContainerFrameItemButtonMixin, "OnClick", hook)
  end
  HookBagPaint()
end

local function FitButtonLabel(button)
  local font = button.GetFontString and button:GetFontString()
  if not font then return 72 end
  if font.SetFontObject and GameFontHighlight then font:SetFontObject(GameFontHighlight) end
  if font.SetWordWrap then font:SetWordWrap(false) end
  if font.SetJustifyH then font:SetJustifyH("CENTER") end
  if font.SetJustifyV then font:SetJustifyV("MIDDLE") end
  if font.ClearAllPoints then
    font:ClearAllPoints()
    font:SetPoint("LEFT", button, "LEFT", 8, 0)
    font:SetPoint("RIGHT", button, "RIGHT", -8, 0)
  end
  local width = 72
  if font.GetStringWidth then
    local ok, measured = pcall(font.GetStringWidth, font)
    if ok and type(measured) == "number" and measured > width then width = measured end
  end
  return width
end

local function PlaceEqualButtons(buttons, parent, y, edge, gap, height)
  local count = #buttons
  if count < 1 then return end
  local longest = 72
  local i
  for i = 1, count do
    local label = FitButtonLabel(buttons[i])
    if label > longest then longest = label end
  end
  local each = longest + 20
  local parentWidth = 408
  if parent == frame then parentWidth = 440 end
  if parent.GetWidth then
    local ok, measured = pcall(parent.GetWidth, parent)
    if ok and type(measured) == "number" and measured > 100 then parentWidth = measured end
  end
  local available = (parentWidth - (edge * 2) - (gap * (count - 1))) / count
  if available < each and parent == frame then
    parentWidth = (each * count) + (gap * (count - 1)) + (edge * 2)
    frame:SetWidth(parentWidth)
    available = each
  elseif available > each then
    each = available
  end
  for i = 1, count do
    local button = buttons[i]
    button:ClearAllPoints()
    button:SetSize(each, height)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", edge + ((i - 1) * (each + gap)), y)
  end
end

local function ApplyDialogChrome(dialog)
  if dialog.SetBackdrop then
    pcall(dialog.SetBackdrop, dialog, {
      bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
      edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
      tile = true,
      tileSize = 32,
      edgeSize = 32,
      insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
  end
  if dialog.SetBackdropColor then
    pcall(dialog.SetBackdropColor, dialog, 1, 1, 1, 1)
  end
end

local function BuildUI()
  frame = CreateFrame("Frame", "SupplyMailFrame", UIParent, "BackdropTemplate")
  frame:SetSize(440, 520)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  frame:SetFrameStrata("HIGH")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  ApplyDialogChrome(frame)
  TrackEscape()

  if not _G["SupplyMailFrameTitleBG"] then
    local header = frame:CreateTexture(nil, "ARTWORK")
    header:SetSize(280, 64)
    header:SetPoint("TOP", 0, 12)
    header:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
  end

  local portrait = frame:CreateTexture(nil, "OVERLAY")
  portrait:SetSize(20, 20)
  portrait:SetPoint("TOPLEFT", 18, -6)
  portrait:SetTexture("Interface\\MailFrame\\Mail-Icon")

  local drag = CreateFrame("Frame", nil, frame)
  drag:SetPoint("TOPLEFT", 70, 4)
  drag:SetPoint("TOPRIGHT", -36, 4)
  drag:SetHeight(28)
  drag:EnableMouse(true)
  drag:RegisterForDrag("LeftButton")
  drag:SetScript("OnDragStart", function() frame:StartMoving() end)
  drag:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)

  if not _G["SupplyMailFrameClose"] then
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -3, -3)
  end

  local title = _G["SupplyMailFrameTitle"]
  if not title or not title.SetText then
    title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -2)
  end
  title:SetText("SupplyMail")

  local pageLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  pageLabel:SetPoint("TOP", 0, -26)
  pageLabel:SetText("Packages")

  local packScroll = CreateFrame("ScrollFrame", nil, frame)
  packScroll:SetPoint("TOPLEFT", 16, -48)
  packScroll:SetPoint("BOTTOMRIGHT", -16, 44)
  packScroll:EnableMouseWheel(true)
  packScroll:SetScript("OnMouseWheel", function(_, delta)
    Wheel(packScroll, delta)
  end)
  if packScroll.SetClipsChildren then packScroll:SetClipsChildren(true) end
  ui.packScroll = packScroll

  local packHost = CreateFrame("Frame", nil, packScroll)
  packHost:SetSize(330, 400)
  packScroll:SetScrollChild(packHost)
  ui.packHost = packHost

  local configFrame = CreateFrame("Frame", "SupplyMailConfig", UIParent, "BackdropTemplate")
  configFrame:SetSize(440, 520)
  configFrame:SetPoint("CENTER", UIParent, "CENTER", 160, 80)
  configFrame:SetFrameStrata("DIALOG")
  if configFrame.SetFrameLevel then configFrame:SetFrameLevel(20) end
  configFrame:SetClampedToScreen(true)
  configFrame:SetMovable(true)
  configFrame:EnableMouse(true)
  ApplyDialogChrome(configFrame)
  ui.configFrame = configFrame
  local configHeader = configFrame:CreateTexture(nil, "ARTWORK")
  configHeader:SetSize(280, 64)
  configHeader:SetPoint("TOP", 0, 12)
  configHeader:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
  local configDrag = CreateFrame("Frame", nil, configFrame)
  configDrag:SetPoint("TOPLEFT", 70, 4)
  configDrag:SetPoint("TOPRIGHT", -36, 4)
  configDrag:SetHeight(28)
  configDrag:EnableMouse(true)
  configDrag:RegisterForDrag("LeftButton")
  configDrag:SetScript("OnDragStart", function() configFrame:StartMoving() end)
  configDrag:SetScript("OnDragStop", function() configFrame:StopMovingOrSizing() end)
  local configClose = CreateFrame("Button", nil, configFrame, "UIPanelCloseButton")
  configClose:SetPoint("TOPRIGHT", -3, -3)
  local configTitle = configFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  configTitle:SetPoint("TOP", 0, -2)
  configTitle:SetText("SupplyMail")
  local configLabel = configFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  configLabel:SetPoint("TOP", 0, -26)
  configLabel:SetText("Config")
  configFrame:Hide()
  if UISpecialFrames then
    UISpecialFrames[#UISpecialFrames + 1] = "SupplyMailConfig"
  end

  local mailScroll = CreateFrame("ScrollFrame", nil, configFrame)
  mailScroll:SetPoint("TOPLEFT", 16, -48)
  mailScroll:SetPoint("BOTTOMRIGHT", -16, 44)
  mailScroll:EnableMouseWheel(true)
  mailScroll:SetScript("OnMouseWheel", function(_, delta)
    Wheel(mailScroll, delta)
  end)
  if mailScroll.SetClipsChildren then mailScroll:SetClipsChildren(true) end
  ui.mailScroll = mailScroll

  local host = CreateFrame("Frame", nil, mailScroll)
  host:SetSize(408, 900)
  mailScroll:SetScrollChild(host)
  host:EnableMouseWheel(true)
  host:SetScript("OnMouseWheel", function(_, delta)
    Wheel(mailScroll, delta)
  end)
  ui.host = host
  Clip(mailScroll)
  Clip(host)

  ui.roles = {}
  ui.profs = {}

  local modeRow = CreateFrame("Frame", nil, host)
  modeRow:SetHeight(24)
  modeRow:SetPoint("TOPLEFT", host, "TOPLEFT", 4, -4)
  modeRow:SetPoint("TOPRIGHT", host, "TOPRIGHT", -4, -4)
  local profMode = CreateFrame("Button", nil, modeRow, "UIPanelButtonTemplate")
  profMode:SetPoint("TOPLEFT", modeRow, "TOPLEFT", 0, 0)
  profMode:SetPoint("BOTTOMRIGHT", modeRow, "BOTTOM", -4, 0)
  profMode:SetText("Professions")
  profMode:SetScript("OnClick", function()
    EnsureDB()
    db.mode = "profession"
    if ui.showMode then ui.showMode() end
    if ui.pushSettings then ui.pushSettings() end
    Refresh()
  end)
  Tip(profMode, "Raw gathers go to Mining, Herbalism, and Skinning. Crafting reagents go to the other six. Each has its own name.")
  local customMode = CreateFrame("Button", nil, modeRow, "UIPanelButtonTemplate")
  customMode:SetPoint("TOPLEFT", modeRow, "TOP", 4, 0)
  customMode:SetPoint("BOTTOMRIGHT", modeRow, "BOTTOMRIGHT", 0, 0)
  customMode:SetText("Custom")
  customMode:SetScript("OnClick", function()
    EnsureDB()
    db.mode = "custom"
    if ui.showMode then ui.showMode() end
    if ui.pushSettings then ui.pushSettings() end
    Refresh()
  end)
  Tip(customMode, "The five named roles, paste lists, directory, and kit.")
  ui.modeRow = modeRow
  ui.profMode = profMode
  ui.customMode = customMode

  local sentText = {
    mining = "Ore, stone, coal, and uncut gems.\nNot bars, ingots, flux, grinding stones, or weightstones.",
    herbalism = "Herbs.",
    skinning = "Raw leather and hides.\nNot cured leather. Not armor kits.",
    alchemy = "Elementals, empty vials, and oils.",
    blacksmithing = "Bars, ingots, flux, grinding stones, sharpening stones, and weightstones.",
    enchanting = "Gear that can be disenchanted, enchanting materials, and vellum.",
    engineering = "Parts, explosives, and devices.",
    leatherworking = "Cured leather.",
    tailoring = "Bolts of cloth.",
    cooking = "Raw meat, ribs, and fish that cooking uses, and spices.\nCooked food stays in your bags.",
    firstaid = "Cloth used for bandages.\nBolts of cloth stay with Tailoring.",
  }

  local profPrev
  local pi
  for pi = 1, #PROFESSIONS do
    local prof = PROFESSIONS[pi]
    local row = CreateFrame("Frame", nil, host)
    row:SetHeight(68)
    Clip(row)
    row:SetPoint("LEFT", host, "LEFT", 4, 0)
    row:SetPoint("RIGHT", host, "RIGHT", -4, 0)
    if profPrev then
      row:SetPoint("TOP", profPrev, "BOTTOM", 0, -6)
    else
      row:SetPoint("TOPLEFT", modeRow, "BOTTOMLEFT", 0, -6)
    end
    local label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", 4, -2)
    label:SetSize(118, 16)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    label:SetText(prof.label)
    label:SetTextColor(0.95, 0.88, 0.7)
    local nameBox = MakeEdit(row, 120)
    nameBox:SetPoint("TOPLEFT", 124, -1)
    nameBox:SetMaxLetters(32)
    BindBox(nameBox, "profNames", prof.key)
    Tip(nameBox, "Character who receives " .. prof.label .. ". Leave this empty to skip it.")
    local built = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    built:SetHeight(18)
    built:SetPoint("TOPLEFT", nameBox, "TOPRIGHT", 6, -1)
    built:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    built:SetText("Built in")
    if built.Disable then built:Disable() end
    Tip(built, "Profession mode chooses these itself. This is not a paste list.")
    local shown = sentText[prof.key] or ""
    local listBox = MakePaste(row, 36)
    listBox.clip:SetPoint("TOPLEFT", 4, -26)
    listBox.clip:SetPoint("BOTTOMRIGHT", -4, 2)
    listBox.filling = true
    listBox:SetText(shown)
    listBox.filling = false
    if listBox.Reflow then listBox:Reflow() end
    listBox:SetScript("OnTextChanged", function(self)
      if self.filling then return end
      if self:GetText() ~= shown then
        self.filling = true
        self:SetText(shown)
        self.filling = false
      end
      if self.Reflow then self:Reflow() end
    end)
    listBox:SetScript("OnEditFocusGained", function(self)
      self:ClearFocus()
    end)
    Tip(listBox, "What " .. prof.label .. " sends. The list is built in and stays as it is.")
    ui.profs[prof.key] = { name = nameBox, row = row }
    profPrev = row
    row:Hide()
  end
  ui.profTail = profPrev

  local previous
  local i
  for i = 1, #ROLES do
    local role = ROLES[i]
    local row = CreateFrame("Frame", nil, host)
    row:SetHeight(68)
    Clip(row)
    row:SetPoint("LEFT", host, "LEFT", 4, 0)
    row:SetPoint("RIGHT", host, "RIGHT", -4, 0)
    if previous then
      row:SetPoint("TOP", previous, "BOTTOM", 0, -6)
    else
      row:SetPoint("TOPLEFT", modeRow, "BOTTOMLEFT", 0, -6)
    end

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", 4, -2)
    label:SetSize(118, 16)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    label:SetText(role.label)
    label:SetTextColor(0.95, 0.88, 0.7)

    local nameBox = MakeEdit(row, 120)
    nameBox:SetPoint("TOPLEFT", 124, -1)
    nameBox:SetMaxLetters(32)
    BindBox(nameBox, "names", role.key)
    Tip(nameBox, "Character who receives " .. role.label .. ". Leave this empty to skip the role.")

    local def = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    def:SetHeight(18)
    def:SetPoint("TOPLEFT", nameBox, "TOPRIGHT", 6, -1)
    def:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    def:SetText(DefaultTitle(role.key))
    def:SetScript("OnClick", function()
      ApplyDefault(role.key)
    end)
    Tip(def, "Replace this box with " .. DefaultTitle(role.key) .. ".")

    local paste = MakePaste(row, 36)
    paste.clip:SetPoint("TOPLEFT", 4, -26)
    paste.clip:SetPoint("BOTTOMRIGHT", -4, 2)
    BindBox(paste, "lists", role.key)
    Tip(paste, "One item name per line. Scroll inside this box. A line matches when the item name contains it.")

    ui.roles[role.key] = { name = nameBox, paste = paste, row = row }
    previous = row
  end
  ui.customTail = previous

  local function ShowMode()
    EnsureDB()
    local prof = CurrentMode() == "profession"
    local n
    for n = 1, #PROFESSIONS do
      local row = ui.profs[PROFESSIONS[n].key].row
      if prof then row:Show() else row:Hide() end
    end
    for n = 1, #ROLES do
      local row = ui.roles[ROLES[n].key].row
      if prof then row:Hide() else row:Show() end
    end
    local anchor = prof and ui.profTail or ui.customTail
    ui.kitBlock:ClearAllPoints()
    ui.kitBlock:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)
    ui.kitBlock:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -8)
    if prof then
      profMode:SetText("Professions")
      customMode:SetText("Custom")
    end
  end
  ui.showMode = ShowMode

  local kitBlock = CreateFrame("Frame", nil, host)
  ui.kitBlock = kitBlock
  kitBlock:SetHeight(112)
  Clip(kitBlock)
  kitBlock:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -8)
  kitBlock:SetPoint("TOPRIGHT", previous, "BOTTOMRIGHT", 0, -8)

  ui.kitHeader = kitBlock:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  ui.kitHeader:SetPoint("TOPLEFT", 4, -2)
  ui.kitHeader:SetPoint("TOPRIGHT", -4, -2)
  ui.kitHeader:SetHeight(16)
  ui.kitHeader:SetJustifyH("LEFT")
  ui.kitHeader:SetWordWrap(false)
  ui.kitHeader:SetText("Kit — nothing reserved")
  ui.kitHeader:SetTextColor(0.95, 0.82, 0.45)
  Tip(ui.kitHeader, "Items you stock. A kit item is left out of every suggested package, for every role.")

  ui.kitBox = MakeEdit(kitBlock, 200)
  ui.kitBox:SetPoint("TOPLEFT", 4, -20)
  ui.kitBox:SetMaxLetters(80)
  ui.kitBox:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    AddKitFromText()
  end)
  Tip(ui.kitBox, "Full item name, or an item id. The name has to be the whole item name.")

  ui.kitAdd = CreateFrame("Button", nil, kitBlock, "UIPanelButtonTemplate")
  ui.kitAdd:SetSize(52, 20)
  ui.kitAdd:SetPoint("LEFT", ui.kitBox, "RIGHT", 6, 0)
  ui.kitAdd:SetText("Add")
  ui.kitAdd:SetScript("OnClick", function()
    AddKitFromText()
  end)

  ui.bagButton = CreateFrame("Button", nil, kitBlock, "UIPanelButtonTemplate")
  ui.bagButton:SetSize(88, 20)
  ui.bagButton:SetPoint("LEFT", ui.kitAdd, "RIGHT", 6, 0)
  ui.bagButton:SetText("From bag")
  ui.bagButton:SetScript("OnClick", function()
    ToggleBagPick()
  end)
  Tip(ui.bagButton, "Then click an item in your bags. It stays in the bag and is reserved.")

  local kitScroll = CreateFrame("ScrollFrame", nil, kitBlock)
  kitScroll:SetPoint("TOPLEFT", 4, -44)
  kitScroll:SetPoint("BOTTOMRIGHT", -4, 2)
  Clip(kitScroll)
  kitScroll:EnableMouseWheel(true)
  kitScroll:SetScript("OnMouseWheel", function(_, delta)
    Wheel(kitScroll, delta)
  end)
  ui.kitScroll = kitScroll

  local kitChild = CreateFrame("Frame", nil, kitScroll)
  kitChild:SetSize(440, 22)
  kitScroll:SetScrollChild(kitChild)
  kitChild:EnableMouseWheel(true)
  kitChild:SetScript("OnMouseWheel", function(_, delta)
    Wheel(kitScroll, delta)
  end)
  ui.kitChild = kitChild

  ui.kitEmpty = kitChild:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  ui.kitEmpty:SetPoint("TOPLEFT", 4, -2)
  ui.kitEmpty:SetHeight(16)
  ui.kitEmpty:SetWordWrap(false)
  ui.kitEmpty:SetText("Nothing reserved. Stock you want to keep goes here.")

  ui.kitRows = {}
  ui.kitRowsMade = 0
  local function EnsureKitRow(index)
    local row = ui.kitRows[index]
    if row then return row end
    row = CreateFrame("Frame", nil, kitChild)
    row:SetSize(430, 20)
    Clip(row)
    row:SetPoint("TOPLEFT", 0, -((index - 1) * 22))
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", function(_, delta)
      Wheel(kitScroll, delta)
    end)
    local remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    remove:SetSize(64, 18)
    remove:SetPoint("RIGHT", -2, 0)
    remove:SetText("Remove")
    remove:SetScript("OnClick", function()
      RemoveKitAt(row.index)
    end)
    row.remove = remove
    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", 4, 0)
    text:SetPoint("RIGHT", remove, "LEFT", -6, 0)
    text:SetHeight(16)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    text:SetTextColor(0.9, 0.84, 0.7)
    row.text = text
    ui.kitRows[index] = row
    ui.kitRowsMade = index
    return row
  end
  ui.ensureKitRow = EnsureKitRow
  local kitSlot
  for kitSlot = 1, 8 do
    EnsureKitRow(kitSlot):Hide()
  end

  local summaryBlock = CreateFrame("Frame", nil, packHost)
  summaryBlock:SetHeight(64)
  Clip(summaryBlock)
  summaryBlock:SetPoint("TOPLEFT", packHost, "TOPLEFT", 4, -4)
  summaryBlock:SetPoint("TOPRIGHT", packHost, "TOPRIGHT", -4, -4)

  ui.summary = summaryBlock:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ui.summary:SetPoint("TOPLEFT", 4, -2)
  ui.summary:SetPoint("TOPRIGHT", -4, -2)
  ui.summary:SetHeight(28)
  ui.summary:SetJustifyH("LEFT")
  ui.summary:SetJustifyV("TOP")
  ui.summary:SetWordWrap(true)
  ui.summary:SetTextColor(0.95, 0.9, 0.78)

  ui.limit = summaryBlock:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  ui.limit:SetPoint("BOTTOMLEFT", 4, 2)
  ui.limit:SetPoint("BOTTOMRIGHT", -4, 2)
  ui.limit:SetHeight(28)
  ui.limit:SetJustifyH("LEFT")
  ui.limit:SetJustifyV("BOTTOM")
  ui.limit:SetWordWrap(true)
  ui.limit:SetTextColor(0.7, 0.64, 0.5)

  local packageBlock = CreateFrame("Frame", nil, packHost)
  packageBlock:SetHeight(320)
  Clip(packageBlock)
  packageBlock:SetPoint("TOPLEFT", summaryBlock, "BOTTOMLEFT", 0, -6)
  packageBlock:SetPoint("TOPRIGHT", summaryBlock, "BOTTOMRIGHT", 0, -6)

  local header = packageBlock:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  header:SetPoint("TOPLEFT", 4, -2)
  header:SetPoint("TOPRIGHT", -4, -2)
  header:SetHeight(16)
  header:SetJustifyH("LEFT")
  header:SetWordWrap(false)
  header:SetText("Suggested packages")
  header:SetTextColor(0.95, 0.82, 0.45)

  ui.sortNote = packageBlock:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  ui.sortNote:SetPoint("TOPLEFT", 4, -20)
  ui.sortNote:SetPoint("TOPRIGHT", -4, -20)
  ui.sortNote:SetHeight(28)
  ui.sortNote:SetJustifyH("LEFT")
  ui.sortNote:SetJustifyV("TOP")
  ui.sortNote:SetWordWrap(true)
  ui.sortNote:SetText("Send mails that package. Approve all mails the first one, then click again for the next. The color bar matches that package in your bags.")
  ui.sortNote:SetTextColor(0.78, 0.72, 0.58)

  local scroll = CreateFrame("ScrollFrame", nil, packageBlock)
  scroll:SetPoint("TOPLEFT", 4, -50)
  scroll:SetPoint("BOTTOMRIGHT", -4, 2)
  Clip(scroll)
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", OnWheel)
  ui.scroll = scroll

  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(310, 80)
  scroll:SetScrollChild(child)
  child:EnableMouseWheel(true)
  child:SetScript("OnMouseWheel", OnWheel)
  ui.child = child

  ui.empty = child:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  ui.empty:SetPoint("TOPLEFT", 8, -8)
  ui.empty:SetPoint("TOPRIGHT", -8, -8)
  ui.empty:SetJustifyH("LEFT")
  ui.empty:SetText("No role has both a saved name and a matching item.")

  ui.rows = {}
  for i = 1, #PROFESSIONS do
    local row = CreateFrame("Frame", nil, child)
    row:SetSize(300, 76)
    row:SetPoint("TOPLEFT", 0, -((i - 1) * 80))
    Clip(row)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", OnWheel)

    local accent = row:CreateTexture(nil, "BACKGROUND")
    accent:SetPoint("TOPLEFT", 0, 0)
    accent:SetPoint("BOTTOMLEFT", 0, 0)
    accent:SetWidth(5)
    if accent.SetColorTexture then accent:SetColorTexture(0.8, 0.7, 0.4, 1) end
    row.accent = accent

    local who = CreateFrame("Frame", nil, row)
    who:SetSize(36, 36)
    who:SetPoint("TOPLEFT", 8, -2)
    local whoSlot = who:CreateTexture(nil, "BACKGROUND")
    whoSlot:SetAllPoints()
    whoSlot:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    row.whoSlot = whoSlot
    local whoIcon = who:CreateTexture(nil, "ARTWORK")
    whoIcon:SetPoint("TOPLEFT", 5, -5)
    whoIcon:SetPoint("BOTTOMRIGHT", -5, 5)
    whoIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.who = whoIcon

    local iconStrip = CreateFrame("Frame", nil, row)
    iconStrip:SetPoint("TOPLEFT", 48, -2)
    iconStrip:SetPoint("TOPRIGHT", -68, -2)
    iconStrip:SetHeight(36)
    Clip(iconStrip)
    row.icons = {}
    local iconIndex
    for iconIndex = 1, 12 do
      local holder = CreateFrame("Frame", nil, iconStrip)
      holder:SetSize(34, 34)
      holder:SetPoint("LEFT", (iconIndex - 1) * 36, 0)
      local slot = holder:CreateTexture(nil, "BACKGROUND")
      slot:SetAllPoints()
      slot:SetTexture("Interface\\Buttons\\UI-Quickslot2")
      holder.border = slot
      local tex = holder:CreateTexture(nil, "ARTWORK")
      tex:SetPoint("TOPLEFT", 5, -5)
      tex:SetPoint("BOTTOMRIGHT", -5, 5)
      tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      holder.tex = tex
      local count = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      count:SetPoint("BOTTOMRIGHT", -1, 1)
      holder.count = count
      holder:Hide()
      row.icons[iconIndex] = holder
    end

    local button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    button:SetSize(64, 18)
    button:SetPoint("TOPRIGHT", -2, -2)
    button:SetText("Send")
    button:SetScript("OnClick", function()
      if row.roleKey then SendRole(row.roleKey) end
    end)
    row.button = button
    Tip(button, "Mails this package to the name on Config. One click sends one letter.")

    local rowTitle = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rowTitle:SetPoint("TOPLEFT", 4, -44)
    rowTitle:SetPoint("TOPRIGHT", -4, -44)
    rowTitle:SetHeight(14)
    rowTitle:SetJustifyH("LEFT")
    rowTitle:SetWordWrap(false)
    rowTitle:SetTextColor(0.96, 0.9, 0.75)
    row.title = rowTitle

    local items = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    items:SetPoint("TOPLEFT", 4, -58)
    items:SetPoint("TOPRIGHT", -4, -58)
    items:SetHeight(16)
    items:SetJustifyH("LEFT")
    items:SetWordWrap(false)
    items:SetTextColor(0.82, 0.76, 0.64)
    row.items = items

    row:Hide()
    ui.rows[i] = row
    Clip(row)
  end

  host:SetHeight(1100)
  packHost:SetHeight(400)

  PlaceEqualButtons({ profMode, customMode }, modeRow, 0, 0, 8, 22)

  local dirFrame = CreateFrame("Frame", "SupplyMailDirectory", UIParent, "BackdropTemplate")
  dirFrame:SetSize(440, 520)
  dirFrame:SetPoint("CENTER", UIParent, "CENTER", 240, 110)
  dirFrame:SetFrameStrata("DIALOG")
  if dirFrame.SetFrameLevel then dirFrame:SetFrameLevel(40) end
  dirFrame:SetClampedToScreen(true)
  dirFrame:SetMovable(true)
  dirFrame:EnableMouse(true)
  ApplyDialogChrome(dirFrame)
  ui.dirFrame = dirFrame
  local dirHeader = dirFrame:CreateTexture(nil, "ARTWORK")
  dirHeader:SetSize(280, 64)
  dirHeader:SetPoint("TOP", 0, 12)
  dirHeader:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
  local dirDrag = CreateFrame("Frame", nil, dirFrame)
  dirDrag:SetPoint("TOPLEFT", 70, 4)
  dirDrag:SetPoint("TOPRIGHT", -36, 4)
  dirDrag:SetHeight(28)
  dirDrag:EnableMouse(true)
  dirDrag:RegisterForDrag("LeftButton")
  dirDrag:SetScript("OnDragStart", function() dirFrame:StartMoving() end)
  dirDrag:SetScript("OnDragStop", function() dirFrame:StopMovingOrSizing() end)
  local dirClose = CreateFrame("Button", nil, dirFrame, "UIPanelCloseButton")
  dirClose:SetPoint("TOPRIGHT", -3, -3)
  local dirTitle = dirFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  dirTitle:SetPoint("TOP", 0, -2)
  dirTitle:SetText("SupplyMail")
  local dirLabel = dirFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  dirLabel:SetPoint("TOP", 0, -26)
  dirLabel:SetText("Directory")
  dirFrame:Hide()
  if UISpecialFrames then
    UISpecialFrames[#UISpecialFrames + 1] = "SupplyMailDirectory"
  end

  local dirPanel = CreateFrame("Frame", nil, dirFrame)
  dirPanel:SetPoint("TOPLEFT", 16, -48)
  dirPanel:SetPoint("BOTTOMRIGHT", -16, 44)
  ui.dirPanel = dirPanel

  local dirHint = dirPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  dirHint:SetPoint("TOPLEFT", 8, -2)
  dirHint:SetPoint("TOPRIGHT", -8, -2)
  dirHint:SetJustifyH("LEFT")
  dirHint:SetText("Check a branch, then Copy. Unchecked names are left out. This window does not send mail.")
  dirHint:SetTextColor(0.85, 0.78, 0.64)

  local dirScroll = CreateFrame("ScrollFrame", nil, dirPanel)
  dirScroll:SetPoint("TOPLEFT", 0, -20)
  dirScroll:SetPoint("BOTTOMRIGHT", 0, 52)
  dirScroll:EnableMouseWheel(true)
  dirScroll:SetScript("OnMouseWheel", function(_, delta)
    Wheel(dirScroll, delta)
  end)
  ui.dirScroll = dirScroll

  local dirChild = CreateFrame("Frame", nil, dirScroll)
  dirChild:SetSize(460, 40)
  dirScroll:SetScrollChild(dirChild)
  dirChild:EnableMouseWheel(true)
  dirChild:SetScript("OnMouseWheel", function(_, delta)
    Wheel(dirScroll, delta)
  end)
  ui.dirChild = dirChild
  ui.tree = CloneTree(CATALOG)
  ui.treeRows = {}
  ui.treeRowsMade = 0

  local function VisibleNodes(nodes, depth, out)
    local i
    for i = 1, #nodes do
      local node = nodes[i]
      out[#out + 1] = { node = node, depth = depth }
      if node.children and node.open then
        VisibleNodes(node.children, depth + 1, out)
      end
    end
  end

  local function EnsureTreeRow(index)
    local row = ui.treeRows[index]
    if row then return row end
    row = CreateFrame("Frame", nil, dirChild)
    row:SetSize(450, 20)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", function(_, delta)
      Wheel(dirScroll, delta)
    end)
    local expander = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    expander:SetSize(18, 18)
    expander:SetPoint("LEFT", 0, 0)
    expander:SetText("+")
    expander:SetScript("OnClick", function()
      if row.node and row.node.children then
        row.node.open = not row.node.open
        ui.drawTree()
      end
    end)
    row.expander = expander
    local check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    check:SetSize(22, 22)
    check:SetPoint("LEFT", expander, "RIGHT", 2, 0)
    check:SetScript("OnClick", function(self)
      if row.drawing or not row.node then return end
      local on = self:GetChecked() and true or false
      ToggleAt(ui.tree, row.node, on)
      ui.drawTree()
    end)
    row.check = check
    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", check, "RIGHT", 2, 0)
    text:SetPoint("RIGHT", -4, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    text:SetTextColor(0.92, 0.86, 0.72)
    row.text = text
    ui.treeRows[index] = row
    ui.treeRowsMade = index
    return row
  end

  local function DrawTree()
    local visible = {}
    VisibleNodes(ui.tree, 0, visible)
    local i
    for i = 1, #visible do
      local entry = visible[i]
      local row = EnsureTreeRow(i)
      row.node = entry.node
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", 8 + (entry.depth * 16), -((i - 1) * 22))
      row.text:SetText(entry.node.name or "")
      if entry.node.children then
        row.expander:Show()
        if entry.node.open then row.expander:SetText("-") else row.expander:SetText("+") end
      else
        row.expander:Hide()
      end
      row.drawing = true
      row.check:SetChecked(entry.node.checked and true or false)
      row.drawing = false
      row:Show()
    end
    local made = ui.treeRowsMade or 0
    for i = #visible + 1, made do
      ui.treeRows[i].node = nil
      ui.treeRows[i]:Hide()
    end
    dirChild:SetHeight(math.max(#visible, 1) * 22 + 8)
  end
  ui.drawTree = DrawTree
  DrawTree()

  local copyBox = CreateFrame("EditBox", nil, dirPanel)
  copyBox:SetMultiLine(true)
  copyBox:SetAutoFocus(false)
  copyBox:SetFontObject(GameFontHighlightSmall)
  copyBox:SetMaxLetters(8000)
  copyBox:SetTextInsets(6, 6, 4, 4)
  copyBox:SetPoint("BOTTOMLEFT", 0, 0)
  copyBox:SetPoint("BOTTOMRIGHT", 0, 0)
  copyBox:SetHeight(48)
  copyBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  local copyBg = copyBox:CreateTexture(nil, "BACKGROUND")
  copyBg:SetAllPoints()
  copyBg:SetColorTexture(0.02, 0.02, 0.02, 0.75)
  ui.copyBox = copyBox

  ui.approve = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  ui.approve:SetSize(120, 22)
  ui.approve:SetPoint("BOTTOMLEFT", 70, 18)
  ui.approve:SetText("Approve all")
  ui.approve:SetScript("OnClick", function()
    ApproveAll()
  end)
  Tip(ui.approve, "Sends the first package still listed. One click is one letter. Click again after it goes out.")

  ui.debugButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  ui.debugButton:SetSize(100, 22)
  ui.debugButton:SetPoint("LEFT", ui.approve, "RIGHT", 6, 0)
  ui.debugButton:SetText("Copy debug")
  ui.debugButton:SetScript("OnClick", function()
    ShowDebug()
  end)
  Tip(ui.debugButton, "Copies the alt-name list and why each recipient warns. Press Ctrl+C and paste it back.")

  local debugPanel = CreateFrame("Frame", nil, frame)
  debugPanel:SetFrameStrata("DIALOG")
  debugPanel:SetPoint("BOTTOMLEFT", 12, 88)
  debugPanel:SetPoint("BOTTOMRIGHT", -12, 88)
  debugPanel:SetHeight(140)
  if debugPanel.SetClipsChildren then debugPanel:SetClipsChildren(true) end
  debugPanel:Hide()
  ui.debugPanel = debugPanel
  local debugBg = debugPanel:CreateTexture(nil, "BACKGROUND")
  debugBg:SetAllPoints()
  debugBg:SetColorTexture(0.02, 0.02, 0.02, 0.94)

  ui.debugBox = CreateFrame("EditBox", nil, debugPanel)
  ui.debugBox:SetMultiLine(true)
  ui.debugBox:SetAutoFocus(false)
  ui.debugBox:SetFontObject(GameFontHighlightSmall)
  ui.debugBox:SetMaxLetters(12000)
  ui.debugBox:SetTextInsets(6, 6, 4, 4)
  ui.debugBox:SetAllPoints()
  ui.debugBox:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
    debugPanel:Hide()
  end)

  ui.copyButton = CreateFrame("Button", nil, dirFrame, "UIPanelButtonTemplate")
  ui.copyButton:SetSize(120, 22)
  ui.copyButton:SetPoint("BOTTOMLEFT", 16, 16)
  ui.copyButton:SetText("Copy")
  ui.copyButton:SetScript("OnClick", function()
    local text = CheckedText(ui.tree)
    local count = 0
    if text ~= "" then
      local line
      for line in string.gmatch(text, "[^\n]+") do
        count = count + 1
      end
    end
    if count < 1 then
      Status("Nothing is checked. Check a name or a branch first.", true)
      return
    end
    ui.copyBox:SetText(text)
    ui.copyBox:Show()
    ui.copyBox:SetFocus()
    ui.copyBox:HighlightText()
    if type(CopyToClipboard) == "function" then
      local ok = pcall(CopyToClipboard, text)
      if ok then
        Status("Copied " .. tostring(count) .. " names. Paste them into a role box on Config. Nothing was sent.")
        return
      end
    end
    Status("Press Ctrl+C to copy " .. tostring(count) .. " names, then paste them into a role box. Nothing was sent.", true)
  end)
  Tip(ui.copyButton, "Copies the checked item names, one per line. Unchecked names are not copied. This does not send mail.")

  ui.configButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  ui.configButton:SetSize(80, 22)
  ui.configButton:SetPoint("LEFT", ui.debugButton, "RIGHT", 6, 0)
  ui.configButton:SetText("Config")
  ui.configButton:SetScript("OnClick", function()
    configFrame:Show()
  end)
  Tip(ui.configButton, "Opens names, lists, and the kit in their own window. The package list stays open.")

  ui.dirButton = CreateFrame("Button", nil, configFrame, "UIPanelButtonTemplate")
  ui.dirButton:SetSize(100, 22)
  ui.dirButton:SetPoint("BOTTOMLEFT", 16, 16)
  ui.dirButton:SetText("Directory")
  ui.dirButton:SetScript("OnClick", function()
    dirFrame:Show()
  end)
  Tip(ui.dirButton, "Opens the item directory in its own window. It does not send mail.")

  local guide = CreateFrame("Frame", "SupplyMailGuide", UIParent, "BackdropTemplate")
  guide:SetSize(440, 280)
  guide:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
  guide:SetFrameStrata("DIALOG")
  if guide.SetFrameLevel then guide:SetFrameLevel(60) end
  guide:SetClampedToScreen(true)
  guide:SetMovable(true)
  guide:EnableMouse(true)
  ApplyDialogChrome(guide)
  local guideHeader = guide:CreateTexture(nil, "ARTWORK")
  guideHeader:SetSize(280, 64)
  guideHeader:SetPoint("TOP", 0, 12)
  guideHeader:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
  local guideTitle = guide:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  guideTitle:SetPoint("TOP", 0, -2)
  guideTitle:SetText("SupplyMail")
  local guideLabel = guide:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  guideLabel:SetPoint("TOP", 0, -26)
  guideLabel:SetText("Guide")
  local guideClose = CreateFrame("Button", nil, guide, "UIPanelCloseButton")
  guideClose:SetPoint("TOPRIGHT", -3, -3)
  local guideBody = guide:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  guideBody:SetPoint("TOPLEFT", 24, -52)
  guideBody:SetPoint("TOPRIGHT", -24, -52)
  guideBody:SetJustifyH("LEFT")
  guideBody:SetJustifyV("TOP")
  guideBody:SetWordWrap(true)
  guideBody:SetHeight(150)
  local guideSteps = {
    "SupplyMail sends one package each time you click. Approve all sends the first package. After that letter goes out, click again for the next.",
    "Open Config once and type who receives each list. Choose Professions or Custom. Those names stay for every character on this account.",
    "Packaging is automatic. SupplyMail reads your bags and lists what matches. You do not pick the stacks yourself.",
    "Put items you want to keep on the kit. Kit items are never mailed. Soulbound items and anything you have equipped are never mailed.",
    "A package for the character you are logged in on stays at the bottom of the list. SupplyMail does not mail that character.",
    "At a mailbox, click Approve all. That is the send. One package per click.",
  }
  local guideStep = 1
  local guideBack = CreateFrame("Button", nil, guide, "UIPanelButtonTemplate")
  guideBack:SetSize(80, 22)
  guideBack:SetPoint("BOTTOMLEFT", 16, 16)
  guideBack:SetText("Back")
  local guideNext = CreateFrame("Button", nil, guide, "UIPanelButtonTemplate")
  guideNext:SetSize(80, 22)
  guideNext:SetPoint("BOTTOMRIGHT", -16, 16)
  guideNext:SetText("Next")
  local function ShowGuideStep()
    guideBody:SetText(guideSteps[guideStep] or "")
    if guideStep <= 1 then guideBack:Disable() else guideBack:Enable() end
    if guideStep >= #guideSteps then
      guideNext:SetText("Done")
    else
      guideNext:SetText("Next")
    end
  end
  local function OpenGuide()
    guideStep = 1
    ShowGuideStep()
    guide:Show()
  end
  ui.openGuide = OpenGuide
  guideBack:SetScript("OnClick", function()
    if guideStep > 1 then
      guideStep = guideStep - 1
      ShowGuideStep()
    end
  end)
  guideNext:SetScript("OnClick", function()
    if guideStep >= #guideSteps then
      EnsureDB()
      db.seenWelcome = true
      guide:Hide()
      return
    end
    guideStep = guideStep + 1
    ShowGuideStep()
  end)
  guideClose:SetScript("OnClick", function()
    EnsureDB()
    db.seenWelcome = true
    guide:Hide()
  end)
  guide:Hide()
  local guideButton = CreateFrame("Button", nil, configFrame, "UIPanelButtonTemplate")
  guideButton:SetSize(80, 22)
  guideButton:SetPoint("LEFT", ui.dirButton, "RIGHT", 8, 0)
  guideButton:SetText("Guide")
  guideButton:SetScript("OnClick", OpenGuide)
  Tip(guideButton, "Opens the walkthrough again.")

  local settingsPanel = CreateFrame("Frame", "SupplyMailSettingsPanel", UIParent)
  settingsPanel:Hide()
  local settingsScroll = CreateFrame("ScrollFrame", nil, settingsPanel)
  settingsScroll:SetAllPoints()
  local settingsChild = CreateFrame("Frame", nil, settingsScroll)
  settingsChild:SetSize(420, 1600)
  settingsScroll:SetScrollChild(settingsChild)
  settingsScroll:EnableMouseWheel(true)
  settingsScroll:SetScript("OnMouseWheel", function(_, delta)
    Wheel(settingsScroll, delta)
  end)
  ui.setFields = {}
  local settingsY = -8
  local function SettingsLabel(text)
    local fs = settingsChild:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", 8, settingsY)
    fs:SetText(text)
    settingsY = settingsY - 18
  end
  SettingsLabel("Mode")
  local setProf = CreateFrame("Button", nil, settingsChild, "UIPanelButtonTemplate")
  setProf:SetSize(140, 22)
  setProf:SetPoint("TOPLEFT", 8, settingsY)
  local setCustom = CreateFrame("Button", nil, settingsChild, "UIPanelButtonTemplate")
  setCustom:SetSize(140, 22)
  setCustom:SetPoint("LEFT", setProf, "RIGHT", 8, 0)
  setCustom:SetText("Custom")
  setProf:SetText("Professions")
  settingsY = settingsY - 30
  local function UseMode(mode)
    if ui.settingsFilling then return end
    EnsureDB()
    db.mode = mode
    if ui.showMode then ui.showMode() end
    if ui.pushSettings then ui.pushSettings() end
    Refresh()
  end
  setProf:SetScript("OnClick", function() UseMode("profession") end)
  setCustom:SetScript("OnClick", function() UseMode("custom") end)
  SettingsLabel("Profession recipients")
  local pi
  for pi = 1, #PROFESSIONS do
    local key = PROFESSIONS[pi].key
    SettingsLabel(PROFESSIONS[pi].label)
    local box = MakeEdit(settingsChild, 260)
    box:SetPoint("TOPLEFT", 8, settingsY)
    settingsY = settingsY - 26
    box:SetScript("OnTextChanged", function(self)
      if ui.settingsFilling or uiLock then return end
      EnsureDB()
      db.profNames[key] = Trim(self:GetText() or "")
      FillBoxes()
      Refresh()
    end)
    ui.setFields["prof:" .. key] = box
  end
  SettingsLabel("Custom recipients and include lists")
  local ri
  for ri = 1, #ROLES do
    local key = ROLES[ri].key
    SettingsLabel(ROLES[ri].label .. " name")
    local nameBox = MakeEdit(settingsChild, 260)
    nameBox:SetPoint("TOPLEFT", 8, settingsY)
    settingsY = settingsY - 26
    nameBox:SetScript("OnTextChanged", function(self)
      if ui.settingsFilling or uiLock then return end
      EnsureDB()
      db.names[key] = Trim(self:GetText() or "")
      FillBoxes()
      Refresh()
    end)
    ui.setFields["name:" .. key] = nameBox
    SettingsLabel(ROLES[ri].label .. " include list")
    local listBox = MakePaste(settingsChild, 48)
    listBox.clip:SetPoint("TOPLEFT", settingsChild, "TOPLEFT", 8, settingsY)
    listBox.clip:SetPoint("RIGHT", settingsChild, "RIGHT", -16, 0)
    settingsY = settingsY - 56
    listBox:SetScript("OnTextChanged", function(self)
      if self.Reflow then self:Reflow() end
      if ui.settingsFilling or uiLock then return end
      EnsureDB()
      db.lists[key] = self:GetText() or ""
      FillBoxes()
      Refresh()
    end)
    ui.setFields["list:" .. key] = listBox
  end
  SettingsLabel("Kit, one item name or id per line")
  local kitBox = MakePaste(settingsChild, 72)
  kitBox.clip:SetPoint("TOPLEFT", settingsChild, "TOPLEFT", 8, settingsY)
  kitBox.clip:SetPoint("RIGHT", settingsChild, "RIGHT", -16, 0)
  settingsY = settingsY - 80
  kitBox:SetScript("OnTextChanged", function(self)
    if self.Reflow then self:Reflow() end
    if ui.settingsFilling or uiLock then return end
    EnsureDB()
    local nextKit = {}
    local line
    for line in string.gmatch(self:GetText() or "", "[^\n]+") do
      local trimmed = Trim(line)
      if trimmed ~= "" then
        local id = tonumber(string.match(trimmed, "^(%d+)"))
        local name = trimmed
        if id then
          name = Trim(string.gsub(trimmed, "^%d+%s*", ""))
          if name == "" then name = LookupNameByID(id) or "" end
        end
        nextKit[#nextKit + 1] = { id = id, name = name }
      end
    end
    db.kit = NormalizeKitList(nextKit)
    FillBoxes()
    Refresh()
  end)
  ui.setFields.kit = kitBox
  settingsChild:SetHeight(math.abs(settingsY) + 40)
  ui.pushSettings = function()
    if not ui.setFields then return end
    EnsureDB()
    ui.settingsFilling = true
    local i
    for i = 1, #PROFESSIONS do
      local key = PROFESSIONS[i].key
      local box = ui.setFields["prof:" .. key]
      if box then box:SetText(db.profNames[key] or "") end
    end
    for i = 1, #ROLES do
      local key = ROLES[i].key
      local box = ui.setFields["name:" .. key]
      if box then box:SetText(db.names[key] or "") end
      local listBox = ui.setFields["list:" .. key]
      if listBox then
        listBox:SetText(db.lists[key] or "")
        if listBox.Reflow then listBox:Reflow() end
      end
    end
    local kitLines = {}
    for i = 1, #db.kit do
      local entry = db.kit[i]
      if entry.id and entry.name and entry.name ~= "" then
        kitLines[#kitLines + 1] = tostring(entry.id) .. " " .. entry.name
      elseif entry.name and entry.name ~= "" then
        kitLines[#kitLines + 1] = entry.name
      elseif entry.id then
        kitLines[#kitLines + 1] = tostring(entry.id)
      end
    end
    if ui.setFields.kit then
      ui.setFields.kit:SetText(table.concat(kitLines, "\n"))
      if ui.setFields.kit.Reflow then ui.setFields.kit:Reflow() end
    end
    ui.settingsFilling = false
  end
  settingsPanel.OnRefresh = function()
    if ui.pushSettings then ui.pushSettings() end
  end
  if Settings and type(Settings.RegisterCanvasLayoutCategory) == "function" and type(Settings.RegisterAddOnCategory) == "function" then
    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, settingsPanel, "SupplyMail")
    if ok and category then
      pcall(Settings.RegisterAddOnCategory, category)
    end
  end


  ui.status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ui.status:SetPoint("BOTTOMLEFT", 16, 12)
  ui.status:SetPoint("BOTTOMRIGHT", -16, 12)
  ui.status:SetHeight(36)
  ui.status:SetJustifyH("LEFT")
  ui.status:SetJustifyV("TOP")
  ui.status:SetWordWrap(true)
  ui.status:SetTextColor(0.95, 0.9, 0.78)
  ui.status:SetText("Open a mailbox. Nothing sends until you click.")

  configFrame:SetScript("OnShow", function()
    if ui.profMode and ui.customMode and ui.modeRow then
      PlaceEqualButtons({ ui.profMode, ui.customMode }, ui.modeRow, 0, 0, 8, 22)
    end
  end)
  frame:SetScript("OnHide", function()
    kitArm = false
  end)
  frame:Hide()
end

local function Boot()
  if booted then return end
  booted = true
  EnsureDB()
  if not boxesFilled then
    FillBoxes()
    boxesFilled = true
  end
  if wantShow and frame then
    frame:Show()
  end
  if frame then
    frame:Show()
  end
  RequestAccountAlts()
  Refresh()
  if db.seenWelcome ~= true and ui.openGuide then
    ui.openGuide()
  end
  if print then
    print("|cffd7b56dSupplyMail|r 1.10.14 loaded. Type /supplymail if the window is closed.")
  end
end

local function OnMailboxOpened()
  mailFlag = true
  if not booted then
    wantShow = true
    return
  end
  if frame then
    frame:Show()
    Refresh()
  end
end

local function OnMailboxClosed()
  mailFlag = false
  ClearBagColors()
  if inflight or confirmOpen then
    inflight = nil
    confirmOpen = false
    Status("The mailbox closed. Check your bags before you send again.", true)
  end
  if frame and frame:IsShown() then
    Refresh()
  end
end

local handlers = {}

handlers.ADDON_LOADED = function(name)
  if name == "DataStore" then
    RequestAccountAlts()
    return
  end
  if name ~= "SupplyMail" then return end
  Boot()
end

handlers.MAIL_SHOW = function()
  OnMailboxOpened()
end

handlers.MAIL_CLOSED = function()
  OnMailboxClosed()
end

handlers.PLAYER_INTERACTION_MANAGER_FRAME_SHOW = function(kind)
  if kind == MailInteractionType() then
    OnMailboxOpened()
  end
end

handlers.PLAYER_INTERACTION_MANAGER_FRAME_HIDE = function(kind)
  if kind == MailInteractionType() then
    OnMailboxClosed()
  end
end

handlers.MAIL_SEND_SUCCESS = function()
  inflight = nil
  confirmOpen = false
  NoteMailSent()
  statusUntil = 0
  Refresh()
  Status(SessionLine())
end

handlers.MAIL_FAILED = function()
  pendingCredit = nil
  ClearHeld()
  inflight = nil
  confirmOpen = false
  ClearComposition()
  Status("The mailbox refused that letter. Nothing else was sent.", true)
  Refresh()
end

handlers.SECURE_TRANSFER_CONFIRM_SEND_MAIL = function()
  confirmOpen = true
  Status("The game wants you to confirm this letter. Accept or cancel that window. SupplyMail will not press it, and it will not send another letter.", true)
end

handlers.SECURE_TRANSFER_CANCEL = function()
  if not inflight and not confirmOpen then return end
  confirmOpen = false
  inflight = nil
  ClearHeld()
  ClearComposition()
  Status("That letter was cancelled. Items should be back in your bags. Nothing else was sent.", true)
  Refresh()
end

handlers.BAG_UPDATE_DELAYED = function()
  paintAt = 0
  PaintBags()
  if frame and frame:IsShown() then
    Refresh()
  end
end

handlers.MAIL_SEND_INFO_UPDATE = function()
  if frame and frame:IsShown() then
    Refresh()
  end
end

handlers.UI_ERROR_MESSAGE = function(a, b)
  if not inflight then return end
  if GetTime() - (inflight.at or 0) > 4 then return end
  local message = b
  if type(a) == "string" then message = a end
  message = Plain(message)
  if type(message) == "string" and message ~= "" then
    Status(message, true)
  end
end

BuildUI()
WatchBagClicks()

local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(_, event, ...)
  local fn = handlers[event]
  if not fn then return end
  local ok, err = pcall(fn, ...)
  if not ok then
    print("|cffff8080SupplyMail|r " .. tostring(event) .. ": " .. tostring(err))
  end
end)
eventFrame:SetScript("OnUpdate", function(_, elapsed)
  acc = acc + (elapsed or 0)
  if acc < 0.25 then return end
  acc = 0
  if awaitMail and GetTime and GetTime() - awaitMailAt > 3 then
    awaitMail = false
  end
  if not inflight or confirmOpen or sending then return end
  if GetTime() - inflight.at > 12 then
    inflight = nil
    ClearHeld()
    Status("The mailbox did not answer. Click again if that letter still needs sending.", true)
    Refresh()
  end
end)

local watch = {
  "ADDON_LOADED",
  "MAIL_SHOW",
  "MAIL_CLOSED",
  "MAIL_SEND_SUCCESS",
  "MAIL_FAILED",
  "MAIL_SEND_INFO_UPDATE",
  "PLAYER_INTERACTION_MANAGER_FRAME_SHOW",
  "PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
  "SECURE_TRANSFER_CONFIRM_SEND_MAIL",
  "SECURE_TRANSFER_CANCEL",
  "BAG_UPDATE_DELAYED",
  "UI_ERROR_MESSAGE",
}
local w
for w = 1, #watch do
  pcall(eventFrame.RegisterEvent, eventFrame, watch[w])
end

SLASH_SUPPLYMAIL1 = "/supplymail"
SlashCmdList.SUPPLYMAIL = function(msg)
  if type(msg) == "string" and string.lower(Trim(msg)) == "guide" then
    if ui.openGuide then ui.openGuide() end
    return
  end
  if type(msg) == "string" and (string.lower(Trim(msg)) == "trace" or string.lower(Trim(msg)) == "debug") then
    ShowDebug()
    return
  end
  if not booted then
    wantShow = true
    if frame then
      if frame:IsShown() then
        frame:Hide()
      else
        frame:Show()
      end
    end
    return
  end
  if not frame then return end
  if frame:IsShown() then
    frame:Hide()
  else
    frame:Show()
    Refresh()
  end
end

-- Plain snapshot for dev/preview.html. The harness writes it. The game server is not involved.
function SupplyMailPreview()
  if not booted then return nil end
  EnsureDB()
  local extras = BuildExtras()
  local kitIds, kitNames = KitIndex(db.kit)
  local packages = Scan()
  local legend = {}
  local i
  for i = 1, #ROLES do
    local role = ROLES[i]
    local color = ROLE_COLOR[role.key]
    legend[i] = { key = role.key, label = role.label, r = color[1], g = color[2], b = color[3] }
  end
  local outPackages = {}
  for i = 1, #packages do
    local package = packages[i]
    local color = ROLE_COLOR[package.key]
    local items = {}
    local s
    for s = 1, #package.slots do
      local slot = package.slots[s]
      items[s] = {
        name = slot.name,
        count = slot.count,
        bag = slot.bag,
        slot = slot.slot,
      }
    end
    outPackages[i] = {
      key = package.key,
      label = package.label,
      recipient = package.recipient,
      r = color[1],
      g = color[2],
      b = color[3],
      items = items,
    }
  end
  local outBags = {}
  local bag
  for bag = 0, 5 do
    local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
    n = ok and tonumber(Plain(n)) or 0
    if n and n > 0 then
      if n > 32 then n = 32 end
      local slots = {}
      local slotIndex
      for slotIndex = 1, n do
        local item = ReadSlot(bag, slotIndex)
        local role = nil
        local color = nil
        if MailboxOpen() then
          role = item and RoleFor(item, extras, kitIds, kitNames) or nil
          color = role and ROLE_COLOR[role] or nil
        end
        slots[slotIndex] = {
          slot = slotIndex,
          name = item and item.name or "",
          count = item and item.count or 0,
          role = role or "",
          colored = color and true or false,
          r = color and color[1] or 0,
          g = color and color[2] or 0,
          b = color and color[3] or 0,
        }
      end
      outBags[#outBags + 1] = { bag = bag, slots = slots }
    end
  end
  return {
    version = "1.10.14",
    alts = AccountAlts(),
    sortNote = "Send mails one package. Approve all mails the first package, then click again for the next.",
    legend = legend,
    packages = outPackages,
    bags = outBags,
  }
end
