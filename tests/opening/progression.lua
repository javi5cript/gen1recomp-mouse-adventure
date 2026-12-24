-- Opt-in, isolated checkpoints after the fresh game's first save and reload.
-- The engine stages locations and supplies. Every decision, reward, evolution,
-- battle and save is made by the native game through the mod's mouse controls.
return function(game, h)
  local result, top, ui, step = h.result, h.top, h.ui, h.step
  local wait, mark, stage = h.untilState, h.milestone, h.stage
  local yellow = result.game == "yellow"
  assert(result.scenario == "progression" and love.filesystem.getIdentity():match(
    "^mouse%-adventure%-smoke%-" .. result.game .. "%-[%x%-]+$"), "Expected an isolated progression run")
  local console = require("src.dev.Console").new(game)
  local StatBox = require("src.battle.BattleState").StatBox
  local Evolution = require("src.ui.EvolutionState")
  result.setup, result.fights = {}, {}
  local function count(id) return game.save.inventory[id] or 0 end
  local function setup(command)
    assert(h.idle() and (command:match("^give [%u%d_]+ %d+$") or command:match("^warp [%u%d_]+ %d+ %d+$")),
      "Unexpected setup command or scene")
    result.setup[#result.setup+1] = {tick=result.ticks, command=command}
    console:exec(command)
  end
  local function warp(map, x, y, ambush)
    setup("warp " .. map .. " " .. x .. " " .. y)
    step(12)
    if ambush then wait(function() return top().boxTx end) else wait(h.idle) end
    local ow = game.overworld
    assert(ow.map.id == map and ow.player.cellX == x and ow.player.cellY == y, "Setup failed for " .. map)
  end
  local function slotOf(mon)
    for i, member in ipairs(game.save.party) do
      if member == mon then return i end
    end
    error("Expected party member " .. mon.species)
  end
  local function member(species, level)
    local index = #game.save.party+1
    setup("give " .. species .. " " .. level)
    local mon = game.save.party[index]
    assert(mon and mon.species == species and mon.level == level, "Setup failed for " .. species)
    return mon
  end
  local function supply(id)
    assert(count(id) == 0, "Already carrying " .. id)
    setup("give " .. id .. " 1")
    assert(count(id) == 1, "Setup failed for " .. id)
  end
  local function back() ui(80,72,2) end
  local function choice() return top().firstItem and top().labels end
  local function advance()
    if getmetatable(top()) == StatBox then ui(112,48)
    elseif choice() and top().pending ~= nil then step(4)
    else h.advance() end
  end
  local function accept()
    if choice() and top().pending == nil then h.choice(1) else advance() end
  end
  local function readPrompt(expected)
    wait(function() return top().boxTx and (top().waiting or top().done) end)
    local text = table.concat(top().pages[top().pageIndex], " ")
    assert(not expected or text:find(expected, 1, true), "Unexpected prompt, expected " .. tostring(expected))
  end
  local function closeMenus()
    wait(h.idle, function()
      local s = top()
      if s.kind == "bag" or s.screenId == "StartMenu" then back()
      else advance() end
    end)
  end
  local function selectItem(id)
    local bag = top()
    assert(bag.kind == "bag" and count(id) > 0, "Expected " .. id .. " in the bag")
    for i, item in ipairs(bag.items) do
      if item.value == id then
        wait(function() return i > bag.scroll and i <= bag.scroll+(bag.cursorRows or 3) end, function()
          love.wheelmoved(0, i <= bag.scroll and 1 or -1)
          step(5)
        end, 300)
        h.listItem(i)
        return
      end
    end
    error("No bag row for " .. id)
  end
  local function useOn(id, mon)
    h.startMenu()
    assert(h.menu("ITEM"), "Missing ITEM command")
    wait(function() return top().kind == "bag" end)
    selectItem(id)
    assert(h.menu("USE"), "Missing USE for " .. id)
    wait(function() return top().pickOnly end, accept)
    ui(60,(slotOf(mon)-1)*16+8)
  end
  local function teach(mon, id, move, slot, protectedSlot)
    stage("teach-" .. move:lower())
    useOn(id, mon)
    wait(function() return top().newMoveId == move and top().selecting end, accept)
    local picker = top()
    assert(picker.mon == mon and #mon.moves == 4, "Wrong move replacement target")
    if protectedSlot then
      ui(60,60+protectedSlot*8)
      readPrompt("can't be deleted")
      assert(mon.moves[protectedSlot].id == "SURF" and count(id) == 1, "An HM was replaced")
      mark("hm-deletion-refused")
      wait(function() return top() == picker end, advance)
    end
    ui(60,60+slot*8)
    closeMenus()
    assert(mon.moves[slot].id == move and mon.moves[slot].pp == game.data.moves[move].pp
      and count(id) == (id:sub(1,2) == "HM" and 1 or 0), "Wrong learned move, PP or machine count")
    mark(move:lower() .. "-learned")
  end

  -- Exercise a real loss with the two low-level members caught or received
  -- during the opening, before the high-level test party is available.
  local function blackout()
    stage("gym-blackout")
    local money, party = game.save.money, game.save.party
    assert(game.save.lastHeal.map == "VIRIDIAN_POKECENTER", "Expected Viridian as the last heal point")
    warp("CINNABAR_GYM", 3,4)
    h.worldClick(3,3)
    wait(function() return top().isBattle end, advance, 4800)
    local b, replaced = top(), false
    assert(b.oppClass == "OPP_BLAINE" and b.kind == "trainer", "Expected Blaine")
    wait(function() return b.result == "lose" and game.overworld.map.id == "VIRIDIAN_CITY" and h.idle() end,
      function()
        local s = top()
        if s == b and b.phase == "menu" and b.player.mon.hp > 0 then
          ui(88,116)
        elseif s == b and b.phase == "moveSelect" then
          ui(60,108)
        elseif s.forceSwitch then
          assert(not replaced and party[1].hp == 0 and party[2].hp > 0, "Incorrect forced switch")
          ui(60,8) -- the fainted lead cannot be sent back out
          readPrompt("no will")
          mark("fainted-switch-refused")
          wait(function() return top() == s end, advance)
          ui(60,24)
          wait(function() return b.player.mon == party[2] end, advance)
          replaced = true
          mark("forced-switch")
        else
          advance()
        end
      end, 18000)
    local player = game.overworld.player
    assert(replaced and b.blackedOut and player.cellX == 23 and player.cellY == 26,
      "Expected a blackout outside Viridian Pokemon Center")
    assert(game.save.money == math.floor(money/2) and count("VOLCANOBADGE") == 0
      and count("TM_FIRE_BLAST") == 0 and not game.save.flags.EVENT_BEAT_BLAINE,
      "Loss failed to deduct money or awarded a victory prize")
    h.checkHealed()
    result.blackout = {trainer=b.oppClass, result=b.result, before=money, after=game.save.money}
    mark("blackout-recovered")
  end

  assert(#game.save.party == 2 and game.save.party[2].nickname == "MOUSE", "Expected the extended route party")
  blackout()

  -- Evolution, move replacement and field actions.
  stage("progression-setup")
  local bug = member("CATERPIE", 6)
  local star = member("STARYU", 100)
  local psychic = member("ALAKAZAM", 100)
  local ground = member("DUGTRIO", 100)
  supply("RARE_CANDY")
  supply("WATER_STONE")
  supply("HM_SURF")
  if yellow then supply("THUNDER_STONE") end
  mark("progression-party")

  stage("cancel-evolution")
  useOn("RARE_CANDY", bug)
  wait(function() return getmetatable(top()) == Evolution and top().t >= 100 end, advance)
  local evo = top()
  assert(evo.mon == bug and evo.newSpecies == "METAPOD" and evo.cancelable, "Expected level evolution")
  mark("level-evolution")
  back()
  assert(evo.canceled, "Right-click did not cancel evolution")
  closeMenus()
  assert(bug.species == "CATERPIE" and bug.level == 7 and not game.save.pokedex.owned.METAPOD
    and count("RARE_CANDY") == 0, "Canceled evolution changed species or lost the level")
  mark("evolution-canceled")

  stage("stone-evolution")
  useOn("WATER_STONE", star)
  wait(function() return getmetatable(top()) == Evolution and top().t >= 100 end, advance)
  evo = top()
  assert(evo.mon == star and evo.newSpecies == "STARMIE" and not evo.cancelable, "Expected stone evolution")
  back()
  assert(not evo.canceled, "Right-click interrupted stone evolution")
  mark("stone-evolution")
  closeMenus()
  assert(star.species == "STARMIE" and game.save.pokedex.owned.STARMIE and count("WATER_STONE") == 0,
    "Water Stone did not evolve Staryu and update the Pokedex")
  mark("starmie-evolved")

  if yellow then
    stage("starter-refusal")
    local starter = game.save.party[1]
    useOn("THUNDER_STONE", starter)
    readPrompt("refusing")
    mark("pikachu-refused-stone")
    closeMenus()
    assert(starter.species == "PIKACHU" and count("THUNDER_STONE") == 1 and not game.save.pokedex.owned.RAICHU,
      "Expected Yellow's starter to refuse the Thunder Stone")
  end
  teach(star, "HM_SURF", "SURF", 2)

  local function openParty()
    h.startMenu()
    assert(h.menu("POKéMON"), "Missing party command")
    wait(function() return top().screenId == "PartyMenu" end)
    return top()
  end
  local function lead(mon)
    if game.save.party[1] == mon then return end
    local party = openParty()
    local index = slotOf(mon)
    h.partyAction(index, "switch")
    assert(party.swapFrom == index, "Could not reorder the party")
    ui(60,8)
    wait(function() return not party.swapAnim end)
    assert(game.save.party[1] == mon, "Wrong lead after SWITCH")
    back()
    closeMenus()
  end
  local function surf(allowed)
    stage(allowed and "surf-allowed" or "surf-denied")
    warp("PALLET_TOWN", 5, 13)
    local ow, p = game.overworld, game.overworld.player
    assert((count("SOULBADGE") == 1) == allowed and not p.surfing and ow:facingIsShoreOrWater(),
      "Expected to face water with the specified badge state")
    local party = openParty()
    h.partyAction(slotOf(star), "surf")
    if not allowed then
      readPrompt("new BADGE")
      mark("surf-badge-required")
      wait(function() return top() == party end, advance)
      assert(party.submenu and not p.surfing and p.cellY == 13, "Surf was allowed without the Soul Badge")
      back()
      back()
      closeMenus()
    else
      wait(h.idle, advance)
      assert(p.surfing and p.cellY == 14, "Surf did not enter the water")
      mark("surf-entered-water")
      h.walkTo(5,13)
      wait(h.idle, advance)
      assert(not p.surfing and p.cellY == 13, "Failed to dismount on shore")
      mark("surf-returned-to-land")
    end
  end

  -- The same battle controls drive gym battles and the League.
  local function attack(battle, moves)
    for _, id in ipairs(moves) do
      for i, move in ipairs(battle.player.curMoves) do
        if move.id == id and move.pp > 0 then
          ui(60,100+i*8)
          return id
        end
      end
    end
    error("No usable attack for " .. battle.player.mon.species)
  end
  local function trainerRestrictions(b)
    local function menu() return top() == b and b.phase == "menu" end
    wait(menu, advance)
    ui(136,132) -- RUN
    assert(b.phase == "messages" and not b.result, "RUN did not trigger a refusal")
    -- Advance the continuation line only. Leave the final refusal visible.
    wait(function() return b.msgPrompt end, function()
      if b.msgWaiting and (b.msgPreWait or 0) <= 0 then ui(80,120) else step() end
    end)
    mark("trainer-run-refused")
    wait(menu, advance)
    local balls = count("POKE_BALL")
    ui(88,132)
    wait(function() return top().kind == "bag" end)
    selectItem("POKE_BALL")
    wait(function() return b.animPlaying and b.animName == "BLOCKBALL_ANIM" end)
    mark("trainer-ball-blocked")
    wait(menu, advance)
    assert(not b.result and count("POKE_BALL") == balls-1 and #game.save.party == 6
      and #game.save.boxes[game.save.currentBox] == 0 and not game.save.pokedex.owned.GOLDEEN,
      "Blocked throw did not consume exactly one ball or changed ownership")
  end
  local function trainer(id, size, moves, switchTo, shiftTo)
    local name = id:lower()
    stage("battle-" .. name)
    wait(function() return top().isBattle end, advance, 4800)
    local b = top()
    assert(b.kind == "trainer" and not b.demo and b.oppClass == "OPP_" .. id
      and #b.enemyParty == size, "Unexpected trainer or roster for " .. id)
    assert(b.player.mon == game.save.party[1], "Wrong battle lead")
    local log = {trainer=id, partyIndex=b.partyIndex, opponents={}, lead=b.player.mon.species,
      attacks={}, shifts=0, started=result.ticks}
    result.fights[#result.fights+1] = log
    for i, mon in ipairs(b.enemyParty) do
      log.opponents[i] = {species=mon.species, level=mon.level}
    end
    if id == "JR_TRAINER_F" then
      assert(b.enemy.mon.species == "GOLDEEN", "Expected the Cerulean Gym trainer")
      trainerRestrictions(b)
    end
    local switched, started = false, false
    wait(function() return b.result and top() == game.overworld end, function()
      local s = top()
      if s == b and s.phase == "menu" then
        if not started then
          mark(name .. "-battle")
          started = true
        end
        if switchTo and not switched then
          ui(136,116)
          wait(function() return top().screenId == "PartyMenu" end)
          h.partyAction(slotOf(switchTo), "battle_switch")
          wait(function() return b.player.mon == switchTo end, advance)
          switched = true
          log.switchedTo = switchTo.species
          mark(name .. "-switched")
        else
          ui(88,116)
        end
      elseif s == b and s.phase == "moveSelect" then
        local index = b.enemyIndex
        local move = attack(b, moves[b.enemy.mon.species] or moves)
        log.attacks[#log.attacks+1] = {move=move, enemy=index}
      elseif choice() and s.pending == nil then
        log.shifts = log.shifts+1
        if shiftTo and log.shifts == 1 then
          h.choice(1)
          wait(function() return top().forceSwitch end)
          ui(60,(slotOf(shiftTo)-1)*16+8)
          wait(function() return b.player.mon == shiftTo end, advance)
          log.shiftedTo = shiftTo.species
          mark(name .. "-shift")
        else
          h.choice(2) -- stay in when the trainer sends out the next opponent
        end
      elseif getmetatable(s) == Evolution and not log.evolution and s.t >= 100 then
        assert(s.mon == bug and s.via == "LEVEL" and s.cancelable and b.result == "win",
          "Unexpected evolution during " .. name)
        log.evolution = s.newSpecies
        mark("battle-evolution")
      else
        advance()
      end
    end, 30000)
    log.result, log.finished = b.result, result.ticks
    assert(b.result == "win" and #log.attacks > 0, "Did not win against " .. id)
    assert(not shiftTo or log.shiftedTo == shiftTo.species, "Did not accept the free switch")
    for _, mon in ipairs(b.enemyParty) do
      assert(mon.hp == 0, id .. " still has a healthy team member")
    end
    return log
  end
  -- Independent expectations for the eight gyms, including version changes.
  local gyms = {
    -- City, trainer, tile, team size, badge, TM and expected prize flag.
    {"PEWTER", "BROCK", 4,1, 2, "BOULDERBADGE", "TM_BIDE", "34", star, {"SURF"}},
    {"CERULEAN", "MISTY", 4,2, 2, "CASCADEBADGE", "TM_BUBBLEBEAM", "11", bug, {"PSYBEAM"}},
    {"VERMILION", "LT_SURGE", 5,1, yellow and 1 or 3, "THUNDERBADGE", "TM_THUNDERBOLT", "24", ground, {"EARTHQUAKE"}},
    {"CELADON", "ERIKA", 4,3, 3, "RAINBOWBADGE", "TM_MEGA_DRAIN", "21", psychic, {"PSYBEAM"}},
    {"FUCHSIA", "KOGA", 4,10, 4, "SOULBADGE", "TM_TOXIC", "06", psychic, {"PSYCHIC_M"}},
    {"SAFFRON", "SABRINA", 9,8, yellow and 3 or 4, "MARSHBADGE", "TM_PSYWAVE", "46", ground, {"SLASH"}},
    {"CINNABAR", "BLAINE", 3,3, yellow and 3 or 4, "VOLCANOBADGE", "TM_FIRE_BLAST", "38", star, {"SURF"}},
    {"VIRIDIAN", "GIOVANNI", 2,1, 5, "EARTHBADGE", "TM_FISSURE", "27", star, {"SURF"}},
  }
  local function badges(n)
    for i, gym in ipairs(gyms) do
      local earned = i <= n
      assert(count(gym[6]) == (earned and 1 or 0)
        and (not not game.save.flags["EVENT_BEAT_" .. gym[2]]) == earned
        and (not not game.save.flags["EVENT_GOT_TM" .. gym[8]]) == earned,
        "Unexpected reward state for " .. gym[2])
    end
  end
  badges(0)
  surf(false)
  for i, gym in ipairs(gyms) do
    local city, id, x, y, size, badge, tm, _, first, moves = unpack(gym)
    stage("gym-" .. city:lower())
    if id == "MISTY" then
      -- This tile is in the Jr. Trainer's sight line. Resolve the automatic
      -- encounter before challenging the leader from the same spot.
      warp(city .. "_GYM", x, y+1, true)
      trainer("JR_TRAINER_F", 1, {"SWIFT"})
      wait(h.idle, advance)
      stage("gym-cerulean")
      badges(i-1)
      lead(first)
    else
      lead(first)
      warp(city .. "_GYM", x, y+1)
    end
    local money = game.save.money
    assert(count(tm) == 0, "Already carrying " .. tm)
    h.worldClick(x,y)
    local log = trainer(id, size, moves, id == "MISTY" and psychic or nil)
    wait(h.idle, advance, 4800)
    assert(log.partyIndex == (id == "GIOVANNI" and 3 or 1), "Wrong gym battle variant")
    badges(i)
    assert(count(tm) == 1 and game.save.money > money, "Missing prize for " .. id)
    log.badge, log.tm, log.winnings = badge, tm, game.save.money-money
    mark(id:lower() .. "-reward")
    if id == "BROCK" then
      assert(bug.species == "CATERPIE" and not log.evolution, "Canceled evolution retried without a level")
      h.worldClick(x,y)
      wait(function() return top().boxTx end, advance)
      wait(h.idle, advance)
      assert(count(tm) == 1 and game.save.money == money+log.winnings, "Brock awarded duplicate prizes")
      mark("brock-revisited")
    elseif id == "MISTY" then
      assert(log.switchedTo == psychic.species and bug.level > 7 and log.evolution == "METAPOD"
        and bug.species == "METAPOD" and game.save.pokedex.owned.METAPOD, "Missing battle evolution")
      mark("metapod-evolved")
    elseif id == "LT_SURGE" then
      teach(star, tm, "THUNDERBOLT", 3, 2)
    elseif id == "KOGA" then
      surf(true)
    end
  end
  stage("trainer-card")
  h.startMenu()
  assert(h.menu(game.save.player.name), "Missing trainer card")
  wait(function() return top().screenId == "TrainerCard" end)
  mark("eight-badges")
  ui(80,72)
  closeMenus()

  -- Check the same cave entrance on both sides of the Champion battle.
  local function caveEntrance(open)
    stage(open and "cave-open" or "cave-closed")
    warp("CERULEAN_CITY", 4,13)
    local guard = game.overworld:npcAtCell(4,12)
    if open then
      assert(not guard, "Cave entrance still blocked after winning the League")
      h.walkTo(4,11)
      wait(function() return game.overworld.map.id == "CERULEAN_CAVE_1F" and h.idle() end)
      mark("cerulean-cave-entered")
    else
      assert(guard and guard.def.name == "CERULEANCITY_SUPER_NERD3", "Missing cave guard")
      h.worldClick(4,12)
      readPrompt()
      mark("cerulean-cave-guard")
      wait(h.idle, advance)
      assert(game.overworld:npcAtCell(4,12) == guard, "Cave opened before the League")
    end
  end
  caveEntrance(false)
  supply("TM_ICE_BEAM")
  teach(star, "TM_ICE_BEAM", "ICE_BEAM", 4)
  stage("league-preparation")
  warp("INDIGO_PLATEAU_LOBBY", 7,7)
  h.heal(7,5)
  mark("league-party-healed")
  -- Walk around the counter. No further setup until after the credits.
  h.walkTo(3,7)
  h.walkTo(3,2)
  h.walkTo(8,2)
  local rooms = {
    {"LORELEIS_ROOM", "LORELEI", star, {"THUNDERBOLT", JYNX={"SURF"}}},
    {"BRUNOS_ROOM", "BRUNO", star, {"SURF", "PSYBEAM"}, psychic},
    {"AGATHAS_ROOM", "AGATHA", psychic, {"PSYCHIC_M", "PSYBEAM"}},
  }
  local function enter(map, x)
    stage("enter-" .. map:lower())
    -- Exit mats require walking through the north edge, not stopping on it.
    h.walkTo(x,-1)
    wait(function() return game.overworld.map.id == map and h.idle() end, nil, 4800)
  end
  local function roomFlag(room) return "EVENT_BEAT_" .. room .. "_TRAINER_0" end
  for i, spec in ipairs(rooms) do
    local room, id, first, moves, shiftTo = unpack(spec)
    enter(room, i == 1 and 8 or 4)
    local ow, flags = game.overworld, game.save.flags
    assert(flags.EVENT_STARTED_ELITE_4 and flags["EVENT_AUTOWALKED_INTO_" .. room]
      and not flags[roomFlag(room)] and ow.player.cellX == 4 and ow.player.cellY == 5,
      "Unexpected arrival in " .. room)
    if i == 1 then
      h.walkTo(4,10)
      readPrompt("Don't run away")
      mark("league-retreat-blocked")
      wait(h.idle, advance)
      assert(ow.player.cellY == 9, "Could retreat through the sealed entrance")
    end
    lead(first)
    h.walkTo(4,2)
    h.worldClick(5,2)
    trainer(id, 5, moves, nil, shiftTo)
    wait(h.idle, advance)
    assert(flags[roomFlag(room)], "Missing victory flag for " .. id)
    mark(id:lower() .. "-defeated")
  end
  enter("LANCES_ROOM", 4)
  local flags, p = game.save.flags, game.overworld.player
  assert(p.cellX == 6 and p.cellY == 11 and flags.EVENT_LANCES_ROOM_LOCK_DOOR
    and not flags.EVENT_BEAT_LANCE, "Lance's entrance did not lock")
  mark("lance-door-locked")
  lead(star)
  h.walkTo(6,2)
  trainer("LANCE", 5, {"ICE_BEAM", GYARADOS={"THUNDERBOLT"}, AERODACTYL={"SURF"}})
  wait(h.idle, advance)
  assert(flags.EVENT_BEAT_LANCE, "Lance's victory did not register")
  mark("lance-defeated")
  h.walkTo(5,2)
  h.walkTo(5,-1)
  assert(not flags.EVENT_BEAT_CHAMPION_RIVAL and #(game.save.hallOfFame or {}) == 0,
    "Champion rewards recorded before the fight")
  local champion = trainer("RIVAL3", 6, {"SURF", "SWIFT", PIDGEOT={"THUNDERBOLT"},
    GYARADOS={"THUNDERBOLT"}, EXEGGUTOR={"ICE_BEAM"}, VENUSAUR={"ICE_BEAM"},
    CLOYSTER={"THUNDERBOLT"}, VAPOREON={"THUNDERBOLT"}, BLASTOISE={"THUNDERBOLT"}})
  local expected = yellow and (game.save.rivalStarter or 1) or (result.game == "red" and 1 or 2)
  assert(champion.partyIndex == expected, "Wrong Champion party for this rival")
  -- Save a separate copy of the winning team to verify both reloads.
  stage("hall-of-fame")
  wait(function() return top().screenId == "HallOfFame" end, advance, 9000)
  assert(flags.EVENT_BEAT_CHAMPION_RIVAL and flags.EVENT_BEAT_CHAMPION_RIVAL_THIS_RUN,
    "Champion win did not set both flags")
  local team = {}
  for i, mon in ipairs(game.save.party) do
    team[i] = {species=mon.species, level=mon.level, nickname=mon.nickname}
  end
  result.champions = team
  local function checkRecord()
    local records = game.save.hallOfFame
    assert(game.save.flags.EVENT_BEAT_CHAMPION_RIVAL and records and #records == 1
      and #records[1] == 6 and #game.save.party == 6, "Missing winning team")
    for i, mon in ipairs(team) do
      for _, copy in ipairs({records[1][i], game.save.party[i]}) do
        assert(copy.species == mon.species and copy.level == mon.level and copy.nickname == mon.nickname,
          "Incorrect team or Hall of Fame entry at slot " .. i)
      end
    end
    badges(8)
  end
  checkRecord()
  local hall = top()
  for i = 1,6 do
    wait(function() return top() == hall and hall.index == i and hall.phase == "mons"
      and hall.scrollX == 96 end)
    assert(not hall.showHofBanner, "Missed the Hall of Fame entry")
    ui(80,72)
    assert(hall.showHofBanner and hall.index == i, "Hall of Fame click did not reveal the banner")
    if i == 1 or i == 6 then mark("hall-of-fame-" .. i) end
    ui(80,72)
    assert(hall.phase ~= "mons", "Hall of Fame banner did not advance")
  end
  wait(function() return hall.phase == "player_stats" end)
  mark("champion-stats")
  ui(80,72)
  assert(hall.phase ~= "player_stats", "Champion stats did not advance")
  stage("credits")
  wait(function() return top().screenId == "Credits" end, advance)
  local credits, previous = top(), game.save
  wait(function() return credits.phase == "hold" end)
  mark("credits")
  wait(function() return credits.phase == "end_wait" end, nil, 24000)
  mark("the-end")
  ui(80,72)
  assert(top() ~= credits, "Click on THE END did not return to the title sequence")
  stage("league-continue")
  h.continueGame("champion-continue")
  p = game.overworld.player
  assert(game.save ~= previous and game.overworld.map.id == "PALLET_TOWN" and p.cellX == 5 and p.cellY == 6
    and game.save.lastHeal.map == "PALLET_TOWN", "League autosave did not restore the player at home")
  h.checkHealed()
  checkRecord()
  mark("champion-restored")

  -- Postgame access, rematches, a full-party capture and persistent storage.
  stage("league-reentry")
  flags = game.save.flags
  assert(flags.EVENT_BEAT_CHAMPION_RIVAL_THIS_RUN and flags.EVENT_BEAT_LANCE, "Run flags missing from autosave")
  warp("INDIGO_PLATEAU_LOBBY", 8,1)
  assert(not flags.EVENT_STARTED_ELITE_4 and not flags.EVENT_BEAT_CHAMPION_RIVAL_THIS_RUN
    and not flags.EVENT_BEAT_LANCE and not flags.EVENT_LANCES_ROOM_LOCK_DOOR, "League did not reset for a rematch")
  for _, spec in ipairs(rooms) do
    assert(not flags[roomFlag(spec[1])] and not game.save.defeatedTrainers[spec[1] .. "_obj_1"],
      "Cannot challenge " .. spec[2] .. " again")
  end
  checkRecord()
  mark("league-reset")

  caveEntrance(true)
  stage("legendary")
  supply("MASTER_BALL")
  warp("CERULEAN_CAVE_B1F", 27,14)
  local ow = game.overworld
  local legendary = assert(ow:npcAtCell(27,13), "Missing legendary encounter")
  local boxNumber = game.save.currentBox
  assert(legendary.def.pokemon == "MEWTWO" and not game.save.pokedex.owned.MEWTWO
    and #game.save.party == 6 and #game.save.boxes[boxNumber] == 0, "Expected room in storage, not the party")
  h.worldClick(27,13)
  wait(function() return top().isBattle and top().phase == "menu" end, advance)
  local wild = top()
  assert(wild.kind == "wild" and not wild.demo and wild.enemy.mon.species == "MEWTWO"
    and wild.enemy.mon.level == 70, "Wrong legendary encounter")
  mark("mewtwo-encounter")
  ui(88,132)
  wait(function() return top().kind == "bag" end)
  selectItem("MASTER_BALL")
  wait(function()
    local anim = wild.animPlayer
    return wild.animPlaying and wild.animName == "ULTRATOSS_ANIM"
      and anim.stepIndex >= math.ceil(#anim.steps/2)
  end)
  assert(wild.lastBall == "MASTER_BALL" and count("MASTER_BALL") == 0, "Wrong ball selected")
  mark("master-ball-thrown")
  wait(function() return getmetatable(top()) == require("src.ui.DexEntryMenu") end, advance, 4800)
  assert(wild.result == "caught" and top().def.id == "MEWTWO", "Missing capture or Pokedex entry")
  mark("mewtwo-dex")
  wait(choice, function()
    if getmetatable(top()) == require("src.ui.DexEntryMenu") then ui(80,72) else advance() end
  end)
  h.choice(2) -- decline a nickname
  wait(h.idle, advance)
  local function checkCatch()
    local box = game.save.boxes[boxNumber]
    assert(#box == 1 and box[1].species == "MEWTWO" and box[1].level == 70, "Mewtwo missing from storage")
    assert(not box[1].nickname, "Declining the nickname should leave the name unchanged")
    assert(game.save.pokedex.owned.MEWTWO, "Mewtwo missing from the Pokedex")
    assert(count("MASTER_BALL") == 0, "Master Ball was not consumed")
    assert(game.save.flags.EVENT_BEAT_MEWTWO, "Legendary encounter was not cleared")
    checkRecord()
    return box[1]
  end
  assert(not ow:npcAtCell(27,13), "Captured encounter is still on the map")
  local stored = checkCatch()
  result.legendary = {species=stored.species, level=stored.level, ball=wild.lastBall, box=boxNumber}
  mark("mewtwo-stored")

  stage("league-pc")
  warp("VIRIDIAN_POKECENTER", 13,4)
  h.worldClick(13,3)
  wait(function() return top().items and top().tx end, advance)
  local pc = top()
  assert(h.menu("<PK><MN>LEAGUE"), "League PC unavailable after induction")
  wait(function() return top().screenId == "LeaguePC" end, advance)
  local viewer = top()
  for i = 1,6 do
    assert(top() == viewer and viewer.teamIndex == 1 and viewer.monIndex == i
      and viewer:currentMon() == game.save.hallOfFame[1][i], "Unexpected League PC entry")
    if i == 1 or i == 6 then mark("league-pc-" .. i) end
    ui(80,72)
  end
  wait(function() return top() == pc end)
  stage("full-party")
  assert(h.menu("SOMEONE'S PC"), "Missing storage PC")
  wait(function() return top().screenId == "BoxMenu" end, advance)
  local storage = top()
  assert(h.menu("WITHDRAW <PK><MN>"), "Missing withdrawal command")
  readPrompt("can't take")
  mark("full-party-withdrawal-refused")
  wait(function() return top() == storage end, advance)
  checkCatch()
  assert(h.menu("SEE YA!"), "Missing storage exit")
  wait(function() return top() == pc end)
  assert(h.menu("LOG OFF"), "Missing PC exit")
  wait(h.idle, advance)

  stage("postgame-save")
  warp("CERULEAN_CAVE_B1F", 27,14)
  previous = game.save
  h.saveAndReload("postgame-")
  ow = game.overworld
  assert(game.save ~= previous and ow.map.id == "CERULEAN_CAVE_B1F" and ow.player.cellX == 27
    and ow.player.cellY == 14 and not ow:npcAtCell(27,13), "Wrong save location or respawned legendary")
  checkCatch()
  assert(not game.save.flags.EVENT_BEAT_CHAMPION_RIVAL_THIS_RUN and game.save.pokedex.owned.STARMIE
    and game.save.pokedex.owned.METAPOD and count("HM_SURF") == 1 and count("TM_THUNDERBOLT") == 0,
    "Lost progression after reload")
  stage("complete")
  mark("postgame-restored")
end
