// Native route changes and WebView close events can arrive in either order.
// Only wake the upstream client's pending backoff. It owns the actual socket,
// authentication and delivery semantics. Never resubmit application frames.
export function createRouteRecovery({state, hidden, wake, schedule = setTimeout, cancel = clearTimeout}) {
  let generation = 0
  const timers = new Set()
  function stop() {
    generation++
    for (const timer of timers) cancel(timer)
    timers.clear()
  }
  function changed() {
    stop()
    if (hidden() || state() === 'auth-failed' || state() === 'disconnected') return
    const owner = generation
    for (const delay of [0, 250, 750, 1500, 2200]) {
      const timer = schedule(() => {
        timers.delete(timer)
        if (owner !== generation || hidden()) return
        if (state() === 'reconnecting') wake()
      }, delay)
      timers.add(timer)
    }
  }
  function stateChanged(value) {
    if (value === 'connected' || value === 'auth-failed' || value === 'disconnected') stop()
  }
  return {changed, stateChanged, stop}
}
