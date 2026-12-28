-- Walk the badge checks. With all eight, continue on foot through Victory Road.
return function(game, h)
  local result, top, ui, step = h.result, h.top, h.ui, h.step
  local wait, mark, stage = h.untilState, h.milestone, h.stage
  local yellow = result.game == "yellow"
  assert((result.scenario == "climb" or result.scenario == "nobadge") and love.filesystem.getIdentity():match(
    "^mouse%-adventure%-smoke%-" .. result.game .. "%-[%x%-]+$"), "Expected an isolated progression run")
  local console = require("src.dev.Console").new(game)
  local StatBox = require("src.battle.BattleState").StatBox
  local Evolution = require("src.ui.EvolutionState")
  result.setup, result.fights = {}, {}
  local function count(id) return game.save.inventory[id] or 0 end
  local function setup(command)
    assert(h.idle() and (command == "warp ROUTE_22_GATE 4 6" or (result.scenario=="climb" and command=="give HM_STRENGTH 1")),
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


  local function openParty()
    h.startMenu()
    assert(h.menu("POKéMON"), "Missing party command")
    wait(function() return top().screenId == "PartyMenu" end)
    return top()
  end

  local ow, party = game.overworld,game.save.party
  local badges={"BOULDERBADGE","CASCADEBADGE","THUNDERBADGE","RAINBOWBADGE","SOULBADGE","MARSHBADGE","VOLCANOBADGE","EARTHBADGE"}
  local n=({nobadge=0,climb=8})[result.scenario]
  local function passed(i)
    return game.save.flags[i==1 and "PASSED_ROUTE22_GATE" or "EVENT_PASSED_"..badges[i].."_CHECK"]
  end
  local function check(passes)
    for i,b in ipairs(badges) do
      assert(count(b)==(i<=n and 1 or 0), "Unexpected inventory for "..b)
      assert((not not passed(i))==(i<=passes), "Unexpected pass flag for "..b)
    end
  end
  check(0)
  assert((n==8 and #party==6 and #game.save.hallOfFame==2) or (n<8 and #party==2))
  result.badges=n
  result.gates={}
  stage("gate-preparation")
  mark("before-gates")
  if n==8 then
    assert(party[2].species=="MEWTWO" and party[1].species=="STARMIE")
    supply("HM_STRENGTH")
    teach(party[2],"HM_STRENGTH","STRENGTH",3)
  end
  warp("ROUTE_22_GATE",4,6)
  local function house()
    assert(ow.map.id=="ROUTE_22_GATE")
  end
  local function gate(i,x,y)
    stage("gate-"..badges[i]:lower())
    check(i-1)
    if i==1 then house() else assert(ow.map.id=="ROUTE_23") end
    local location=ow.map.id
    h.walkTo(x,y)
    wait(function() return top().boxTx end)
    readPrompt()
    local text=table.concat(top().pages[top().pageIndex]," ")
    local ok=i<=n
    result.gates[i]={map=location,x=x,y=y,badge=badges[i],passed=ok,swimming=not not ow.player.surfing}
    check(ok and i or i-1)
    assert(ow.player.cellY==y and ow.player.cellX==x)
    assert((i==5 or i==6)==(not not ow.player.surfing))
    assert(#text>0)
    mark(badges[i]:lower()..(ok and "-passed" or "-denied"))
    wait(h.idle,advance)
    assert(ow.map.id==location and ow.player.cellX==x and ow.player.cellY==(ok and y or y+1),"Unexpected guard movement")
    check(ok and i or i-1)
    if not ok then
      mark("turned-back")
      stage("gate-reload")
      local original=game.save
      h.saveAndReload("gate-")
      assert(original~=game.save and game.overworld.map.id==location and game.overworld.player.cellY==y+1)
      check(i-1)
      stage("complete")
      mark("gates-restored")
    end
    return ok
  end
  if not gate(1,4,2) then return end
  h.walkTo(4,-1)
  wait(function() return ow.map.id=="ROUTE_23" and h.idle() end,advance)
  assert(ow.player.cellX==7 and ow.player.cellY>136)
  if not gate(2,7,136) then return end

  result.encounters,result.boulders,result.strength = {},{},{}
  local star,m=party[1],party[2]
  local function battle(s)
    assert(not s.demo and (s.kind=="wild" or s.kind=="trainer"))
    local key={kind=s.kind, trainer=s.oppClass, index=s.partyIndex, map=ow.map.id, x=ow.player.cellX,y=ow.player.cellY, start=result.ticks, species=s.enemy.mon.species}
    local trainer=s.kind=="trainer"
    if trainer then
      key.team,key.moves={},{}
      for _,mon in ipairs(s.enemyParty) do key.team[#key.team+1]={species=mon.species,level=mon.level} end
      mark("road-trainer-"..(#result.fights+1))
    end
    wait(function() return s.result and top()==ow end,function()
      if s==top() and s.phase=="menu" then
        if trainer then ui(88,116) else ui(136,132) end
      elseif trainer and top()==s and s.phase=="moveSelect" then
        local species=s.enemy.mon.species
        local preferred=({GOLBAT="THUNDERBOLT", BLASTOISE="THUNDERBOLT",VENUSAUR="ICE_BEAM",
           VICTREEBEL="ICE_BEAM", VILEPLUME="ICE_BEAM",EXEGGUTOR="ICE_BEAM",GYARADOS="THUNDERBOLT",
           SEADRA="THUNDERBOLT",DEWGONG="THUNDERBOLT",CLOYSTER="THUNDERBOLT",SLOWBRO="THUNDERBOLT",
           GLOOM="ICE_BEAM",BELLSPROUT="ICE_BEAM",PERSIAN="SURF",CHARIZARD="SURF",IVYSAUR="ICE_BEAM",
           WARTORTLE="THUNDERBOLT",WEEPINBELL="ICE_BEAM",STARMIE="THUNDERBOLT"})[species] or "SURF"
        for _,id in ipairs({preferred,"SURF","ICE_BEAM","SWIFT","THUNDERBOLT"}) do
          for i,mv in ipairs(s.player.curMoves) do
            if mv.id==id and mv.pp>0 then
              key.moves[#key.moves+1]={enemy=s.enemyIndex,id=id}
              ui(60,100+i*8)
              return
            end
          end
        end
        error("Ran out of attacks in Victory Road")
      elseif trainer and choice() and top().pending==nil then h.choice(2)
      else advance() end
    end,40000)
    key.result,key.finish=s.result,result.ticks
    if trainer then
      assert(s.result=="win" and #key.moves>0)
      for _,other in ipairs(s.enemyParty) do assert(other.hp==0) end
      result.fights[#result.fights+1]=key
    else
      assert(s.result=="run")
    end
    result.encounters[#result.encounters+1]=key
  end
  local function settle()
    wait(h.idle,function()
      if top().isBattle then battle(top()) else advance() end
    end,70000)
  end
  local function go(x,y,arrival)
    local start=ow.map.id
    local begin=result.ticks
    result.goal={map=start,x=x,y=y,arrival=arrival}
    repeat
      h.walkTo(x,y)
      settle()
      assert(result.ticks-begin<120000,"Path did not finish")
    until ow.map.id~=start or (ow.player.cellX==x and ow.player.cellY==y)
    if arrival then
      wait(function() return ow.map.id==arrival and h.idle() end,advance,2400)
    else
      assert(ow.map.id==start,"Unexpected transition at "..x..","..y)
    end
  end
  local function walk(points)
    for _,p in ipairs(points) do go(unpack(p)) end
  end
  local function strength(label)
    stage("strength-"..label)
    assert(not ow.strengthActive and m.moves[3].id=="STRENGTH" and count("HM_STRENGTH")==1)
    openParty()
    h.partyAction(slotOf(m),"strength")
    wait(function() return h.idle() and ow.strengthActive end,advance,4800)
    result.strength[#result.strength+1]=ow.map.id
    mark("strength-"..label)
  end
  local function stone(x,y,flag,label)
    local obj=ow:pushableAtCell(x,y)
    assert(obj,"No boulder at "..x..","..y)
    assert(not flag or game.save.flags[flag],"No switch flag at "..x..","..y)
    result.boulders[#result.boulders+1]={map=ow.map.id,x=x,y=y,flag=flag,name=obj.def.name}
    if label then mark(label) end
  end
  local function crossing(i,x,y)
    assert(gate(i,x,y))
    settle()
  end
  stage("lower-route")
  walk({{7,134},{14,134},{14,126},{9,126},{9,120}})
  crossing(3,9,119)
  walk({{9,117},{10,117},{10,106}})
  crossing(4,10,105)
  go(10,104)
  assert(not ow.player.surfing and ow:facingIsShoreOrWater(),"Not facing the water")
  stage("water-crossing")
  openParty()
  h.partyAction(slotOf(star),"surf")
  wait(function() return h.idle() and ow.player.surfing end,advance)
  mark("route-23-surf")
  go(10,97)
  crossing(5,10,96)
  walk({{10,93},{12,93},{12,86}})
  crossing(6,12,85)
  walk({{12,84},{7,84},{7,77},{10,77},{10,71}})
  assert(not ow.player.surfing and ow.map.id=="ROUTE_23")
  mark("opposite-shore")
  stage("upper-route")
  walk({{10,69},{13,69},{13,57}})
  crossing(7,13,56)
  walk({{13,49},{7,49},{7,36}})
  crossing(8,7,35)
  check(8)
  walk({{7,34},{4,34},{4,31,"VICTORY_ROAD_1F"}})
  mark("road-entrance")
  local first="EVENT_VICTORY_ROAD_1_BOULDER_ON_SWITCH"
  local second="EVENT_VICTORY_ROAD_2_BOULDER_ON_SWITCH1"
  local third="EVENT_VICTORY_ROAD_3_BOULDER_ON_SWITCH1"
  local drop="EVENT_VICTORY_ROAD_3_BOULDER_ON_SWITCH2"
  local last="EVENT_VICTORY_ROAD_2_BOULDER_ON_SWITCH2"
  for _,flag in ipairs({first,second,third,drop,last}) do assert(not game.save.flags[flag]) end
  stone(5,15)
  strength("first-floor")
  stage("first-boulder")
  go(ow.player.cellX,16)
  walk({{4,16},{4,14},{5,14},{5,15},{4,15},{4,16},{8,16}})
  stone(9,16)
  walk({{8,17},{9,17},{9,15},{8,15},{8,14},{15,14}})
  stone(16,14)
  walk({{15,15},{16,15},{16,13},{16,14},{14,14},{14,12},{16,12},{16,11},{17,11},{17,12}})
  stone(17,13,first,"first-switch")
  stage("first-staircase")
  walk({{14,12},{14,14},{8,14},{8,16},{5,16},{5,12},{11,12},{11,6},{7,6},{7,8},{3,8},{3,4},{2,4},{2,1},{1,1,"VICTORY_ROAD_2F"}})
  assert(not game.save.flags[first] and not ow:pushableAtCell(23,16))
  mark("first-switch-reset")
  strength("second-floor")
  stage("second-boulder")
  stone(4,14)
  walk({{0,9},{3,9},{3,13},{5,13},{5,14},{4,14},{4,13},{3,13},{3,15},{4,15},{4,16},{2,16}})
  stone(1,16,second,"second-switch")
  stage("second-staircase")
  walk({{3,16},{3,11},{5,11},{5,8},{13,8},{13,14},{15,14},{15,16},{28,16},{28,11},{23,11},{23,7,"VICTORY_ROAD_3F"}})
  strength("third-floor")
  stage("third-boulder")
  stone(22,3)
  walk({{22,7},{22,2},{23,2},{23,1},{15,1},{7,1}})
  stone(6,1)
  walk({{7,0},{6,0},{6,1},{7,1},{7,2},{3,2},{3,1},{2,1},{2,4},{1,4},{1,5},{2,5}})
  stone(3,5,third,"third-switch")
  stage("third-floor-crossing")
  walk({{2,2},{6,2},{6,1},{20,1},{20,6},{17,6},{17,4},{9,4},{9,10},{5,10},{5,8},{1,8},{1,15},{2,15},{2,16},{21,16},{21,15}})
  stone(22,15)
  go(22,15)
  assert(game.save.flags[drop] and not ow:pushableAtCell(23,15))
  mark("boulder-dropped")
  go(23,15,"VICTORY_ROAD_2F")
  assert(ow.player.cellX==22 and ow.player.cellY==16)
  stone(23,16,drop,"followed-boulder")
  strength("lower-return")
  stage("return-boulder")
  walk({{22,17},{24,17},{24,16},{17,16},{10,16}})
  stone(9,16,last,"final-switch")
  walk({{15,16},{15,14},{24,14},{25,14,"VICTORY_ROAD_3F"}})
  assert(not ow.strengthActive)
  stage("road-exit")
  walk({{27,8},{26,8,"VICTORY_ROAD_2F"},{27,8},{30,8,"ROUTE_23"}})
  assert(not ow.strengthActive and ow.player.cellX==14)
  mark("victory-road-exited")
  walk({{14,33},{18,33},{18,20},{14,20},{14,10},{13,10},{13,6},{10,6},{10,-1,"INDIGO_PLATEAU"}})
  mark("indigo-plateau")
  go(ow.player.cellX,5,"INDIGO_PLATEAU_LOBBY")
  stage("arrived-at-league")
  assert(#result.setup==2 and #result.strength==4 and #result.gates==8)
  check(8)
  local original=game.save
  mark("lobby-arrival")
  h.saveAndReload("arrival-")
  assert(original~=game.save and game.overworld.map.id=="INDIGO_PLATEAU_LOBBY")
  assert(game.save.party[2].species=="MEWTWO" and game.save.party[2].moves[3].id=="STRENGTH" and count("HM_STRENGTH")==1)
  assert(#game.save.hallOfFame==2 and game.save.flags.EVENT_BEAT_CHAMPION_RIVAL and game.save.flags.EVENT_BEAT_MEWTWO)
  check(8)
  stage("complete")
  mark("gates-restored")
end
