-- Continue the same fresh game. All actions use the opening driver's
-- mouse callbacks. In particular, wait for real grass encounters and let
-- the game decide each escape, capture, item cost and party change.
return function(game, h)
  local ow, result = game.overworld, h.result
  local top, ui, wait, advance = h.top, h.ui, h.untilState, h.advance
  local stage, mark = h.stage, h.milestone
  local function count(id) return game.save.inventory[id] or 0 end
  local function selectItem(id)
    for i, item in ipairs(top().items) do
      if item.value == id then h.listItem(i); return end
    end
    error("Missing list entry for " .. id)
  end
  local function hasChoice()
    return top().labels and top().firstItem
  end
  local function back() ui(80,72,2) end
  local StatBox = require("src.battle.BattleState").StatBox
  local recover = false
  result.captureAttempts = {}
  local function wildBattle(battle, catch)
    assert(battle.kind == "wild" and not battle.demo, "Unexpected battle on Route 1")
    local species = battle.enemy.mon.species
    local balls, attempts = count("POKE_BALL"), 0
    local dex, named, opened, commands = false, false, false, false
    local log, weaken, retreat
    local function checkpoint(name)
      local i = #result.captureAttempts
      mark(i == 1 and name or name .. "-" .. i)
    end
    if catch then
      log = {species=species, hp=battle.enemy.mon.hp}
      result.captureAttempts[#result.captureAttempts+1] = log
      -- A single unboosted hit improves the odds. Pikachu's electric
      -- attack can knock out a low-level Pidgey, so skip it in Yellow.
      local lead = game.save.party[1]
      weaken = result.game ~= "yellow" and lead.hp*2 > lead.stats.hp
      checkpoint("wild-encounter")
    end
    wait(function() return battle.result and top() == ow end, function()
      local s = top()
      if s == battle and s.phase == "menu" then
        if catch then
          if not commands then checkpoint("wild-commands"); commands = true end
          assert(count("POKE_BALL") > 0, "Ran out of balls during the wild encounter")
          local lead = game.save.party[1]
          -- Wait for damage only at full HP. The first hit opens ITEM
          -- for the Potion. Later hits trigger the two nurse visits.
          local visit = result.scenario == "healing" and #result.captureAttempts <= 2
          local damaged = lead.hp < lead.stats.hp
          if result.potion and (lead.hp*2 <= lead.stats.hp or (visit and damaged)) then
            retreat = true
            ui(136,132) -- RUN, heal at the Center and find another encounter
          elseif weaken or (not damaged and (not result.potion or visit)) then
            ui(88,116)
          else
            ui(88,132) -- ITEM
          end
        else
          ui(136,132) -- RUN
        end
      elseif catch and s == battle and s.phase == "moveSelect" then
        -- Once the target is weakened, wait for damage using a status
        -- move so the Potion test still requires real missing HP.
        local slot
        for i, move in ipairs(battle.player.curMoves) do
          if weaken and (move.id == "TACKLE" or move.id == "SCRATCH") then
            slot, log.attack = i, move.id
          elseif not weaken and (move.id == "GROWL" or move.id == "TAIL_WHIP") then
            slot = i
          end
        end
        assert(slot, "Expected the starter's initial moves")
        weaken = false
        ui(60,100+slot*8)
      elseif catch and getmetatable(s) == StatBox then
        ui(112,48)
      elseif catch and s.kind == "bag" then
        if not opened then
          opened = true
          local hp, potions = game.save.party[1].hp, count("POTION")
          checkpoint("battle-bag")
          back()
          wait(function() return top() == battle and battle.phase == "menu" end)
          assert(count("POKE_BALL") == balls and count("POTION") == potions and game.save.party[1].hp == hp,
            "Cancelling the battle bag spent an item or lost HP")
          checkpoint("battle-bag-cancelled")
        elseif not result.potion then
          selectItem("POTION")
          wait(function() return top().pickOnly end)
          local lead, potions = game.save.party[1], count("POTION")
          local hp = lead.hp
          ui(60,8)
          assert(lead.hp > hp and count("POTION") == potions-1,
            "Using a Potion did not heal the starter and consume one item")
          result.potion = {before=hp, after=lead.hp}
          mark("potion-used")
          wait(function() return top() == battle end, advance)
        else
          selectItem("POKE_BALL")
          attempts = attempts+1
          assert(count("POKE_BALL") == balls-attempts, "Expected a ball to be consumed")
          if attempts == 1 then
            wait(function()
              local anim = battle.animPlayer
              return battle.animPlaying and battle.animName == "TOSS_ANIM"
                and anim.stepIndex >= math.ceil(#anim.steps/2)
            end, nil, 600)
            assert(battle.lastBall == "POKE_BALL", "Unexpected ball type")
            checkpoint("ball-thrown")
          end
        end
      elseif catch and getmetatable(s) == require("src.ui.DexEntryMenu") then
        if not dex then mark("caught-dex-entry"); dex = true end
        ui(80,72)
      elseif catch and hasChoice() and s.pending == nil then
        assert(battle.result == "caught" and dex, "Unexpected prompt before the catch")
        h.choice(1) -- give the new party member a nickname
      elseif catch and s.glyphs and s.grid then
        h.namePlayer("MOUSE")
        named = true
      else
        advance()
      end
    end, 18000)
    if not catch then
      assert(battle.result == "run", "Could not escape the wild encounter")
      result.escapes = result.escapes + 1
      if result.escapes == 1 then mark("wild-escape") end
      return
    end
    log.result, log.throws, log.remainingHP = battle.result, attempts, battle.enemy.mon.hp
    assert(balls-count("POKE_BALL") == attempts, "Ball use did not match the number of throws")
    if (retreat and battle.result == "run") or (log.attack and battle.result == "win") then
      assert(#game.save.party == 1 and not game.save.pokedex.owned[species], "Uncaught target joined the party")
      if retreat then result.escapes = result.escapes+1 end
      if result.scenario == "healing" and #result.captureAttempts <= 2 then
        local lead = game.save.party[1]
        assert(retreat and lead.hp > 0 and lead.hp < lead.stats.hp, "No damage before healing")
        mark("retreated-" .. #result.captureAttempts)
      end
      recover = true
      return
    end
    assert(battle.result == "caught" and attempts > 0, "Wild capture ended in " .. tostring(battle.result))
    local mon = game.save.party[2]
    assert(#game.save.party == 2 and mon.species == species, "Caught Pokemon missing from party")
    assert(dex and game.save.pokedex.owned[species], "Missing Pokedex registration")
    assert(named and mon.nickname == "MOUSE", "Nickname was not retained")
    result.caught = {species=species, nickname=mon.nickname, throws=result.purchase.count-count("POKE_BALL")}
    mark("wild-caught")
  end

  -- A wild encounter can interrupt any leg, including the final step.
  -- Release steering before attending to the battle, then resume only the
  -- unfinished leg. The mod itself still receives ordinary held input.
  result.escapes = 0
  local function settle(catch)
    wait(h.idle, function()
      if top().isBattle then wildBattle(top(), catch) else advance() end
    end, 24000)
  end
  local function go(x, y, catch)
    local map = ow.map
    repeat
      h.walkTo(x, y)
      settle(catch)
    until ow.map ~= map or (ow.player.cellX == x and ow.player.cellY == y)
      or (catch and (result.caught or recover))
  end
  local function enter(x, y, map)
    go(x,y)
    assert(ow.map.id == map, "Expected " .. map .. ", reached " .. ow.map.id)
  end
  local function leaveLab()
    enter(5,ow.map.heightCells,"PALLET_TOWN")
    go(12,12); go(9,12); go(9,6); go(10,6)
    enter(10,-1,"ROUTE_1")
  end
  local route = {{10,30},{8,30},{8,26},{12,26},{12,21},{9,21},{9,17},{17,17}}
  -- The second youngster patrols the four grass tiles at y=13. Check
  -- both his current tile and destination, leaving a tile of clearance.
  -- A wild battle may interrupt the sidestep, so look again afterwards.
  result.routeDetours = 0
  local function crossGrass(from, to)
    local x = 17
    go(x,from)
    for i = 1,8 do
      if not ow:npcAtCell(x,13) and not ow:npcAtCell(x == 17 and 16 or 15,13) then
        go(x,to)
        if x ~= 17 then go(17,to) end
        return
      end
      x = x == 17 and 14 or 17
      result.routeDetours = result.routeDetours+1
      go(x,from)
    end
    error("Could not pass the Route 1 youngster")
  end
  local function toMart(interruptDrag)
    for _, p in ipairs(route) do go(p[1],p[2]) end
    crossGrass(14,12)
    go(17,4); go(10,4)
    enter(10,-1,"VIRIDIAN_CITY")
    go(20,28); go(19,28); go(19,26); go(26,26)
    if interruptDrag then
      -- Reproduce a lost drag on the original approach to the Mart. Use
      -- the engine's cancellation event without changing window focus.
      local interrupted = false
      h.walkTo(26,20,function(p)
        if not interrupted and p.targetX == 26 and p.targetY == 25 then
          assert(game.modPointers and game.modPointers.mouse, "Expected a live drag")
          interrupted = true
          game:cancelPointers()
          wait(h.idle, nil, 120)
          assert(p.cellX == 26 and p.cellY == 25, "Drag did not stop at the intended tile")
          mark("mart-drag-cancelled")
        end
      end)
      assert(interrupted and ow.player.cellX == 26 and ow.player.cellY == 20 and h.idle(),
        "Did not finish the interrupted walk to the Mart")
      mark("mart-walk-resumed")
    else
      go(26,20)
    end
    go(29,20)
    enter(29,19,"VIRIDIAN_MART")
  end
  local function toRoute()
    go(3,ow.player.cellY)
    enter(3,ow.map.heightCells,"VIRIDIAN_CITY")
    go(29,20); go(26,20); go(26,26); go(19,26); go(19,28); go(20,28)
    enter(20,ow.map.heightCells,"ROUTE_1")
  end

  stage("parcel")
  settle()
  leaveLab()
  mark("route-one")
  -- Guarantee coverage of the native RUN command even on a quiet route.
  for i = 1,80 do
    if result.escapes > 0 then break end
    go(10,i%2 == 1 and 33 or 35)
  end
  assert(result.escapes > 0, "No wild encounter for the escape test")
  toMart(result.scenario == "healing")
  assert(count("OAKS_PARCEL") == 1 and game.save.flags.EVENT_GOT_OAKS_PARCEL,
    "The clerk did not hand over the parcel")
  mark("parcel-received")

  stage("pokedex")
  toRoute()
  go(10,4); go(17,4)
  crossGrass(12,14)
  for i = #route,1,-1 do go(route[i][1],route[i][2]) end
  enter(10,ow.map.heightCells,"PALLET_TOWN")
  go(10,6); go(9,6); go(9,12); go(12,12)
  enter(12,11,"OAKS_LAB")
  go(5,3)
  h.worldClick(5,2)
  wait(function() return game.save.flags.EVENT_GOT_POKEDEX and h.idle() end, advance, 7200)
  assert(count("OAKS_PARCEL") == 0 and game.save.flags.EVENT_OAK_GOT_PARCEL,
    "Oak did not accept the parcel")
  mark("pokedex-received")

  stage("shop")
  leaveLab()
  toMart()
  go(3,5); go(2,5)
  h.worldClick(0,5)
  wait(function() return top().screenId == "ShopMenu" end, advance)
  mark("shop-counter")
  local shop = top()
  assert(h.menu("BUY"), "Missing BUY command")
  wait(function() return top().itemBox end, nil, 120)
  local list, before, money = top(), count("POKE_BALL"), game.save.money
  selectItem("POKE_BALL")
  local box = top()
  assert(getmetatable(box) == require("src.ui.QuantityBox") and box.qty == 1, "Missing quantity box")
  love.wheelmoved(0,4)
  h.step(10)
  assert(top() == box and box.qty == 5, "Wheel failed to select five balls")
  mark("shop-quantity")
  ui(148,84)
  wait(hasChoice)
  h.choice(2)
  wait(function() return top() == list end)
  assert(count("POKE_BALL") == before and game.save.money == money, "Cancelled purchase changed the bag or money")
  mark("purchase-cancelled")
  selectItem("POKE_BALL")
  local price = game.data.items.POKE_BALL.price
  -- The native selector wraps from 1 to 99. Let the clerk refuse this
  -- purchase, then reopen BUY to check that the menu is still usable.
  love.wheelmoved(0,-1)
  h.step(3)
  assert(top().qty == 99 and 99*price > money, "Expected an unaffordable order")
  ui(148,84)
  wait(hasChoice)
  h.choice(1)
  wait(function() return top().boxTx and top().done end, advance)
  assert(count("POKE_BALL") == before and game.save.money == money, "Declined purchase spent money or gave items")
  mark("purchase-refused")
  wait(function() return top() == shop end, advance)
  assert(h.menu("BUY"), "Could not reopen BUY after a refused purchase")
  wait(function() return top().itemBox end, nil, 120)
  list = top()
  selectItem("POKE_BALL")
  local purchase = math.min(12,math.floor(money/price))
  assert(purchase >= 5, "Insufficient starting money for capture coverage")
  for remaining = purchase-1,1,-6 do
    love.wheelmoved(0,math.min(6,remaining))
    h.step(14)
  end
  assert(top().qty == purchase, "Unexpected purchase quantity")
  ui(148,84)
  wait(hasChoice)
  h.choice(1)
  wait(function() return top() == list end, advance)
  assert(count("POKE_BALL") == before+purchase and game.save.money == money-purchase*price,
    "Receipt, inventory and money did not agree")
  result.purchase = {count=purchase, cost=purchase*price}
  mark("balls-bought")
  back()
  wait(function() return top() == shop end)
  assert(h.menu("QUIT"), "Missing QUIT command")
  settle()

  local function healAtCenter()
    go(17,4); go(10,4)
    enter(10,-1,"VIRIDIAN_CITY")
    go(20,28); go(19,28); go(19,26); go(23,26)
    enter(23,25,"VIRIDIAN_POKECENTER")
    go(3,3)
    h.heal(3,1)
  end
  stage("capture")
  toRoute()
  go(10,4); go(17,4)
  -- Walk back and forth in grass without forcing an encounter or a seed.
  for i = 1,80 do
    go(17,i%2 == 1 and 9 or 6,true)
    if result.caught then break end
    if recover then
      recover = false
      stage("capture-recovery")
      healAtCenter()
      mark("capture-healed-" .. #result.captureAttempts)
      enter(3,ow.map.heightCells,"VIRIDIAN_CITY")
      go(19,26); go(19,28); go(20,28)
      enter(20,ow.map.heightCells,"ROUTE_1")
      go(10,4); go(17,4)
      stage("capture")
    end
  end
  assert(result.caught, "No catch after repeated walks through the grass")

  stage("party")
  h.startMenu()
  assert(h.menu("POKéMON"), "Missing party command")
  wait(function() return top().screenId == "PartyMenu" end)
  local party = top()
  h.partyAction(2,"stats")
  wait(function() return top().screenId == "SummaryMenu" and (top().whiteHold or 0) <= 0 end)
  assert(top().mon == game.save.party[2], "Displayed the wrong Pokemon's summary")
  ui(80,72)
  assert(top().page == 2, "Could not open the moves page")
  mark("caught-summary")
  ui(80,72)
  wait(function() return top() == party end)
  local lead, new = game.save.party[1], game.save.party[2]
  local function swap()
    h.partyAction(2,"switch")
    assert(party.swapFrom == 2, "Did not enter SWITCH mode")
    ui(60,8)
    wait(function() return not party.swapAnim end)
  end
  swap()
  assert(game.save.party[1] == new and game.save.party[2] == lead, "Switch did not reorder the party")
  mark("party-swapped")
  swap()
  assert(game.save.party[1] == lead and game.save.party[2] == new, "Could not restore the party order")
  back()
  wait(function() return top().screenId == "StartMenu" end)
  back()
  settle()

  stage("pokecenter")
  healAtCenter()
  mark("party-healed")

  stage("storage")
  go(3,4); go(13,4)
  h.worldClick(13,3)
  wait(function() return top().items and top().tx end, advance)
  local pc = top()
  assert(h.menu("SOMEONE'S PC"), "Missing storage PC")
  wait(function() return top().screenId == "BoxMenu" end, advance)
  local storage, box = top(), game.save.boxes[game.save.currentBox]
  assert(#box == 0, "A fresh game's first box should be empty")
  assert(h.menu("DEPOSIT <PK><MN>"), "Missing DEPOSIT command")
  wait(function() return top().kind == "pc_box_deposit" end)
  assert(top().items[2].label == "MOUSE", "Wrong Pokemon on the deposit list")
  h.listItem(2)
  assert(h.menu("DEPOSIT"), "Missing deposit confirmation")
  wait(function() return top() == storage end, advance)
  assert(#game.save.party == 1 and game.save.party[1] == lead and #box == 1 and box[1] == new,
    "Deposit did not transfer the selected Pokemon")
  mark("pokemon-deposited")
  assert(h.menu("DEPOSIT <PK><MN>"), "Missing DEPOSIT with one party member")
  wait(function() return top().boxTx and top().done end, advance)
  assert(#game.save.party == 1 and game.save.party[1] == lead and #box == 1 and box[1] == new,
    "The PC allowed depositing the last party member")
  mark("last-deposit-refused")
  wait(function() return top() == storage end, advance)
  assert(h.menu("WITHDRAW <PK><MN>"), "Missing WITHDRAW command")
  wait(function() return top().kind == "pc_box_withdraw" end)
  assert(top().items[1].label == "MOUSE", "Wrong Pokemon on the withdrawal list")
  h.listItem(1)
  assert(h.menu("WITHDRAW"), "Missing withdrawal confirmation")
  wait(function() return top() == storage end, advance)
  assert(#box == 0 and #game.save.party == 2 and game.save.party[2] == new,
    "Withdraw did not return the same Pokemon to the party")
  mark("pokemon-withdrawn")
  assert(h.menu("SEE YA!"), "Missing storage exit")
  wait(function() return top() == pc end)
  assert(h.menu("LOG OFF"), "Missing PC exit")
  settle()

  stage("save-continue")
  local previous, x, y = game.save, ow.player.cellX, ow.player.cellY
  local balls, balance = count("POKE_BALL"), game.save.money
  h.saveAndReload("")
  assert(game.save ~= previous and game.overworld.map.id == "VIRIDIAN_POKECENTER"
    and game.overworld.player.cellX == x and game.overworld.player.cellY == y, "Continue did not reload the saved position")
  local restored = game.save.party[2]
  assert(restored and restored.species == result.caught.species and restored.nickname == "MOUSE"
    and game.save.pokedex.owned[restored.species] and game.save.party[1].species == result.starter
    and count("POKE_BALL") == balls and count("POTION") == 0 and game.save.money == balance
    and #game.save.boxes[game.save.currentBox] == 0,
    "Party, Pokedex, money or inventory did not survive Continue")
  stage(result.scenario == "extended" and "complete" or result.scenario .. "-setup")
  mark("save-restored")
end
