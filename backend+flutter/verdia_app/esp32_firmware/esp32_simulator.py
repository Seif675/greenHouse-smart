"""Simulateur d'ESP32 pour tester toute la chaîne sans carte physique.

Il se comporte exactement comme station.ino :
  - envoie les 4 mesures (POST /api/measurements, en-tête X-Device-Token) ;
  - interroge les commandes en attente toutes les N secondes et les confirme (PATCH) ;
  - la pompe allumée fait monter l'humidité du sol, le ventilateur fait baisser la température.

Usage :
  python esp32_simulator.py --api https://<service>.onrender.com/api --device 1 --token <jeton>
  (le jeton est affiché dans l'application : Réglages > Mes serres > Ajouter une serre)

Options : --mesure 60 (s entre deux mesures, 60 par défaut comme EF1), --commandes 10.
Aucune dépendance : Python 3.8+ suffit.
"""
import argparse
import json
import random
import time
import urllib.error
import urllib.request


def appel(methode, url, token, corps=None):
    data = json.dumps(corps).encode() if corps is not None else None
    req = urllib.request.Request(url, data=data, method=methode, headers={
        "X-Device-Token": token,
        "Accept": "application/json",
        **({"Content-Type": "application/json"} if data else {}),
    })
    try:
        with urllib.request.urlopen(req, timeout=10) as r:
            texte = r.read().decode()
            return r.status, (json.loads(texte) if texte else None)
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()[:300]
    except Exception as e:  # réseau indisponible : on réessaiera
        return 0, str(e)


class Serre:
    def __init__(self):
        self.temperature = 24.0
        self.humidite_air = 60.0
        self.lumiere = 15000.0
        self.sol = 55.0
        self.pompe_fin = 0.0
        self.ventilateur = 0
        self.toit = 0
        self.lampe = 0

    def pompe_active(self):
        return time.time() < self.pompe_fin

    def evoluer(self, dt):
        h = time.localtime().tm_hour
        jour = 6 <= h <= 19
        cible_t = 27 if jour else 19
        self.temperature += (cible_t - self.temperature) * 0.02 * dt / 10
        self.temperature -= (self.ventilateur / 100) * 0.08 * dt / 10 + (self.toit / 100) * 0.05 * dt / 10
        self.temperature += random.uniform(-0.15, 0.15)
        self.sol += (1.2 if self.pompe_active() else -0.08) * dt / 10 + random.uniform(-0.1, 0.1)
        self.humidite_air += (0.3 if self.pompe_active() else -0.02) * dt / 10 + random.uniform(-0.3, 0.3)
        base_lux = 25000 if jour else 50
        self.lumiere = base_lux + self.lampe * 80 + random.uniform(-500, 500) * (1 if jour else 0.05)
        self.temperature = max(-10, min(60, self.temperature))
        self.sol = max(0, min(100, self.sol))
        self.humidite_air = max(0, min(100, self.humidite_air))
        self.lumiere = max(0, min(100000, self.lumiere))

    def executer(self, cmd):
        on = cmd.get("action") == "on"
        act = cmd.get("actuator")
        val = cmd.get("value")
        if act in ("pump", "valve"):
            if on and self.sol > 80:
                print("   arrosage refusé : sol déjà très humide (> 80 %)")
                return False
            duree = min(cmd.get("durationSeconds") or 600, 1800)
            self.pompe_fin = time.time() + duree if on else 0
        elif act == "fan":
            self.ventilateur = (val if val is not None else 100) if on else 0
        elif act in ("roof", "motor"):
            self.toit = (val if val is not None else 100) if on else 0
        elif act == "grow_lamp":
            self.lampe = (val if val is not None else 100) if on else 0
        elif act == "led":
            pass
        else:
            return False
        return True


def main():
    p = argparse.ArgumentParser(description="Simulateur ESP32 Smart Greenhouse")
    p.add_argument("--api", required=True, help="ex. https://xxx.onrender.com/api")
    p.add_argument("--device", type=int, required=True)
    p.add_argument("--token", required=True)
    p.add_argument("--mesure", type=float, default=60)
    p.add_argument("--commandes", type=float, default=10)
    a = p.parse_args()
    api = a.api.rstrip("/")
    if not api.endswith("/api"):
        api += "/api"

    serre = Serre()
    derniere_mesure = 0.0
    derniere_cmd = 0.0
    precedent = time.time()
    print(f"Simulateur ESP32 -> {api} (appareil #{a.device}). Ctrl+C pour arrêter.")
    while True:
        maintenant = time.time()
        serre.evoluer(maintenant - precedent)
        precedent = maintenant

        if maintenant - derniere_mesure >= a.mesure:
            derniere_mesure = maintenant
            corps = {"deviceId": a.device, "readings": [
                {"sensor": "temperature", "value": round(serre.temperature, 1)},
                {"sensor": "air_humidity", "value": round(serre.humidite_air, 1)},
                {"sensor": "light", "value": round(serre.lumiere)},
                {"sensor": "soil_moisture", "value": round(serre.sol, 1)},
            ]}
            code, rep = appel("POST", f"{api}/measurements", a.token, corps)
            etat = "pompe ON" if serre.pompe_active() else "pompe off"
            print(f"POST /measurements -> {code}  T={serre.temperature:.1f}°C sol={serre.sol:.1f}% ({etat})"
                  + ("" if code == 201 else f"  {rep}"))

        if maintenant - derniere_cmd >= a.commandes:
            derniere_cmd = maintenant
            code, rep = appel("GET", f"{api}/devices/{a.device}/commands?status=pending", a.token)
            if code == 200 and isinstance(rep, dict):
                for cmd in rep.get("items", []):
                    ok = serre.executer(cmd)
                    c2, _ = appel("PATCH", f"{api}/commands/{cmd['id']}", a.token,
                                  {"status": "executed" if ok else "failed"})
                    print(f"Commande #{cmd['id']} {cmd['actuator']} {cmd['action']} -> "
                          f"{'executed' if ok else 'failed'} (HTTP {c2})")
            elif code != 200:
                print(f"GET commandes -> {code} {rep}")
        time.sleep(1)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("\nArrêt du simulateur.")
