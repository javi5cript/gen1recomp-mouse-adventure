-- Extra live walk from the Viridian save. No console, warps or in-game setup.
return function(game,h)
  local top, ui, mark, wait, stage = h.top, h.ui, h.milestone, h.untilState, h.stage
  local ow, save, r = game.overworld, game.save, h.result
  local p, lead = ow.player, save.party[1]
  local StatBox = require("src.battle.BattleState").StatBox
  local Evolution = require("src.ui.EvolutionState")
  assert(love.filesystem.getIdentity():match("^mouse%-adventure%-smoke%-"..r.game.."%-[%x%-]+$") and r.scenario=="pewter")
  assert(ow.map.id=="VIRIDIAN_POKECENTER" and p.cellX==13 and p.cellY==4 and lead.species=="SQUIRTLE" and #save.party==2)
  assert(not save.flags.EVENT_BEAT_BROCK and not save.inventory.BOULDERBADGE)
  local q={battles={},heals=0,earnedLevels={},start=lead.level,exp=lead.exp,walks=0,maps={ow.map.id}}
  r.journey=q
  local function choice() return top().firstItem and top().labels and top().pending==nil end
  local function back() ui(80,72,2) end
  local function advance()
    if getmetatable(top())==StatBox then ui(112,48)
    elseif choice() then h.choice(2)
    else h.advance() end
  end
  local function hasMove(id)
    for _,m in ipairs(lead.moves) do if m.id==id and m.pp>0 then return m end end
  end
  local function attack(b)
    for _,id in ipairs({"WATER_GUN","BUBBLE","TACKLE"}) do
      for i,m in ipairs(b.player.curMoves) do
        if m.id==id and m.pp>0 then ui(60,100+i*8) return id end
      end
    end
    error("No usable attack")
  end
  local function battle(b,train)
    local trainer=b.kind=="trainer"
    local data={enemy=b.enemy.mon.species,trainer=b.oppClass,level=b.enemy.mon.level,map=ow.map.id,
      exp=lead.exp,hp=lead.hp,startLevel=lead.level,moves={}}
    if trainer then
      data.partyIndex=b.partyIndex
      data.opponents={}
      for i,m in ipairs(b.enemyParty) do data.opponents[i]={species=m.species,level=m.level} end
    end
    q.battles[#q.battles+1]=data
    local begun=false
    assert(b.player.mon==lead and not b.demo,"Wrong battle lead")
    wait(function() return b.result and h.idle() end,function()
      local s=top()
      if s==b and s.phase=="menu" then
        if not begun and trainer then
          q.trainers=(q.trainers or 0)+1
          mark("trainer-"..q.trainers.."-"..b.oppClass:lower())
          begun=true
        end
        if train or trainer then ui(88,116) else ui(136,132) end
      elseif s==b and b.phase=="moveSelect" then
        data.moves[#data.moves+1]=attack(b)
      elseif getmetatable(s)==Evolution and s.t>=100 and not q.evolution then
        q.evolution={from=s.mon.species,to=s.newSpecies,level=lead.level,via=s.via}
        mark("earned-evolution")
      elseif s.forceSwitch then
        error("Lead fainted in "..ow.map.id)
      else advance() end
    end,25000)
    data.result,data.after,data.hpAfter,data.earned=b.result,lead.level,lead.hp,lead.exp-data.exp
    assert(data.result==((train or trainer) and "win" or "run"),"Unexpected outcome")
    if b.result=="win" then assert(data.earned>0,"Missing experience") end
    if lead.level~=data.startLevel then
      q.earnedLevels[#q.earnedLevels+1]=lead.level
      if (lead.level==8 or lead.level==10 or lead.level>=15) then mark("earned-level-"..lead.level) end
    end
    if trainer then assert(b.result=="win") end
  end
  local function settle(train)
    wait(h.idle,function()
      if top().isBattle then battle(top(),train) else advance() end
    end,30000)
  end
  local function walk(x,y,train)
    local map=ow.map
    q.walks=q.walks+1
    repeat
      h.walkTo(x,y)
      settle(train)
    until ow.map~=map or p.cellX==x and p.cellY==y or train and lead.hp*2<=lead.stats.hp
  end
  local function enter(x,y,map)
    walk(x,y)
    assert(ow.map.id==map,"Expected "..map..", found "..ow.map.id)
    q.maps[#q.maps+1]=map
  end
  local function heal()
    walk(3,3)
    h.heal(3,1)
    q.heals=q.heals+1
  end
  local function checkpoint(name)
    h.startMenu()
    assert(h.menu("SAVE"))
    wait(choice,h.advance)
    h.choice(1)
    wait(h.idle,h.advance)
    mark(name)
  end
  local function exitCenter(town)
    walk(3,p.cellY)
    enter(3,ow.map.heightCells,town)
  end
  stage("route-one-training")
  exitCenter("VIRIDIAN_CITY")
  local function train()
    walk(19,26) walk(19,28) walk(20,28)
    enter(20,36,"ROUTE_1")
    walk(10,4) walk(17,4)
    walk(17,7,true)
    for i=1,150 do
      if lead.level>=11 or lead.hp*2<=lead.stats.hp then break end
      walk(i%2==1 and 10 or 17,7,true)
    end
    if p.cellY~=7 then walk(17,4)
    else walk(17,7) walk(17,4) end
    walk(10,4)
    enter(10,-1,"VIRIDIAN_CITY")
    walk(20,28) walk(19,28) walk(19,26) walk(23,26)
    enter(23,25,"VIRIDIAN_POKECENTER")
    heal()
    if lead.level>=11 then checkpoint("viridian-training-saved") end
    exitCenter("VIRIDIAN_CITY")
  end
  while lead.level<11 do
    assert(q.heals<20,"Too many heals before level 11")
    train()
  end
  assert(hasMove("BUBBLE"),"Squirtle never learned Bubble")
  mark("trained-for-forest")
  stage("forest-supplies")
  walk(26,26) walk(26,20) walk(29,20)
  enter(29,19,"VIRIDIAN_MART")
  walk(3,5) walk(2,5)
  h.worldClick(0,5)
  wait(function() return top().screenId=="ShopMenu" end,h.advance)
  local shop,money=top(),save.money
  assert(h.menu("BUY"))
  wait(function() return top().itemBox end)
  local list=top()
  for i,item in ipairs(list.items) do if item.value=="ANTIDOTE" then h.listItem(i) break end end
  assert(top().qty==1)
  love.wheelmoved(0,1)
  h.step(5)
  assert(top().qty==2)
  ui(148,84)
  wait(choice,h.advance)
  h.choice(1)
  wait(function() return top()==list end,h.advance)
  assert(save.inventory.ANTIDOTE==2 and money-save.money==2*game.data.items.ANTIDOTE.price)
  back()
  wait(function() return top()==shop end)
  assert(h.menu("QUIT"))
  settle()
  mark("antidotes-purchased")
  walk(3,5) enter(3,ow.map.heightCells,"VIRIDIAN_CITY")
  stage("route-two")
  walk(19,20) walk(19,6)
  local lane=ow:npcAtCell(18,5) and 17 or 18
  walk(lane,6)
  enter(lane,-1,"ROUTE_2")
  mark("route-two-south")
  walk(p.cellX,67) walk(7,67) walk(7,58) walk(4,58) walk(4,52)
  walk(10,52) walk(10,44) walk(3,44)
  enter(3,43,"VIRIDIAN_FOREST_SOUTH_GATE")
  walk(5,p.cellY)
  enter(5,-1,"VIRIDIAN_FOREST")
  stage("forest")
  mark("forest-south")
  local function antidote()
    if not lead.status then return end
    local amount=save.inventory.ANTIDOTE
    assert(amount and amount>0,"Out of Antidotes")
    h.startMenu()
    assert(h.menu("ITEM"))
    wait(function() return top().kind=="bag" end)
    for i,item in ipairs(top().items) do if item.value=="ANTIDOTE" then h.listItem(i) break end end
    assert(h.menu("USE"))
    wait(function() return top().pickOnly end,h.advance)
    ui(60,8)
    wait(h.idle,function()
      if top().kind=="bag" or top().screenId=="StartMenu" then back() else h.advance() end
    end)
    assert(not lead.status and (save.inventory.ANTIDOTE or 0)==amount-1,"Poison not cured")
    q.cures=(q.cures or 0)+1
    mark("poison-cured-"..q.cures)
  end
  walk(17,p.cellY) walk(17,43) walk(26,43) walk(26,32)
  antidote()
  walk(31,32) walk(31,18) walk(25,18) walk(25,12)
  local amount=save.inventory.ANTIDOTE
  h.worldClick(25,11)
  wait(function() return top().boxTx end,h.advance)
  settle()
  assert(save.inventory.ANTIDOTE==amount+1,"No Antidote from the field pickup")
  mark("forest-antidote")
  walk(26,12) walk(26,9) walk(18,9) walk(18,19) walk(12,19)
  walk(12,2) walk(7,2) walk(7,25) walk(1,25)
  walk(1,17)
  assert((q.trainers or 0)>=1,"Missed the forest trainer")
  antidote()
  mark("forest-north")
  enter(1,-1,"VIRIDIAN_FOREST_NORTH_GATE")
  walk(5,p.cellY)
  enter(5,-1,"ROUTE_2")
  stage("pewter")
  walk(3,9) walk(8,9)
  enter(8,-1,"PEWTER_CITY")
  mark("reached-pewter")
  walk(18,30) walk(13,30) walk(13,26)
  enter(13,25,"PEWTER_POKECENTER")
  heal()
  checkpoint("pewter-healed")
  local function approach()
    exitCenter("PEWTER_CITY")
    walk(20,26) walk(20,13) walk(10,13) walk(10,18) walk(16,18)
    enter(16,17,"PEWTER_GYM")
    walk(4,p.cellY) walk(4,2)
  end
  local function returnToNurse()
    enter(4,14,"PEWTER_CITY")
    walk(10,18) walk(10,13) walk(20,13) walk(20,26) walk(13,26)
    enter(13,25,"PEWTER_POKECENTER")
    heal()
  end
  stage("pewter-gym")
  approach()
  assert(q.battles[#q.battles].trainer=="OPP_JR_TRAINER_M")
  local battles=#q.battles
  returnToNurse()
  approach()
  assert(#q.battles==battles,"Beaten gym trainer restarted on reentry")
  mark("approached-brock")
  local money=save.money
  h.worldClick(4,1)
  wait(function() return top().isBattle end,advance,5000)
  assert(top().oppClass=="OPP_BROCK" and #top().enemyParty==2)
  battle(top(),true)
  assert(save.flags.EVENT_BEAT_BROCK and save.flags.EVENT_GOT_TM34 and save.inventory.BOULDERBADGE==1
    and save.inventory.TM_BIDE==1 and save.money>money,"No Brock rewards")
  q.brock={money=save.money-money,level=lead.level,exp=lead.exp}
  mark("brock-earned")
  returnToNurse()
  checkpoint("badge-saved")
  stage("route-two-training")
  while lead.level<16 do
    exitCenter("PEWTER_CITY")
    walk(13,30) walk(18,30)
    enter(18,36,"ROUTE_2")
    walk(8,3)
    for i=1,200 do
      if lead.level>=16 or lead.hp*2<=lead.stats.hp or lead.status then break end
      walk(i%2==1 and 1 or 8,3,true)
    end
    walk(8,3)
    enter(8,-1,"PEWTER_CITY")
    walk(18,30) walk(13,30) walk(13,26)
    enter(13,25,"PEWTER_POKECENTER")
    heal()
    assert(q.heals<55,"Too many retraining trips")
  end
  assert(q.evolution and q.evolution.via=="LEVEL" and lead.species=="WARTORTLE" and save.pokedex.owned.WARTORTLE)
  assert(hasMove("WATER_GUN"))
  mark("wartortle-trained")
  stage("pewter-save")
  h.saveAndReload("pewter-")
  assert(game.save~=save and game.save.party[1].species=="WARTORTLE" and game.save.party[1].exp==lead.exp
    and game.save.flags.EVENT_BEAT_BROCK and game.save.inventory.BOULDERBADGE==1 and game.save.inventory.TM_BIDE==1
    and game.save.party[2].nickname=="MOUSE" and game.overworld.map.id=="PEWTER_POKECENTER")
  stage("complete")
  mark("pewter-restored")
end
