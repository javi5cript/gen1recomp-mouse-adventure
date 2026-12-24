-- A separate run from the League route. Keep the two-member party and the
-- actual balance from the extended route. Only the first location is staged.
return function(game, h)
  local result, top, ui = h.result, h.top, h.ui
  local wait, mark, stage, advance = h.untilState, h.milestone, h.stage, h.advance
  local ow, save = game.overworld, game.save
  local gate, center = "SAFARI_ZONE_GATE", "SAFARI_ZONE_CENTER"
  local money, stock, hp = save.money, save.inventory.POKE_BALL, save.party[1].hp
  assert(result.scenario == "safari" and love.filesystem.getIdentity():match(
    "^mouse%-adventure%-smoke%-" .. result.game .. "%-[%x%-]+$"), "Expected an isolated Safari run")
  assert(h.idle() and #save.party == 2 and save.party[2].nickname == "MOUSE"
    and money > 500 and money < 1000, "Expected the extended route party and balance")
  local log = {battles={}, commands={}, throws=0, entry=money, regularBalls=stock}
  result.safari = log
  result.setup = {{tick=result.ticks, command="warp SAFARI_ZONE_GATE 3 3"}}
  require("src.dev.Console").new(game):exec(result.setup[1].command)
  h.step(12)
  wait(h.idle)

  local function ask() return top().labels and top().firstItem and top().pending == nil end
  local function arrive(map)
    wait(function() return h.idle() and ow.map.id == map end, advance, 4000)
  end
  local function enter(yes)
    assert(ow.map.id == gate and not save.safari and ow.player.cellY >= 3, "Not at the gate")
    h.walkTo(ow.player.cellX,2)
    wait(ask, advance)
    h.choice(yes and 1 or 2)
  end
  enter(false)
  arrive(gate)
  assert(ow.player.cellY == 3 and not save.safari and save.money == money, "Declining cost money or let us in")
  mark("admission-declined")
  stage("safari-entry")
  enter(true)
  arrive(center)
  local safari = assert(save.safari, "Missing Safari game")
  assert(safari.balls == 30 and safari.steps == 500 and save.money == money-500, "Incorrect paid admission")
  log.paid, log.steps, log.balls = money-save.money, safari.steps, safari.balls
  mark("safari-paid")

  local function leave(yes)
    -- Walk off the arrival tile before trying to cross the exit mat.
    assert(ow.map.id == center and ow.player.cellX == 14, "Expected the west gate lane")
    if ow.player.cellY == 25 then
      h.walkTo(14,24)
      arrive(center)
    end
    h.walkTo(14,26)
    wait(ask, advance)
    assert(ow.map.id == gate, "Expected the leaving-early prompt")
    h.choice(yes and 1 or 2)
    arrive(yes and gate or center)
    if yes then
      assert(not save.safari and ow.player.cellY >= 3, "Early exit did not end the Safari game")
    else
      assert(save.safari == safari and safari.balls == 30, "Staying restarted the game or lost balls")
    end
  end
  stage("safari-stay")
  leave(false)
  assert(save.money == money-500, "Staying charged a second fee")
  mark("safari-stay")
  h.walkTo(14,23)
  arrive(center)
  assert(safari.steps < 500 and safari.steps >= 495, "Steps did not count down")

  -- The wild opponent can flee on any turn. Continue the sequence at the
  -- next encounter, keeping the game's actual catch rates and random rolls.
  stage("safari-hunt")
  local dex = false
  local function command(b)
    local n, rate = #log.commands, b.safariCatchRate
    if n == 0 then
      mark("safari-commands")
      ui(124,116)
      assert(b.menuIndex == 2 and b.baitFactor > 0 and b.escapeFactor == 0
        and b.safariCatchRate == math.floor(rate/2), "BAIT failed")
      mark("safari-bait")
      return "bait"
    elseif n == 1 then
      ui(48,132)
      assert(b.menuIndex == 3 and b.baitFactor == 0 and b.escapeFactor > 0
        and b.safariCatchRate == math.min(rate*2,255), "THROW ROCK failed")
      mark("safari-rock")
      return "rock"
    elseif n == 2 or log.caught then
      ui(124,132)
      assert(b.menuIndex == 4 and b.result == "run", "Safari RUN failed")
      if n == 2 then mark("safari-run") end
      return "run"
    end
    assert(safari.balls > 0, "Safari ball menu stayed open after the last throw")
    ui(32,116)
    log.throws = log.throws+1
    assert(b.menuIndex == 1 and safari.balls == 30-log.throws, "Incorrect Safari Ball count")
    if log.throws == 1 then
      wait(function() return b.animPlaying and b.animName == "ULTRATOSS_ANIM" end, nil, 1200)
      assert(b.lastBall == "SAFARI_BALL", "Unexpected ball type")
      mark("safari-ball")
    end
    return "ball"
  end
  local function battle(b)
    assert(b.kind == "wild" and b.safari == safari and not b.demo, "Expected a Safari encounter")
    local info = {species=b.enemy.mon.species, level=b.enemy.mon.level, steps=safari.steps, balls=safari.balls}
    log.battles[#log.battles+1] = info
    wait(function() return h.idle() and b.result end, function()
      if top() == b and b.phase == "menu" then
        log.commands[#log.commands+1] = command(b)
        assert(save.inventory.POKE_BALL == stock and safari.balls == 30-log.throws, "Wrong ball spent")
      elseif getmetatable(top()) == require("src.ui.DexEntryMenu") then
        assert(b.result == "caught" and top().def.id == info.species, "Wrong Safari Pokedex entry")
        if not dex then dex = true mark("safari-dex") end
        ui(80,72)
      elseif ask() then
        assert(b.result == "caught" and dex, "Unexpected Safari prompt")
        h.choice(2)
      else
        advance()
      end
    end, 30000)
    info.outcome = b.result
    if b.result == "caught" then
      local mon = save.party[3]
      assert(dex and b.lastBall == "SAFARI_BALL" and #save.party == 3 and mon.species == info.species
        and mon.level == info.level and not mon.nickname and save.pokedex.owned[info.species], "Missing Safari catch")
      log.caught = info.species
      mark("safari-caught")
    else
      assert(b.result == "run", "Unexpected Safari battle result")
    end
    assert(save.party[1].hp == hp and save.inventory.POKE_BALL == stock, "Safari affected HP or normal balls")
  end
  local function walkGrass(x)
    repeat
      assert(ow.player.cellY == 23 and safari.steps > 0, "Lost the Safari grass path")
      h.walkTo(x,23)
      wait(h.idle, function()
        if top().isBattle then battle(top()) else advance() end
      end, 32000)
    until not save.safari or ow.player.cellX == x or (log.caught and x ~= 14)
  end
  while save.safari and not log.caught do
    walkGrass(7)
    if save.safari then walkGrass(14) end
  end
  assert(log.caught, "No Safari catch before time or balls ran out")
  log.remaining, log.timeLeft = safari.balls, safari.steps
  stage("safari-exit")
  if save.safari then
    leave(true)
  else
    -- A successful final throw also ends the game and returns to the gate.
    assert(safari.balls == 0 or safari.steps == 0, "Safari session ended prematurely")
    arrive(gate)
  end
  assert(save.money == money-500 and not save.inventory.SAFARI_BALL, "Fee or ball balance changed on exit")
  mark("safari-returned")

  -- The earlier Poké Mart purchase leaves less than a second admission.
  stage("safari-low-funds")
  local left = save.money
  enter(true)
  if result.game == "yellow" then
    arrive(center)
    local low = save.safari
    assert(low and low.balls == math.min(29,math.floor(left/23)+1) and save.money == 0,
      "Yellow did not offer reduced admission")
    log.discountBalls = low.balls
    mark("discount-admission")
    leave(true)
  else
    arrive(gate)
    assert(not save.safari and save.money == left, "Underfunded entry succeeded or took money")
    log.denied = true
    mark("underfunded-admission-refused")
  end
  stage("safari-save")
  h.saveAndReload("safari-")
  local loaded = game.save
  assert(loaded ~= save and not loaded.safari and loaded.money == save.money and game.overworld.map.id == gate
    and loaded.inventory.POKE_BALL == stock and not loaded.inventory.SAFARI_BALL,
    "Safari session or ball balance changed after reload")
  assert(#loaded.party == 3 and loaded.party[3].species == log.caught and loaded.pokedex.owned[log.caught],
    "Safari catch did not survive reload")
  stage("complete")
  mark("safari-restored")
end
