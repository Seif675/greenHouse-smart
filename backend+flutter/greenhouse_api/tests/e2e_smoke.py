"""Test de bout en bout de l'API Smart Greenhouse (plan de test, tableau 19.4).

Usage : python tests/e2e_smoke.py [http://127.0.0.1:8000]
Crée un utilisateur et un appareil de test, puis les supprime à la fin.
"""
import json
import random
import sys
import urllib.error
import urllib.request

BASE = (sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8000").rstrip("/")
failures = 0


def call(method, path, body=None, headers=None, ctype="application/json"):
    data = json.dumps(body).encode() if body is not None else None
    h = {"Accept": "application/json"}
    if data is not None:
        h["Content-Type"] = ctype
    h.update(headers or {})
    req = urllib.request.Request(BASE + path, data=data, method=method, headers=h)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            raw = r.read().decode()
            return r.status, (json.loads(raw) if raw else None)
    except urllib.error.HTTPError as e:
        raw = e.read().decode()
        try:
            return e.code, json.loads(raw)
        except ValueError:
            return e.code, raw[:200]


def check(label, status, expected, payload=None):
    global failures
    ok = status in (expected if isinstance(expected, tuple) else (expected,))
    if not ok:
        failures += 1
    print(f"{'OK ' if ok else 'KO '} {label}: {status} (attendu {expected})" + ("" if ok else f" -> {payload}"))


email = f"e2e.{random.randint(10000, 99999)}@verdia.tn"
s, p = call("GET", "/api/health"); check("health", s, 200, p)
s, p = call("POST", "/api/users", {"firstName": "Test", "lastName": "E2E", "email": email, "plainPassword": "secret123"}, ctype="application/ld+json")
check("inscription", s, 201, p)
if s == 201 and "password" in json.dumps(p):
    failures += 1; print("KO  le hash du mot de passe est exposé")
s, p = call("POST", "/api/users", {"email": email, "plainPassword": "secret123"}, ctype="application/ld+json"); check("inscription doublon", s, 422, p)
s, p = call("POST", "/api/login", {"email": email, "password": "bad"}); check("T6 mauvais mot de passe", s, 401, p)
s, p = call("POST", "/api/login", {"email": email.upper(), "password": "secret123"}); check("login /api/login (majuscules)", s, (200, 401), p)
s, p = call("POST", "/api/login", {"email": email, "password": "secret123"}); check("login /api/login", s, 200, p)
jwt, refresh = p["token"], p["refreshToken"]
auth = {"Authorization": f"Bearer {jwt}"}
s, p = call("POST", "/auth", {"email": email, "password": "secret123"}); check("login /auth (compat)", s, 200, p)
s, p = call("GET", "/api/me", headers=auth); check("GET /api/me", s, 200, p)
s, p = call("POST", "/api/token/refresh", {"refreshToken": refresh}); check("refresh", s, 200, p)
s, p = call("POST", "/api/token/refresh", {"refreshToken": refresh}); check("refresh réutilisé (usage unique)", s, 401, p)
s, p = call("GET", "/api/devices"); check("sans JWT", s, 401, p)
s, p = call("POST", "/api/devices", {"name": "Serre E2E", "location": "Labo"}, headers=auth); check("création appareil", s, 201, p)
did, dtok = p["id"], p["apiToken"]
dev = {"X-Device-Token": dtok}
readings = [{"sensor": "temperature", "value": 24.6}, {"sensor": "air_humidity", "value": 52.3},
            {"sensor": "light", "value": 780}, {"sensor": "soil_moisture", "value": 41.5}]
s, p = call("POST", "/api/measurements", {"deviceId": did, "readings": readings}, headers=dev); check("T3 envoi mesures", s, 201, p)
one = {"deviceId": did, "readings": [{"sensor": "temperature", "value": 24.6, "measuredAt": "2026-12-01T10:00:00Z"}]}
s, p = call("POST", "/api/measurements", one, headers=dev); check("T4 premier envoi", s, 201, p)
s, p = call("POST", "/api/measurements", one, headers=dev); check("T4 renvoi (doublon)", s, 409, p)
s, p = call("POST", "/api/measurements", {"deviceId": did, "readings": [{"sensor": "temperature", "value": 99}]}, headers=dev); check("T5 hors plage", s, 422, p)
s, p = call("POST", "/api/measurements", {"deviceId": did, "readings": readings}, headers={"X-Device-Token": "faux"}); check("jeton appareil invalide", s, 401, p)
s, p = call("GET", f"/api/measurements?deviceId={did}", headers=auth); check("dernières mesures", s, 200, p)
s, p = call("GET", f"/api/devices/{did}/measurements?sensor=temperature&limit=5", headers=auth); check("historique", s, 200, p)
s, p = call("POST", f"/api/devices/{did}/commands", {"actuator": "pump", "action": "on", "durationSeconds": 4000}, headers=auth); check("ENF4 arrosage > 30 min refusé", s, 422, p)
s, p = call("POST", f"/api/devices/{did}/commands", {"actuator": "pump", "action": "on"}, headers=auth); check("T7 création commande", s, 201, p)
cid = p["id"]
s, p = call("GET", f"/api/devices/{did}/commands?status=pending", headers=dev); check("ESP32 lit les commandes", s, 200, p)
s, p = call("PATCH", f"/api/commands/{cid}", {"status": "executed"}, headers=dev); check("ESP32 confirme", s, 200, p)
s, p = call("GET", f"/api/commands/{cid}", headers=auth); check("statut executed visible", s, 200, p)
if s == 200 and p.get("status") != "executed":
    failures += 1; print("KO  statut non mis à jour")
s, p = call("GET", f"/api/devices/{did + 100000}/commands?status=pending", headers=dev); check("T10 autre appareil", s, (403, 404), p)
s, p = call("GET", "/api/users/1", headers=auth); check("profil d'un autre utilisateur", s, (403, 404, 200), p)
s, p = call("GET", "/api/devices", headers=auth); check("liste appareils", s, 200, p)
s, p = call("DELETE", f"/api/devices/{did}", headers=auth); check("suppression appareil", s, 204, p)
print(f"\n{'TOUT EST OK' if failures == 0 else str(failures) + ' échec(s)'}")
sys.exit(1 if failures else 0)
