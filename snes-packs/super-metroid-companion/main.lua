-- Super Metroid (Japan, USA) companion: Samus's tanks and ammo, items and beams, bosses, area and room, game time.
--
-- Reads work RAM only (bank $7E). Addresses: Data Crystal's Super Metroid RAM map and the LiveSplit
-- autosplitter (UNHchabo/AutoSplitters), which reads the same ones every frame. See NOTES.md.

local ROOMS = pack.require("rooms")

local W = 0x7E0000
local function u8(a) return mem.u8(W + a) end
local function u16(a) return mem.u16(W + a) end

local GAME_STATE = 0x0998
local AREA, ROOM = 0x079F, 0x079B
local ITEMS_EQUIPPED, ITEMS_COLLECTED = 0x09A2, 0x09A4
local BEAMS_EQUIPPED, BEAMS_COLLECTED = 0x09A6, 0x09A8
local ENERGY, MAX_ENERGY = 0x09C2, 0x09C4
local MISSILES, MAX_MISSILES = 0x09C6, 0x09C8
local SUPERS, MAX_SUPERS = 0x09CA, 0x09CC
local PBS, MAX_PBS = 0x09CE, 0x09D0
local MAX_RESERVE, RESERVE = 0x09D4, 0x09D6
local IGT_FRAMES, IGT_SECONDS, IGT_MINUTES, IGT_HOURS = 0x09DA, 0x09DC, 0x09DE, 0x09E0
local BOSSES = 0xD828 -- one byte per area, Crateria first

local AREAS = { [0] = "Crateria", "Brinstar", "Norfair", "Wrecked Ship", "Maridia", "Tourian", "Ceres Station" }
local AREA_COLORS = { [0] = "#6f8f6a", "#4f9a4a", "#c8553d", "#8a8a6a", "#3f7fbf", "#9a6ab0", "#7a7a8a" }

local ITEMS = {
  { key = "morph", name = "Morph Ball", short = "MORPH", bit = 0x0004 },
  { key = "bombs", name = "Bombs", short = "BOMB", bit = 0x1000 },
  { key = "spring", name = "Spring Ball", short = "SPRING", bit = 0x0002 },
  { key = "hijump", name = "Hi-Jump Boots", short = "HI-JUMP", bit = 0x0100 },
  { key = "speed", name = "Speed Booster", short = "SPEED", bit = 0x2000 },
  { key = "varia", name = "Varia Suit", short = "VARIA", bit = 0x0001 },
  { key = "gravity", name = "Gravity Suit", short = "GRAVITY", bit = 0x0020 },
  { key = "space", name = "Space Jump", short = "SPACE", bit = 0x0200 },
  { key = "screw", name = "Screw Attack", short = "SCREW", bit = 0x0008 },
  { key = "grapple", name = "Grapple Beam", short = "GRAPPLE", bit = 0x4000 },
  { key = "xray", name = "X-Ray Scope", short = "X-RAY", bit = 0x8000 },
}

local BEAMS = {
  { key = "charge", name = "Charge Beam", short = "CHARGE", bit = 0x1000 },
  { key = "ice", name = "Ice Beam", short = "ICE", bit = 0x0002 },
  { key = "wave", name = "Wave Beam", short = "WAVE", bit = 0x0001 },
  { key = "spazer", name = "Spazer", short = "SPAZER", bit = 0x0004 },
  { key = "plasma", name = "Plasma Beam", short = "PLASMA", bit = 0x0008 },
}

-- Bit in the area's boss byte ($7E:D828 + area), as the autosplitter's bossFlagEnum.
local BOSS_LIST = {
  { name = "Kraid", area = 1, bit = 0x01, major = true },
  { name = "Phantoon", area = 3, bit = 0x01, major = true },
  { name = "Draygon", area = 4, bit = 0x01, major = true },
  { name = "Ridley", area = 2, bit = 0x01, major = true },
  { name = "Mother Brain", area = 5, bit = 0x02, major = true },
  { name = "Bomb Torizo", area = 0, bit = 0x04 },
  { name = "Spore Spawn", area = 1, bit = 0x02 },
  { name = "Crocomire", area = 2, bit = 0x02 },
  { name = "Botwoon", area = 4, bit = 0x02 },
  { name = "Golden Torizo", area = 2, bit = 0x04 },
}

local function popcount(v)
  local n = 0
  while v ~= 0 do
    n = n + (v & 1)
    v = v >> 1
  end
  return n
end

local function upgrades(list, collected, equipped)
  local out = {}
  for _, it in ipairs(list) do
    local has = collected & it.bit ~= 0
    out[#out + 1] = {
      name = it.name, short = it.short,
      has = has,
      off = has and (equipped & it.bit == 0), -- collected but switched off on the pause screen
    }
  end
  return out
end

-- The game is past the title and file select (gameplay, doors, pause, cutscenes) with a believable Samus.
local function inGame()
  local state = u8(GAME_STATE)
  local maxEnergy = u16(MAX_ENERGY)
  return state >= 0x06 and state <= 0x28 and maxEnergy >= 99 and maxEnergy <= 1499
end

function update(ui)
  if not inGame() then
    return { ready = false, waiting = "Start or load a game" }
  end

  local energy, maxEnergy = u16(ENERGY), u16(MAX_ENERGY)
  local reserve, maxReserve = u16(RESERVE), u16(MAX_RESERVE)
  local collected, equipped = u16(ITEMS_COLLECTED), u16(ITEMS_EQUIPPED)
  local beams, beamsOn = u16(BEAMS_COLLECTED), u16(BEAMS_EQUIPPED)
  local maxMissiles, maxSupers, maxPbs = u16(MAX_MISSILES), u16(MAX_SUPERS), u16(MAX_PBS)

  -- Item collection the way the game's own percentage counts it: 100 items in all.
  local tanks = (maxEnergy - 99) // 100
  local reserves = maxReserve // 100
  local found = tanks + reserves + maxMissiles // 5 + maxSupers // 5 + maxPbs // 5
    + popcount(collected & 0xF32F) + popcount(beams & 0x100F)

  local bosses, majors = {}, 0
  for _, b in ipairs(BOSS_LIST) do
    local dead = u8(BOSSES + b.area) & b.bit ~= 0
    if dead and b.major then majors = majors + 1 end
    bosses[#bosses + 1] = { name = b.name, dead = dead, major = b.major == true, mark = dead and "✓" or "" }
  end

  local area = u8(AREA)
  local roomId = u16(ROOM)
  local h, m, s = u16(IGT_HOURS), u16(IGT_MINUTES), u16(IGT_SECONDS)

  -- Energy tanks as squares, the way the HUD draws them.
  local tankList = {}
  local fullTanks = energy // 100
  for i = 1, tanks do tankList[i] = { full = i <= fullTanks } end

  return {
    ready = true,
    area = AREAS[area] or "Unknown",
    areaColor = AREA_COLORS[area] or "#555",
    room = ROOMS[roomId] or string.format("Room %04X", roomId),
    time = string.format("%d:%02d:%02d", h, m, s),
    energy = energy, maxEnergy = maxEnergy,
    energyLow = energy < 30,
    energyText = string.format("%02d", energy % 100),
    tanks = tankList, tankCount = tanks,
    reserve = reserve, maxReserve = maxReserve,
    hasReserve = maxReserve > 0,
    missiles = u16(MISSILES), maxMissiles = maxMissiles,
    supers = u16(SUPERS), maxSupers = maxSupers,
    pbs = u16(PBS), maxPbs = maxPbs,
    items = upgrades(ITEMS, collected, equipped),
    beams = upgrades(BEAMS, beams, beamsOn),
    found = found,
    percent = found .. "%",
    bosses = bosses,
    majors = majors .. "/5",
  }
end
