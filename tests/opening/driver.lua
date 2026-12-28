-- Native frame driver. All player actions go through mouse callbacks.
-- Only the opt-in progression, Safari, trade, tour and League routes use isolated setup commands.
return function(game)
  local Json = require("src.link.Json")
  local Viewport = require("src.render.GameViewport")
  local version = require("src.core.GameVersion").get()
  local reportPath = assert(os.getenv("MOUSE_ADVENTURE_REPORT"))
  local scenario = os.getenv("MOUSE_ADVENTURE_SCENARIO") or "opening"
  local renderInterval = tonumber(os.getenv("POKEPORT_SPEED")) or 1
  local section, prefix = nil, ""
  assert(scenario ~= "pewter" or version == "blue", "The Pewter route requires Blue")
  local progression = scenario == "progression"
  local safari = scenario == "safari"
  local trades = scenario == "trades"
  local healing = scenario == "healing"
  assert(not healing or version == "yellow", "The healing route requires Yellow")
  local extended = scenario ~= "opening"
  local budget = ({opening=35000, extended=150000, progression=500000, safari=150000,
    trades=220000, healing=180000, tour=700000, league=900000, pewter=900000})[scenario]
  assert(budget, "Unknown smoke route")
  local result = { status = "running", game = version, milestones = {}, clicks = 0, ticks = 0,
    scenario = scenario, speed = renderInterval }
  local phase = "startup"
  local held

  local function top() return game.stack:top() end
  local function snapshot()
    local s, p = top(), game.overworld.player
    local items = {}
    for id, count in pairs(game.save.inventory or {}) do
      items[#items+1] = { id = id, count = count }
    end
    table.sort(items, function(a,b) return a.id < b.id end)
    local party = {}
    for _, mon in ipairs(game.save.party or {}) do
      party[#party+1] = { species = mon.species, level = mon.level, hp = mon.hp,
        nickname = mon.nickname, owned = game.save.pokedex and game.save.pokedex.owned[mon.species] }
    end
    local box = game.save.boxes and game.save.boxes[game.save.currentBox]
    local menus = {}
    for _, item in ipairs(s and s.items or {}) do
      menus[#menus+1] = tostring(type(item) == "table" and (item.label or item.id or "?") or item)
    end
    return {
      stage = phase, mode = s and s.mode, phase = s and s.phase,
      screen = s and s.update and debug.getinfo(s.update, "S").short_src,
      map = game.overworld.map and game.overworld.map.id,
      money = game.save.money, pokedex = game.save.flags.EVENT_GOT_POKEDEX,
      screenId = s and s.screenId, kind = s and s.kind,
      surfing = p and p.surfing, submenu = s and s.submenu == true or nil,
      dexSpecies = s and s.screenId == "DexEntryMenu" and s.def and s.def.id or nil,
      leagueTeam = s and s.teamIndex, leagueMember = s and s.monIndex,
      champion = game.save.flags.EVENT_BEAT_CHAMPION_RIVAL,
      mewtwo = game.save.flags.EVENT_BEAT_MEWTWO,
      trainer = s and s.oppClass, enemyIndex = s and s.enemyIndex,
      safariBalls = game.save.safari and game.save.safari.balls,
      safariSteps = game.save.safari and game.save.safari.steps,
      evolution = s and s.newSpecies, via = s and s.via, cancelable = s and s.cancelable,
      hallOfFame = game.save.hallOfFame and #game.save.hallOfFame,
      enemy = s and s.isBattle and s.enemy and s.enemy.mon and s.enemy.mon.species,
      animation = s and s.isBattle and s.animPlaying and s.animName or nil,
      lastBall = s and s.isBattle and s.lastBall or nil,
      stored = box and #box, lastHeal = game.save.lastHeal and game.save.lastHeal.map,
      lastStored = box and box[#box] and box[#box].species,
      x = p and p.cellX, y = p and p.cellY, moving = p and p.moving, facing = p and p.facing,
      playerName = game.save.player.name, rivalName = game.save.player.rival,
      party = party, bag = items, menus = menus,
      pcPotion = game.save.pcItems and game.save.pcItems.POTION,
      glyphs = s and s.glyphs and table.concat(s.glyphs),
      battle = s and s.isBattle, demo = s and s.demo, oakDemo = s and s.oakDemo,
      prompt = s and s.msgPrompt, index = s and s.index, qty = s and s.qty,
    }
  end
  local function write()
    result.state = snapshot()
    local file = assert(io.open(reportPath, "wb"))
    assert(file:write(Json.encode(result)))
    assert(file:close())
  end
  local function step(n)
    for _ = 1, n or 1 do
      result.ticks = result.ticks + 1
      if section then section.ticks = result.ticks end
      if result.ticks % (progression and 600 or 300) == 0 then write() end
      assert(result.ticks < budget, "Smoke route exceeded its frame budget")
      coroutine.yield()
    end
  end
  -- Fast-forward runs several driver/logic steps per draw. Wait for the
  -- correct hit boxes before clicking, but still sample movement every tick.
  local function awaitDraw()
    if renderInterval > 1 then step((-result.ticks) % renderInterval) end
  end
  local function shot(name)
    assert(love.filesystem.createDirectory("smoke"))
    love.graphics.captureScreenshot("smoke/" .. name .. ".png")
    step(math.max(2, renderInterval))
  end
  local function milestone(name)
    name = prefix .. name
    result.milestones[#result.milestones+1] = { name = name, tick = result.ticks, state = snapshot() }
    write()
    shot(string.format("%02d-%s", #result.milestones, name))
  end
  local function mouseContact()
    return game.modPointers and game.modPointers.mouse
  end
  local function release()
    if held and mouseContact() == held.contact then
      love.mousereleased(held.x, held.y, 1, false)
    end
    held = nil
  end
  local function click(x, y, button)
    assert(not held, "A click cannot interrupt an unfinished steering gesture")
    button = button or 1
    love.mousemoved(x, y, 0, 0, false)
    love.mousepressed(x, y, button, false, 1)
    result.clicks = result.clicks + 1
    step(2)
    love.mousereleased(x, y, button, false, 1)
    step(10)
  end
  local function ui(x, y, button)
    local state, oldPhase = top(), top().phase
    awaitDraw()
    if top() ~= state or state.phase ~= oldPhase then return end
    local r, v = game.renderer:frameRects(), assert(Viewport.rect, "No rendered viewport")
    click(v.x + r.uox + x*r.Ux, v.y + r.uoy + y*r.Uy, button)
  end
  local function dock(index)
    awaitDraw()
    local w, h = love.graphics.getDimensions()
    local cols, cellH = math.max(2, math.min(6, math.floor(w/100))), 32
    local rows = math.max(1, math.min(math.ceil(12/cols), math.floor((h*0.45-48)/cellH)))
    assert(index <= rows*cols and w >= 300 and h >= 240, "Dock control not on first page")
    local height, cellW = rows*cellH+48, w/cols
    click(((index-1)%cols+0.5)*cellW, h-height+math.floor((index-1)/cols)*cellH+cellH/2)
  end
  local function menu(label)
    local s = top()
    if not s or not s.items or not s.tx then return false end
    for i, item in ipairs(s.items) do
      local text = type(item) == "table" and item.label or item
      if text == label then
        local row = i-(s.scroll or 0)
        local count = math.min(s.maxVisible or #s.items, #s.items)
        assert(row >= 1 and row <= count, "Requested menu row is not visible: " .. label)
        local y = s.itemY and (s.ty+s.itemY+(row-1)*s.rowStep)*8
          or (s.ty+s.th-2-(count-row)*s.rowStep)*8
        ui((s.tx+2)*8, y+4)
        return true
      end
    end
    return false
  end
  local function choice(index)
    local s = top()
    assert(s.labels and s.tx and s.firstItem, "Expected a native choice box")
    ui((s.tx+2)*8, (s.ty+s.firstItem+(index-1)*2)*8+4)
  end
  local function listItem(index)
    local s = top()
    assert(s.items and s.rows, "Expected a native item list")
    local row = index-(s.scroll or 0)
    assert(row > 0 and row <= s.rows, "Requested item row is not visible")
    ui(s.itemBox and 56 or 32, s.itemBox and (36+(row-1)*16) or (12+row*16))
  end
  local function advance()
    -- A prompt may have finished typing since the last draw. Let the
    -- caller inspect it again before trying to dismiss it.
    if result.ticks % renderInterval ~= 0 then awaitDraw() return end
    local s = top()
    if s.boxTx then
      ui((s.boxTx+1)*8, (s.boxTy+1)*8)
    elseif s.isBattle and s.phase == "messages" then
      ui(80, 120)
    elseif getmetatable(s) == require("src.ui.IntroMovie")
        or getmetatable(s) == require("src.ui.YellowIntro")
        or getmetatable(s) == require("src.ui.TitleState") then
      ui(80, 72)
    else
      step(12)
    end
  end
  local function untilState(predicate, act, limit)
    local start = result.ticks
    while not predicate() do
      assert(result.ticks-start < (limit or 2400), "Timed out during " .. phase)
      if act then act() else step() end
    end
  end
  local function namePlayer(text)
    local s = top()
    assert(s.glyphs and s.grid, "Expected the native naming screen")
    assert(#s.glyphs == 0, "Naming screen was not empty")
    for n = 1, #text do
      local char, found = text:sub(n,n), false
      for row, cells in ipairs(s:grid()) do
        for col, glyph in ipairs(cells) do
          if glyph == char then
            ui(col*16, 28+row*16)
            found = true
            break
          end
        end
        if found then break end
      end
      assert(found and table.concat(s.glyphs) == text:sub(1,n), "Name glyph click failed: " .. char)
    end
    dock(3)
    untilState(function() return top() ~= s end)
  end
  local function worldPoint(px, py)
    local r, ow, v = game.renderer, game.overworld, assert(Viewport.rect)
    assert(r.wipeSx and r.wipeSy, "World has not rendered")
    return v.x+r.wipeWox+(px-math.floor(ow.camera.x))*r.wipeSx,
      v.y+r.wipeWoy+(py-math.floor(ow.camera.y))*r.wipeSy
  end
  local function worldClick(x, y)
    awaitDraw()
    local wx, wy = worldPoint(x*16+8, y*16+4)
    click(wx, wy)
  end
  local function idle()
    local ow = game.overworld
    return top() == ow and not ow.player.moving and not ow.transitioning
      and not ow.player.inputLocked and not ow.runner:isRunning()
      and #(ow.scriptMoves or {}) == 0 and not ow.emote and not ow.engaging and not ow.healAnim
  end
  local function walkTo(x, y, onStep)
    awaitDraw()
    assert(idle(), "Cannot start walking while a native script or UI owns input")
    local ow, p = game.overworld, game.overworld.player
    local map, start, restarts = ow.map, result.ticks, 0
    local dx, dy = x-p.cellX, y-p.cellY
    assert(dx == 0 or dy == 0, "Expected a cardinal waypoint")
    if dx == 0 and dy == 0 then return end
    dx, dy = dx == 0 and 0 or (dx > 0 and 1 or -1), dy == 0 and 0 or (dy > 0 and 1 or -1)
    while ow.map == map and top() == ow and not ow.runner:isRunning() do
      -- A focus or visibility reset cancels the native contact. Moving the
      -- old pointer now only produces hover events. Let any step land
      -- before starting another drag along the original line.
      if held and mouseContact() ~= held.contact then
        held = nil
        restarts = restarts + 1
        assert(restarts <= 2, "Repeated mouse cancellations during " .. phase)
        untilState(function() return not p.moving or ow.map ~= map or top() ~= ow end, nil, 120)
        awaitDraw()
        if ow.map ~= map or top() ~= ow or ow.runner:isRunning() then break end
        assert(idle() and ow.player == p and dx*(x-p.cellX)+dy*(y-p.cellY) >= 0
          and (dx == 0 and p.cellX == x or dy == 0 and p.cellY == y),
          "World changed during interrupted walk")
      end
      if p.cellX == x and p.cellY == y or p.moving and p.targetX == x and p.targetY == y then
        release()
        untilState(function() return not p.moving or ow.map ~= map end)
        break
      end
      if result.ticks-start >= 900 then
        error(string.format("Walk blocked on %s at %d,%d before %d,%d (%d restarts)",
          map.id, p.cellX, p.cellY, x, y, restarts))
      end
      local wx, wy = worldPoint(p.px+8+dx*40, p.py+4+dy*40)
      if not held then
        assert(not mouseContact(), "Another mouse gesture owns the pointer")
        if restarts > 0 then
          result.walkRestarts = result.walkRestarts or {}
          table.insert(result.walkRestarts, {map=map.id, x=p.cellX, y=p.cellY, toX=x, toY=y, tick=result.ticks})
        end
        love.mousemoved(wx, wy, 0, 0, false)
        love.mousepressed(wx, wy, 1, false, 1)
        held = { x = wx, y = wy, contact = assert(mouseContact(), "Walking press was not registered") }
        result.clicks = result.clicks+1
      else
        love.mousemoved(wx, wy, wx-held.x, wy-held.y, false)
        held.x, held.y = wx, wy
      end
      step()
      if onStep and p.moving and ow.map == map and top() == ow then onStep(p) end
    end
    release()
    step(2)
  end
  local function settle()
    untilState(idle, advance)
  end

  local function startMenu()
    -- Let the overworld's dock render after a battle or menu transition.
    step(12)
    assert(idle(), "Expected idle overworld before opening the Start menu")
    dock(3)
    untilState(function() return top().screenId == "StartMenu" end, nil, 180)
  end
  local function partyAction(slot, action)
    local party = top()
    assert(party.screenId == "PartyMenu", "Expected the party screen")
    ui(60,(slot-1)*16+8)
    assert(party.submenu and party.index == slot, "Did not open the requested party slot")
    for i, item in ipairs(party.subItems) do
      if item.action == action then
        ui(120,(18-2*#party.subItems)*8+(i-1)*16+4)
        return
      end
    end
    error("Missing party command " .. action)
  end
  local function continueGame(checkpoint)
    untilState(function() return top().items and top().tx end, advance)
    assert(menu("CONTINUE"), "The new save was not offered at the title")
    untilState(function() return top().titleUiBox and top().save end)
    if checkpoint then milestone(checkpoint) end
    ui(80,96)
    settle()
  end
  local function saveAndReload(prefix)
    startMenu()
    assert(menu("SAVE"), "Missing SAVE command")
    untilState(function() return top().labels and top().firstItem end, advance)
    choice(1)
    settle()
    milestone(prefix == "" and "game-saved" or prefix .. "saved")
    startMenu()
    assert(menu("QUIT"), "Missing QUIT command")
    untilState(function() return top().labels and top().firstItem end, advance)
    choice(1)
    untilState(function() return top().screenId == "TitleState" end)
    continueGame(prefix .. "continue-info")
  end
  local function checkHealed()
    for _, mon in ipairs(game.save.party) do
      assert(mon.hp == mon.stats.hp and not mon.status, "Party member not fully healed")
      for _, move in ipairs(mon.moves) do
        assert(move.pp == game.data.moves[move.id].pp, "PP not fully restored for " .. move.id)
      end
    end
  end
  local function heal(x, y)
    local map, previous = game.overworld.map.id, game.save.lastHeal
    worldClick(x,y)
    untilState(function() return top().labels and top().firstItem end, advance)
    assert(top().labels[1] == "HEAL", "Expected the nurse's HEAL option")
    choice(1)
    -- Yellow can briefly look idle while Pikachu hops onto the counter.
    -- A repeat visit to this Center must produce a new healing record.
    untilState(function()
      local heal = game.save.lastHeal
      return heal and heal ~= previous and heal.map == map and idle()
    end, advance, 4800)
    checkHealed()
  end
  local function route(filename)
    local file = assert(os.getenv("POKEPORT_DRIVER")):gsub("driver%.lua$", filename)
    local play = assert(loadfile(file))()
    play(game, {
      top=top, idle=idle, step=step, ui=ui, dock=dock, menu=menu, choice=choice,
      listItem=listItem, worldClick=worldClick, walkTo=walkTo, advance=advance,
      untilState=untilState, milestone=milestone, namePlayer=namePlayer, result=section or result,
      startMenu=startMenu, partyAction=partyAction, continueGame=continueGame, saveAndReload=saveAndReload,
      heal=heal, checkHealed=checkHealed,
      stage=function(name) phase=name end,
    })
  end

  -- Separate results for each chapter keep previous rosters and setup logs.
  local function chapter(key, mode, filename)
    prefix = key .. "-"
    section = {scenario=mode, game=version, ticks=result.ticks, started=result.ticks}
    result[key] = section
    route(filename)
    section.finished = result.ticks
    section, prefix = nil, ""
  end
  local function run()
    assert(love.filesystem.getIdentity() == os.getenv("POKEPORT_IDENTITY"),
      "Unexpected save identity")
    assert(version == os.getenv("POKEPORT_VERSION"), "Unexpected game version")
    assert(not require("src.core.SaveData").isPortable(), "Portable mode is not isolated")
    local loaded = game.modStatus.loaded
    assert(#loaded == 1 and loaded[1].id == "click_to_move", "Expected only Mouse Adventure loaded")
    assert(#game.modStatus.errors == 0, "The mod loader reported errors")
    step(3)
    milestone("boot")
    local names = 0
    untilState(function() return top().isOverworld and names == 2 end, function()
      local s = top()
      if s.glyphs and s.grid then
        names = names + 1
        assert(names <= 2, "Unexpected extra naming screen")
        namePlayer(names == 1 and "ASH" or "GARY")
        milestone(names == 1 and "named-ash" or "named-gary")
      elseif not menu("NEW GAME") and not menu("NEW NAME") then
        advance()
      end
    end, 7200)
    phase = "bedroom"
    assert(game.save.player.name == "ASH" and game.save.player.rival == "GARY",
      "The requested names were not saved")
    assert(game.overworld.map.id == "REDS_HOUSE_2F", "Expected the starting bedroom")
    settle()
    milestone("bedroom")
    phase = "pc-potion"
    walkTo(1, 6)
    walkTo(1, 2)
    walkTo(0, 2)
    worldClick(0, 1)
    untilState(function() return top().items and top().tx end, advance)
    local pc = top()
    assert(pc.index == 1, "Expected the first PC row")
    love.wheelmoved(0, -1)
    step(3)
    assert(top() == pc and pc.index == 2, "Wheel did not move down exactly one PC row")
    love.wheelmoved(0, 1)
    step(3)
    assert(top() == pc and pc.index == 1, "Wheel did not return to the first PC row")
    assert(menu("WITHDRAW ITEM"), "The bedroom PC did not offer withdrawal")
    untilState(function() return top().kind == "pc_item_withdraw" end)
    local potion
    for i, item in ipairs(top().items) do
      if item.value == "POTION" then potion = i end
    end
    listItem(assert(potion, "The PC Potion is missing"))
    untilState(function() return getmetatable(top()) == require("src.ui.QuantityBox") end)
    assert(top().qty == 1, "Expected to withdraw exactly one Potion")
    ui(140, 84) -- confirm by clicking the displayed amount
    untilState(function()
      return game.save.inventory.POTION == 1 and not game.save.pcItems.POTION
    end, advance)
    milestone("potion-withdrawn")
    untilState(function() return top().kind == "pc_item_withdraw" end, advance)
    listItem(#top().items)
    untilState(function() return top().items and top().tx end)
    assert(menu("LOG OFF"), "Could not log off the bedroom PC")
    settle()

    phase = "downstairs"
    walkTo(7, 2)
    walkTo(7, 1)
    untilState(function() return game.overworld.map.id == "REDS_HOUSE_1F" and idle() end)
    milestone("downstairs")
    phase = "outside"
    walkTo(7, 6)
    walkTo(3, 6)
    -- The mat needs DOWN held through landing. Aim past the edge so the
    -- native exit takes over before walkTo releases the mouse.
    walkTo(3, game.overworld.map.heightCells)
    untilState(function() return game.overworld.map.id == "PALLET_TOWN" and idle() end)
    milestone("outside")

    phase = "oak-scene"
    walkTo(10, game.overworld.player.cellY)
    walkTo(10, version == "yellow" and 0 or 1)
    milestone("oak-triggered")
    if version == "yellow" then
      -- Observe the actual post-throw prompt. Reaching the lab alone would
      -- also pass if a broken engine or mod skipped Oak's demonstration.
      untilState(function()
        local s = top()
        return s.isBattle and s.demo and s.oakDemo and s.result and s.msgPrompt
      end, advance, 7200)
      milestone("oak-catch-prompt")
    end
    untilState(function()
      return game.overworld.map.id == "OAKS_LAB"
        and game.save.flags.EVENT_OAK_ASKED_TO_CHOOSE_MON and idle()
    end, advance, 7200)
    assert(game.save.flags.EVENT_FOLLOWED_OAK_INTO_LAB, "Oak escort was not completed")
    milestone("oak-lab")

    phase = "starter"
    local species = version == "red" and "CHARMANDER"
      or version == "blue" and "SQUIRTLE" or "PIKACHU"
    local ballX = version == "red" and 6 or 7
    walkTo(5, 4)
    walkTo(ballX, 4)
    worldClick(ballX, 3)
    untilState(function() return game.save.flags.EVENT_GOT_STARTER and idle() end, function()
      local s = top()
      if getmetatable(s) == require("src.ui.DexEntryMenu") then
        ui(80, 72)
      elseif s.labels and s.firstItem then
        -- The take-starter question precedes the gift; the optional nickname
        -- question appears after the real party member has been added.
        choice(#game.save.party == 0 and 1 or 2)
      else
        advance()
      end
    end, 3600)
    assert(#game.save.party == 1 and game.save.party[1].species == species,
      "Received the wrong starter")
    result.starter = species
    milestone("starter-received")

    phase = "rival-battle"
    walkTo(game.overworld.player.cellX, 5)
    walkTo(5, 5)
    walkTo(5, 6)
    untilState(function() return top().isBattle and not top().demo end, advance)
    local battle = top()
    milestone("gary-battle-started")
    local StatBox = require("src.battle.BattleState").StatBox
    untilState(function() return battle.result and top() == game.overworld end, function()
      if getmetatable(top()) == StatBox then
        ui(112, 48)
      elseif top() ~= battle then
        advance()
      elseif battle.phase == "menu" then
        ui(88, 116)
      elseif battle.phase == "moveSelect" then
        ui(60, 108)
      else
        advance()
      end
    end, 9000)
    assert(battle.result == "win" or battle.result == "lose", "Rival battle did not resolve naturally")
    result.battleResult = battle.result
    untilState(function() return game.save.flags.EVENT_BATTLED_RIVAL_IN_OAKS_LAB end)
    phase = extended and "post-rival" or "complete"
    milestone("gary-battle-completed")
    if extended then route("extended.lua") end
    if scenario == "league" then
      chapter("clear", "progression", "progression.lua")
      chapter("rematch", "rematch", "rematch.lua")
      chapter("road", "climb", "gates.lua")
    elseif scenario == "tour" then
      chapter("gate", "nobadge", "gates.lua")
      chapter("gyms", "tour", "gyms.lua")
    elseif scenario == "pewter" then
      route("pewter.lua")
    end
    if healing then
      assert(#result.captureAttempts >= 3 and result.captureAttempts[1].result == "run"
        and result.captureAttempts[2].result == "run" and result.caught, "Missed a recovery")
      checkHealed()
      phase = "complete"
      milestone("healing-restored")
    end
    if progression then route("progression.lua") end
    if safari then route("safari.lua") end
    if trades then route("trades.lua") end
  end
  local ok, err = xpcall(run, debug.traceback)
  release()
  if not ok then
    result.status, result.error = "failed", err
    write()
    shot("failure")
    error(err)
  end
  result.status = "passed"
  write()
end
