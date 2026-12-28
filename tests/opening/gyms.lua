-- Approach every gym from its doorway and solve it with mouse input.
return function(game, h)
  local result, top, ui, step = h.result, h.top, h.ui, h.step
  local wait, mark, stage = h.untilState, h.milestone, h.stage
  local yellow = result.game == "yellow"
  assert(result.scenario == "tour" and love.filesystem.getIdentity():match(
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

  result.leaders,result.quizzes,result.trash,result.turns,result.pads={}, {}, {}, {}, {}
  local ow=game.overworld
  local prior=game.save.party
  assert(#prior==2 and prior[2].nickname=="MOUSE" and #game.save.boxes[1]==0)
  stage("party-preparation")
  mark("prior-catch")
  local water=member("BLASTOISE",100)
  local ground=member("DUGTRIO",100)
  local psychic=member("ALAKAZAM",100)
  local plant=member("IVYSAUR",100)
  supply("HM_SURF");supply("HM_CUT")
  teach(water,"HM_SURF","SURF",2)
  teach(plant,"HM_CUT","CUT",2)
  local function position() return ow.player.cellX,ow.player.cellY end
  local function here(x,y) return ow.player.cellX==x and ow.player.cellY==y end
  local function pick(b)
    local actor=b.player.mon
    local order
    if actor==ground then
      if b.oppClass=="OPP_LT_SURGE" or ow.map.id=="CINNABAR_GYM" then
        order={"EARTHQUAKE","SLASH","DIG"}
      else order={"SLASH","EARTHQUAKE","DIG"} end
    elseif actor==psychic then
      if b.oppClass=="OPP_KOGA" then order={"PSYCHIC_M","PSYBEAM"}
      else order={"PSYBEAM","PSYCHIC_M"} end
    elseif actor==water then
      order={"SURF","HYDRO_PUMP","BITE","SKULL_BASH"}
    else error("Wrong lead "..actor.species) end
    for _,id in ipairs(order) do
      for i,mv in ipairs(b.player.curMoves) do
        if mv.id==id and mv.pp>0 then
          ui(60,100+i*8)
          return id
        end
      end
    end
    error("No attack left")
  end
  local function fight(b)
    assert(b.kind=="trainer" and not b.demo and b.player.mon==game.save.party[1])
    local i=#result.fights+1
    local entry={map=ow.map.id,trainer=b.oppClass,variant=b.partyIndex,x=ow.player.cellX,y=ow.player.cellY,
      lead=b.player.mon.species,opponents={},moves={},start=result.ticks,money=game.save.money}
    for _,p in ipairs(b.enemyParty) do entry.opponents[#entry.opponents+1]={species=p.species,level=p.level} end
    result.fights[i]=entry
    local seen=false
    wait(function() return b.result and top()==ow end,function()
      if top()==b and b.phase=="menu" then
        if not seen then mark("tour-trainer-"..i);seen=true end
        ui(88,116)
      elseif top()==b and b.phase=="moveSelect" then
        local enemy=b.enemyIndex
        local id=pick(b)
        entry.moves[#entry.moves+1]={id=id,enemy=enemy}
      elseif choice() and not top().pending then h.choice(2)
      else advance() end
    end,42000)
    assert(b.result=="win" and seen and #entry.moves>0,"Trainer fight did not end in victory")
    for _,p in ipairs(b.enemyParty) do assert(p.hp==0) end
    entry.result,entry.finish=b.result,result.ticks
    entry.reward=game.save.money-entry.money
  end
  local function settle()
    wait(function() return h.idle() and not ow.player.spinning and not ow.queuedScript end,
      function()
        if top().isBattle then fight(top())
        else advance() end
      end,65000)
  end
  local function leg(x,y)
    result.goal={map=ow.map.id,x=x,y=y}
    h.walkTo(x,y)
    settle()
  end
  local function enter(x,y,name)
    leg(x,y)
    wait(function() return ow.map.id==name and h.idle() end,advance,4200)
  end
  -- Recompute test waypoints after an approaching trainer moves. Only native
  -- mouse steering is sent. Never change the map, player, NPCs or collision.
  local function obstruction(x,y)
    if not ow.map:inBounds(x,y) or not ow.map:isWalkableCell(x,y) then return true end
    local npc = ow:npcAtCell(x,y)
    -- The companion follows a reverse step through a one-tile aisle.
    if npc and not npc.pikachuFollower then return true end
    for _,p in ipairs(ow.map.def.warps or {}) do if p.x==x and p.y==y then return true end end
    for _,p in ipairs(game.data.field.spinners[ow.map.id] or {}) do if p.x==x and p.y==y then return true end end
  end
  local function path(x,y,adjacent)
    local ax,ay=position()
    local root={x=ax,y=ay}
    local seen={[ay*100+ax]=true}
    local q,i={root},1
    while q[i] do
      local p=q[i];i=i+1
      if (math.abs(p.x-x)+math.abs(p.y-y))==(adjacent and 1 or 0) then
        local a={}
        while p~=root do table.insert(a,1,p);p=p.before end
        return a
      end
      for _,v in ipairs({{0,-1},{-1,0},{1,0},{0,1}}) do
        local nx,ny=p.x+v[1],p.y+v[2]
        if not seen[ny*100+nx] and not obstruction(nx,ny) then
          seen[ny*100+nx]=true
          q[#q+1]={x=nx,y=ny,before=p}
        end
      end
    end
  end
  local function walk(x,y,adjacent)
    local start=ow.map.id
    for tries=1,90 do
      local a=assert(path(x,y,adjacent),"No way to "..x..","..y..(adjacent and " object" or ""))
      if #a==0 then return end
      local ax,ay=position()
      local stop=a[1]
      for i=2,#a do
        if a[i].x~=ax and a[i].y~=ay then break end
        stop=a[i]
      end
      leg(stop.x,stop.y)
      assert(ow.map.id==start,"Unexpected map change")
    end
    error("Could not reach "..x..","..y)
  end
  local function obj(x,y)
    walk(x,y,true)
    h.worldClick(x,y)
    wait(function() return not h.idle() end,nil,180)
  end
  local function locked(x,y,landing,label)
    h.walkTo(x,y)
    readPrompt()
    assert(here(x,y))
    mark(label.."-denied")
    settle()
    assert(here(x,landing),"Player not pushed back at "..label)
    mark(label.."-pushed-back")
  end
  local leaders={
    {"BROCK",4,1,"BOULDERBADGE","TM_BIDE","34",water},
    {"MISTY",4,2,"CASCADEBADGE","TM_BUBBLEBEAM","11",psychic},
    {"LT_SURGE",5,1,"THUNDERBADGE","TM_THUNDERBOLT","24",ground},
    {"ERIKA",4,3,"RAINBOWBADGE","TM_MEGA_DRAIN","21",psychic},
    {"KOGA",4,10,"SOULBADGE","TM_TOXIC","06",psychic},
    {"SABRINA",9,8,"MARSHBADGE","TM_PSYWAVE","46",ground},
    {"BLAINE",3,3,"VOLCANOBADGE","TM_FIRE_BLAST","38",ground},
    {"GIOVANNI",2,1,"EARTHBADGE","TM_FISSURE","27",water},
  }
  local function prize(i)
    local id,x,y,badge,tm,number=unpack(leaders[i])
    assert(count(badge)==1 and count(tm)==1 and game.save.flags["EVENT_BEAT_"..id]
      and game.save.flags["EVENT_GOT_TM"..number],"Missing badge or TM: "..id)
  end
  local function boss(i)
    local id,x,y,badge,tm,number,mon=unpack(leaders[i])
    assert(count(badge)==0 and count(tm)==0 and game.save.party[1]==mon)
    walk(x,y,true)
    stage("leader-"..id:lower())
    mark("reached-"..id:lower())
    local cash=game.save.money
    local was=#result.fights
    obj(x,y)
    settle()
    assert(#result.fights==was+1 and result.fights[was+1].trainer=="OPP_"..id)
    assert(result.fights[was+1].variant==(i==8 and 3 or 1))
    assert(game.save.money>cash)
    prize(i)
    result.leaders[#result.leaders+1]={trainer=id,fight=was+1,winnings=game.save.money-cash,badge=badge,tm=tm}
    mark("earned-"..id:lower())
  end
  local function arrive(i,city,x,y,map)
    stage("enter-"..leaders[i][1]:lower())
    lead(leaders[i][7])
    warp(city,x,y+1)
    enter(x,y,map)
    mark("entry-"..leaders[i][1]:lower())
  end
  for i,def in ipairs(leaders) do assert(count(def[4])==0) end

  do
    stage("viridian-lock")
    warp("VIRIDIAN_CITY",33,8)
    locked(32,8,10,"viridian")
    assert(ow.map.id=="VIRIDIAN_CITY" and not game.save.flags.EVENT_BEAT_GIOVANNI)
    arrive(1,"PEWTER_CITY",16,17,"PEWTER_GYM")
    boss(1)
  end
  do
    arrive(2,"CERULEAN_CITY",30,19,"CERULEAN_GYM")
    boss(2)
  end
  do
    arrive(3,"VERMILION_CITY",12,19,"VERMILION_GYM")
    stage("electric-locks")
    local flags,puz=game.save.flags,game.save.trashPuzzle
    local function door(open)
      assert((not not ow.map:isWalkableCell(4,4))==open and (not not ow.map:isWalkableCell(5,4))==open,"Unexpected door")
    end
    door(false)
    local function press(k,first,second,label)
      local x,y=1+2*math.floor(k/3),7+2*(k%3)
      obj(x,y)
      readPrompt()
      local log={index=k,x=x,y=y,first=puz.first,second=puz.second,one=not not flags.EVENT_1ST_LOCK_OPENED,two=not not flags.EVENT_2ND_LOCK_OPENED}
      result.trash[#result.trash+1]=log
      assert(log.one==first and log.two==second,"Unexpected can "..k)
      mark(label)
      settle()
      door(second)
    end
    assert(puz and puz.first%2==0 and not flags.EVENT_1ST_LOCK_OPENED and not flags.EVENT_2ND_LOCK_OPENED)
    press(1,false,false,"ordinary-trash")
    press(puz.first,true,false,"first-lock")
    local wrong=0
    while wrong==puz.first or wrong==puz.second do wrong=wrong+1 end
    press(wrong,false,false,"both-locks-reset")
    assert(puz.second==nil and puz.first%2==0)
    press(puz.first,true,false,"first-lock-again")
    assert(puz.second and puz.second>=0 and puz.second<=14)
    press(puz.second,true,true,"electric-door-release")
    mark("electric-door-open")
    boss(3)
  end
  do
    arrive(4,"CELADON_CITY",12,27,"CELADON_GYM")
    stage("cut-tree")
    walk(5,9)
    walk(5,8)
    assert(ow.player.facing=="up" and not ow.map:isWalkableCell(5,7) and count("CASCADEBADGE")==1)
    mark("tree-before-cut")
    openParty()
    h.partyAction(slotOf(plant),"cut")
    wait(function() return h.idle() and ow.map:isWalkableCell(5,7) end,accept,6000)
    assert(count("HM_CUT")==1 and plant.moves[2].id=="CUT")
    mark("tree-cut")
    walk(5,6)
    boss(4)
  end
  do
    stage("midway-rest")
    warp("VIRIDIAN_POKECENTER",3,3)
    h.heal(3,1)
    arrive(5,"FUCHSIA_CITY",5,27,"FUCHSIA_GYM")
    stage("invisible-maze")
    boss(5)
  end
  do
    stage("saffron-blocked")
    lead(water)
    warp("SAFFRON_CITY",33,4)
    local block=assert(ow:npcAtCell(34,4),"No Rocket at Gym")
    assert(block.def.name=="SAFFRONCITY_ROCKET3")
    h.worldClick(34,4)
    readPrompt()
    mark("rocket-at-door")
    settle()
    stage("card-key-door")
    warp("SILPH_CO_11F",6,14)
    assert(count("CARD_KEY")==0 and not ow.map:isWalkableCell(6,13))
    h.worldClick(6,13)
    readPrompt()
    mark("card-key-needed")
    settle()
    assert(not game.save.flags.EVENT_SILPH_CO_11_UNLOCKED_DOOR and not ow.map:isWalkableCell(6,13))
    warp("SILPH_CO_5F",20,16)
    obj(21,16)
    settle()
    assert(count("CARD_KEY")==1 and not ow:npcAtCell(21,16))
    mark("card-key-found")
    warp("SILPH_CO_11F",6,14)
    h.worldClick(6,13)
    readPrompt()
    settle()
    assert(game.save.flags.EVENT_SILPH_CO_11_UNLOCKED_DOOR and ow.map:isWalkableCell(6,13))
    mark("card-key-worked")
    stage("silph-president")
    local i=#result.fights+1
    leg(6,13)
    step(24)
    settle()
    assert(#result.fights==i and result.fights[i].trainer=="OPP_GIOVANNI" and result.fights[i].variant==2)
    assert(game.save.flags.EVENT_BEAT_SILPH_CO_GIOVANNI and not game.save.flags.EVENT_BEAT_GIOVANNI)
    assert(not ow:npcAtCell(6,9) and count("EARTHBADGE")==0)
    mark("silph-liberated")
    assert(count("MASTER_BALL")==0 and not game.save.flags.EVENT_GOT_MASTER_BALL)
    -- The arrival point beside the desk is ordinary floor, not an active
    -- transporter. Stop on it before turning right to reach the president.
    walk(5,6)
    assert(not ow.map:isWarpTileCell(5,5))
    leg(5,5); leg(6,5)
    assert(here(6,5) and ow.map.id=="SILPH_CO_11F")
    obj(7,5)
    settle()
    assert(count("MASTER_BALL")==1 and game.save.flags.EVENT_GOT_MASTER_BALL)
    mark("president-gift")
    obj(7,5)
    readPrompt()
    settle()
    assert(count("MASTER_BALL")==1)
    mark("president-revisited")
    stage("saffron-open")
    lead(ground)
    warp("SAFFRON_CITY",33,4)
    assert(not ow:npcAtCell(34,4))
    mark("rocket-gone")
    leg(34,4)
    enter(34,3,"SAFFRON_GYM")
    mark("entry-sabrina")
    stage("saffron-teleporters")
    for k,p in ipairs({{11,15,19,17},{15,15,19,3},{15,5,1,3},{1,5,11,11}}) do
      walk(p[1],p[2],true)
      leg(p[1],p[2])
      wait(function() return here(p[3],p[4]) and h.idle() end,advance)
      assert(ow.map.id=="SAFFRON_GYM")
      result.pads[k]=p
      mark("teleport-"..k)
    end
    boss(6)
  end
  do
    stage("secret-key")
    lead(ground)
    warp("CINNABAR_ISLAND",18,5)
    assert(count("SECRET_KEY")==0)
    locked(18,4,5,"cinnabar")
    assert(ow.map.id=="CINNABAR_ISLAND")
    warp("POKEMON_MANSION_B1F",5,14)
    obj(5,13)
    settle()
    assert(count("SECRET_KEY")==1 and not ow:npcAtCell(5,13))
    mark("secret-key-found")
    warp("CINNABAR_ISLAND",18,5)
    enter(18,3,"CINNABAR_GYM")
    assert(count("SECRET_KEY")==1)
    mark("entry-blaine")
    local machines={{15,7,2,18,6},{10,1,2,12,6},{9,7,2,12,12},{9,13,2,7,16},{1,13,1,4,12},{1,7,2,4,6}}
    if yellow then
      stage("yellow-quiz-first")
      local num=#result.fights
      obj(17,8)
      readPrompt()
      mark("quiz-required")
      settle()
      assert(#result.fights==num and not game.save.flags.EVENT_CINNABAR_GYM_GATE0_UNLOCKED)
    end
    for i,q in ipairs(machines) do
      stage("quiz-"..i)
      local flag="EVENT_CINNABAR_GYM_GATE"..(i-1).."_UNLOCKED"
      assert(not game.save.flags[flag],"Opened gate before quiz "..i)
      local x,y,reply,gx,gy=unpack(q)
      walk(x,y+1)
      assert(not ow.map:isWalkableCell(gx,gy),"Door already open "..i)
      local num=#result.fights
      h.worldClick(x,y)
      wait(function() return choice() and top().pending==nil end,advance,7200)
      mark("quiz-question-"..i)
      h.choice(reply)
      settle()
      assert(game.save.flags[flag] and ow.map:isWalkableCell(gx,gy),"Quiz gate failed "..i)
      assert(#result.fights==num+(i==1 and 1 or 0),"Unexpected guardian on quiz "..i)
      if i==1 then
        assert(result.fights[#result.fights].trainer=="OPP_BURGLAR")
        assert(game.save.defeatedTrainers.CINNABAR_GYM_obj_3)
      end
      result.quizzes[i]={gate=i,yes=reply==1,trainer=(#result.fights>num),open=true}
      mark("quiz-open-"..i)
    end
    boss(7)
  end
  do
    stage("viridian-open")
    lead(water)
    for i=1,7 do prize(i) end
    warp("VIRIDIAN_CITY",33,8)
    leg(32,8)
    assert(here(32,8))
    mark("viridian-unlocked")
    enter(32,7,"VIRIDIAN_GYM")
    mark("entry-giovanni")
    stage("viridian-spinners")
    walk(15,4); walk(12,4); walk(12,5); walk(10,5)
    local before=ow:npcAtCell(10,1)
    if before then walk(10,4) end
    assert(not ow:npcAtCell(10,1),"Trainer did not move")
    mark("upper-aisle-cleared")
    walk(19,12)
    for k,p in ipairs({{19,11,19,2},{19,1,11,1}}) do
      leg(p[1],p[2])
      assert(here(p[3],p[4]),"Incorrect spinner landing")
      result.turns[k]=p
      mark("spinner-"..k)
    end
    boss(8)
  end
  stage("tour-card")
  h.startMenu()
  assert(h.menu(game.save.player.name))
  wait(function() return top().screenId=="TrainerCard" end)
  mark("tour-card")
  ui(80,72);closeMenus()
  stage("tour-reload")
  local original,map=game.save,ow.map.id
  h.saveAndReload("tour-")
  assert(game.save~=original and game.overworld.map.id==map and #game.save.party==6)
  for i=1,8 do prize(i) end
  assert(game.save.flags.EVENT_1ST_LOCK_OPENED and game.save.flags.EVENT_2ND_LOCK_OPENED)
  assert(game.save.flags.EVENT_BEAT_SILPH_CO_GIOVANNI and game.save.flags.EVENT_GOT_MASTER_BALL
    and count("MASTER_BALL")==1 and count("CARD_KEY")==1 and game.save.flags.EVENT_SILPH_CO_11_UNLOCKED_DOOR)
  for i=0,5 do assert(game.save.flags["EVENT_CINNABAR_GYM_GATE"..i.."_UNLOCKED"]) end
  stage("complete")
  mark("tour-restored")
end
