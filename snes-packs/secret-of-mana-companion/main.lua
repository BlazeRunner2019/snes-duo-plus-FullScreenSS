-- Secret of Mana (USA) companion: where you are, the party's levels, HP, MP and experience, and on a hero's
-- page their stats, gear, action grid, weapon and magic levels; a gear page (all the armor you own and who
-- wears it), a weapons page (each weapon's forged form and who holds it) and an items page (consumables,
-- Mana seeds, money).
--
-- Reads work RAM only (bank $7E). Addresses: the SFC Development Wiki's Seiken Densetsu 2 page, Data
-- Crystal's Secret of Mana RAM map and Moppleton's Secret of Mana Randomizer. See NOTES.md.

local PLACES = pack.require("places")

local W = 0x7E0000
local function u8(a) return mem.u8(W + a) end
local function u16(a) return mem.u16(W + a) end
local function u24(a) return mem.u16(W + a) | (mem.u8(W + a + 2) << 16) end

-- One 0x200-byte block per hero, the boy's first. Offsets inside a block:
local BLOCKS = { 0xE000, 0xE200, 0xE400 }
local GRAPHIC = 0x180 -- 0x80 boy, 0x81 girl, 0x82 sprite
local LEVEL, HP, MAX_HP, MP, MAX_MP = 0x181, 0x182, 0x184, 0x186, 0x187
local STR, AGI, CON, INT, WIS = 0x188, 0x189, 0x18A, 0x18B, 0x18C
local EXP = 0x18D -- 3 bytes
local HIT, ATTACK, EVADE, DEFENSE, MDEFENSE = 0x197, 0x198, 0x1A4, 0x1A5, 0x1A8
local WEAPON_LEVELS, WEAPON_SKILL = 0x1C0, 0x1D0 -- 4 bytes of two nibbles; 8 bytes of 0-99
local MAGIC_LEVELS, MAGIC_SKILL = 0x1C4, 0x1D8
local WEAPON_TYPE = 0x1E4 -- 0 glove ... 7 javelin
local HEAD, BODY, ARMS = 0x1E0, 0x1E1, 0x1E2 -- equipped armor ids
local MONEY = 0xCC6A -- 3 bytes
local MAP_NUMBER = 0x00DC -- u16: the map the party is on (its last exit's destination)
local GEAR = { head = 0xCC24, body = 0xCC30, arms = 0xCC3C } -- 12 slots each, 0xFF ends the list
local CONSUMABLES = 0xCC48 -- 11 slots: count << 5 | item, 0xFF ends the list
local FORGE = 0xCC54 -- one byte per weapon type, glove first: forged level 0-8
local GRID = 0xCC7A -- one byte per hero (boy, girl, sprite): action grid cell 0-15
local SEEDS = 0xCF90 -- 8 bytes, non-zero once the seed is in hand

local HEROES = {
  [0x80] = { name = "Boy", role = "Sword", color = "#d9634c" },
  [0x81] = { name = "Girl", role = "Healer", color = "#e07fb0" },
  [0x82] = { name = "Sprite", role = "Black magic", color = "#6fa8dc" },
}

-- In the order of the nibbles: byte 0 high, byte 0 low, byte 1 high, ...
local WEAPONS = { "Glove", "Sword", "Axe", "Spear", "Whip", "Bow", "Boomerang", "Javelin" }
local SPIRITS = { "Gnome", "Undine", "Salamando", "Sylphid", "Luna", "Dryad", "Shade", "Wisp" }
-- The girl and the sprite each learn all but one: Wisp is hers, Shade his.
local KNOWS = {
  [0x81] = { Shade = false },
  [0x82] = { Wisp = false },
}

local HERO_INDEX = { [0x80] = 0, [0x81] = 1, [0x82] = 2 }

-- Armor ids: headgear 0x01-0x14, body armor 0x16-0x29, armwear 0x2B-0x3E (0x00, 0x15, 0x2A: nothing worn).
local HEADGEAR = { "Bandanna", "Hair Ribbon", "Rabite Cap", "Head Gear", "Quill Cap", "Steel Cap", "Golden Tiara",
  "Raccoon Cap", "Quilted Hood", "Tiger Cap", "Circlet", "Ruby Armet", "Unicorn Helm", "Dragon Helm", "Duck Helm",
  "Needle Helm", "Cockatrice Cap", "Amulet Helm", "Griffin Helm", "Faerie Crown" }
local BODY_ARMOR = { "Overalls", "Kung Fu Suit", "Midge Robe", "Chain Vest", "Spiky Suit", "Kung Fu Dress",
  "Fancy Overalls", "Chest Guard", "Golden Vest", "Ruby Vest", "Tiger Suit", "Tiger Bikini", "Magical Armor",
  "Tortoise Mail", "Flower Suit", "Battle Suit", "Vestguard", "Vampire Cape", "Power Suit", "Faerie Cloak" }
local ARMWEAR = { "Wristband", "Elbow Pad", "Power Wrist", "Cobra Bracelet", "Wolf's Band", "Silver Band",
  "Golem Ring", "Frosty Ring", "Ivy Amulet", "Gold Bracelet", "Shield Ring", "Lazuli Ring", "Guardian Ring",
  "Gauntlet", "Ninja Gloves", "Dragon Ring", "Watcher Ring", "Imp's Ring", "Amulet Ring", "Faerie's Ring" }

local function armorName(id)
  if id >= 0x01 and id <= 0x14 then return HEADGEAR[id] end
  if id >= 0x16 and id <= 0x29 then return BODY_ARMOR[id - 0x15] end
  if id >= 0x2B and id <= 0x3E then return ARMWEAR[id - 0x2A] end
  return nil
end

-- Each weapon's nine forms, forged level 0 to 8.
local FORMS = {
  { "Spiked Knuckle", "Power Glove", "Moogle Claw", "Chakra Hand", "Heavy Glove", "Hyper Fist", "Griffin Claw",
    "Dragon Claw", "Aura Glove" },
  { "Rusty Sword", "Broad Sword", "Herald Sword", "Claymore", "Excalibur", "Masamune", "Gigas Sword",
    "Dragon Buster", "Mana Sword" },
  { "Watts' Axe", "Lode Axe", "Stout Axe", "Battle Axe", "Golden Axe", "Were-Buster", "Great Axe", "Gigas Axe",
    "Doom Axe" },
  { "Spear", "Heavy Spear", "Sprite's Spear", "Partisan", "Halberd", "Oceanid Spear", "Gigas Lance",
    "Dragon Lance", "Daedalus Lance" },
  { "Whip", "Black Whip", "Backhand Whip", "Chain Whip", "Flail of Hope", "Morning Star", "Hammer Flail",
    "Nimbus Chain", "Gigas Flail" },
  { "Chobin's Bow", "Short Bow", "Long Bow", "Great Bow", "Bow of Hope", "Elfin Bow", "Wing Bow", "Doom Bow",
    "Garuda Buster" },
  { "Boomerang", "Chakram", "Lode Boomerang", "Rising Sun", "Red Cleaver", "Cobra Shuttle", "Frizbar",
    "Shuriken", "Ninja's Trump" },
  { "Pole Dart", "Javelin", "Light Trident", "Lode Javelin", "Fork of Hope", "Imp's Fork", "Elf's Harpoon",
    "Dragon Dart", "Valkyrian" },
}

local ITEM_NAMES = { [0] = "Candy", "Chocolate", "Royal Jam", "Faerie Walnut", "Medical Herb", "Cup of Wishes",
  "Magic Rope", "Flammie Drum", "Moogle Belt", "Midge Mallet", "Barrel" }
local SEED_NAMES = { "Water", "Earth", "Wind", "Fire", "Light", "Dark", "Moon", "Tree" }

-- The action grid: 4 x 4, left to right then top to bottom; the top left is the most aggressive, the bottom
-- right (the game's default) the most cautious.
local function grid(cell)
  local cells = {}
  for i = 0, 15 do cells[#cells + 1] = { on = i == cell } end
  local col, row = cell % 4, cell // 4
  local stance = ({ "Charges in", "Moves in", "Holds back", "Keeps away" })[col + 1]
  local attack = ({ "attacks at once", "attacks often", "attacks when charged", "waits to fully charge" })[row + 1]
  return { cells = cells, text = stance .. ", " .. attack }
end

local function nibbles(base, count, i)
  local byte = u8(base + (i - 1) // 2)
  if (i - 1) % 2 == 0 then return byte >> 4 end
  return byte & 0x0F
end

local function hero(slot)
  local b = BLOCKS[slot]
  local graphic = u8(b + GRAPHIC)
  local info = HEROES[graphic]
  local maxHp = u16(b + MAX_HP)
  if not info or maxHp < 1 or maxHp > 999 then return nil end
  local hp = u16(b + HP)
  return {
    slot = slot, graphic = graphic, b = b,
    name = info.name, role = info.role, color = info.color,
    level = u8(b + LEVEL),
    hp = hp, maxHp = maxHp,
    mp = u8(b + MP), maxMp = u8(b + MAX_MP),
    hasMp = u8(b + MAX_MP) > 0,
    exp = u24(b + EXP),
    down = hp == 0,
    low = hp > 0 and hp * 4 <= maxHp,
  }
end

local function detail(h)
  local b = h.b
  local weapons = {}
  local equipped = u8(b + WEAPON_TYPE)
  for i, name in ipairs(WEAPONS) do
    local level = nibbles(b + WEAPON_LEVELS, 8, i)
    local skill = u8(b + WEAPON_SKILL + i - 1)
    weapons[#weapons + 1] = {
      name = name, level = level, skill = skill,
      text = string.format("Lv %d · %d%%", level, math.min(skill, 99)),
      equipped = (i - 1) == equipped,
    }
  end
  local magic = {}
  local knows = KNOWS[h.graphic]
  if knows then
    for i, name in ipairs(SPIRITS) do
      if knows[name] ~= false then
        local level = nibbles(b + MAGIC_LEVELS, 8, i)
        local skill = u8(b + MAGIC_SKILL + i - 1)
        magic[#magic + 1] = { name = name, level = level, skill = skill,
          text = string.format("Lv %d · %d%%", level, math.min(skill, 99)) }
      end
    end
  end
  local weaponType = equipped & 7
  local forged = u8(FORGE + weaponType) & 0x3F
  local gridCell = u8(GRID + HERO_INDEX[h.graphic]) & 0x0F
  return {
    name = h.name, role = h.role, color = h.color, level = h.level,
    hp = h.hp, maxHp = h.maxHp, mp = h.mp, maxMp = h.maxMp, hasMp = h.hasMp,
    exp = h.exp,
    weapon = forged <= 8 and FORMS[weaponType + 1][forged + 1] or WEAPONS[weaponType + 1],
    gear = {
      { slot = "Head", name = armorName(u8(b + HEAD)) or "--" },
      { slot = "Body", name = armorName(u8(b + BODY)) or "--" },
      { slot = "Arms", name = armorName(u8(b + ARMS)) or "--" },
    },
    grid = grid(gridCell),
    stats = {
      { name = "Strength", value = u8(b + STR) },
      { name = "Agility", value = u8(b + AGI) },
      { name = "Constitution", value = u8(b + CON) },
      { name = "Intelligence", value = u8(b + INT) },
      { name = "Wisdom", value = u8(b + WIS) },
    },
    combat = {
      { name = "Attack", value = u16(b + ATTACK) },
      { name = "Defense", value = u16(b + DEFENSE) },
      { name = "Magic def.", value = u16(b + MDEFENSE) },
      { name = "Hit", value = u8(b + HIT) .. "%" },
      { name = "Evade", value = u8(b + EVADE) .. "%" },
    },
    weapons = weapons,
    magic = magic,
    hasMagic = #magic > 0,
  }
end

local function placeName()
  local map = u16(MAP_NUMBER)
  local p = PLACES[map]
  if type(p) == "table" then return "Boss: " .. p.boss end
  return p or ""
end

local function gearList(base, names)
  local out = {}
  for i = 0, 11 do
    local v = u8(base + i)
    if v == 0xFF then break end
    local name = armorName(v & 0x3F)
    if name then
      local who = v >> 6
      out[#out + 1] = { name = name, worn = who ~= 0, who = ({ "", "Boy", "Girl", "Sprite" })[who + 1] }
    end
  end
  if #out == 0 then out[1] = { name = "Nothing yet", worn = false, who = "" } end
  return out
end

local function weaponList(party)
  local holders = {}
  for _, h in ipairs(party) do
    local t = u8(h.b + WEAPON_TYPE) & 7
    holders[t] = holders[t] and (holders[t] .. " " .. h.name) or h.name
  end
  local out = {}
  for t = 0, 7 do
    local forged = u8(FORGE + t) & 0x3F
    local owned = forged <= 8
    out[#out + 1] = {
      kind = WEAPONS[t + 1]:upper(),
      name = owned and FORMS[t + 1][forged + 1] or "Not found",
      level = owned and ("Lv " .. forged) or "",
      owned = owned, missing = not owned,
      who = holders[t] or "",
    }
  end
  return out
end

local function inventory()
  local items = {}
  for i = 0, 10 do
    local v = u8(CONSUMABLES + i)
    if v == 0xFF then break end
    local name = ITEM_NAMES[v & 0x1F]
    if name then items[#items + 1] = { name = name, count = v >> 5, none = v >> 5 == 0 } end
  end
  local seeds, count = {}, 0
  for i, name in ipairs(SEED_NAMES) do
    local has = u8(SEEDS + i - 1) ~= 0
    if has then count = count + 1 end
    seeds[#seeds + 1] = { name = name, has = has }
  end
  return items, seeds, count
end

function update(ui)
  ui = ui or {}
  local party = {}
  for slot = 1, #BLOCKS do
    local h = hero(slot)
    if h then party[#party + 1] = h end
  end
  if #party == 0 then
    return { ready = false, waiting = "Start or load a game" }
  end

  local page = ui.page or "party"
  local out = {
    ready = true,
    money = u24(MONEY),
    place = placeName(),
    party = {},
    tabs = {
      { name = "PARTY", page = "party", on = page == "party" or page == "hero" },
      { name = "GEAR", page = "gear", on = page == "gear" },
      { name = "WEAPONS", page = "weapons", on = page == "weapons" },
      { name = "ITEMS", page = "items", on = page == "items" },
    },
  }
  for i, h in ipairs(party) do
    out.party[i] = {
      name = h.name, role = h.role, color = h.color, level = h.level,
      hp = h.hp, maxHp = h.maxHp, mp = h.mp, maxMp = h.maxMp, hasMp = h.hasMp,
      exp = h.exp, down = h.down, low = h.low,
    }
  end

  if page == "hero" and ui.selected then
    local h = party[(tonumber(ui.selected) or 0) + 1]
    if h then out.detail = detail(h) end
  elseif page == "gear" then
    out.gear = {
      { title = "HEAD", items = gearList(GEAR.head) },
      { title = "BODY", items = gearList(GEAR.body) },
      { title = "ARMS", items = gearList(GEAR.arms) },
    }
  elseif page == "weapons" then
    out.weapons = weaponList(party)
  elseif page == "items" then
    out.items, out.seeds, out.seedCount = inventory()
    out.seedText = out.seedCount .. "/8"
  end
  return out
end
