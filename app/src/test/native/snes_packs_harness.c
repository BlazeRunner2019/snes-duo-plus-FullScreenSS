// Desktop tests for the SNES companion packs in snes-packs/: each pack's real main.lua runs in the real
// Lua sandbox (script.c) over a fake SNES work RAM (fake_bus.c) set up like a game in progress, and the
// snapshot its update() returns is checked. Run by run.sh under ASan/UBSan.
//
//   snes_packs_harness <path to snes-packs>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "bus.h"
#include "fake_bus.h"
#include "script.h"

static int failures = 0;
static int checks = 0;
static const char* packsRoot = "snes-packs";

static char* read_file(const char* path) {
    FILE* f = fopen(path, "rb");
    if (!f) { fprintf(stderr, "cannot read %s\n", path); exit(2); }
    fseek(f, 0, SEEK_END);
    long n = ftell(f);
    fseek(f, 0, SEEK_SET);
    char* s = malloc((size_t) n + 1);
    size_t got = fread(s, 1, (size_t) n, f);
    s[got] = '\0';
    fclose(f);
    return s;
}

/*
 * Loads [pack]'s main.lua with the companion screen's UI state set to [ui] (a Lua table constructor), then runs
 * [checks]: Lua run after update(ui) with the snapshot in `r` (and `eq(actual, expected, what)` to compare).
 * Any failed check raises, and is reported with its message.
 */
static void checks_run(const char* pack, const char* dir, const char* src, int line);

static void check_pack(const char* pack, const char* ui, const char* checks, int line) {
    char dir[1024], path[1100];
    snprintf(dir, sizeof(dir), "%s/%s", packsRoot, pack);
    snprintf(path, sizeof(path), "%s/main.lua", dir);
    char* main = read_file(path);
    static const char* PRELUDE =
        "\nlocal function __eq(a, b, what)\n"
        "  if a ~= b then error((what or '?') .. ': got ' .. tostring(a) .. ', want ' .. tostring(b), 2) end\n"
        "end\n"
        "actions = actions or {}\n"
        "function actions.__check()\n"
        "  local eq = __eq\n"
        "  local r = update(ui)\n";
    size_t size = strlen(main) + strlen(ui) + strlen(PRELUDE) + strlen(checks) + 64;
    char* src = malloc(size);
    snprintf(src, size, "ui = %s\n%s%s%s\n  return { ok = true }\nend\n", ui, main, PRELUDE, checks);
    checks_run(pack, dir, src, line);
    free(src);
    free(main);
}

static void checks_run(const char* pack, const char* dir, const char* src, int line) {
    checks++;
    if (!gbaduo_script_load(src, dir)) {
        failures++;
        fprintf(stderr, "FAIL %s:%d: %s did not load: %s\n", __FILE__, line, pack, gbaduo_script_last_error());
        return;
    }
    char* r = gbaduo_script_action("__check", NULL, NULL, 0, false);
    if (!r || !strstr(r, "\"ok\":true")) {
        failures++;
        fprintf(stderr, "FAIL %s:%d: %s: %s\n", __FILE__, line, pack, gbaduo_script_last_error());
    }
    free(r);
    gbaduo_script_unload();
}

#define CHECK_PACK(pack, ui, checks) check_pack((pack), (ui), (checks), __LINE__)

static void poke8(uint32_t a, uint8_t v) { gbaduo_bus_write8(0x7E0000u + a, v); }
static void poke16(uint32_t a, uint16_t v) { poke8(a, (uint8_t) v); poke8(a + 1, (uint8_t) (v >> 8)); }
static void poke24(uint32_t a, uint32_t v) { poke16(a, (uint16_t) v); poke8(a + 2, (uint8_t) (v >> 16)); }
static void set_bit(uint32_t base, int id) { poke8(base + (id >> 3), (uint8_t) (fake_peek(0x7E0000u + base + (id >> 3)) | (1 << (id & 7)))); }

/* ---- Super Metroid ------------------------------------------------------------------ */

static void super_metroid(void) {
    const char* pack = "super-metroid-companion";
    fake_reset(GBADUO_BUS_SNES);
    CHECK_PACK(pack, "{}", "eq(r.ready, false, 'ready'); eq(r.waiting, 'Start or load a game', 'waiting')");

    poke8(0x0998, 0x08);                       // normal gameplay
    poke8(0x079F, 2);                          // Norfair
    poke16(0x079B, 0xACB3);                    // Bubble Mountain
    poke16(0x09C2, 438); poke16(0x09C4, 599);  // 5 tanks
    poke16(0x09D6, 60); poke16(0x09D4, 100);   // 1 reserve
    poke16(0x09C6, 27); poke16(0x09C8, 35);
    poke16(0x09CA, 8); poke16(0x09CC, 10);
    poke16(0x09CE, 5); poke16(0x09D0, 10);
    poke16(0x09A4, 0x3105);                    // morph, bombs, hi-jump, speed, varia
    poke16(0x09A2, 0x3005);                    // hi-jump switched off
    poke16(0x09A8, 0x1005);                    // charge, wave, spazer
    poke16(0x09A6, 0x1001);                    // spazer switched off
    poke8(0xD828, 0x04);                       // Bomb Torizo
    poke8(0xD829, 0x03);                       // Kraid, Spore Spawn
    poke16(0x09E0, 1); poke16(0x09DE, 12); poke16(0x09DC, 47);

    CHECK_PACK(pack, "{}",
        "eq(r.ready, true, 'ready')\n"
        "eq(r.area, 'Norfair', 'area'); eq(r.room, 'Bubble Mountain', 'room'); eq(r.time, '1:12:47', 'time')\n"
        "eq(r.energy, 438, 'energy'); eq(r.energyText, '38', 'energyText'); eq(r.tankCount, 5, 'tanks')\n"
        "eq(#r.tanks, 5, '#tanks'); eq(r.tanks[4].full, true, 'tank 4'); eq(r.tanks[5].full, false, 'tank 5')\n"
        "eq(r.reserve, 60, 'reserve'); eq(r.hasReserve, true, 'hasReserve')\n"
        "eq(r.missiles, 27, 'missiles'); eq(r.maxSupers, 10, 'maxSupers'); eq(r.pbs, 5, 'pbs')\n"
        // 5 tanks + 1 reserve + 7 + 2 + 2 ammo packs + 5 items + 3 beams
        "eq(r.percent, '25%', 'percent'); eq(r.majors, '1/5', 'majors')\n"
        "local by = {}; for _, i in ipairs(r.items) do by[i.short] = i end; for _, i in ipairs(r.beams) do by[i.short] = i end\n"
        "eq(by['HI-JUMP'].has, true, 'hi-jump'); eq(by['HI-JUMP'].off, true, 'hi-jump off')\n"
        "eq(by.MORPH.has, true, 'morph'); eq(by.MORPH.off, false, 'morph on')\n"
        "eq(by.GRAVITY.has, false, 'gravity'); eq(by.SPAZER.off, true, 'spazer off'); eq(by.PLASMA.has, false, 'plasma')\n"
        "local b = {}; for _, x in ipairs(r.bosses) do b[x.name] = x.dead end\n"
        "eq(b.Kraid, true, 'Kraid'); eq(b['Spore Spawn'], true, 'Spore Spawn'); eq(b['Bomb Torizo'], true, 'Bomb Torizo')\n"
        "eq(b.Phantoon, false, 'Phantoon'); eq(b.Ridley, false, 'Ridley')");

    // Low energy, and a room the table doesn't name.
    poke16(0x09C2, 25);
    poke16(0x079B, 0x1234);
    CHECK_PACK(pack, "{}", "eq(r.room, 'Room 1234', 'room'); eq(r.energyLow, true, 'energyLow'); eq(r.tanks[1].full, false, 'tank 1')");
}

/* ---- Secret of Mana ----------------------------------------------------------------- */

static void secret_of_mana(void) {
    const char* pack = "secret-of-mana-companion";
    fake_reset(GBADUO_BUS_SNES);
    CHECK_PACK(pack, "{ page = 'party' }", "eq(r.ready, false, 'ready')");

    // The boy: block 0xE000.
    poke8(0xE180, 0x80);
    poke8(0xE181, 12);
    poke16(0xE182, 250); poke16(0xE184, 300);
    poke24(0xE18D, 74565);
    poke8(0xE1C0, 0x23);                       // glove 2, sword 3
    poke8(0xE1D1, 45);                         // sword skill
    poke8(0xE1E4, 1);                          // sword equipped
    poke8(0xE188, 21);                         // strength
    poke16(0xE198, 57);                        // attack
    // The girl: block 0xE200, knocked out.
    poke8(0xE380, 0x81);
    poke8(0xE381, 11);
    poke16(0xE382, 0); poke16(0xE384, 210);
    poke8(0xE386, 20); poke8(0xE387, 30);
    poke8(0xE3C4, 0x12);                       // gnome 1, undine 2
    poke8(0xE3DF, 63);                         // wisp skill
    // No sprite yet: block 0xE400 stays empty.
    poke24(0xCC6A, 10000);

    CHECK_PACK(pack, "{ page = 'party' }",
        "eq(r.ready, true, 'ready'); eq(r.money, 10000, 'money'); eq(#r.party, 2, 'party size'); eq(r.detail, nil, 'detail')\n"
        "local boy, girl = r.party[1], r.party[2]\n"
        "eq(boy.name, 'Boy', 'boy'); eq(boy.level, 12, 'boy level'); eq(boy.hp, 250, 'boy hp'); eq(boy.maxHp, 300, 'boy maxHp')\n"
        "eq(boy.exp, 74565, 'boy exp'); eq(boy.hasMp, false, 'boy mp'); eq(boy.down, false, 'boy down')\n"
        "eq(girl.name, 'Girl', 'girl'); eq(girl.down, true, 'girl down'); eq(girl.mp, 20, 'girl mp'); eq(girl.maxMp, 30, 'girl maxMp')");

    // The boy's page: weapons, no magic.
    CHECK_PACK(pack, "{ page = 'hero', selected = 0 }",
        "local d = r.detail; eq(d.name, 'Boy', 'name'); eq(d.hasMagic, false, 'hasMagic')\n"
        "eq(d.weapons[1].name, 'Glove', 'w1'); eq(d.weapons[1].level, 2, 'glove level'); eq(d.weapons[1].equipped, false, 'glove eq')\n"
        "eq(d.weapons[2].name, 'Sword', 'w2'); eq(d.weapons[2].level, 3, 'sword level'); eq(d.weapons[2].skill, 45, 'sword skill')\n"
        "eq(d.weapons[2].text, 'Lv 3 · 45%', 'sword text'); eq(d.weapons[2].equipped, true, 'sword eq')\n"
        "eq(d.stats[1].name, 'Strength', 'stat'); eq(d.stats[1].value, 21, 'strength'); eq(d.combat[1].value, 57, 'attack')");

    // The girl's page: her magic, Wisp but not Shade.
    CHECK_PACK(pack, "{ page = 'hero', selected = 1 }",
        "local d = r.detail; eq(d.name, 'Girl', 'name'); eq(d.hasMagic, true, 'hasMagic'); eq(#d.magic, 7, '#magic')\n"
        "local m = {}; for _, x in ipairs(d.magic) do m[x.name] = x end\n"
        "eq(m.Gnome.level, 1, 'gnome'); eq(m.Undine.level, 2, 'undine'); eq(m.Wisp.skill, 63, 'wisp'); eq(m.Shade, nil, 'shade')");

    // A selection past the party (the sprite hasn't joined) shows no page instead of failing.
    CHECK_PACK(pack, "{ page = 'hero', selected = 2 }", "eq(r.detail, nil, 'detail')");
}

/* ---- Donkey Kong Country 2 ------------------------------------------------------------ */

static void donkey_kong_country_2(void) {
    const char* pack = "donkey-kong-country-2-companion";
    fake_reset(GBADUO_BUS_SNES);
    CHECK_PACK(pack, "{}", "eq(r.ready, false, 'ready')");

    poke16(0x08BE, 7);                         // lives
    poke16(0x08CA, 12);                        // banana coins
    poke16(0x08CC, 3);                         // Kremkoins
    poke16(0x08CE, 2);                         // DK coins
    poke8(0x00D3, 0x0C);                       // in Mainbrace Mayhem
    poke8(0x0902, 0x05);                       // K and N
    set_bit(0x59F2, 0x03);                     // Pirate Panic cleared
    set_bit(0x59F2, 0x09);                     // Krow's Nest cleared
    set_bit(0x59D2, 0x03);                     // Pirate Panic's DK coin
    set_bit(0x59B2, 0x6F);                     // both its bonus barrels
    set_bit(0x59B2, 0x70);
    set_bit(0x59B2, 0x78);                     // one of Mainbrace Mayhem's three
    set_bit(0x59B2, 0xB9);                     // Stronghold Showdown: its clear is a bonus flag
    set_bit(0x59F2, 0x99);                     // Jungle Jinx, an id past 0x80

    CHECK_PACK(pack, "{}",
        "eq(r.ready, true, 'ready'); eq(r.lives, 7, 'lives'); eq(r.bananaCoins, 12, 'banana coins')\n"
        "eq(r.kremkoins, 3, 'kremkoins'); eq(r.dkCoins, 2, 'dk coins'); eq(r.level, 'Mainbrace Mayhem', 'level')\n"
        "eq(r.kong[1].got, true, 'K'); eq(r.kong[2].got, false, 'O'); eq(r.kong[3].got, true, 'N'); eq(r.kong[4].got, false, 'G')\n"
        "eq(r.clears, '4/45', 'clears'); eq(r.coins, '1/39', 'coins'); eq(r.bonus:sub(1, 2), '3/', 'bonus')\n"
        "local w = r.world; eq(w.name, 'Gangplank Galleon', 'world'); eq(w.progress, '2/6', 'progress'); eq(r.worlds[1].on, true, 'tab 1 on')\n"
        "local pp, mm, kn = w.levels[1], w.levels[2], w.levels[6]\n"
        "eq(pp.name, 'Pirate Panic', 'pp'); eq(pp.done, true, 'pp done'); eq(pp.coin, true, 'pp coin'); eq(pp.allBonus, true, 'pp bonus'); eq(pp.bonus, '●●', 'pp marks')\n"
        "eq(mm.done, false, 'mm done'); eq(mm.bonus, '●○○', 'mm marks'); eq(mm.allBonus, false, 'mm all')\n"
        "eq(kn.name, \"Krow's Nest\", 'kn'); eq(kn.boss, true, 'kn boss'); eq(kn.done, true, 'kn done'); eq(kn.hasCoin, false, 'kn coin')\n"
        "local keep = r.worlds[6].levels[7]; eq(keep.name, 'Stronghold Showdown', 'ss'); eq(keep.done, true, 'ss done')\n"
        "eq(r.worlds[8].levels[1].done, true, 'jungle jinx')");

    // A tap on world 6's tab.
    CHECK_PACK(pack, "{ world = 5 }",
        "eq(r.world.name, \"K. Rool's Keep\", 'world'); eq(r.worlds[6].on, true, 'tab 6 on'); eq(r.worlds[1].on, false, 'tab 1 off')");
    // A world index out of range falls back to the first.
    CHECK_PACK(pack, "{ world = 42 }", "eq(r.world.name, 'Gangplank Galleon', 'world')");
}

int main(int argc, char** argv) {
    if (argc > 1) packsRoot = argv[1];
    super_metroid();
    secret_of_mana();
    donkey_kong_country_2();
    printf("snes packs: %d checks, %d failed\n", checks, failures);
    return failures ? 1 : 0;
}
