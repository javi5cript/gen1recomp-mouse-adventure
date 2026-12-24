-- Offline trade exercises. The partner is an in-memory test party. LinkState
-- owns the local choices, exchange, autosaves and evolution movies.
return function(game, h)
  local r, top, wait, step = h.result, h.top, h.untilState, h.step
  local mark, stage, dock = h.milestone, h.stage, h.dock
  local version = r.game
  assert(r.scenario == "trades" and love.filesystem.getIdentity():match(
    "^mouse%-adventure%-smoke%-" .. version .. "%-[%x%-]+$"), "Test profile required")
  local Net = require("src.link.Net")
  local LinkState = require("src.link.LinkState")
  local Handshake = require("src.link.Handshake")
  local Protocol = require("src.link.Protocol")
  local Pokemon = require("src.pokemon.Pokemon")
  local TradeAnim = require("src.ui.TradeAnim")
  local Evolution = require("src.ui.EvolutionState")
  local SaveData = require("src.core.SaveData")
  local console = require("src.dev.Console").new(game)
  local report = assert(os.getenv("MOUSE_ADVENTURE_REPORT"))
  local function disk()
    return assert(love.filesystem.read(SaveData.saveFilename(version)))
  end
  -- Preserve the exact bytes read from the game's save file as test
  -- evidence beside the result. Never write into the save itself.
  local function evidence(label)
    local name,n = report:gsub("result%.json$", "trade-" .. label .. ".snapshot")
    assert(n == 1 and name ~= report)
    local raw = disk()
    local out = assert(io.open(name,"wb"))
    assert(out:write(raw))
    assert(out:close())
    return assert(SaveData.decode(raw))
  end
  local function back() h.ui(80,72,2) end
  local function prompt() return top().firstItem and top().labels end
  local function quitToTitle()
    h.startMenu()
    assert(h.menu("QUIT"))
    wait(prompt, h.advance)
    h.choice(1)
    wait(function() return top().screenId == "TitleState" end)
    h.continueGame("trade-continue-info")
  end
  local pairsToTest = {
    {"MAGIKARP", "KADABRA", "ALAKAZAM", 25},
    {"PSYDUCK", "MACHOKE", "MACHAMP", 32},
    {"GROWLITHE", "GRAVELER", "GOLEM", 33},
    {"DROWZEE", "HAUNTER", "GENGAR", 34},
  }
  stage("trade-setup")
  assert(h.idle() and #game.save.party == 2 and game.save.party[2].nickname == "MOUSE")
  local peerParty = {}
  local owner = (game.save.player.id + 1) % 65536
  r.trades = {owner=owner,transport="loopback",setup={},receipts={},cancellations={}}
  local log = r.trades
  for i, pair in ipairs(pairsToTest) do
    local give = "give " .. pair[1] .. " " .. (5+i)
    log.setup[i] = {command=give,tick=r.ticks}
    console:exec(give)
    assert(game.save.party[2+i].species == pair[1])
    -- Only the partner's temporary fixtures are constructed here.
    local partner = Pokemon.new(game.data,pair[2],pair[4])
    partner.ot,partner.otId = "LAB",owner
    peerParty[i] = partner
  end
  h.saveAndReload("lab-")
  local party, save = game.save.party, game.save
  local original, money = disk(), save.money
  assert(#party == 6 and party[2].nickname == "MOUSE")
  local starter, caught = party[1],party[2]
  mark("trade-ready")

  local function navigate(link, index)
    for i=2,index do
      dock(6)
      assert(link.index == i,"Could not select trade slot " .. i)
    end
    dock(1)
    assert(link.pickChoice == 1)
    dock(8)
    assert(link.pickChoice == 2)
  end
  local function stats(link, mon, label)
    dock(1)
    wait(function() return top().screenId == "SummaryMenu" end,nil,180)
    assert(top().mon == mon and top().page == 1)
    mark(label)
    wait(function() return top() == link end, function() h.ui(80,72) end, 900)
    assert(not link.pickChoice)
  end
  local function exchange(i, cancel)
    local pair, slot = pairsToTest[i],2+i
    local sent = party[slot]
    assert(h.idle() and sent.species == pair[1] and peerParty[i].species == pair[2])
    stage("pair-" .. (cancel or i))
    -- Use a pre-paired, in-memory transport. No other player or relay
    -- participates in these exchanges.
    local host, partner = Net.loopbackPair()
    assert(host.mode == "loopback" and partner.mode == "loopback")
    local link = LinkState.newFromSession(game,host,"trade",true)
    game.stack:push(link)
    local hello = Handshake.hello(game)
    hello.name = "LAB"
    local first = partner:poll()
    assert(#first == 1 and first[1].type == "hello" and first[1].mode == "trade")
    assert(Handshake.checkCompat(hello,first[1]) == "full")
    partner:send(hello)
    local peer = Protocol.TradeSession.new(game.data,peerParty,{strict=true,peerName=first[1].name})
    partner:send(peer:opening())
    local function pump()
      for _,message in ipairs(partner:poll()) do
        local reply = peer:handle(message)
        if reply then partner:send(reply) end
      end
      step(1)
    end
    wait(function()
      return link.trade and link.trade.stage == "picking" and peer.stage == "picking"
    end,pump,240)
    assert(link.verdict == "full" and #link.trade.theirParty == 4 and #peer.theirParty == 6)
    assert(link.trade.theirParty[i].species == pair[2] and peer.theirParty[slot].species == pair[1])
    if cancel == "player" then
      mark("trade-offers")
      dock(8)
      assert(link.side == "theirs")
      stats(link,link.trade.theirParty[1],"trade-partner-stats")
      dock(7)
      assert(link.side == "mine")
      dock(1)
      assert(link.pickChoice == 1)
      stats(link,starter,"trade-local-stats")
      dock(1)
      back()
      assert(link.pickChoice == nil and link.trade.stage == "picking")
      mark("trade-submenu-return")
    end
    stage("choose-" .. (cancel or i))
    navigate(link,slot)
    dock(1)
    wait(function() return peer.theirPick == slot end,pump,180)
    assert(link.trade.stage == "waitPick" and peer.stage == "picking")
    if cancel == "player" then
      -- Render "Waiting for them..." and arrange for the partner's
      -- selection to arrive on the next update, alongside an early click.
      local stride = tonumber(os.getenv("POKEPORT_SPEED")) or 1
      step((-r.ticks)%stride)
      mark("waiting-for-partner")
      step((-r.ticks)%stride)
    end
    partner:send(peer:pick(i))
    if cancel == "player" then
      assert(link.trade.stage == "waitPick" and not link.confirmed)
      dock(1)
      assert(link.trade.stage == "confirming","Partner pick did not arrive")
      log.earlyConfirm = link.confirmed == true
      mark("offer-arrived")
      assert(not link.confirmed, "Waiting-screen click accepted an unseen trade offer")
    end
    wait(function() return link.trade.stage == "confirming" end,pump,180)
    assert(link.trade.myPick == slot and link.trade.theirPick == i and peer.stage == "confirming")
    mark("confirm-" .. (cancel or pair[2]:lower()))
    if cancel == "player" then
      back()
      wait(function() return peer.stage == "cancelled" end,pump,180)
    else
      dock(1)
      wait(function() return peer.theirConfirm == true end,pump,180)
      assert(link.confirmed and top() == link and party[slot] == sent)
      back()
      assert(top() == link and link.confirmed and link.trade.stage == "confirming")
      partner:send(peer:confirm(cancel == nil))
    end
    if cancel then
      wait(h.idle,h.advance,1800)
      assert(peer.stage == "cancelled" and not game.linkSession and host.closed)
      assert(party[slot] == sent and disk() == original and save.money == money)
      assert(not save.pokedex.owned[pair[2]] and not save.pokedex.owned[pair[3]])
      log.cancellations[#log.cancellations+1] = cancel
      mark("cancelled-" .. cancel)
      partner:close()
      return
    end

    stage("trade-animation-" .. i)
    assert(peer.stage == "done")
    local delivered = peer:apply()
    assert(delivered.species == pair[1] and delivered.level == sent.level)
    wait(function() return getmetatable(top()) == TradeAnim end,nil,240)
    assert(host.closed and not game.linkSession)
    partner:close()
    local got = party[slot]
    assert(got ~= sent and got.species == pair[2] and got.level == pair[4] and got.traded)
    assert(got.ot == "LAB" and got.otId == owner and save.pokedex.owned[pair[2]])
    local before = evidence(i .. "-received")
    assert(before.party[slot].species == pair[2] and before.party[slot].traded)
    mark("arrived-" .. pair[2]:lower())
    stage("trade-evolution-" .. i)
    wait(function() return getmetatable(top()) == Evolution and top().t >= 100 end,h.advance,12000)
    local evo = top()
    assert(evo.via == "TRADE" and evo.mon == got and evo.newSpecies == pair[3] and not evo.cancelable)
    back()
    assert(not evo.canceled,"Trade evolution was cancelled")
    mark("evolving-" .. pair[2]:lower())
    wait(h.idle,h.advance,6000)
    assert(got.species == pair[3] and got.level == pair[4] and party[slot] == got and got.traded)
    assert(save.pokedex.owned[pair[3]] and got.otId == owner and got.ot == "LAB")
    local after = evidence(i .. "-evolved")
    assert(after.party[slot].species == pair[3] and after.pokedex.owned[pair[3]])
    assert(party[1] == starter and party[2] == caught and #party == 6 and save.money == money)
    log.receipts[i] = {sent=sent.species,slot=slot,from=pair[2],to=got.species,level=got.level,
      partnerSlot=i,trainer=got.ot,owner=got.otId,via=evo.via}
    mark("evolved-" .. pair[3]:lower())
  end
  exchange(1,"player")
  exchange(1,"partner")
  for i=1,4 do exchange(i) end
  -- Do not manually save after the exchanges. CONTINUE must see the
  -- native post-evolution autosave, including the fourth trade.
  stage("trade-reload")
  quitToTitle()
  assert(game.save ~= save and #game.save.party == 6 and game.save.money == money)
  assert(game.save.party[1].species == starter.species and game.save.party[2].nickname == "MOUSE")
  for i,pair in ipairs(pairsToTest) do
    local mon = game.save.party[2+i]
    assert(mon.species == pair[3] and mon.level == pair[4] and mon.ot == "LAB" and mon.otId == owner and mon.traded)
    assert(game.save.pokedex.owned[pair[2]] and game.save.pokedex.owned[pair[3]])
  end
  stage("complete")
  mark("trade-restored")
end
