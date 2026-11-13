'use strict';

function formatTime(date) {
  return [date.getHours(), date.getMinutes(), date.getSeconds()]
    .map(value => String(value).padStart(2, '0')).join(':');
}

function remainingMilliseconds(timer, now) {
  return Math.max(0, Math.min(30000, timer.deadline === null ? timer.remaining : timer.deadline - now));
}

if (typeof module !== 'undefined') module.exports = { formatTime, remainingMilliseconds };

if (typeof document !== 'undefined') {
  const clock = document.getElementById('clock');
  const mode = document.getElementById('mode');
  const remaining = document.getElementById('remaining');
  const toggle = document.getElementById('toggle');
  const orientation = window.matchMedia('(orientation: landscape)');
  let interval = null;
  let active = false;
  let timer = { remaining: 30000, deadline: null };
  try {
    const saved = JSON.parse(localStorage.getItem('workspace.restTimer'));
    if (saved && Number.isFinite(saved.remaining) && saved.remaining >= 0 && saved.remaining <= 30000 &&
        (saved.deadline === null || Number.isFinite(saved.deadline))) timer = saved;
  } catch (_) { /* A disabled or full local store must not stop the clock. */ }

  function persist() {
    try { localStorage.setItem('workspace.restTimer', JSON.stringify(timer)); } catch (_) {}
  }
  function render() {
    clock.textContent = formatTime(new Date());
    mode.textContent = orientation.matches ? 'Отдых' : 'Тренировка';
    const value = remainingMilliseconds(timer, Date.now());
    remaining.textContent = String(Math.ceil(value / 1000));
    if (value === 0 && timer.deadline !== null) {
      timer = { remaining: 0, deadline: null }; persist();
    }
    toggle.textContent = timer.deadline !== null ? 'Пауза' : value === 0 ? 'Начать заново' : 'Запустить';
  }
  toggle.addEventListener('click', () => {
    const value = remainingMilliseconds(timer, Date.now());
    timer = timer.deadline !== null ? { remaining: value, deadline: null } :
      { remaining: value || 30000, deadline: Date.now() + (value || 30000) };
    persist(); render();
  });
  document.getElementById('reset').addEventListener('click', () => {
    timer = { remaining: 30000, deadline: null }; persist(); render();
  });
  orientation.addEventListener('change', render);
  window.workspaceVisibility = visible => {
    active = Boolean(visible);
    document.body.dataset.active = String(active);
    if (interval !== null) clearInterval(interval);
    interval = null;
    if (active) { render(); interval = setInterval(render, 250); } else persist();
  };
  document.addEventListener('visibilitychange', () => window.workspaceVisibility(!document.hidden));
  window.addEventListener('pagehide', () => window.workspaceVisibility(false));
  window.workspaceVisibility(!document.hidden);
}
