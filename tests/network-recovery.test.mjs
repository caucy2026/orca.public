import assert from 'node:assert/strict'
import test from 'node:test'
import { createRouteRecovery } from '../phone/mobile/route-recovery.mjs'

function fixture() {
  let state = 'connected', now = 0, hidden = false
  const pending = new Map(), nudges = []
  const api = createRouteRecovery({
    state: () => state, hidden: () => hidden,
    wake: () => { nudges.push(now); state = 'connecting' },
    schedule: (fn, ms) => { pending.set(fn, now + ms); return fn },
    cancel: fn => pending.delete(fn)
  })
  return {
    api, nudges,
    state: value => { state = value; api.stateChanged(value) },
    hide: () => { hidden = true },
    advance(ms) {
      const end = now + ms
      for (const [fn, at] of pending) {
        if (at <= end) { now = at; pending.delete(fn); fn() }
      }
      now = end
    }
  }
}

test('handoff before close wakes a later backoff without disturbing a pending handshake', () => {
  const f = fixture()
  f.api.changed(); f.advance(25)
  f.state('reconnecting'); f.advance(400)
  assert.equal(f.nudges.length, 1)
  f.state('handshaking'); f.advance(3000)
  assert.equal(f.nudges.length, 1)
})
test('second network replaces the previous schedule, bounded with no timer after the burst', () => {
  const f = fixture()
  f.state('reconnecting'); f.api.changed(); f.advance(5)
  assert.equal(f.nudges.length,1)
  f.state('reconnecting'); f.api.changed(); f.advance(5)
  assert.equal(f.nudges.length,2)
  f.advance(3000); f.state('reconnecting'); f.advance(30000)
  assert.equal(f.nudges.length,2)
})
for (const outcome of ['connected','auth-failed','disconnected','hidden','disposed']) {
  test(outcome + ' prevents stale redial', () => {
    const f = fixture()
    f.api.changed()
    if (outcome === 'hidden') f.hide()
    else if (outcome === 'disposed') f.api.stop()
    else f.state(outcome)
    f.state('reconnecting'); f.advance(3000)
    assert.deepEqual(f.nudges,[])
  })
}
