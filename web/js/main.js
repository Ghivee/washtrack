import { h, toast } from './util.js';
import * as api from './api.js';
import { openOrder } from './shared.js';
import { tabs as studentTabs } from './student.js';
import { tabs as cashierTabs } from './cashier.js';
import { tabs as courierTabs } from './courier.js';
import { tabs as ownerTabs } from './owner.js';

const ROLE_TABS = { student: studentTabs, cashier: cashierTabs, courier: courierTabs, owner: ownerTabs };
const app = document.getElementById('app');
const state = { snap: null, user: null, tab: null, live: false, stopRealtime: null };

const DEMO = [['Mahasiswa', 'aulia@contoh.test'], ['Kasir', 'kasir@contoh.test'], ['Kurir', 'kurir@contoh.test'], ['Pemilik', 'pemilik@contoh.test']];

function authScreen(mode = 'login') {
  const err = h('p', { class: 'error', role: 'alert' });
  const field = (id, label, type = 'text', extra = {}) => h('div', { class: 'field' }, h('label', { for: id }, label), h('input', { id, type, required: true, autocomplete: type === 'password' ? 'current-password' : 'off', ...extra }));
  const val = (form, id) => form.querySelector(`#${id}`).value;
  const submit = (fn) => async (e) => {
    e.preventDefault(); err.textContent = '';
    const btn = e.currentTarget.querySelector('button[type=submit]'); btn.disabled = true;
    try { await fn(e.currentTarget); } catch (x) { err.textContent = x.message; } finally { btn.disabled = false; }
  };
  let form;
  if (mode === 'login') {
    const loginId = field('login', 'Nomor HP atau email', 'text', { value: '' });
    const pass = field('password', 'Kata sandi', 'password');
    form = h('form', { class: 'stack', onsubmit: submit(async (f) => { await api.login(val(f, 'login'), val(f, 'password')); await boot(); }) }, loginId, pass, err, h('button', { class: 'btn block', type: 'submit' }, 'Masuk'),
      h('div', { class: 'card tint stack' }, h('strong', { class: 'small' }, 'Akun demo (kata sandi washtrack123)'), h('div', { class: 'demo' }, DEMO.map(([l, e]) => h('button', { type: 'button', class: 'btn ghost small', onclick: async () => { try { await api.login(e, 'washtrack123'); await boot(); } catch (x) { err.textContent = x.message; } } }, l)))),
      h('div', { class: 'row between small' }, h('button', { type: 'button', class: 'btn ghost small', onclick: () => render(authScreen('register')) }, 'Daftar mahasiswa'), h('button', { type: 'button', class: 'btn ghost small', onclick: () => render(authScreen('reset')) }, 'Lupa sandi')));
  } else if (mode === 'register') {
    form = h('form', { class: 'stack', onsubmit: submit(async (f) => { await api.register({ name: val(f, 'n'), phone: val(f, 'p'), email: val(f, 'e'), password: val(f, 'pw'), address: val(f, 'a'), landmark: val(f, 'l') }); await boot(); }) },
      field('n', 'Nama lengkap'), field('p', 'Nomor HP', 'tel'), field('e', 'Email', 'email'), field('pw', 'Kata sandi (min. 6 karakter)', 'password', { minlength: 6, autocomplete: 'new-password' }), field('a', 'Alamat kos'), h('div', { class: 'field' }, h('label', { for: 'l' }, 'Patokan (opsional)'), h('input', { id: 'l' })), err,
      h('button', { class: 'btn block', type: 'submit' }, 'Buat akun'), h('button', { type: 'button', class: 'btn ghost block', onclick: () => render(authScreen('login')) }, 'Kembali'));
  } else {
    form = h('form', { class: 'stack', onsubmit: submit(async (f) => { await api.resetPassword({ phone: val(f, 'p'), email: val(f, 'e'), newPassword: val(f, 'pw') }); toast('Kata sandi diganti, silakan masuk.'); render(authScreen('login')); }) },
      field('p', 'Nomor HP', 'tel'), field('e', 'Email', 'email'), field('pw', 'Kata sandi baru', 'password', { minlength: 6, autocomplete: 'new-password' }), err, h('button', { class: 'btn block', type: 'submit' }, 'Ganti kata sandi'), h('button', { type: 'button', class: 'btn ghost block', onclick: () => render(authScreen('login')) }, 'Kembali'));
  }
  return h('div', { class: 'auth' }, h('div', { class: 'hero' }, h('div', { class: 'logo', 'aria-hidden': 'true' }), h('h1', {}, 'WashTrack'), h('p', { class: 'muted' }, 'Pantau cucian kampus dari jemput sampai antar')), form);
}

function render(node) { app.replaceChildren(node); }

function shell() {
  const tabs = ROLE_TABS[state.user.role];
  const tab = tabs.find((t) => t.id === state.tab) ?? tabs[0];
  state.tab = tab.id;
  const ctx = makeCtx();
  const nav = h('nav', { class: 'nav', 'aria-label': 'Menu utama' }, tabs.map((t) => {
    const n = t.badge?.(ctx) ?? 0;
    return h('button', { 'aria-current': t.id === tab.id ? 'page' : null, onclick: () => { state.tab = t.id; draw(); } }, h('span', { class: 'ico', 'aria-hidden': 'true' }, t.icon), h('span', {}, t.label, n > 0 && h('span', { class: 'badge', 'aria-label': `${n} baru` }, n)));
  }));
  return h('div', { class: 'shell' },
    h('header', { class: 'topbar' }, h('div', { class: 'brand' }, h('span', { class: 'logo', 'aria-hidden': 'true' }), 'WashTrack'),
      h('div', { class: 'row small muted' }, h('span', { class: `status-dot${state.live ? ' live' : ''}`, role: 'img', 'aria-label': state.live ? 'Terhubung real-time' : 'Tidak terhubung' }), h('span', { id: 'live-label' }, state.live ? 'Live' : 'Offline'), h('span', {}, '•'), state.user.name.split(' ')[0])),
    nav, h('main', { id: 'main' }, tab.render(ctx)));
}

function makeCtx() {
  return {
    snap: state.snap, user: state.user,
    refresh, go: (t) => { state.tab = t; draw(); }, render: draw, open: (id) => openOrder(makeCtx(), id),
    logout: async () => { state.stopRealtime?.(); await api.logout(); state.snap = null; render(authScreen()); },
  };
}

let drawLock = false;
function draw() {
  if (!state.snap) return;
  if (drawLock) return;
  drawLock = true;
  const keepScroll = window.scrollY;
  const focusId = document.activeElement?.id;
  const typing = document.activeElement && ['INPUT', 'TEXTAREA', 'SELECT'].includes(document.activeElement.tagName);
  // Jangan menimpa formulir yang sedang diisi saat pembaruan real-time datang.
  if (!(typing && state.fromRealtime)) {
    render(shell());
    window.scrollTo(0, keepScroll);
    if (focusId) document.getElementById(focusId)?.focus();
  }
  drawLock = false;
}

async function refresh() {
  try {
    state.snap = await api.get('/api/sync');
    const me = state.snap.users.find((u) => u.id === state.user.id);
    if (me) state.user = me;
    draw();
  } catch (e) {
    if (e.status === 401) { state.stopRealtime?.(); render(authScreen()); } else toast(e.message, true);
  }
}

let debounce;
async function boot() {
  state.user = api.currentUser();
  if (!state.user) return render(authScreen());
  state.tab = null;
  await refresh();
  state.stopRealtime?.();
  state.stopRealtime = api.connectRealtime({
    onChange: () => { clearTimeout(debounce); debounce = setTimeout(async () => { state.fromRealtime = true; await refresh(); state.fromRealtime = false; }, 120); },
    onState: (on) => { state.live = on; if (state.snap) { document.querySelector('.status-dot')?.classList.toggle('live', on); const l = document.getElementById('live-label'); if (l) l.textContent = on ? 'Live' : 'Offline'; } },
  });
}

if ('serviceWorker' in navigator && location.protocol === 'https:') navigator.serviceWorker.register('/sw.js').catch(() => {});
boot();
