// Read results, engine logs and save data only.
// Literal Lua tables are parsed, never loaded as executable game code.
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const zlib = require('node:zlib');
const lua = require('luaparse');
const read = file => JSON.parse(fs.readFileSync(file, 'utf8'));
const hash = file => crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
const values = Object.values;
const games = ['red', 'blue', 'yellow'];
const files = ['manifest.json','main.lua','mouse_ui.lua','mouse_targets.lua','README.md','LICENSE','THIRD_PARTY_NOTICES.md'];
const scripts = {league:['progression.lua','rematch.lua','gates.lua'], tour:['gyms.lua','gates.lua'], pewter:['pewter.lua']};
const leaders = ['BROCK','MISTY','LT_SURGE','ERIKA','KOGA','SABRINA','BLAINE','GIOVANNI'];
const badges = ['BOULDER','CASCADE','THUNDER','RAINBOW','SOUL','MARSH','VOLCANO','EARTH'].map(s=>s+'BADGE');
const tms = ['BIDE','BUBBLEBEAM','THUNDERBOLT','MEGA_DRAIN','TOXIC','PSYWAVE','FIRE_BLAST','FISSURE'].map(s=>'TM_'+s);
const prizes = ['34','11','24','21','06','46','38','27'];
const league = ['LORELEI','BRUNO','AGATHA','LANCE','RIVAL3'];
const team = roster => values(roster).map(m=>[m.species,m.level,m.nickname||null]);

function fromLua(file) {
  const ast = lua.parse(fs.readFileSync(file, 'latin1'), {luaVersion:'5.1',encodingMode:'pseudo-latin1'});
  assert.equal(ast.body.length,1);
  assert.equal(ast.body[0].type,'ReturnStatement');
  function value(n) {
    if (n.type==='NumericLiteral'||n.type==='BooleanLiteral'||n.type==='StringLiteral'||n.type==='NilLiteral')return n.value;
    if(n.type==='UnaryExpression'&&n.operator==='-'&&n.argument.type==='NumericLiteral')return -n.argument.value;
    assert.equal(n.type,'TableConstructorExpression',file+': '+n.type);
    const obj=Object.create(null);
    let i=0;
    for(const f of n.fields){
      const key=f.type==='TableKeyString'?f.key.name:f.type==='TableKey'?value(f.key):++i;
      assert(!Object.hasOwn(obj,key));
      obj[key]=value(f.value);
    }
    return obj;
  }
  return value(ast.body[0].arguments[0]);
}

function checkPng(file) {
  const bytes=fs.readFileSync(file);
  assert(bytes.length>=45,'Truncated screenshot '+file);
  assert.equal(bytes.subarray(0,8).toString('hex'),'89504e470d0a1a0a',file);
  assert.equal(bytes.subarray(12,16).toString(),'IHDR');
  const width=bytes.readUInt32BE(16), height=bytes.readUInt32BE(20);
  const channels=({2:3,6:4})[bytes[25]];
  assert(width>=300 && height>=240 && channels && bytes[24]===8 && bytes[28]===0,file);
  const stride=width*channels+1;
  const blocks=[];
  let i=8, last;
  while(i<bytes.length) {
    assert(i+12<=bytes.length,'Missing PNG chunk header in '+file);
    const n=bytes.readUInt32BE(i), type=bytes.toString('ascii',i+4,i+8);
    assert(i+n+12<=bytes.length,'Truncated PNG chunk in '+file);
    if (zlib.crc32) assert.equal(zlib.crc32(bytes.subarray(i+4,i+8+n)),bytes.readUInt32BE(i+8+n),file);
    if(type==='IDAT')blocks.push(bytes.subarray(i+8,i+8+n));
    last=type;
    i+=n+12;
  }
  assert.equal(last,'IEND');assert.equal(i,bytes.length);
  const raw=zlib.inflateSync(Buffer.concat(blocks),{maxOutputLength:128*1024*1024});
  assert.equal(raw.length,stride*height,'Incomplete screenshot '+file);
  for (let row=0;row<height;row++) assert(raw[row*stride]<=4,'Bad PNG row filter in '+file);
  return width+'x'+height;
}



function verify(root, game) {
  const id = path.basename(root);
  assert(games.includes(game));
  const folder = path.join(root, game);
  const env = read(path.join(folder,'environment.json'));
  const r = read(path.join(folder,'result.json'));
  assert.equal(r.status, 'passed', r.error || 'Run is incomplete');
  assert.equal(r.state.stage,'complete');
  assert(Object.hasOwn(scripts,r.scenario));
  assert.deepEqual([env.game,r.game,env.scenario,env.speed],[game,game,r.scenario,r.speed]);
  assert(new RegExp('^mouse-adventure-smoke-'+game+'-[0-9a-f-]{36}$').test(env.identity));
  assert.equal(env.isolated,path.join(process.env.APPDATA,env.identity));
  assert.equal(fs.realpathSync(env.isolated),env.isolated);
  assert.equal(hash(path.join(env.isolated,game,'rom-cache.complete')),env.cacheMarkerSha256);
  assert.deepEqual(Object.keys(env.files).sort(),files.slice().sort());
  for (const name of files) {
    assert.equal(hash(path.join(root,'package',name)),env.files[name],name);
    assert.equal(hash(path.join(env.isolated,'mods','click_to_move',name)),env.files[name],name);
  }
  const drivers = ['driver.lua','extended.lua','options.lua',...scripts[r.scenario]];
  for (const name of drivers) assert(Object.hasOwn(env.driverFiles, name), name);
  for (const [name, expected] of Object.entries(env.driverFiles)) {
    assert.match(name, /^[a-z]+\.lua$/);
    assert.equal(hash(path.join(root,'driver',name)), expected, name);
  }

  const marks = new Map(), dims = new Set();
  const images = path.join(folder,'screenshots');
  assert.equal(fs.readdirSync(images).length,r.milestones.length);
  for (const [i,m] of r.milestones.entries()) {
    assert(!marks.has(m.name) && /^[a-z0-9_-]+$/i.test(m.name),m.name);
    assert(m.tick<=r.ticks && (!i || m.tick>r.milestones[i-1].tick));
    const file = String(i+1).padStart(2,'0')+'-'+m.name+'.png';
    dims.add(checkPng(path.join(images,file)));
    marks.set(m.name,m);
  }
  const at = name => { assert(marks.has(name), 'Missing '+name); return marks.get(name).state; };
  const tick = name => marks.get(name).tick;
  const bag = (s,item) => s.bag.find(t=>t.id===item)?.count || 0;
  assert.equal(r.milestones[0].name,'boot');
  assert.equal(at('bedroom').map,'REDS_HOUSE_2F');
  assert.equal(at('gary-battle-started').trainer,'OPP_RIVAL1');
  assert.equal(at('save-restored').party[1].nickname,'MOUSE');
  assert.equal(at('save-restored').party[1].species,r.caught.species);
  assert.equal(r.caught.throws,r.captureAttempts.reduce((n,b)=>n+b.throws,0));
  assert.equal(bag(at('save-restored'),'POKE_BALL'),r.purchase.count-r.caught.throws);
  assert.equal(r.captureAttempts.at(-1).result,'caught');
  assert(r.escapes>0 && r.caught.throws>0);

  const log = fs.readFileSync(path.join(folder,'engine.log'),'utf8');
  const warnings = log.split(/\r?\n/).filter(s=>/\[(warn|error|critical)\]|traceback|exception|driver error/i.test(s));
  for (const w of warnings) assert(game==='yellow' && w==='[warn] wild battle with no healthy party; skipping',w);
  const battles = [...log.matchAll(/battle over: (\w+)/g)].map(m=>m[1]);
  const maps = [...log.matchAll(/\[info\] map: (\w+) at /g)].map(m=>m[1]);
  const caught = battles.indexOf('caught');
  assert(caught>0);
  assert.equal(battles[0],r.battleResult);
  const wild = battles.slice(1,caught+1);
  assert.equal(wild.filter(t=>t==='run').length,r.escapes);
  assert.deepEqual(wild.filter(t=>t!=='run'),r.captureAttempts.filter(a=>a.result!=='run').map(a=>a.result));
  const later = battles.slice(caught+1);

  const legacy = path.join(env.isolated,game==='red'?'save.lua':'save_'+game+'.lua');
  const file = fs.existsSync(legacy)? legacy : path.join(env.isolated,'saves',game,'slot1.lua');
  assert.equal(fs.realpathSync(file),file);
  const save = fromLua(file);
  assert.equal(save.version,game);
  assert.deepEqual([save.player.name,save.player.rival],['ASH','GARY']);
  assert.deepEqual([save.player.map,save.player.x,save.player.y,save.money],[r.state.map,r.state.x,r.state.y,r.state.money]);
  assert.deepEqual({...save.inventory},Object.fromEntries(r.state.bag.map(b=>[b.id,b.count])));
  assert.deepEqual(team(save.party),team(r.state.party));
  assert.equal(values(save.boxes).length,12);
  assert.equal(values(save.boxes).flatMap(box=>values(box)).length,r.scenario==='league'?1:0);
  assert(save.pokedex.owned[r.caught.species]);
  const pet = values(save.party).find(m=>m.nickname==='MOUSE');
  assert.equal(pet.species,r.caught.species);
  assert.equal(pet.otId,save.player.id);
  const generated = path.join(env.isolated,game,'data','generated');
  const trainersById = fromLua(path.join(generated,'trainers.lua'));
  const moves = fromLua(path.join(generated,'moves.lua'));
  for (const [i,m] of values(save.party).entries()) {
    assert.equal(m.hp,r.state.party[i].hp);
    for (const mv of values(m.moves)) assert(mv.pp>=0 && mv.pp<=moves[mv.id].pp,mv.id);
  }
  function prize(i) {
    assert(save.flags['EVENT_BEAT_'+leaders[i]] && save.flags['EVENT_GOT_TM'+prizes[i]], leaders[i]);
    assert.equal(save.inventory[badges[i]],1);
    assert.equal(save.inventory[tms[i]]||0,(r.scenario==='league' && i===2)?0:1);
  }
  function trainer(f) {
    assert.equal(f.result,'win');
    const id='OPP_'+f.trainer.replace(/^OPP_/,'');
    const data=trainersById[id];
    const variant=f.partyIndex||f.variant||f.index;
    assert(data?.parties[variant],id+' team '+variant);
    const expected=values(data.parties[variant]).map(({species,level})=>({species,level}));
    assert.deepEqual(f.opponents||f.team,expected,f.trainer);
    assert((f.moves||f.attacks).length>0);
    return data.baseMoney*expected.at(-1).level;
  }
  function earned(i,f,before,after) {
    assert.equal(f.trainer.replace(/^OPP_/,''),leaders[i]);
    assert.equal(f.partyIndex||f.variant,i===7?3:1);
    const amount=trainer(f);
    assert(amount>0);
    assert.equal(after.money-before.money,amount,leaders[i]+' prize');
    for (const item of [badges[i],tms[i]]) {
      assert.equal(bag(before,item),0,item+' present before fight');
      assert.equal(bag(after,item),1,item+' missing after fight');
    }
    return amount;
  }
  function evolution(name,slot,from,to,level,cancelable) {
    const s=at(name);
    assert.deepEqual([s.party[slot].species,s.evolution,s.party[slot].level,s.cancelable],
      [from,to,level,cancelable],name);
  }
  const proof = {
    game,run:id,scenario:r.scenario,speed:r.speed,images:marks.size,ticks:r.ticks,clicks:r.clicks,dims:[...dims],
    warnings,escapes:r.escapes,rival:r.battleResult,firstCatch:r.caught,captureAttempts:r.captureAttempts,detours:r.routeDetours,
    outcomes:battles,save:{hash:hash(file),map:save.player.map,party:values(save.party).length,money:save.money},
  };
  if (r.scenario==='pewter') {
    const q = r.journey;
    assert.equal(game,'blue');
    assert(!r.setup && !q.setup && !r.clear && !r.gyms);
    assert.deepEqual(later,q.battles.map(b=>b.result));
    const trainers=q.battles.filter(b=>b.trainer);
    trainers.forEach(trainer);
    assert.deepEqual(trainers.slice(-2).map(f=>f.trainer),['OPP_JR_TRAINER_M','OPP_BROCK']);
    assert(trainers.some(f=>f.trainer==='OPP_BUG_CATCHER'));
    let xp=q.exp, level=q.start;
    for (const b of q.battles) {
      assert.equal(b.exp,xp);
      assert.equal(b.startLevel,level);
      assert(b.result==='win'? b.earned>0 : b.result==='run' && b.earned===0);
      xp+=b.earned;
      level=b.after;
    }
    assert.deepEqual(maps.slice(-q.maps.length-1),[...q.maps,'PEWTER_POKECENTER']);
    assert.equal(at('forest-antidote').map,'VIRIDIAN_FOREST');
    earned(0,trainers.at(-1),at('approached-brock'),at('brock-earned'));
    assert.deepEqual(q.evolution,{from:'SQUIRTLE',to:'WARTORTLE',level:16,via:'LEVEL'});
    evolution('earned-evolution',0,'SQUIRTLE','WARTORTLE',16,true);
    assert.equal(at('wartortle-trained').party[0].species,'WARTORTLE');
    assert.deepEqual([save.party[1].species,save.party[1].level,save.party[1].exp],['WARTORTLE',16,xp]);
    assert(save.pokedex.owned.WARTORTLE && save.pokedex.owned.SQUIRTLE);
    assert(values(save.party[1].moves).some(m=>m.id==='WATER_GUN'));
    prize(0);
    proof.journey={start:q.start,startExp:q.exp,earned:xp-q.exp,trainerWins:trainers.length,brock:trainers.at(-1),evolution:q.evolution};
  } else if (r.scenario==='league') {
    const {clear,rematch,road} = r;
    assert.equal(clear.blackout.after,Math.floor(clear.blackout.before/2));
    assert.equal(at('clear-blackout-recovered').money,clear.blackout.after);
    evolution('clear-level-evolution',2,'CATERPIE','METAPOD',7,true);
    const canceled=at('clear-evolution-canceled');
    assert.deepEqual([canceled.party[2].species,canceled.party[2].level],['CATERPIE',7]);
    assert.equal(bag(canceled,'WATER_STONE'),1);
    evolution('clear-stone-evolution',3,'STARYU','STARMIE',100,false);
    const stone=at('clear-starmie-evolved');
    assert.deepEqual([stone.party[3].species,stone.party[3].level,bag(stone,'WATER_STONE')],['STARMIE',100,0]);
    if (game==='yellow') {
      const refusal=at('clear-pikachu-refused-stone');
      assert.equal(refusal.party[0].species,'PIKACHU');
      assert.equal(bag(refusal,'THUNDER_STONE'),1);
      assert.equal(save.inventory.THUNDER_STONE,1);
    }
    evolution('clear-battle-evolution',0,'CATERPIE','METAPOD',8,true);
    const evolved=at('clear-metapod-evolved').party[0];
    assert.deepEqual([evolved.species,evolved.level],['METAPOD',8]);
    assert(save.pokedex.owned.METAPOD && save.pokedex.owned.STARMIE);
    assert.equal(at('clear-surf-badge-required').surfing,false);
    assert.equal(at('clear-surf-entered-water').surfing,true);
    assert.equal(at('clear-surf-returned-to-land').surfing,false);
    assert(tick('clear-surf-badge-required')<tick('clear-koga-reward') && tick('clear-koga-reward')<tick('clear-surf-entered-water'));
    assert.deepEqual(clear.fights.map(f=>f.trainer),['BROCK','JR_TRAINER_F',...leaders.slice(1),...league]);
    assert.deepEqual(rematch.fights.map(f=>f.trainer),league);
    for (const f of [...clear.fights,...rematch.fights,...road.fights]) trainer(f);
    for (const [prefix,segment] of [['clear-',clear],['rematch-',rematch]]) {
      assert(segment.setup.every(s=>s.tick<tick(prefix+'league-party-healed') || s.tick>tick(prefix+'champion-restored')));
      assert.equal(at(prefix+'the-end').phase,'end_wait');
      assert.equal(at(prefix+'champion-restored').map,'PALLET_TOWN');
    }
    for (const [i,name] of leaders.entries()) {
      prize(i);
      const f=clear.fights.find(b=>b.trainer===name);
      const key='clear-'+name.toLowerCase();
      const cash=earned(i,f,at(key+'-battle'),at(key+'-reward'));
      assert.deepEqual([f.badge,f.tm,f.winnings],[badges[i],tms[i],cash]);
    }
    assert.deepEqual(later,['lose',...Array(14).fill('win'),'caught','lose',...Array(5).fill('win'),...road.encounters.map(b=>b.result)]);
    const encounter=at('clear-mewtwo-encounter');
    assert.deepEqual(clear.legendary,{species:'MEWTWO',level:70,ball:'MASTER_BALL',box:1});
    assert.deepEqual([encounter.enemy,encounter.stored,bag(encounter,'MASTER_BALL')],['MEWTWO',0,1]);
    assert.equal(encounter.party.length,6);
    for(const name of ['clear-mewtwo-stored','clear-postgame-restored']) {
      const s=at(name);
      assert.deepEqual([s.stored,s.lastStored,s.mewtwo,bag(s,'MASTER_BALL')],[1,'MEWTWO',true,0],name);
      assert.deepEqual(team(s.party),team(encounter.party));
    }
    assert(save.pokedex.owned.MEWTWO);
    assert.equal(at('rematch-rematch-blacked-out').hallOfFame,1);
    assert.equal(rematch.rematchLoss.after,Math.floor(rematch.rematchLoss.before/2));
    assert.equal(at('rematch-rematch-blacked-out').money,rematch.rematchLoss.after);
    assert.equal(at('rematch-team-2-member-6').leagueMember,6);
    assert.equal(values(save.hallOfFame).length,2);
    assert.deepEqual(team(save.hallOfFame[1]),team(clear.champions));
    assert.deepEqual(team(save.hallOfFame[2]),team(rematch.champions));
    assert.deepEqual(team(save.party),team(rematch.champions));
    assert.equal(save.boxes[1][1].species,r.starter);
    assert.equal(save.player.map,'INDIGO_PLATEAU_LOBBY');
    assert(save.flags.EVENT_BEAT_MEWTWO && save.flags.EVENT_BEAT_CHAMPION_RIVAL && !save.flags.EVENT_BEAT_CHAMPION_RIVAL_THIS_RUN);
    assert.deepEqual([save.party[2].species,save.party[2].level,save.party[2].moves[3].id],['MEWTWO',70,'STRENGTH']);
    assert.equal(save.party[2].otId,save.player.id);
    assert.deepEqual(road.setup.map(c=>c.command),['give HM_STRENGTH 1','warp ROUTE_22_GATE 4 6']);
    assert.deepEqual(road.gates.map(c=>c.badge),badges);
    assert(road.gates.every(c=>c.passed));
    assert.deepEqual(road.gates.filter(c=>c.swimming).map(c=>c.badge),badges.slice(4,6));
    for (const b of badges.slice(1)) assert(save.flags['EVENT_PASSED_'+b+'_CHECK']);
    assert(save.flags.PASSED_ROUTE22_GATE);
    const floors=[1,2,3,2].map(i=>'VICTORY_ROAD_'+i+'F');
    assert.deepEqual(road.strength,floors);
    assert.deepEqual(road.boulders.filter(b=>b.flag).map(b=>[b.x,b.y]),[[17,13],[1,16],[3,5],[23,16],[9,16]]);
    assert.deepEqual(maps.slice(-12),['ROUTE_22_GATE','ROUTE_23',...floors,'VICTORY_ROAD_3F','VICTORY_ROAD_2F','ROUTE_23','INDIGO_PLATEAU','INDIGO_PLATEAU_LOBBY','INDIGO_PLATEAU_LOBBY']);
    proof.league={firstWins:clear.fights.length,rematchWins:rematch.fights.length,roadWins:road.fights.length,
      roadEscapes:road.encounters.filter(b=>b.kind==='wild').length,champions:clear.champions,rematch:rematch.champions,legendary:clear.legendary};
  } else if (r.scenario==='tour') {
    const {gate,gyms}=r;
    assert.deepEqual(gate.setup.map(c=>c.command),['warp ROUTE_22_GATE 4 6']);
    assert.equal(gate.gates.length,1);
    assert.equal(gate.gates[0].passed,false);
    assert.equal(at('gate-gates-restored').y,3);
    assert.equal(at('gyms-viridian-pushed-back').y,10);
    assert.equal(at('gyms-cinnabar-pushed-back').y,5);
    assert.deepEqual(gyms.setup.filter(c=>c.command.startsWith('give ')).map(c=>c.command),
      ['give BLASTOISE 100','give DUGTRIO 100','give ALAKAZAM 100','give IVYSAUR 100','give HM_SURF 1','give HM_CUT 1']);
    assert(gyms.setup.every(c=>!c.command.includes('_GYM ')),'Unplanned gym warp');
    const towns=['PEWTER','CERULEAN','VERMILION','CELADON','FUCHSIA','SAFFRON','CINNABAR','VIRIDIAN'];
    assert.deepEqual(gyms.leaders.map(a=>a.trainer),leaders);
    assert.deepEqual(later,gyms.fights.map(f=>f.result));
    gyms.fights.forEach(trainer);
    for (const [i,leader] of gyms.leaders.entries()) {
      prize(i);
      const f=gyms.fights[leader.fight-1];
      assert.equal(f.trainer,'OPP_'+leader.trainer);
      assert.equal(f.variant,i===7?3:1);
      assert.equal(f.map,towns[i]+'_GYM');
      const key=leader.trainer.toLowerCase();
      assert.equal(at('gyms-entry-'+key).map,f.map);
      const cash=earned(i,f,at('gyms-reached-'+key),at('gyms-earned-'+key));
      assert.deepEqual([leader.badge,leader.tm,leader.winnings],[badges[i],tms[i],cash]);
      assert.equal(f.reward,cash);
      assert.equal(f.money,at('gyms-reached-'+key).money);
      const start=tick('gyms-entry-'+key),end=tick('gyms-earned-'+key);
      assert(gyms.setup.every(s=>s.tick<start || s.tick>end));
    }
    assert.deepEqual(gyms.trash.map(t=>[t.one,t.two]),[[false,false],[true,false],[false,false],[true,false],[true,true]]);
    assert.equal(gyms.trash[1].first,gyms.trash[1].index);
    assert.notEqual(gyms.trash[1].second,gyms.trash[2].index);
    assert.equal(gyms.trash[3].first,gyms.trash[3].index);
    assert.equal(gyms.trash[3].second,gyms.trash[4].index);
    assert(save.flags.EVENT_1ST_LOCK_OPENED && save.flags.EVENT_2ND_LOCK_OPENED);
    assert.equal(at('gyms-tree-cut').map,'CELADON_GYM');
    assert.equal(bag(at('gyms-card-key-needed'),'CARD_KEY'),0);
    assert.equal(bag(at('gyms-card-key-found'),'CARD_KEY'),1);
    assert.equal(at('gyms-card-key-found').map,'SILPH_CO_5F');
    assert.equal(at('gyms-secret-key-found').map,'POKEMON_MANSION_B1F');
    assert(save.flags.EVENT_SILPH_CO_11_UNLOCKED_DOOR && save.flags.EVENT_BEAT_SILPH_CO_GIOVANNI);
    assert.deepEqual(gyms.fights.filter(f=>f.trainer==='OPP_GIOVANNI').map(f=>f.variant),[2,3]);
    assert.equal(bag(at('gyms-silph-liberated'),'MASTER_BALL'),0);
    assert.equal(bag(at('gyms-president-gift'),'MASTER_BALL'),1);
    assert.equal(bag(at('gyms-president-revisited'),'MASTER_BALL'),1);
    assert(save.flags.EVENT_GOT_MASTER_BALL);
    for (const key of ['HM_SURF','HM_CUT','CARD_KEY','SECRET_KEY','MASTER_BALL'])assert.equal(save.inventory[key],1,key);
    assert.equal(gyms.pads.length,4);
    assert.equal(gyms.turns.length,2);
    for (const [name,list] of [['teleport',gyms.pads],['spinner',gyms.turns]]) {
      for (const [i,p] of list.entries()) {
        const state=at('gyms-'+name+'-'+(i+1));
        assert.deepEqual([state.x,state.y],p.slice(2));
      }
    }
    assert.deepEqual(gyms.quizzes.map(q=>q.trainer),[true,false,false,false,false,false]);
    assert.deepEqual(gyms.quizzes.map(q=>q.yes),[false,false,false,false,true,false]);
    for(let i=0;i<6;i++)assert(save.flags['EVENT_CINNABAR_GYM_GATE'+i+'_UNLOCKED']);
    if(game==='yellow')assert.equal(at('gyms-quiz-required').map,'CINNABAR_GYM');
    assert.equal(save.player.map,'VIRIDIAN_GYM');
    proof.tour={leaders:gyms.leaders,trainerWins:gyms.fights.length,opponents:gyms.fights.reduce((n,f)=>n+f.opponents.length,0),
      quizzes:gyms.quizzes.length,teleporters:gyms.pads.length,spinners:gyms.turns.length};
  }
  return proof;
}

module.exports = verify;
