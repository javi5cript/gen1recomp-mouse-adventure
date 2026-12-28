const assert = require('node:assert/strict');

// Match the driver's checkpoints to separate retreats and Center visits
// in the native log. A stale heal from the first visit must not pass twice.
module.exports = function verifyHealing(result, log) {
  assert.equal(result.game, 'yellow');
  assert.equal(result.scenario, 'healing');
  const marks = new Map(result.milestones.map(m => [m.name, m]));
  let tick = -1;
  function checkpoint(name) {
    const mark = marks.get(name);
    assert(mark && mark.tick > tick, 'Missing or out-of-order checkpoint: ' + name);
    tick = mark.tick;
    return mark.state;
  }
  let cursor = 0;
  function logged(event) {
    const index = log.indexOf(event, cursor);
    assert(index >= 0, 'Missing or out-of-order engine event: ' + event);
    cursor = index + event.length;
  }

  const stopped = checkpoint('mart-drag-cancelled');
  const stopTick = tick;
  const resumed = checkpoint('mart-walk-resumed');
  assert.deepEqual([stopped.map, stopped.x, stopped.y, stopped.moving], ['VIRIDIAN_CITY', 26, 25, false]);
  assert.deepEqual([resumed.map, resumed.x, resumed.y, resumed.moving], ['VIRIDIAN_CITY', 26, 20, false]);
  assert(result.walkRestarts?.some(w => w.map === stopped.map && w.x === stopped.x && w.y === stopped.y
    && w.toX === resumed.x && w.toY === resumed.y && w.tick > stopTick && w.tick < tick),
    'No new drag after the cancelled press');
  checkpoint('parcel-received');

  const before = checkpoint('battle-bag-cancelled');
  const after = checkpoint('potion-used');
  const potions = state => state.bag.find(item => item.id === 'POTION')?.count ?? 0;
  assert.deepEqual([potions(before), potions(after)], [1, 0]);
  assert.deepEqual(result.potion, { before: before.party[0].hp, after: after.party[0].hp });
  assert(result.potion.before > 0 && result.potion.after > result.potion.before);

  // The Lua driver checks every party member's HP, status and move PP
  // against the game data after each heal and again after Continue.
  const full = result.state.party[0].hp;
  function fullyHealed(name) {
    const state = checkpoint(name);
    assert.equal(state.map, 'VIRIDIAN_POKECENTER', name);
    assert.equal(state.party[0].species, 'PIKACHU', name);
    assert.equal(state.party[0].hp, full, name);
  }
  for (const i of [1, 2]) {
    const attempt = result.captureAttempts[i - 1];
    assert.deepEqual([attempt.result, attempt.throws], ['run', 0]);
    const retreat = checkpoint('retreated-' + i);
    assert.equal(retreat.map, 'ROUTE_1');
    const lead = retreat.party[0];
    assert.equal(lead.species, 'PIKACHU');
    assert(lead.hp > 0 && lead.hp < full, 'No damage before visit ' + i);
    logged(`battle over: run (lead PIKACHU ${lead.hp}/${full})`);
    logged('map: VIRIDIAN_POKECENTER at');
    fullyHealed('capture-healed-' + i);
  }
  logged('battle over: caught');
  checkpoint('wild-caught');
  fullyHealed('party-healed');
  logged('saved game');
  logged('loaded save');
  fullyHealed('save-restored');
  fullyHealed('healing-restored');
};
