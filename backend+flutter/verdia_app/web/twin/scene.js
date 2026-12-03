// Scène 3D procédurale de la serre (Three.js). Aucun fichier 3D externe :
// tout est construit en code, ce qui permet d'animer chaque équipement selon les données.
import * as THREE from 'three';
import { OrbitControls } from './vendor/OrbitControls.js';
import { CSS2DRenderer, CSS2DObject } from './vendor/CSS2DRenderer.js';

// Dimensions de la serre (mètres)
const L = 16, W = 8, WALL = 2.6, RIDGE = 4.2;
const BEDS = [
  { id: 'bedA', z: -2.6, name: 'Planche A', crop: 'Tomates', color: 0x2f8f3a, fruit: 0xe5432d },
  { id: 'bedB', z: 0, name: 'Planche B', crop: 'Poivrons', color: 0x3c9a3f, fruit: 0xf3b21b },
  { id: 'bedC', z: 2.6, name: 'Planche C', crop: 'Laitues', color: 0x63b84a, fruit: null },
];
export const ZONES = BEDS;

const lerp = (a, b, t) => a + (b - a) * t;
const clamp01 = (v) => Math.max(0, Math.min(1, v));

export function createScene(container, { onSelect }) {
  const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  container.appendChild(renderer.domElement);

  const labelRenderer = new CSS2DRenderer();
  labelRenderer.domElement.style.position = 'absolute';
  labelRenderer.domElement.style.inset = '0';
  labelRenderer.domElement.style.pointerEvents = 'none';
  container.appendChild(labelRenderer.domElement);

  const scene = new THREE.Scene();
  scene.fog = new THREE.Fog(0xdfe9e4, 40, 90);

  const camera = new THREE.PerspectiveCamera(42, 1, 0.1, 300);
  camera.position.set(17, 13, 19);
  const controls = new OrbitControls(camera, renderer.domElement);
  controls.target.set(0, 1.2, 0);
  controls.enableDamping = true;
  controls.maxPolarAngle = Math.PI * 0.48;
  controls.minDistance = 6;
  controls.maxDistance = 60;

  // ---------------- Lumières
  const hemi = new THREE.HemisphereLight(0xeaf6ff, 0x5a6b4a, 0.9);
  scene.add(hemi);
  const sun = new THREE.DirectionalLight(0xfff3dd, 2.2);
  sun.castShadow = true;
  sun.shadow.mapSize.set(2048, 2048);
  Object.assign(sun.shadow.camera, { left: -16, right: 16, top: 16, bottom: -16, near: 1, far: 80 });
  scene.add(sun, sun.target);

  // ---------------- Matériaux
  const M = {
    ground: new THREE.MeshStandardMaterial({ color: 0xd8c9a3, roughness: 1 }),
    grass: new THREE.MeshStandardMaterial({ color: 0x8fae6a, roughness: 1 }),
    slab: new THREE.MeshStandardMaterial({ color: 0xc9ccc6, roughness: 0.9 }),
    metal: new THREE.MeshStandardMaterial({ color: 0xe6ebee, metalness: 0.6, roughness: 0.35 }),
    dark: new THREE.MeshStandardMaterial({ color: 0x2b3236, metalness: 0.4, roughness: 0.5 }),
    glass: new THREE.MeshPhysicalMaterial({ color: 0xdff4ff, transparent: true, opacity: 0.16, roughness: 0.05,
      metalness: 0, side: THREE.DoubleSide, depthWrite: false }),
    wood: new THREE.MeshStandardMaterial({ color: 0x8a5a35, roughness: 0.9 }),
    pipe: new THREE.MeshStandardMaterial({ color: 0x1e88e5, roughness: 0.4 }),
    tank: new THREE.MeshStandardMaterial({ color: 0x2a7fba, roughness: 0.5, metalness: 0.1 }),
    white: new THREE.MeshStandardMaterial({ color: 0xf4f6f5, roughness: 0.6 }),
    box: new THREE.MeshStandardMaterial({ color: 0x24a35a, roughness: 0.6 }),
  };

  const root = new THREE.Group();
  scene.add(root);
  const selectable = [];   // objets cliquables
  const groups = {};       // id -> Object3D (pour la surbrillance)
  const tags = {};         // id -> élément DOM de l'étiquette

  function mesh(geo, mat, x = 0, y = 0, z = 0, parent = root) {
    const m = new THREE.Mesh(geo, mat);
    m.position.set(x, y, z);
    m.castShadow = true;
    m.receiveShadow = true;
    parent.add(m);
    return m;
  }
  function register(id, obj) {
    groups[id] = obj;
    obj.traverse((o) => { if (o.isMesh) { o.userData.id = id; selectable.push(o); } });
  }
  function tag(id, text, pos, cls = '') {
    const el = document.createElement('div');
    el.className = 'tag ' + cls;
    el.innerHTML = `<span class="d"></span><span class="t">${text}</span>`;
    el.addEventListener('pointerdown', (e) => { e.stopPropagation(); onSelect(id); });
    const o = new CSS2DObject(el);
    o.position.copy(pos);
    root.add(o);
    tags[id] = el;
    return el;
  }

  // ---------------- Terrain
  const ground = mesh(new THREE.CircleGeometry(70, 64), M.ground);
  ground.rotation.x = -Math.PI / 2;
  ground.castShadow = false;
  for (let i = 0; i < 40; i++) {           // touffes d'herbe / arbustes autour
    const a = Math.random() * Math.PI * 2, r = 14 + Math.random() * 22;
    const s = 0.4 + Math.random() * 0.9;
    const b = mesh(new THREE.IcosahedronGeometry(s, 0), M.grass, Math.cos(a) * r, s * 0.6, Math.sin(a) * r);
    b.scale.y = 0.7;
  }
  // Allée d'accès
  const path = mesh(new THREE.PlaneGeometry(10, 2.2), M.slab, -L / 2 - 5, 0.01, 0);
  path.rotation.x = -Math.PI / 2;

  // ---------------- Dalle + structure
  mesh(new THREE.BoxGeometry(L + 0.6, 0.2, W + 0.6), M.slab, 0, 0.1, 0);
  const serre = new THREE.Group();
  root.add(serre);
  const post = new THREE.BoxGeometry(0.1, WALL, 0.1);
  const roofLen = Math.hypot(W / 2, RIDGE - WALL);
  const roofAngle = Math.atan2(RIDGE - WALL, W / 2);
  for (let x = -L / 2; x <= L / 2 + 0.01; x += 2) {
    for (const s of [-1, 1]) {
      mesh(post, M.metal, x, 0.2 + WALL / 2, s * W / 2, serre);
      const raf = mesh(new THREE.BoxGeometry(0.08, 0.08, roofLen), M.metal, x, 0.2 + (WALL + RIDGE) / 2, s * W / 4, serre);
      raf.rotation.x = s * roofAngle;
    }
  }
  for (const s of [-1, 1]) {   // lisses hautes et basses
    mesh(new THREE.BoxGeometry(L, 0.08, 0.08), M.metal, 0, 0.2 + WALL, s * W / 2, serre);
    mesh(new THREE.BoxGeometry(L, 0.3, 0.12), M.metal, 0, 0.35, s * W / 2, serre);
  }
  mesh(new THREE.BoxGeometry(L, 0.1, 0.1), M.metal, 0, 0.2 + RIDGE, 0, serre); // faîtage

  // Vitrages : murs longs, pignons, toit
  const glassGroup = new THREE.Group();
  serre.add(glassGroup);
  for (const s of [-1, 1]) {
    const wall = mesh(new THREE.PlaneGeometry(L, WALL), M.glass, 0, 0.2 + WALL / 2, s * W / 2, glassGroup);
    wall.castShadow = false;
  }
  const gable = new THREE.Shape();
  gable.moveTo(-W / 2, 0); gable.lineTo(W / 2, 0); gable.lineTo(W / 2, WALL); gable.lineTo(0, RIDGE); gable.lineTo(-W / 2, WALL); gable.closePath();
  for (const s of [-1, 1]) {
    const g = mesh(new THREE.ShapeGeometry(gable), M.glass, s * L / 2, 0.2, 0, glassGroup);
    g.rotation.y = Math.PI / 2;
    g.castShadow = false;
    // Montants du pignon
    for (const z of [-W / 4, W / 4]) mesh(new THREE.BoxGeometry(0.08, WALL + 0.6, 0.08), M.metal, s * L / 2, 0.2 + (WALL + 0.6) / 2, z, serre);
  }
  // Toit côté sud fixe (z>0), côté nord : 4 ouvrants motorisés
  const roofS = mesh(new THREE.PlaneGeometry(L, roofLen), M.glass, 0, 0.2 + (WALL + RIDGE) / 2, W / 4, glassGroup);
  roofS.rotation.x = -Math.PI / 2 + roofAngle;
  roofS.castShadow = false;
  const vents = [];
  const ventGroup = new THREE.Group();
  serre.add(ventGroup);
  const ventW = L / 4 - 0.15;
  for (let i = 0; i < 4; i++) {
    const hinge = new THREE.Group();
    hinge.position.set(-L / 2 + L / 8 + i * L / 4, 0.2 + RIDGE, 0);
    ventGroup.add(hinge);
    const pane = new THREE.Group();
    pane.rotation.x = Math.PI / 2 - roofAngle; // incliné comme le versant nord
    hinge.add(pane);
    const glass = mesh(new THREE.PlaneGeometry(ventW, roofLen), M.glass, 0, -roofLen / 2, 0, pane);
    glass.castShadow = false;
    mesh(new THREE.BoxGeometry(ventW, 0.06, 0.06), M.metal, 0, -roofLen, 0, pane);
    for (const sx of [-1, 1]) mesh(new THREE.BoxGeometry(0.06, roofLen, 0.06), M.metal, sx * ventW / 2, -roofLen / 2, 0, pane);
    vents.push(hinge);
  }
  // Vérin du toit (repère cliquable)
  const roofMotor = mesh(new THREE.BoxGeometry(0.5, 0.25, 0.25), M.dark, -L / 2 + 0.6, 0.2 + RIDGE - 0.25, -0.3, serre);
  register('roof', ventGroup);
  register('roof', roofMotor);
  tag('roof', 'Ouvrants du toit', new THREE.Vector3(0, RIDGE + 1.1, -W / 4));

  // Porte (pignon ouest)
  mesh(new THREE.BoxGeometry(0.06, 2.1, 1.4), M.dark, -L / 2 - 0.02, 0.2 + 1.05, 0, serre).material = M.dark;

  register('serre', glassGroup);
  tag('serre', 'Serre · climat', new THREE.Vector3(L / 2 - 1, RIDGE + 0.8, W / 2));

  // ---------------- Planches de culture + plantes
  const bedMeshes = {};
  const plantSets = {};
  const leafGeo = new THREE.IcosahedronGeometry(0.28, 1);
  const stemGeo = new THREE.CylinderGeometry(0.03, 0.04, 0.6, 5);
  const fruitGeo = new THREE.SphereGeometry(0.07, 8, 6);
  BEDS.forEach((b) => {
    const g = new THREE.Group();
    root.add(g);
    mesh(new THREE.BoxGeometry(L - 3, 0.4, 1.3), M.wood, 0, 0.4, b.z, g);
    const soilMat = new THREE.MeshStandardMaterial({ color: 0x5b3b22, roughness: 1 });
    const soil = mesh(new THREE.BoxGeometry(L - 3.2, 0.05, 1.15), soilMat, 0, 0.62, b.z, g);
    bedMeshes[b.id] = soil;
    // Plantes en instances (rapide)
    const n = 22;
    const leafMat = new THREE.MeshStandardMaterial({ color: b.color, roughness: 0.8 });
    const leaves = new THREE.InstancedMesh(leafGeo, leafMat, n * 2);
    const stems = new THREE.InstancedMesh(stemGeo, new THREE.MeshStandardMaterial({ color: 0x3f6b2a }), n * 2);
    const fruits = b.fruit ? new THREE.InstancedMesh(fruitGeo, new THREE.MeshStandardMaterial({ color: b.fruit, roughness: 0.4 }), n * 4) : null;
    const tmp = new THREE.Object3D();
    let k = 0, f = 0;
    for (let i = 0; i < n; i++) {
      for (const dz of [-0.3, 0.3]) {
        const x = -L / 2 + 2 + i * ((L - 4.2) / (n - 1)) + (Math.random() - 0.5) * 0.1;
        const z = b.z + dz;
        const h = b.crop === 'Laitues' ? 0.15 : 0.35 + Math.random() * 0.15;
        tmp.position.set(x, 0.65 + h / 2, z); tmp.scale.set(1, h / 0.6, 1); tmp.rotation.set(0, 0, 0); tmp.updateMatrix();
        stems.setMatrixAt(k, tmp.matrix);
        const s = b.crop === 'Laitues' ? 0.75 : 0.9 + Math.random() * 0.4;
        tmp.position.set(x, 0.65 + h + 0.12, z); tmp.scale.set(s, b.crop === 'Laitues' ? s * 0.55 : s, s);
        tmp.rotation.set(Math.random(), Math.random() * 3, 0); tmp.updateMatrix();
        leaves.setMatrixAt(k, tmp.matrix);
        if (fruits) for (let j = 0; j < 2; j++) {
          tmp.position.set(x + (Math.random() - 0.5) * 0.4, 0.65 + h + (Math.random() - 0.3) * 0.25, z + (Math.random() - 0.5) * 0.4);
          tmp.scale.set(1, 1, 1); tmp.updateMatrix();
          fruits.setMatrixAt(f++, tmp.matrix);
        }
        k++;
      }
    }
    for (const im of [leaves, stems, fruits]) if (im) { im.castShadow = true; im.receiveShadow = true; g.add(im); }
    plantSets[b.id] = { leaves, leafMat, base: new THREE.Color(b.color), group: g };
    // Goutte-à-goutte
    mesh(new THREE.CylinderGeometry(0.03, 0.03, L - 3.2, 8), M.pipe, 0, 0.68, b.z, g).rotation.z = Math.PI / 2;
    register(b.id, g);
    tag(b.id, `${b.name} · ${b.crop}`, new THREE.Vector3(-L / 2 + 3.2, 1.6, b.z), 'zone');
  });

  // ---------------- Réservoir + pompe + collecteur
  const pumpG = new THREE.Group();
  root.add(pumpG);
  mesh(new THREE.CylinderGeometry(0.7, 0.7, 1.8, 24), M.tank, -L / 2 + 0.9, 1.1, -W / 2 + 1, pumpG);
  const waterTop = mesh(new THREE.CylinderGeometry(0.69, 0.69, 0.02, 24),
    new THREE.MeshStandardMaterial({ color: 0x7cc7ff, transparent: true, opacity: 0.9 }), -L / 2 + 0.9, 1.9, -W / 2 + 1, pumpG);
  const pumpBody = mesh(new THREE.CylinderGeometry(0.22, 0.22, 0.5, 16), M.dark, -L / 2 + 1.9, 0.45, -W / 2 + 1, pumpG);
  pumpBody.rotation.z = Math.PI / 2;
  mesh(new THREE.CylinderGeometry(0.05, 0.05, W - 2, 8), M.pipe, -L / 2 + 1.4, 0.68, 0, pumpG).rotation.x = Math.PI / 2;
  mesh(new THREE.CylinderGeometry(0.05, 0.05, 0.6, 8), M.pipe, -L / 2 + 1.6, 0.68, -W / 2 + 1, pumpG).rotation.z = Math.PI / 2;
  register('pump', pumpG);
  tag('pump', 'Pompe d’arrosage', new THREE.Vector3(-L / 2 + 1.4, 2.4, -W / 2 + 1));

  // Gouttes d'eau (particules) quand la pompe tourne
  const dropCount = 600;
  const dropGeo = new THREE.BufferGeometry();
  const dropPos = new Float32Array(dropCount * 3);
  const dropSeed = new Float32Array(dropCount);
  for (let i = 0; i < dropCount; i++) {
    const b = BEDS[i % 3];
    dropPos[i * 3] = -L / 2 + 1.8 + Math.random() * (L - 3.6);
    dropPos[i * 3 + 1] = 0.68;
    dropPos[i * 3 + 2] = b.z + (Math.random() - 0.5) * 0.9;
    dropSeed[i] = Math.random();
  }
  dropGeo.setAttribute('position', new THREE.BufferAttribute(dropPos, 3));
  const drops = new THREE.Points(dropGeo, new THREE.PointsMaterial({ color: 0x5fc4ff, size: 0.13, transparent: true, opacity: 0.9 }));
  drops.visible = false;
  root.add(drops);

  // ---------------- Ventilateur (pignon est)
  const fanG = new THREE.Group();
  fanG.position.set(L / 2 - 0.15, 1.7, -W / 4);
  root.add(fanG);
  const housing = mesh(new THREE.CylinderGeometry(0.75, 0.75, 0.3, 32, 1, true), M.dark, 0, 0, 0, fanG);
  housing.rotation.z = Math.PI / 2;
  housing.material = M.dark.clone(); housing.material.side = THREE.DoubleSide;
  const blades = new THREE.Group();
  fanG.add(blades);
  mesh(new THREE.SphereGeometry(0.12, 12, 8), M.metal, 0, 0, 0, blades);
  for (let i = 0; i < 5; i++) {
    const bl = mesh(new THREE.BoxGeometry(0.03, 0.62, 0.2), M.metal, 0, 0, 0, blades);
    bl.geometry.translate(0, 0.33, 0);
    bl.rotation.x = (i / 5) * Math.PI * 2;
    bl.rotation.y = 0.35;
  }
  register('fan', fanG);
  tag('fan', 'Ventilateur', new THREE.Vector3(L / 2, 2.8, -W / 4));

  // ---------------- Lampes de culture
  const lampG = new THREE.Group();
  root.add(lampG);
  const lampMat = new THREE.MeshStandardMaterial({ color: 0x333333, emissive: 0xff4fd8, emissiveIntensity: 0 });
  const lampLights = [];
  BEDS.forEach((b) => {
    mesh(new THREE.BoxGeometry(L - 4, 0.08, 0.25), lampMat, 0, 2.45, b.z, lampG);
    for (const x of [-L / 2 + 2.5, L / 2 - 2.5]) mesh(new THREE.CylinderGeometry(0.01, 0.01, 0.4), M.dark, x, 2.68, b.z, lampG);
    const pl = new THREE.PointLight(0xff5fe0, 0, 7, 1.6);
    pl.position.set(0, 2.2, b.z);
    lampG.add(pl);
    lampLights.push(pl);
  });
  register('lamp', lampG);
  tag('lamp', 'Lampes de culture', new THREE.Vector3(2, 3.0, BEDS[2].z));

  // ---------------- Capteurs + ESP32
  const dhtG = new THREE.Group();
  root.add(dhtG);
  mesh(new THREE.CylinderGeometry(0.03, 0.03, 1.8), M.metal, 0.5, 1.1, -1.3, dhtG);
  mesh(new THREE.BoxGeometry(0.18, 0.24, 0.12), M.white, 0.5, 2.05, -1.3, dhtG);
  register('dht', dhtG);
  tag('dht', 'DHT22 · air', new THREE.Vector3(0.5, 2.5, -1.3));

  const soilG = new THREE.Group();
  root.add(soilG);
  mesh(new THREE.BoxGeometry(0.06, 0.5, 0.03), M.dark, 3, 0.75, 0.45, soilG);
  mesh(new THREE.BoxGeometry(0.16, 0.1, 0.08), M.box, 3, 1.0, 0.45, soilG);
  register('soil', soilG);
  tag('soil', 'Capteur de sol', new THREE.Vector3(3, 1.45, 0.45));

  const ldrG = new THREE.Group();
  root.add(ldrG);
  mesh(new THREE.SphereGeometry(0.1, 12, 8, 0, Math.PI * 2, 0, Math.PI / 2), M.white, 4, 0.2 + RIDGE + 0.05, 0, ldrG);
  register('ldr', ldrG);
  tag('ldr', 'LDR · lumière', new THREE.Vector3(4, RIDGE + 0.8, 0));

  const espG = new THREE.Group();
  root.add(espG);
  mesh(new THREE.BoxGeometry(0.15, 0.5, 0.4), M.box, -L / 2 + 0.12, 1.5, 1.6, espG);
  const ledMat = new THREE.MeshStandardMaterial({ color: 0x111111, emissive: 0x33ff88, emissiveIntensity: 0 });
  mesh(new THREE.SphereGeometry(0.03, 8, 6), ledMat, -L / 2 + 0.21, 1.65, 1.6, espG);
  register('esp32', espG);
  tag('esp32', 'ESP32', new THREE.Vector3(-L / 2, 2.05, 1.6));

  // ---------------- Carte thermique (volume d'air coloré)
  const heatMat = new THREE.MeshBasicMaterial({ color: 0x00ff00, transparent: true, opacity: 0.4, depthWrite: false, depthTest: false });
  const heat = mesh(new THREE.BoxGeometry(L - 0.2, WALL - 0.1, W - 0.2), heatMat, 0, 0.2 + WALL / 2, 0);
  heat.castShadow = false; heat.receiveShadow = false;
  heat.visible = false;
  heat.renderOrder = 10;
  heat.raycast = () => {};

  // ---------------- Surbrillance de la sélection
  const selBox = new THREE.BoxHelper(undefined, 0x2fbf71);
  selBox.visible = false;
  scene.add(selBox);
  let selected = null;
  function select(id) {
    selected = id;
    Object.entries(tags).forEach(([k, el]) => el.classList.toggle('sel', k === id));
    const obj = groups[id];
    if (obj && id !== 'serre') { selBox.setFromObject(obj); selBox.visible = true; } else selBox.visible = false;
  }

  // ---------------- Clic dans la scène
  const ray = new THREE.Raycaster();
  const ptr = new THREE.Vector2();
  let downAt = null;
  renderer.domElement.addEventListener('pointerdown', (e) => { downAt = [e.clientX, e.clientY]; });
  renderer.domElement.addEventListener('pointerup', (e) => {
    if (!downAt || Math.hypot(e.clientX - downAt[0], e.clientY - downAt[1]) > 5) return;
    const r = renderer.domElement.getBoundingClientRect();
    ptr.set(((e.clientX - r.left) / r.width) * 2 - 1, -((e.clientY - r.top) / r.height) * 2 + 1);
    ray.setFromCamera(ptr, camera);
    const hit = ray.intersectObjects(selectable, false)[0];
    if (hit) onSelect(hit.object.userData.id);
  });

  // ---------------- Caméras prédéfinies
  const cams = {
    iso: [new THREE.Vector3(17, 13, 19), new THREE.Vector3(0, 1.2, 0)],
    top: [new THREE.Vector3(0.01, 30, 0.01), new THREE.Vector3(0, 0, 0)],
    side: [new THREE.Vector3(0, 4, 22), new THREE.Vector3(0, 1.8, 0)],
  };
  let camAnim = null;
  function setCamera(name) {
    const [p, t] = cams[name];
    camAnim = { p0: camera.position.clone(), t0: controls.target.clone(), p, t, k: 0 };
  }

  // ---------------- État animé
  const live = { fanSpeed: 0, roof: 0, lamp: 0, pump: false, online: false, sun: 70 };
  let fanAngle = 0;
  const sky = { day: new THREE.Color(0xdfe9e4), night: new THREE.Color(0x0e1c26) };

  function update(state, ctrl, opts = {}) {
    live.fanSpeed = ctrl.fanOn ? ctrl.fanSpeed : 0;
    live.roof = ctrl.roof;
    live.lamp = ctrl.lampOn ? ctrl.lampPower : 0;
    live.pump = !!ctrl.pumpOn;
    live.online = !!opts.online;
    live.sun = opts.sun ?? clamp01(state.lightLux / 30000) * 100;
    // Couleur du sol et des feuilles selon l'humidité du sol
    const soilT = clamp01(state.soilMoisture / 100);
    const dry = new THREE.Color(0x9a7a4e), wet = new THREE.Color(0x3b2414);
    const th = opts.thresholds;
    BEDS.forEach((b) => {
      bedMeshes[b.id].material.color.copy(dry).lerp(wet, soilT);
      const p = plantSets[b.id];
      const stress = th ? clamp01((th.minSoil - state.soilMoisture) / 25) + clamp01((state.temperature - th.maxTemp - 2) / 8) : 0;
      p.leafMat.color.copy(p.base).lerp(new THREE.Color(0xb59a3a), clamp01(stress));
    });
    // Carte thermique : bleu (froid) -> vert (dans les seuils) -> rouge (trop chaud)
    const t = state.temperature;
    const lo = th ? th.minTemp : 18, hi = th ? th.maxTemp : 28;
    const c = new THREE.Color();
    if (t <= lo) c.setHSL(0.6, 0.9, 0.5);
    else if (t >= hi) c.setHSL(lerp(0.08, 0, clamp01((t - hi) / 6)), 1, 0.5);
    else c.setHSL(lerp(0.55, 0.12, (t - lo) / (hi - lo)) , 0.9, 0.5);
    heatMat.color.copy(c);
    // Niveau visuel du réservoir
    waterTop.position.y = 1.9 - (ctrl.pumpOn ? 0.15 : 0);
    if (selected && groups[selected] && selected !== 'serre') selBox.setFromObject(groups[selected]);
  }

  function setTagState(id, level, extra) {
    const el = tags[id];
    if (!el) return;
    el.classList.toggle('warn', level === 'warn');
    el.classList.toggle('bad', level === 'bad');
    if (extra !== undefined) {
      let s = el.querySelector('small');
      if (!s) { s = document.createElement('small'); el.appendChild(s); }
      s.textContent = extra;
    }
  }

  function resize() {
    const w = container.clientWidth, h = container.clientHeight;
    if (!w || !h) return;
    renderer.setSize(w, h);
    labelRenderer.setSize(w, h);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
  }
  new ResizeObserver(resize).observe(container);
  resize();

  // ---------------- Boucle de rendu
  const clock = new THREE.Clock();
  function frame() {
    const dt = Math.min(clock.getDelta(), 0.1);
    const time = clock.elapsedTime;
    if (camAnim) {
      camAnim.k = Math.min(1, camAnim.k + dt * 1.5);
      const e = 1 - Math.pow(1 - camAnim.k, 3);
      camera.position.lerpVectors(camAnim.p0, camAnim.p, e);
      controls.target.lerpVectors(camAnim.t0, camAnim.t, e);
      if (camAnim.k >= 1) camAnim = null;
    }
    controls.update();
    // Ventilateur
    fanAngle += dt * (live.fanSpeed / 100) * 25;
    blades.rotation.x = fanAngle;
    // Ouvrants : 0..40°
    const target = (live.roof / 100) * (Math.PI / 4.5);
    vents.forEach((v) => { v.rotation.x += (target - v.rotation.x) * Math.min(1, dt * 3); });
    // Lampes
    const li = live.lamp / 100;
    lampMat.emissiveIntensity += (li * 2.5 - lampMat.emissiveIntensity) * Math.min(1, dt * 4);
    lampLights.forEach((l) => { l.intensity = lampMat.emissiveIntensity * 2.5; });
    // LED de l'ESP32 : clignote si en ligne
    ledMat.emissiveIntensity = live.online ? (Math.sin(time * 6) > 0 ? 2 : 0.2) : 0;
    ledMat.emissive.set(live.online ? 0x33ff88 : 0xff3333);
    if (!live.online) ledMat.emissiveIntensity = 0.8;
    // Gouttes
    drops.visible = live.pump;
    if (live.pump) {
      const a = dropGeo.attributes.position;
      for (let i = 0; i < dropCount; i++) {
        const ph = (time * 1.2 + dropSeed[i]) % 1;
        a.array[i * 3 + 1] = 0.68 - ph * 0.08;
      }
      a.needsUpdate = true;
    }
    // Soleil / nuit
    const s = clamp01(live.sun / 100);
    const ang = lerp(0.15, 1.1, s);
    sun.position.set(-20 * Math.cos(ang), 30 * Math.sin(ang) + 3, 10);
    sun.intensity = lerp(0.35, 2.4, s);
    hemi.intensity = lerp(0.55, 0.95, s);
    scene.fog.color.copy(sky.night).lerp(sky.day, s);
    container.parentElement.classList.toggle('night', s < 0.08);
    renderer.render(scene, camera);
    labelRenderer.render(scene, camera);
    requestAnimationFrame(frame);
  }
  frame();

  return {
    update, select, setCamera, setTagState,
    setHeat(on) { heat.visible = on; },
    setAutoRotate(on) { controls.autoRotate = on; controls.autoRotateSpeed = 0.6; },
    renderer,
  };
}
