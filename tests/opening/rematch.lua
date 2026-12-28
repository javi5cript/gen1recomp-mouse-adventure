-- Play a second challenge in the game just cleared. Use the PC and normal rematch rules.
return function(game, h)
  local result, top, ui, step = h.result, h.top, h.ui, h.step
  local wait, mark, stage = h.untilState, h.milestone, h.stage
  local yellow = result.game == "yellow"
  assert(result.scenario == "rematch" and love.filesystem.getIdentity():match(
    "^mouse%-adventure%-smoke%-" .. result.game .. "%-[%x%-]+$"), "Expected an isolated progression run")
  local console = require("src.dev.Console").new(game)
  local StatBox = require("src.battle.BattleState").StatBox
  local Evolution = require("src.ui.EvolutionState")
  result.setup, result.fights = {}, {}
  local function count(id) return game.save.inventory[id] or 0 end
  local function setup(command)
    assert(h.idle() and (command:match("^warp [%u%d_]+ %d+ %d+$")),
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

  -- Continue after loading the test game's postgame save.
  assert(game.overworld.map.id == "CERULEAN_CAVE_B1F" and #game.save.hallOfFame == 1)
  local party = game.save.party
  local box = game.save.boxes[1]
  local m = box[1]
  local star, mouse, ground, starter, psychic, bug = unpack(party)
  assert(#party == 6 and #box == 1 and m.species == "MEWTWO" and m.level == 70)
  assert(star.species=="STARMIE" and mouse.nickname=="MOUSE" and psychic.species=="ALAKAZAM"
    and bug.species=="METAPOD" and ground.species=="DUGTRIO")
  local first = {}
  for i, mon in ipairs(party) do
    first[i] = {species=mon.species, level=mon.level, nickname=mon.nickname}
  end
  result.first = first
  local function original()
    local team = game.save.hallOfFame[1]
    assert(game.save.flags.EVENT_BEAT_CHAMPION_RIVAL and game.save.flags.EVENT_BEAT_MEWTWO
      and game.save.pokedex.owned.MEWTWO and #team == 6)
    for i, member in ipairs(first) do
      assert(team[i].species==member.species and team[i].level==member.level
        and team[i].nickname==member.nickname, "First induction changed at slot "..i)
    end
  end
  original()
  mark("first-team-restored")

  local function storage(deposit)
    warp("VIRIDIAN_POKECENTER",13,4)
    h.worldClick(13,3)
    wait(function() return top().items and top().tx end,advance)
    local pc = top()
    assert(h.menu("SOMEONE'S PC"))
    wait(function() return top().screenId=="BoxMenu" end,advance)
    local menu = top()
    local action = deposit and "DEPOSIT" or "WITHDRAW"
    for i,index in ipairs(deposit and {1,1,1,2,1} or {1,1,1,1,1}) do
      local source, dest = deposit and party or box, deposit and box or party
      local n, count, change = #source, #dest, source[index]
      assert(h.menu(action.." <PK><MN>"))
      wait(function() return top().kind=="pc_box_"..action:lower() end,advance)
      h.listItem(index)
      assert(h.menu(action))
      wait(function() return top()==menu end,advance)
      assert(#source==n-1 and #dest==count+1 and dest[#dest]==change,"Transfer mismatch")
      if not deposit and i==1 then
        assert(party[2]==m and #box==5,"Did not withdraw Mewtwo")
        mark("mewtwo-withdrawn")
      end
    end
    assert(h.menu("SEE YA!"))
    wait(function() return top()==pc end)
    assert(h.menu("LOG OFF"))
    wait(h.idle,advance)
  end
  stage("store-champions")
  storage(true)
  assert(#party==1 and party[1]==bug and #box==6 and box[1]==m and box[6]==starter)
  assert(game.save.lastHeal.map=="PALLET_TOWN")
  mark("one-member-party")

  stage("rematch-defeat")
  local before = game.save.money
  warp("INDIGO_PLATEAU_LOBBY",8,1)
  h.walkTo(8,-1)
  wait(function() return game.overworld.map.id=="LORELEIS_ROOM" and h.idle() end,advance,4800)
  h.walkTo(4,2)
  h.worldClick(5,2)
  wait(function() return top().isBattle and top().phase=="menu" end,advance,4800)
  local loss = top()
  assert(loss.oppClass=="OPP_LORELEI" and loss.player.mon==bug)
  mark("lorelei-rematch")
  wait(function() return loss.result=="lose" and h.idle() and game.overworld.map.id=="PALLET_TOWN" end,function()
    if top()==loss and loss.phase=="menu" then ui(88,116)
    elseif top()==loss and loss.phase=="moveSelect" then ui(60,108)
    else advance() end
  end,15000)
  h.checkHealed()
  assert(loss.blackedOut and game.save.money==math.floor(before/2) and #game.save.hallOfFame==1)
  assert(not game.save.flags.EVENT_BEAT_LORELEIS_ROOM_TRAINER_0 and #box==6 and box[1]==m)
  result.rematchLoss={before=before,after=game.save.money,level=bug.level,species=bug.species}
  original()
  mark("rematch-blacked-out")
  stage("withdraw-champions")
  storage(false)
  assert(#party==6 and party[2]==m and party[3]==star and party[6]==psychic and #box==1 and box[1]==starter)
  local partyMenu = openParty()
  h.partyAction(slotOf(m),"stats")
  wait(function() return top().screenId=="SummaryMenu" and (top().whiteHold or 0)<=0 end)
  assert(top().mon==m and m.level==70 and m.species=="MEWTWO")
  ui(80,72)
  assert(top().page==2 and #m.moves==4)
  mark("mewtwo-moves")
  ui(80,72)
  wait(function() return top()==partyMenu end)
  back()
  closeMenus()
  original()
  mark("second-party-ready")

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

  badges(8)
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
  assert(flags.EVENT_BEAT_CHAMPION_RIVAL and not flags.EVENT_BEAT_CHAMPION_RIVAL_THIS_RUN and #game.save.hallOfFame == 1,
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
    original()
    local records = game.save.hallOfFame
    assert(game.save.flags.EVENT_BEAT_CHAMPION_RIVAL and records and #records == 2
      and #records[2] == 6 and #game.save.party == 6, "Missing winning team")
    for i, mon in ipairs(team) do
      for _, copy in ipairs({records[2][i], game.save.party[i]}) do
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


  stage("two-league-records")
  warp("VIRIDIAN_POKECENTER",13,4)
  h.worldClick(13,3)
  wait(function() return top().items and top().tx end,advance)
  local pc = top()
  assert(h.menu("<PK><MN>LEAGUE"))
  wait(function() return top().screenId=="LeaguePC" end,advance)
  local view=top()
  for teamIndex=1,2 do
    for k=1,6 do
      assert(top()==view and view.teamIndex==teamIndex and view.monIndex==k
        and view:currentMon()==game.save.hallOfFame[teamIndex][k],"Wrong League PC record")
      if k==6 or k==1 then mark("team-"..teamIndex.."-member-"..k) end
      ui(80,72)
    end
  end
  wait(function() return top()==pc end)
  assert(h.menu("LOG OFF"))
  wait(h.idle,advance)
  stage("second-induction-save")
  local previousSave=game.save
  h.saveAndReload("rematch-")
  assert(game.save~=previousSave and game.overworld.map.id=="VIRIDIAN_POKECENTER")
  checkRecord()
  original()
  local seen=0
  for _,member in ipairs(game.save.party) do
    if member.species=="MEWTWO" then
      seen=seen+1
      assert(member.level==70 and #member.moves==4)
    end
  end
  assert(seen==1 and #game.save.boxes[1]==1 and game.save.boxes[1][1].species==starter.species)
  assert(not game.save.flags.EVENT_BEAT_CHAMPION_RIVAL_THIS_RUN and #game.save.hallOfFame==2)
  h.checkHealed()
  stage("complete")
  mark("rematch-restored")
end
