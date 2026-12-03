// Jumeau numérique ELJNINAA : relie la scène 3D aux données de l'API Symfony
// (mêmes routes que l'application Flutter) ou à un modèle simulé (mode démo).
import { createScene, ZONES } from './scene.js';
import { step, forecast, demoEnvironment, autoRules, DEFAULT_THRESHOLDS } from './model.js';

const $ = (s) => document.querySelector(s);
const fmt = (v, d = 1) => (v == null || Number.isNaN(v) ? '—' : Number(v).toFixed(d));
const ago = (d) => {
  if (!d) return 'jamais';
  const s = Math.round((Date.now() - d.getTime()) / 1000);
  if (s < 60) return `il y a ${s} s`;
  if (s < 3600) return `il y a ${Math.round(s / 60)} min`;
  return `il y a ${Math.round(s / 3600)} h`;
};

// ======================================================================
// État
// ======================================================================
const app = {
  mode: 'demo',               // 'live' | 'demo'
  api: '',
  token: null, refresh: null,
  devices: [], device: null,
  online: false, lastSeen: null, latency: 0, error: null,
  hasMeasurements: false, lastMeasurementAt: null,
  state: { temperature: 24, airHumidity: 62, soilMoisture: 55, lightLux: 18000 },
  ctrl: { pumpOn: false, pumpMinutes: 10, fanOn: false, fanSpeed: 60, roof: 0, lampOn: false, lampPower: 80 },
  pending: {},
  history: { temperature: [], air_humidity: [], soil_moisture: [], light: [] },
  th: { ...DEFAULT_THRESHOLDS },
  autoDemo: true,
  forceDay: false,
  alerts: [],
  activeAlerts: new Set(),
  selected: 'serre',
  view: 'twin',
};

// Seuils partagés avec l'app Flutter Web (même origine : SharedPreferences = localStorage « flutter.* »)
function loadThresholds() {
  const n = (k, d) => { const v = parseFloat(localStorage.getItem('flutter.' + k)); return Number.isFinite(v) ? v : d; };
  app.th = { minTemp: n('th_min_temp', 18), maxTemp: n('th_max_temp', 28), minSoil: n('th_min_soil', 40), maxSoil: n('th_max_soil', 75) };
  app.ctrl.pumpMinutes = Math.max(1, Math.min(30, n('irrigation_minutes', 10)));
}

// ======================================================================
// API (JWT + rafraîchissement automatique, comme ApiClient.dart)
// ======================================================================
function initAuth() {
  const hash = new URLSearchParams(location.hash.slice(1));
  const q = new URLSearchParams(location.search);
  app.api = (hash.get('api') || q.get('api') || sessionStorage.getItem('twin_api') || location.origin).replace(/\/+$/, '').replace(/\/api$/, '');
  if (hash.get('token')) {
    sessionStorage.setItem('twin_token', hash.get('token'));
    if (hash.get('refresh')) sessionStorage.setItem('twin_refresh', hash.get('refresh'));
    if (hash.get('device')) sessionStorage.setItem('twin_device', hash.get('device'));
    sessionStorage.setItem('twin_api', app.api);
    history.replaceState(null, '', location.pathname + location.search); // retire le jeton de l'URL
  }
  app.token = sessionStorage.getItem('twin_token');
  app.refresh = sessionStorage.getItem('twin_refresh');
  if (q.get('demo') !== null) app.token = null;
}

async function apiFetch(path, { method = 'GET', body } = {}, retried = false) {
  const t0 = performance.now();
  const res = await fetch(app.api + path, {
    method,
    headers: { Accept: 'application/json', ...(body ? { 'Content-Type': 'application/json' } : {}), ...(app.token ? { Authorization: 'Bearer ' + app.token } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  app.latency = Math.round(performance.now() - t0);
  if (res.status === 401 && !retried && app.refresh) {
    if (await refreshToken()) return apiFetch(path, { method, body }, true);
  }
  if (res.status === 401) { logout(); throw new Error('Session expirée, reconnectez-vous.'); }
  const data = res.status === 204 ? null : await res.json().catch(() => null);
  if (!res.ok) throw new Error(data?.error?.message || data?.detail || data?.message || `Erreur ${res.status}`);
  return data;
}

async function refreshToken() {
  try {
    const r = await fetch(app.api + '/api/token/refresh', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ refreshToken: app.refresh }) });
    if (!r.ok) return false;
    const d = await r.json();
    app.token = d.token; sessionStorage.setItem('twin_token', d.token);
    if (d.refreshToken) { app.refresh = d.refreshToken; sessionStorage.setItem('twin_refresh', d.refreshToken); }
    return true;
  } catch { return false; }
}

async function login(email, password, api) {
  if (api) app.api = api.replace(/\/+$/, '').replace(/\/api$/, '');
  const r = await fetch(app.api + '/api/login', { method: 'POST', headers: { 'Content-Type': 'application/json', Accept: 'application/json' }, body: JSON.stringify({ email, password }) });
  const d = await r.json().catch(() => ({}));
  if (!r.ok || !d.token) throw new Error(r.status === 401 ? 'E-mail ou mot de passe incorrect.' : (d?.error?.message || `Erreur ${r.status}`));
  app.token = d.token; app.refresh = d.refreshToken || null;
  sessionStorage.setItem('twin_token', app.token);
  if (app.refresh) sessionStorage.setItem('twin_refresh', app.refresh);
  sessionStorage.setItem('twin_api', app.api);
}

function logout() {
  app.token = null; app.refresh = null;
  ['twin_token', 'twin_refresh'].forEach((k) => sessionStorage.removeItem(k));
  setMode('demo');
}

// ---------------- Lecture des données réelles
async function refreshLive() {
  try {
    const d = await apiFetch('/api/devices');
    app.devices = d?.items || [];
    const wanted = +(app.device?.id || sessionStorage.getItem('twin_device') || localStorage.getItem('flutter.selected_device_id') || 0);
    app.device = app.devices.find((x) => x.id === wanted) || app.devices[0] || null;
    renderDevices();
    if (!app.device) { app.error = 'Aucune serre : ajoutez un ESP32 dans l’application (Réglages).'; render(); return; }
    const id = app.device.id;
    app.online = !!app.device.isOnline;
    app.lastSeen = app.device.lastSeenAt ? new Date(app.device.lastSeenAt) : null;
    const hist = (sensor) => apiFetch(`/api/devices/${id}/measurements?sensor=${sensor}&limit=48`).then((r) => (r?.items || []).reverse());
    const [latest, cmds, hT, hS, hH, hL] = await Promise.all([
      apiFetch(`/api/measurements?deviceId=${id}`),
      apiFetch(`/api/devices/${id}/commands?limit=40`),
      hist('temperature'), hist('soil_moisture'), hist('air_humidity'), hist('light'),
    ]);
    const by = latest?.bySensor || {};
    app.hasMeasurements = Object.keys(by).length > 0;
    let newest = null;
    for (const [k, m] of Object.entries(by)) {
      const v = +m.value, at = new Date(m.measuredAt);
      if (!newest || at > newest) newest = at;
      if (k === 'temperature') app.state.temperature = v;
      if (k === 'air_humidity') app.state.airHumidity = v;
      if (k === 'soil_moisture') app.state.soilMoisture = v;
      if (k === 'light') app.state.lightLux = v;
    }
    app.lastMeasurementAt = newest;
    const map = (arr) => arr.map((m) => ({ t: new Date(m.measuredAt), v: +m.value }));
    app.history = { temperature: map(hT), soil_moisture: map(hS), air_humidity: map(hH), light: map(hL) };
    applyCommands(cmds?.items || []);
    app.error = app.hasMeasurements ? null : 'Pas encore de mesures : l’ESP32 (ou le simulateur) doit envoyer des données.';
    checkAlerts();
  } catch (e) {
    app.error = e.message;
  }
  render();
}

// Dernier état connu de chaque actionneur (même logique que Esp32State._loadCommands)
function applyCommands(items) {
  app.pending = {};
  const seen = new Set();
  for (const c of items) {
    const key = c.actuator === 'valve' ? 'pump' : c.actuator;
    if (c.status === 'pending' && !app.pending[key]) app.pending[key] = c;
    if (seen.has(key) || !(c.status === 'executed' || c.status === 'pending')) continue;
    seen.add(key);
    const on = c.action === 'on';
    if (key === 'pump') {
      let run = on;
      if (on && c.durationSeconds) {
        const start = new Date(c.executedAt || c.createdAt);
        if (Date.now() > start.getTime() + c.durationSeconds * 1000) run = false;
      }
      app.ctrl.pumpOn = run;
    } else if (key === 'fan') { app.ctrl.fanOn = on; if (on && c.value != null) app.ctrl.fanSpeed = c.value; }
    else if (key === 'roof') app.ctrl.roof = on ? (c.value ?? 100) : 0;
    else if (key === 'grow_lamp') { app.ctrl.lampOn = on; if (on && c.value != null) app.ctrl.lampPower = c.value; }
  }
  // Événements « commande » dans le fil d'alertes
  const labels = { pump: 'Arrosage', valve: 'Vanne', fan: 'Ventilateur', roof: 'Ouvrants du toit', grow_lamp: 'Lampe de culture', led: 'LED' };
  const status = { pending: 'en attente de l’ESP32', executed: 'exécutée', failed: 'échec', expired: 'expirée (ESP32 hors ligne)' };
  app.cmdEvents = items.slice(0, 15).map((c) => ({
    title: `${labels[c.actuator] || c.actuator} ${c.action === 'on' ? 'ON' : 'OFF'}${c.value != null ? ` (${c.value} %)` : ''}${c.durationSeconds ? ` · ${Math.round(c.durationSeconds / 60)} min` : ''}`,
    sub: `Commande #${c.id} ${status[c.status] || c.status}`,
    time: new Date(c.executedAt || c.createdAt),
    type: c.status === 'failed' || c.status === 'expired' ? 'alert' : c.actuator === 'pump' || c.actuator === 'valve' ? 'water' : 'motor',
  }));
}

// ---------------- Envoi de commandes (live) ou application directe (démo)
async function command(actuator, action, { value, durationSeconds } = {}) {
  if (app.mode === 'demo') {
    const on = action === 'on';
    if (actuator === 'pump') { app.ctrl.pumpOn = on; app.demoPumpUntil = on ? Date.now() + (durationSeconds || 600) * 1000 / 30 : 0; }
    if (actuator === 'fan') { app.ctrl.fanOn = on; if (value != null) app.ctrl.fanSpeed = value; }
    if (actuator === 'roof') app.ctrl.roof = on ? (value ?? 100) : 0;
    if (actuator === 'grow_lamp') { app.ctrl.lampOn = on; if (value != null) app.ctrl.lampPower = value; }
    pushAlert('Commande (démo)', `${actuator} ${action}${value != null ? ' ' + value + ' %' : ''}`, 'motor');
    render();
    return true;
  }
  if (!app.device) return false;
  try {
    const c = await apiFetch(`/api/devices/${app.device.id}/commands`, {
      method: 'POST',
      body: { actuator, action, ...(durationSeconds ? { durationSeconds } : {}), ...(value != null ? { value } : {}) },
    });
    app.pending[actuator] = c;
    toast(app.online ? 'Commande envoyée : l’ESP32 l’exécute dans ~10 s.' : 'Commande en attente : l’ESP32 est hors ligne (expire après 10 min).');
    setTimeout(refreshLive, 1500);
    return true;
  } catch (e) { toast('Erreur : ' + e.message); return false; }
}

// ======================================================================
// Mode démo : la serre est simulée par le modèle physique
// ======================================================================
let demoTimer = null;
function envNow() {
  if (!app.forceDay) return demoEnvironment();
  const d = new Date(); d.setHours(13, 30); return demoEnvironment(d);
}
function demoTick() {
  const env = envNow();
  if (app.autoDemo) {
    const c = autoRules(app.state, app.ctrl, app.th);
    if (c.pumpOn && !app.ctrl.pumpOn) { app.demoPumpUntil = Date.now() + 20000; pushAlert(`Sol sec (${fmt(app.state.soilMoisture, 0)} %)`, 'Arrosage automatique lancé', 'water'); }
    if (c.fanOn && !app.ctrl.fanOn) pushAlert(`Alerte chaleur (${fmt(app.state.temperature)} °C)`, 'Ventilation + ouverture du toit automatiques', 'alert');
    Object.assign(app.ctrl, c);
  }
  if (app.ctrl.pumpOn && app.demoPumpUntil && Date.now() > app.demoPumpUntil) app.ctrl.pumpOn = false;
  app.state = step(app.state, app.ctrl, env, 0.5); // 1 s réelle = 30 s simulées
  app.state.lightLux = Math.round(app.state.lightLux);
  const now = new Date();
  const push = (k, v) => { const h = app.history[k]; h.push({ t: now, v }); if (h.length > 120) h.shift(); };
  push('temperature', app.state.temperature); push('air_humidity', app.state.airHumidity);
  push('soil_moisture', app.state.soilMoisture); push('light', app.state.lightLux);
  app.hasMeasurements = true; app.lastMeasurementAt = now; app.online = true; app.lastSeen = now;
  checkAlerts();
  render();
}

function seedDemo() {
  const env = envNow();
  // Démarrage volontairement un peu chaud et sec pour montrer les alertes et la régulation
  app.state = { temperature: Math.max(26, env.outTemp + 6), airHumidity: 58, soilMoisture: 46, lightLux: Math.round(env.sun * 315) };
  app.ctrl = { ...app.ctrl, pumpOn: false, fanOn: false, roof: 0, lampOn: env.sun < 10, lampPower: 80 };
  app.history = { temperature: [], air_humidity: [], soil_moisture: [], light: [] };
  let s = { ...app.state };
  for (let i = 60; i > 0; i--) {
    s = step(s, app.ctrl, env, 0.5);
    const t = new Date(Date.now() - i * 1000);
    app.history.temperature.push({ t, v: s.temperature - i * 0.02 });
    app.history.air_humidity.push({ t, v: s.airHumidity });
    app.history.soil_moisture.push({ t, v: s.soilMoisture + i * 0.05 });
    app.history.light.push({ t, v: s.lightLux });
  }
  app.devices = [{ id: 0, name: 'Serre démo (simulée)' }];
  app.device = app.devices[0];
  renderDevices();
}

let liveTimer = null;
function setMode(mode) {
  app.mode = mode;
  clearInterval(demoTimer); clearInterval(liveTimer);
  app.alerts = []; app.activeAlerts.clear(); app.cmdEvents = [];
  if (mode === 'demo') {
    seedDemo();
    demoTimer = setInterval(demoTick, 1000);
    demoTick();
  } else {
    app.device = null;
    refreshLive();
    liveTimer = setInterval(refreshLive, 5000);
  }
  render();
}

// ======================================================================
// Alertes (mêmes seuils que l'application)
// ======================================================================
function pushAlert(title, sub, type) {
  app.alerts.unshift({ title, sub, time: new Date(), type });
  if (app.alerts.length > 30) app.alerts.pop();
}
function checkAlerts() {
  if (!app.hasMeasurements) return;
  const s = app.state, th = app.th;
  const check = (k, active, title, sub, type) => {
    if (active && !app.activeAlerts.has(k)) { app.activeAlerts.add(k); pushAlert(title, sub, type); }
    else if (!active) app.activeAlerts.delete(k);
  };
  check('temp_high', s.temperature > th.maxTemp, `Température élevée (${fmt(s.temperature)} °C)`, `Seuil max ${th.maxTemp} °C dépassé`, 'alert');
  check('temp_low', s.temperature < th.minTemp, `Température basse (${fmt(s.temperature)} °C)`, `Sous ${th.minTemp} °C`, 'alert');
  check('soil_low', s.soilMoisture < th.minSoil, `Sol trop sec (${fmt(s.soilMoisture, 0)} %)`, `Sous ${th.minSoil} %`, 'water');
  check('soil_high', s.soilMoisture > th.maxSoil, `Sol très humide (${fmt(s.soilMoisture, 0)} %)`, `Au-dessus de ${th.maxSoil} %`, 'water');
  if (app.mode === 'live') check('offline', !app.online, 'ESP32 hors ligne', `Dernier contact ${ago(app.lastSeen)}`, 'alert');
}
const levelTemp = (t) => (t > app.th.maxTemp + 3 || t < app.th.minTemp - 3 ? 'bad' : t > app.th.maxTemp || t < app.th.minTemp ? 'warn' : 'ok');
const levelSoil = (v) => (v < app.th.minSoil - 10 ? 'bad' : v < app.th.minSoil || v > app.th.maxSoil ? 'warn' : 'ok');

// ======================================================================
// Scène 3D
// ======================================================================
const scene = createScene($('#three'), { onSelect: (id) => select(id) });
function select(id) {
  app.selected = id;
  scene.select(id);
  renderPanel();
}

// ======================================================================
// Rendu de l'interface
// ======================================================================
function equipments() {
  const s = app.state, c = app.ctrl, p = app.pending;
  const pend = (k) => (p[k] ? ' · en attente' : '');
  const has = app.hasMeasurements;
  return [
    { id: 'serre', name: 'Serre · climat', sub: 'Température et humidité de l’air', val: has ? `${fmt(s.temperature)} °C` : '—', lvl: has ? levelTemp(s.temperature) : 'idle' },
    ...ZONES.map((z) => ({ id: z.id, name: `${z.name} · ${z.crop}`, sub: 'Humidité du sol (capteur unique)', val: has ? `${fmt(s.soilMoisture, 0)} %` : '—', lvl: has ? levelSoil(s.soilMoisture) : 'idle' })),
    { id: 'pump', name: 'Pompe d’arrosage', sub: (c.pumpOn ? 'En marche' : 'Arrêtée') + pend('pump'), val: c.pumpOn ? 'ON' : 'OFF', lvl: c.pumpOn ? 'ok' : 'idle' },
    { id: 'fan', name: 'Ventilateur', sub: (c.fanOn ? `${c.fanSpeed} %` : 'Arrêté') + pend('fan'), val: c.fanOn ? 'ON' : 'OFF', lvl: c.fanOn ? 'ok' : 'idle' },
    { id: 'roof', name: 'Ouvrants du toit', sub: (c.roof ? `Ouverts à ${c.roof} %` : 'Fermés') + pend('roof'), val: `${c.roof} %`, lvl: c.roof ? 'ok' : 'idle' },
    { id: 'lamp', name: 'Lampes de culture', sub: (c.lampOn ? `${c.lampPower} %` : 'Éteintes') + pend('grow_lamp'), val: c.lampOn ? 'ON' : 'OFF', lvl: c.lampOn ? 'ok' : 'idle' },
    { id: 'dht', name: 'Capteur DHT22', sub: 'Air : température + humidité', val: has ? `${fmt(s.airHumidity, 0)} %` : '—', lvl: has ? 'ok' : 'idle' },
    { id: 'ldr', name: 'Capteur de lumière', sub: 'Photorésistance (LDR)', val: has ? `${Math.round(s.lightLux)} lx` : '—', lvl: has ? 'ok' : 'idle' },
    { id: 'esp32', name: 'ESP32', sub: app.mode === 'demo' ? 'Simulé' : `Dernier contact ${ago(app.lastSeen)}`, val: app.online ? 'En ligne' : 'Hors ligne', lvl: app.online ? 'ok' : 'bad' },
  ];
}

function render() {
  const live = app.mode === 'live';
  $('#modeBadge').textContent = live ? (app.online ? '● LIVE' : '● HORS LIGNE') : '● SIMULATION';
  $('#modeBadge').className = 'badge ' + (live ? (app.online ? 'live' : 'off') : 'sim');
  $('#title').textContent = app.device?.name || 'Serre';
  $('#connDot').className = 'dot ' + (live ? (app.online ? 'on' : 'off') : 'sim');
  $('#connText').textContent = live ? (app.online ? 'ESP32 en ligne' : 'ESP32 hors ligne') : 'Mode démo (données simulées)';
  $('#connSub').textContent = app.error || (live ? `Mesure ${ago(app.lastMeasurementAt)} · ${app.latency} ms` : 'Modèle thermique + hydrique, régulation auto');
  $('#btnLogin').textContent = app.token ? 'Se déconnecter' : 'Se connecter';
  $('#btnDemo').textContent = live ? 'Mode démo' : (app.token ? 'Données réelles' : 'Mode démo actif');

  const env = envNow();
  scene.update(app.state, app.ctrl, { online: app.online, thresholds: app.th, sun: live ? Math.min(100, app.state.lightLux / 300) : env.sun });

  // KPI sur la vue 3D
  const s = app.state, has = app.hasMeasurements;
  const kpi = (label, val, lvl) => `<div class="kpi ${lvl === 'bad' ? 'bad' : lvl === 'warn' ? 'warn' : ''}"><span class="muted">${label}</span><b>${val}</b></div>`;
  $('#kpis').innerHTML = has ? [
    kpi('Température', `${fmt(s.temperature)} °C`, levelTemp(s.temperature)),
    kpi('Humidité air', `${fmt(s.airHumidity, 0)} %`),
    kpi('Humidité sol', `${fmt(s.soilMoisture, 0)} %`, levelSoil(s.soilMoisture)),
    kpi('Lumière', `${Math.round(s.lightLux)} lx`),
  ].join('') : kpi('Données', app.error ? 'en attente' : 'chargement…');

  // Étiquettes 3D
  scene.setTagState('serre', has ? levelTemp(s.temperature) : 'ok', has ? `${fmt(s.temperature)} °C` : '');
  ZONES.forEach((z) => scene.setTagState(z.id, has ? levelSoil(s.soilMoisture) : 'ok', has ? `${fmt(s.soilMoisture, 0)} %` : ''));
  scene.setTagState('pump', 'ok', app.ctrl.pumpOn ? 'ON' : 'OFF');
  scene.setTagState('fan', 'ok', app.ctrl.fanOn ? `${app.ctrl.fanSpeed} %` : 'OFF');
  scene.setTagState('roof', 'ok', `${app.ctrl.roof} %`);
  scene.setTagState('lamp', 'ok', app.ctrl.lampOn ? `${app.ctrl.lampPower} %` : 'OFF');
  scene.setTagState('esp32', app.online ? 'ok' : 'bad', app.online ? '' : 'hors ligne');
  scene.setTagState('dht', 'ok', has ? `${fmt(s.airHumidity, 0)} %` : '');
  scene.setTagState('ldr', 'ok', has ? `${Math.round(s.lightLux)} lx` : '');

  renderPanel();
  renderAlerts();
  if (app.view === 'data') renderCharts();
  if (app.view === 'sim' && !simTouched) initSimFromState();
}

function renderPanel() {
  const list = equipments();
  const box = $('#equipList');
  if (box.children.length !== list.length) {
    box.innerHTML = list.map((e) => `<div class="equip" data-id="${e.id}"><span class="d"></span><div><div class="n"></div><div class="s"></div></div><div class="v"></div></div>`).join('');
  }
  // Mise à jour sur place (pas de reconstruction : les clics restent fiables)
  list.forEach((e, i) => {
    const el = box.children[i];
    el.className = `equip ${e.lvl} ${e.id === app.selected ? 'sel' : ''}`;
    el.querySelector('.n').textContent = e.name;
    el.querySelector('.s').textContent = e.sub;
    el.querySelector('.v').textContent = e.val;
  });
  const html = detailHtml(app.selected);
  if (html === renderPanel.last) return;
  // Ne pas reconstruire le détail pendant qu'on manipule un curseur
  if (document.activeElement && $('#detail').contains(document.activeElement) && document.activeElement.type === 'range') return;
  renderPanel.last = html;
  $('#detail').innerHTML = html;
}

function spark(arr) {
  const v = arr.slice(-24).map((p) => p.v);
  if (v.length < 2) return '';
  const mn = Math.min(...v), mx = Math.max(...v), r = mx - mn || 1;
  const pts = v.map((y, i) => `${(i / (v.length - 1)) * 260},${38 - ((y - mn) / r) * 34}`).join(' ');
  return `<svg viewBox="0 0 260 40" width="100%" height="40"><polyline fill="none" stroke="#7be0a8" stroke-width="2" points="${pts}"/></svg>`;
}

function detailHtml(id) {
  const s = app.state, c = app.ctrl, th = app.th, has = app.hasMeasurements;
  const canCtl = app.mode === 'demo' || (app.device && app.device.isActive !== false);
  const pend = (k) => (app.pending[k] ? `<div class="muted small">⏳ Commande #${app.pending[k].id} en attente de l’ESP32</div>` : '');
  const zone = ZONES.find((z) => z.id === id);
  if (id === 'serre' || id === 'dht') return `
    <div class="muted small">${id === 'dht' ? 'Capteur DHT22 (GPIO 4)' : 'Climat intérieur'}</div>
    <div class="big">${has ? fmt(s.temperature) + ' °C' : '—'}</div>
    ${spark(app.history.temperature)}
    <table><tr><td>Humidité de l’air</td><td>${has ? fmt(s.airHumidity, 0) + ' %' : '—'}</td></tr>
    <tr><td>Seuils température</td><td>${th.minTemp} – ${th.maxTemp} °C</td></tr>
    <tr><td>État</td><td>${!has ? '—' : levelTemp(s.temperature) === 'ok' ? '✅ Dans la plage' : '⚠️ Hors plage'}</td></tr>
    <tr><td>Dernière mesure</td><td>${ago(app.lastMeasurementAt)}</td></tr></table>`;
  if (zone || id === 'soil') return `
    <div class="muted small">${zone ? `${zone.name} · ${zone.crop}` : 'Capteur d’humidité du sol (GPIO 35)'}</div>
    <div class="big">${has ? fmt(s.soilMoisture, 0) + ' %' : '—'}</div>
    ${spark(app.history.soil_moisture)}
    <table><tr><td>Seuils sol</td><td>${th.minSoil} – ${th.maxSoil} %</td></tr>
    <tr><td>Arrosage</td><td>${c.pumpOn ? '💧 en cours' : 'arrêté'}</td></tr>
    <tr><td>Source</td><td>capteur unique (planche B)</td></tr></table>
    <div class="row"><button class="primary" data-act="water" ${canCtl ? '' : 'disabled'}>💧 Arroser ${c.pumpMinutes} min</button></div>`;
  if (id === 'pump') return `
    <div class="muted small">Relais pompe (GPIO 26) · limite 30 min</div>
    <div class="big">${c.pumpOn ? 'En marche' : 'Arrêtée'}</div>${pend('pump')}
    <label class="small">Durée : <b id="pmV">${c.pumpMinutes}</b> min<input type="range" min="1" max="30" value="${c.pumpMinutes}" data-ctl="pumpMinutes"></label>
    <div class="row"><button class="primary" data-act="pump-on" ${canCtl ? '' : 'disabled'}>Démarrer</button><button class="ghost" data-act="pump-off" ${canCtl ? '' : 'disabled'}>Arrêter</button></div>`;
  if (id === 'fan') return `
    <div class="muted small">Relais ventilateur (GPIO 27)</div>
    <div class="big">${c.fanOn ? c.fanSpeed + ' %' : 'Arrêté'}</div>${pend('fan')}
    <label class="small">Vitesse : <b>${c.fanSpeed}</b> %<input type="range" min="10" max="100" step="10" value="${c.fanSpeed}" data-ctl="fan"></label>
    <div class="row"><button class="primary" data-act="fan-on" ${canCtl ? '' : 'disabled'}>Allumer</button><button class="ghost" data-act="fan-off" ${canCtl ? '' : 'disabled'}>Éteindre</button></div>`;
  if (id === 'roof') return `
    <div class="muted small">Moteur des ouvrants (GPIO 33)</div>
    <div class="big">${c.roof} %</div>${pend('roof')}
    <label class="small">Ouverture<input type="range" min="0" max="100" step="10" value="${c.roof}" data-ctl="roof"></label>
    <div class="muted small">Relâchez le curseur pour envoyer la commande.</div>`;
  if (id === 'lamp') return `
    <div class="muted small">Lampe de culture (GPIO 25)</div>
    <div class="big">${c.lampOn ? c.lampPower + ' %' : 'Éteinte'}</div>${pend('grow_lamp')}
    <label class="small">Intensité : <b>${c.lampPower}</b> %<input type="range" min="10" max="100" step="10" value="${c.lampPower}" data-ctl="lamp"></label>
    <div class="row"><button class="primary" data-act="lamp-on" ${canCtl ? '' : 'disabled'}>Allumer</button><button class="ghost" data-act="lamp-off" ${canCtl ? '' : 'disabled'}>Éteindre</button></div>`;
  if (id === 'ldr') return `
    <div class="muted small">Photorésistance (GPIO 34)</div>
    <div class="big">${has ? Math.round(s.lightLux) + ' lx' : '—'}</div>${spark(app.history.light)}`;
  if (id === 'esp32') return `
    <div class="muted small">Microcontrôleur de la serre</div>
    <div class="big">${app.online ? '🟢 En ligne' : '🔴 Hors ligne'}</div>
    <table><tr><td>Serre</td><td>${app.device?.name || '—'}</td></tr>
    <tr><td>Dernier contact</td><td>${app.mode === 'demo' ? 'simulé' : ago(app.lastSeen)}</td></tr>
    <tr><td>Latence API</td><td>${app.mode === 'demo' ? '—' : app.latency + ' ms'}</td></tr>
    <tr><td>Interrogation commandes</td><td>toutes les 10 s</td></tr></table>`;
  return '<span class="muted small">Cliquez sur un élément.</span>';
}

function renderAlerts() {
  const all = [...app.alerts, ...(app.cmdEvents || [])].sort((a, b) => b.time - a.time).slice(0, 30);
  const li = (e) => `<li class="${e.type}"><b>${e.title}</b><span>${e.sub} · ${e.time.toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' })}</span></li>`;
  $('#alertList').innerHTML = all.map(li).join('') || '<li><b>Aucune alerte</b><span>Tout est dans les seuils.</span></li>';
  $('#miniAlerts').innerHTML = all.slice(0, 5).map(li).join('') || '<li><b>Aucune alerte</b><span>Tout va bien 🌿</span></li>';
  const n = app.activeAlerts.size;
  $('#alertCount').textContent = n;
  $('#alertCount').classList.toggle('hidden', n === 0);
}

function renderDevices() {
  const sel = $('#deviceSelect');
  const html = app.devices.map((d) => `<option value="${d.id}" ${d.id === app.device?.id ? 'selected' : ''}>${d.name}</option>`).join('');
  if (sel.innerHTML !== html) sel.innerHTML = html;
}

// ---------------- Graphiques (canvas, sans bibliothèque)
function lineChart(canvas, series, { band, unit = '', xLabels } = {}) {
  const dpr = window.devicePixelRatio || 1;
  const w = canvas.clientWidth, h = canvas.clientHeight;
  canvas.width = w * dpr; canvas.height = h * dpr;
  const g = canvas.getContext('2d');
  g.scale(dpr, dpr);
  g.clearRect(0, 0, w, h);
  const all = series.flatMap((s) => s.data).concat(band ? band : []);
  if (!all.length) { g.fillStyle = '#a9bdb2'; g.fillText('Pas encore de données', 10, 20); return; }
  let mn = Math.min(...all), mx = Math.max(...all);
  const pad = (mx - mn) * 0.15 || 1; mn -= pad; mx += pad;
  const L = 38, R = 8, T = 8, B = 18;
  const X = (i, n) => L + (i / Math.max(1, n - 1)) * (w - L - R);
  const Y = (v) => T + (1 - (v - mn) / (mx - mn)) * (h - T - B);
  g.font = '10px system-ui'; g.fillStyle = '#a9bdb2'; g.strokeStyle = 'rgba(255,255,255,.08)';
  for (let k = 0; k <= 4; k++) {
    const v = mn + (k / 4) * (mx - mn), y = Y(v);
    g.beginPath(); g.moveTo(L, y); g.lineTo(w - R, y); g.stroke();
    g.fillText(v.toFixed(0) + unit, 2, y + 3);
  }
  if (band) {
    g.fillStyle = 'rgba(47,191,113,.10)';
    g.fillRect(L, Y(band[1]), w - L - R, Y(band[0]) - Y(band[1]));
  }
  if (xLabels) { g.fillStyle = '#a9bdb2'; xLabels.forEach(([i, n, t]) => g.fillText(t, X(i, n) - 10, h - 4)); }
  for (const s of series) {
    g.strokeStyle = s.color; g.lineWidth = 2; g.setLineDash(s.dash || []);
    g.beginPath();
    s.data.forEach((v, i) => (i ? g.lineTo(X(i, s.data.length), Y(v)) : g.moveTo(X(i, s.data.length), Y(v))));
    g.stroke(); g.setLineDash([]);
  }
}

function renderCharts() {
  const defs = [
    ['temperature', 'Température', '°C', '#ff8a5c', [app.th.minTemp, app.th.maxTemp], 1],
    ['air_humidity', 'Humidité de l’air', '%', '#4fb6ff', null, 0],
    ['soil_moisture', 'Humidité du sol', '%', '#c9a227', [app.th.minSoil, app.th.maxSoil], 0],
    ['light', 'Lumière', ' lx', '#ffd54f', null, 0],
  ];
  const box = $('#charts');
  if (!box.children.length) box.innerHTML = defs.map(([k, n]) => `<div class="card chart-card"><div class="head"><span>${n}</span><b id="cv_${k}"></b></div><canvas id="c_${k}"></canvas><div class="muted small" id="cs_${k}"></div></div>`).join('');
  for (const [k, , unit, color, band, d] of defs) {
    const h = app.history[k];
    $('#cv_' + k).textContent = h.length ? fmt(h[h.length - 1].v, d) + ' ' + unit.trim() : '—';
    $('#cs_' + k).textContent = h.length ? `${h.length} mesures · min ${fmt(Math.min(...h.map((p) => p.v)), d)} · max ${fmt(Math.max(...h.map((p) => p.v)), d)}` : 'Aucune mesure';
    lineChart($('#c_' + k), [{ data: h.map((p) => p.v), color }], { band, unit: k === 'light' ? '' : '' });
  }
}

// ======================================================================
// Simulation « et si… »
// ======================================================================
let simTouched = false;
const sim = { outTemp: 25, sun: 70, fan: 0, roof: 0, lamp: 0, pump: 0 };
const simInputs = { outTemp: '#sOut', sun: '#sSun', fan: '#sFan', roof: '#sRoof', lamp: '#sLamp', pump: '#sPump' };

function initSimFromState() {
  const env = envNow();
  Object.assign(sim, {
    outTemp: Math.round(env.outTemp), sun: Math.round(env.sun / 5) * 5,
    fan: app.ctrl.fanOn ? app.ctrl.fanSpeed : 0, roof: app.ctrl.roof, lamp: app.ctrl.lampOn ? app.ctrl.lampPower : 0, pump: 0,
  });
  syncSimInputs();
  runSim();
}
function syncSimInputs() { for (const [k, sel] of Object.entries(simInputs)) $(sel).value = sim[k]; }

function simCtrl(p) { return { fanOn: p.fan > 0, fanSpeed: p.fan, roof: p.roof, lampOn: p.lamp > 0, lampPower: p.lamp, pumpOn: false }; }
function simulate(p) {
  return forecast(app.state, simCtrl(p), { outTemp: p.outTemp, sun: p.sun, outHumidity: 50 }, { minutes: 120, every: 5, pumpMinutes: p.pump });
}
function evaluate(pts) {
  const th = app.th;
  const maxT = Math.max(...pts.map((p) => p.temperature)), minT = Math.min(...pts.map((p) => p.temperature));
  const minS = Math.min(...pts.map((p) => p.soilMoisture)), maxS = Math.max(...pts.map((p) => p.soilMoisture));
  const tHot = pts.find((p) => p.temperature > th.maxTemp)?.t;
  const tDry = pts.find((p) => p.soilMoisture < th.minSoil)?.t;
  const ok = maxT <= th.maxTemp && minT >= th.minTemp && minS >= th.minSoil && maxS <= th.maxSoil + 5;
  return { maxT, minT, minS, maxS, tHot, tDry, ok };
}

// Le jumeau cherche le réglage le plus sobre qui garde la serre dans les seuils
function recommend(p) {
  let best = null;
  for (const fan of [0, 40, 70, 100]) for (const roof of [0, 30, 60, 100]) for (const pump of [0, 5, 10, 15]) {
    const q = { ...p, fan, roof, pump };
    const e = evaluate(simulate(q));
    const cost = fan * 1.0 + roof * 0.3 + pump * 4 + (e.ok ? 0 : 10000 + Math.max(0, e.maxT - app.th.maxTemp) * 100 + Math.max(0, app.th.minSoil - e.minS) * 100);
    if (!best || cost < best.cost) best = { q, e, cost };
  }
  return best;
}

let lastRec = null;
function runSim() {
  $('#vOut').textContent = sim.outTemp + ' °C'; $('#vSun').textContent = sim.sun + ' %';
  $('#vFan').textContent = sim.fan ? sim.fan + ' %' : 'arrêt'; $('#vRoof').textContent = sim.roof + ' %';
  $('#vLamp').textContent = sim.lamp ? sim.lamp + ' %' : 'éteinte'; $('#vPump').textContent = sim.pump ? sim.pump + ' min' : 'non';
  const pts = simulate(sim);
  const e = evaluate(pts);
  const rec = recommend(sim);
  lastRec = rec;
  const recPts = simulate(rec.q);
  const n = pts.length;
  lineChart($('#simChart'), [
    { data: pts.map((p) => p.temperature), color: '#ff8a5c' },
    { data: recPts.map((p) => p.temperature), color: '#ff8a5c', dash: [5, 4] },
    { data: pts.map((p) => p.soilMoisture * 0.5), color: '#c9a227' },
    { data: recPts.map((p) => p.soilMoisture * 0.5), color: '#c9a227', dash: [5, 4] },
  ], { band: [app.th.minTemp, app.th.maxTemp], xLabels: [[0, n, 'maint.'], [6, n, '+30 min'], [12, n, '+1 h'], [18, n, '+1 h 30'], [n - 1, n, '+2 h']] });
  const th = app.th;
  const v = [];
  v.push(`<div class="muted small">Trait plein : votre scénario · pointillés : recommandation du jumeau · orange = température (°C) · jaune = humidité du sol (÷2) · bande verte = seuils de température</div>`);
  v.push(e.maxT > th.maxTemp
    ? `<div class="verdict bad">🌡️ La température dépasse ${th.maxTemp} °C dans <b>${e.tHot} min</b> (max prévu ${fmt(e.maxT)} °C).</div>`
    : e.minT < th.minTemp ? `<div class="verdict warn">❄️ La température descend à ${fmt(e.minT)} °C (seuil ${th.minTemp} °C).</div>`
      : `<div class="verdict good">🌡️ Température maîtrisée : entre ${fmt(e.minT)} et ${fmt(e.maxT)} °C.</div>`);
  v.push(e.minS < th.minSoil
    ? `<div class="verdict bad">💧 Le sol passe sous ${th.minSoil} % dans <b>${e.tDry ?? 0} min</b> (min ${fmt(e.minS, 0)} %).</div>`
    : `<div class="verdict good">💧 Sol OK : minimum ${fmt(e.minS, 0)} %.</div>`);
  const r = rec.q;
  v.push(`<div class="verdict ${rec.e.ok ? 'good' : 'warn'}">🤖 Recommandation : ventilateur ${r.fan ? r.fan + ' %' : 'arrêté'}, toit ${r.roof} %, arrosage ${r.pump ? r.pump + ' min' : 'non'} → max ${fmt(rec.e.maxT)} °C, sol min ${fmt(rec.e.minS, 0)} %${rec.e.ok ? '' : ' (impossible de tout garder dans les seuils)'}.
    <div class="row" style="margin-top:6px"><button class="ghost" id="btnUseRec">Utiliser cette recommandation</button></div></div>`);
  $('#simVerdict').innerHTML = v.join('');
  $('#btnUseRec').onclick = () => { Object.assign(sim, { fan: rec.q.fan, roof: rec.q.roof, pump: rec.q.pump }); simTouched = true; syncSimInputs(); runSim(); };
}

async function applySim() {
  const live = app.mode === 'live';
  if (live && !confirmApply()) return;
  await command('fan', sim.fan ? 'on' : 'off', { value: sim.fan || undefined });
  await command('roof', sim.roof ? 'on' : 'off', { value: sim.roof || undefined });
  await command('grow_lamp', sim.lamp ? 'on' : 'off', { value: sim.lamp || undefined });
  if (sim.pump) await command('pump', 'on', { durationSeconds: sim.pump * 60 });
  toast(live ? 'Réglages envoyés à la serre.' : 'Réglages appliqués à la serre simulée.');
}
function confirmApply() {
  return window.confirm(`Envoyer ces commandes à « ${app.device?.name} » ?\nVentilateur ${sim.fan} %, toit ${sim.roof} %, lampe ${sim.lamp} %, arrosage ${sim.pump} min`);
}

// ======================================================================
// Événements de l'interface
// ======================================================================
function toast(msg) {
  const t = $('#toast');
  t.textContent = msg; t.classList.add('show');
  clearTimeout(toast._t); toast._t = setTimeout(() => t.classList.remove('show'), 3500);
}

function setView(v) {
  app.view = v;
  document.querySelectorAll('.nav').forEach((b) => b.classList.toggle('active', b.dataset.view === v));
  document.querySelectorAll('.view').forEach((s) => s.classList.remove('active'));
  $('#view' + v[0].toUpperCase() + v.slice(1)).classList.add('active');
  if (v === 'data') { $('#charts').innerHTML = ''; renderCharts(); }
  if (v === 'sim') { if (!simTouched) initSimFromState(); else runSim(); }
}

function bindUi() {
  document.querySelectorAll('.nav').forEach((b) => b.addEventListener('click', () => setView(b.dataset.view)));
  $('#equipList').addEventListener('click', (e) => { const el = e.target.closest('.equip'); if (el) { select(el.dataset.id); setView('twin'); } });
  document.querySelectorAll('[data-cam]').forEach((b) => b.addEventListener('click', () => scene.setCamera(b.dataset.cam)));
  $('#btnDay').addEventListener('click', (e) => { app.forceDay = e.currentTarget.classList.toggle('on'); if (app.mode === 'demo') { app.state.lightLux = envNow().sun * 315; } render(); });
  $('#btnHeat').addEventListener('click', (e) => { const on = e.currentTarget.classList.toggle('on'); scene.setHeat(on); });
  $('#btnRotate').addEventListener('click', (e) => { const on = e.currentTarget.classList.toggle('on'); scene.setAutoRotate(on); });
  $('#btnFull').addEventListener('click', () => { const v = $('#viewport'); document.fullscreenElement ? document.exitFullscreen() : v.requestFullscreen?.(); });

  // Détail : boutons et curseurs
  $('#detail').addEventListener('click', (e) => {
    const a = e.target.closest('[data-act]')?.dataset.act;
    if (!a) return;
    const c = app.ctrl;
    if (a === 'water' || a === 'pump-on') command('pump', 'on', { durationSeconds: c.pumpMinutes * 60 });
    if (a === 'pump-off') command('pump', 'off');
    if (a === 'fan-on') command('fan', 'on', { value: c.fanSpeed });
    if (a === 'fan-off') command('fan', 'off');
    if (a === 'lamp-on') command('grow_lamp', 'on', { value: c.lampPower });
    if (a === 'lamp-off') command('grow_lamp', 'off');
  });
  $('#detail').addEventListener('input', (e) => {
    const k = e.target.dataset.ctl, v = +e.target.value;
    if (k === 'pumpMinutes') { app.ctrl.pumpMinutes = v; $('#pmV').textContent = v; }
    if (k === 'fan') { app.ctrl.fanSpeed = v; e.target.previousElementSibling.textContent = v; }
    if (k === 'lamp') { app.ctrl.lampPower = v; e.target.previousElementSibling.textContent = v; }
  });
  $('#detail').addEventListener('change', (e) => {
    const k = e.target.dataset.ctl, v = +e.target.value;
    if (k === 'roof') command('roof', v > 0 ? 'on' : 'off', { value: v || undefined });
    if (k === 'fan' && app.ctrl.fanOn) command('fan', 'on', { value: v });
    if (k === 'lamp' && app.ctrl.lampOn) command('grow_lamp', 'on', { value: v });
    e.target.blur();
    renderPanel();
  });

  // Simulation
  for (const [k, sel] of Object.entries(simInputs)) $(sel).addEventListener('input', (e) => { sim[k] = +e.target.value; simTouched = true; runSim(); });
  $('#btnPreset').addEventListener('click', () => { Object.assign(sim, { outTemp: 38, sun: 100, fan: 0, roof: 0, lamp: 0, pump: 0 }); simTouched = true; syncSimInputs(); runSim(); });
  $('#btnReset').addEventListener('click', () => { simTouched = false; initSimFromState(); });
  $('#btnApply').addEventListener('click', applySim);

  // Connexion / démo
  $('#btnLogin').addEventListener('click', () => {
    if (app.token) { logout(); toast('Déconnecté.'); return; }
    $('#lApi').value = app.api; $('#lErr').textContent = '';
    $('#loginDlg').showModal();
  });
  $('#loginForm').addEventListener('submit', async (e) => {
    if (e.submitter?.value !== 'ok') return;
    e.preventDefault();
    $('#lSubmit').disabled = true; $('#lErr').textContent = '';
    try {
      await login($('#lEmail').value.trim().toLowerCase(), $('#lPass').value, $('#lApi').value.trim());
      $('#loginDlg').close(); $('#lPass').value = '';
      setMode('live');
      toast('Connecté : données réelles de la serre.');
    } catch (err) { $('#lErr').textContent = err.message; }
    $('#lSubmit').disabled = false;
  });
  $('#btnDemo').addEventListener('click', () => {
    if (app.mode === 'live') setMode('demo');
    else if (app.token) setMode('live');
  });
  $('#deviceSelect').addEventListener('change', (e) => {
    if (app.mode !== 'live') return;
    sessionStorage.setItem('twin_device', e.target.value);
    app.device = app.devices.find((d) => d.id === +e.target.value);
    refreshLive();
  });
  setInterval(() => { $('#clock').textContent = new Date().toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' }); }, 1000);
}

// ======================================================================
loadThresholds();
initAuth();
bindUi();
setMode(app.token ? 'live' : 'demo');
select('serre');
window.__twin = app; // pratique pour déboguer dans la console
