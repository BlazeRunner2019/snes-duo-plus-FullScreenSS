-- Secret of Mana (USA) companion: the party's levels, HP, MP and experience, money, and each hero's
-- stats, weapon levels and magic levels on a detail page.
--
-- Reads work RAM only (bank $7E). Addresses: the SFC Development Wiki's Seiken Densetsu 2 page and
-- Data Crystal's Secret of Mana RAM map. See NOTES.md.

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
local MONEY = 0xCC6A -- 3 bytes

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
  return {
    name = h.name, role = h.role, color = h.color, level = h.level,
    hp = h.hp, maxHp = h.maxHp, mp = h.mp, maxMp = h.maxMp, hasMp = h.hasMp,
    exp = h.exp,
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

  local out = {
    ready = true,
    money = u24(MONEY),
    party = {},
  }
  for i, h in ipairs(party) do
    out.party[i] = {
      name = h.name, role = h.role, color = h.color, level = h.level,
      hp = h.hp, maxHp = h.maxHp, mp = h.mp, maxMp = h.maxMp, hasMp = h.hasMp,
      exp = h.exp, down = h.down, low = h.low,
    }
  end

  if ui.page == "hero" and ui.selected then
    local h = party[ui.selected + 1]
    if h then out.detail = detail(h) end
  end
  return out
end
