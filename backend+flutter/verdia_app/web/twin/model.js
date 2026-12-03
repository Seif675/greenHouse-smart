// Modèle physique simplifié de la serre (jumeau numérique).
// Utilisé (1) pour le mode démo, (2) pour la simulation « et si… » sur 2 h.
// Bilan thermique : échanges avec l'extérieur + gain solaire + ventilation + lampe.
// Bilan hydrique du sol : évaporation (dépend de T et du soleil) + arrosage.

export const DEFAULT_THRESHOLDS = { minTemp: 18, maxTemp: 28, minSoil: 40, maxSoil: 75 };

const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

/** Un pas de simulation de `dtMin` minutes. state et ctrl ne sont pas modifiés. */
export function step(state, ctrl, env, dtMin) {
  const { temperature: T, airHumidity: H, soilMoisture: S } = state;
  const fan = (ctrl.fanOn ? ctrl.fanSpeed : 0) / 100;      // 0..1
  const roof = ctrl.roof / 100;                             // 0..1
  const lamp = (ctrl.lampOn ? ctrl.lampPower : 0) / 100;    // 0..1
  const pump = ctrl.pumpOn ? 1 : 0;
  const sun = env.sun / 100;                                // 0..1

  // --- Température (°C / min)
  const kEnv = 0.012;                      // pertes à travers la paroi
  const kSun = 0.22 * (1 - 0.35 * roof);   // effet de serre, réduit si le toit est ouvert
  const kVent = 0.05 * fan + 0.035 * roof; // renouvellement d'air
  const kLamp = 0.03;
  const dT = kEnv * (env.outTemp - T) + kSun * sun - kVent * (T - env.outTemp) + kLamp * lamp;

  // --- Humidité du sol (% / min)
  const evap = 0.035 * (1 + 0.06 * Math.max(0, T - 18)) * (0.4 + 0.6 * sun);
  const dS = -evap + pump * 1.6;

  // --- Humidité de l'air (% / min)
  const target = clamp(env.outHumidity + 25 * (S / 100) - 1.2 * Math.max(0, T - 22), 15, 98);
  const dH = 0.04 * (target - H) - (0.25 * fan + 0.15 * roof) * Math.max(0, H - env.outHumidity) * 0.1 + pump * 0.35;

  // --- Lumière (lux) : soleil filtré par la couverture + lampe
  const light = Math.round(sun * 42000 * 0.75 + lamp * 9000);

  return {
    temperature: T + dT * dtMin,
    airHumidity: clamp(H + dH * dtMin, 5, 100),
    soilMoisture: clamp(S + dS * dtMin, 0, 100),
    lightLux: light,
  };
}

/** Prévision : renvoie un point toutes les `every` minutes sur `minutes`. */
export function forecast(state, ctrl, env, { minutes = 120, every = 5, pumpMinutes = 0 } = {}) {
  let s = { ...state };
  const pts = [{ t: 0, ...s }];
  for (let m = 1; m <= minutes; m++) {
    const c = { ...ctrl, pumpOn: m <= pumpMinutes };
    s = step(s, c, env, 1);
    if (m % every === 0) pts.push({ t: m, ...s });
  }
  return pts;
}

/** Environnement extérieur du mode démo, en fonction de l'heure de la journée. */
export function demoEnvironment(date = new Date()) {
  const h = date.getHours() + date.getMinutes() / 60;
  const day = Math.max(0, Math.sin(((h - 6) / 14) * Math.PI)); // lever 6 h, coucher 20 h
  return {
    outTemp: 14 + 12 * day,
    outHumidity: 55 - 15 * day,
    sun: Math.round(100 * day),
  };
}

/** Régulation automatique (mêmes règles que l'application Flutter). */
export function autoRules(state, ctrl, th) {
  const c = { ...ctrl };
  if (state.soilMoisture < th.minSoil) c.pumpOn = true;
  if (state.soilMoisture >= th.maxSoil) c.pumpOn = false;
  if (state.temperature > th.maxTemp) { c.fanOn = true; c.fanSpeed = Math.max(c.fanSpeed, 70); c.roof = Math.max(c.roof, 50); }
  if (state.temperature < th.minTemp + 1) { c.fanOn = false; c.roof = 0; }
  return c;
}
