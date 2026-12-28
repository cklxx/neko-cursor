/**
 * NekoCursor — Clean-room 2.5D Procedural Pet Rig & Kinematics Engine
 * MIT License
 */
(function (global) {
  "use strict";

  const DEG = Math.PI / 180;
  const CAM_ELEV = 23 * DEG;
  const SIN_E = Math.sin(CAM_ELEV);
  const COS_E = Math.cos(CAM_ELEV);

  const clamp = (v, lo, hi) => (v < lo ? lo : v > hi ? hi : v);
  const lerp = (a, b, t) => a + (b - a) * t;
  const smoothstep = (e0, e1, x) => {
    const t = clamp((x - e0) / (e1 - e0), 0, 1);
    return t * t * (3 - 2 * t);
  };
  const wrapAngle = (a) => Math.atan2(Math.sin(a), Math.cos(a));

  const v3 = (x = 0, y = 0, z = 0) => ({ x, y, z });
  const add = (a, b, s = 1) => ({ x: a.x + b.x * s, y: a.y + b.y * s, z: a.z + b.z * s });
  const sub = (a, b) => ({ x: a.x - b.x, y: a.y - b.y, z: a.z - b.z });
  const dot = (a, b) => a.x * b.x + a.y * b.y + a.z * b.z;
  const cross = (a, b) => ({
    x: a.y * b.z - a.z * b.y,
    y: a.z * b.x - a.x * b.z,
    z: a.x * b.y - a.y * b.x,
  });
  const len = (a) => Math.hypot(a.x, a.y, a.z);
  const norm = (a, fb = v3(0, 1, 0)) => {
    const l = len(a);
    return l > 1e-6 ? { x: a.x / l, y: a.y / l, z: a.z / l } : fb;
  };
  const lerp3 = (a, b, t) => ({
    x: lerp(a.x, b.x, t),
    y: lerp(a.y, b.y, t),
    z: lerp(a.z, b.z, t),
  });

  // Project 3D pet space (+X right, +Y up, +Z forward) to 2D canvas (+x right, +y down)
  function project(p) {
    return {
      x: p.x,
      y: p.z * SIN_E - p.y * COS_E,
      depth: p.z * COS_E + p.y * SIN_E,
    };
  }

  // Rotate vector by Roll(Z) -> Pitch(X) -> Yaw(Y)
  function makeBasis(yaw, pitch, roll) {
    const cy = Math.cos(yaw), sy = Math.sin(yaw);
    const cp = Math.cos(pitch), sp = Math.sin(pitch);
    const cr = Math.cos(roll), sr = Math.sin(roll);
    return (x, y, z) => {
      const rx = x * cr - y * sr;
      const ry = x * sr + y * cr;
      const py = ry * cp - z * sp;
      const pz = ry * sp + z * cp;
      return {
        x: rx * cy + pz * sy,
        y: py,
        z: -rx * sy + pz * cy,
      };
    };
  }

  // 2-bone analytic inverse kinematics
  function solveIK2(origin, target, upperLen, lowerLen, poleDir) {
    let delta = sub(target, origin);
    let dist = len(delta);
    const maxReach = (upperLen + lowerLen) * 0.99;
    let clampedTarget = target;
    let uL = upperLen;
    let lL = lowerLen;

    if (dist > maxReach) {
      const stretch = Math.min(dist / maxReach, 1.35);
      uL *= stretch;
      lL *= stretch;
      if (dist > maxReach * 1.35) {
        clampedTarget = add(origin, delta, (maxReach * 1.35) / dist);
        delta = sub(clampedTarget, origin);
        dist = len(delta);
      }
    }

    const dir = norm(delta, v3(0, -1, 0));
    const safeDist = Math.max(dist, Math.abs(uL - lL) + 0.4);
    let bend = add(poleDir, dir, -dot(poleDir, dir));
    if (len(bend) < 0.04) {
      bend = add(v3(0, 1, 0), dir, -dir.y);
    }
    bend = norm(bend, v3(0, 1, 0));

    const along = clamp((uL * uL - lL * lL + safeDist * safeDist) / (2 * safeDist), -uL, uL);
    const out = Math.sqrt(Math.max(0, uL * uL - along * along));
    const knee = add(add(origin, dir, along), bend, out);
    return { knee, paw: clampedTarget };
  }

  const PET_CATALOG = [
    {
      id: "black",
      name: "黑猫",
      enName: "Black Cat",
      species: "cat",
      word: "MEOW!",
      pitch: 1.0,
      fur: "#0B0B0E",
      rim: "#3F3F46",
      eyeMode: "ring",
      eyeColor: "#F0B93A",
      pupilColor: null,
      noseColor: null,
      mouthColor: "#B23244",
      earInner: null,
      pattern: "solid",
      scale: 1.0,
      headScale: [26.5, 20.5, 22],
      earStyle: "cat",
      tailStyle: "cat",
      bodyScale: 1.0,
    },
    {
      id: "orange",
      name: "橘猫",
      enName: "Orange Tabby",
      species: "cat",
      word: "MEOW!",
      pitch: 0.92,
      fur: "#EE8E36",
      rim: "#B85512",
      stripeColor: "#C55C14",
      eyeMode: "pupil",
      eyeColor: "#FFF6DF",
      pupilColor: "#1D0E05",
      lidColor: "#5C2A09",
      noseColor: "#E06B68",
      mouthColor: "#7E1B28",
      earInner: "#F5B89E",
      pattern: "tabby",
      scale: 1.02,
      headScale: [27.5, 21, 22.5],
      earStyle: "cat",
      tailStyle: "cat",
      bodyScale: 1.05,
    },
    {
      id: "tuxedo",
      name: "奶牛猫",
      enName: "Tuxedo Cat",
      species: "cat",
      word: "MEOW!",
      pitch: 1.06,
      fur: "#15151A",
      rim: "#43434C",
      patchColor: "#F6F6F2",
      eyeMode: "pupil",
      eyeColor: "#C9EC76",
      pupilColor: "#12170C",
      lidColor: "#33333A",
      noseColor: "#E88794",
      mouthColor: "#A83042",
      earInner: "#4A3A3E",
      pattern: "tuxedo",
      scale: 1.0,
      headScale: [26.5, 20.5, 22],
      earStyle: "cat",
      tailStyle: "cat",
      bodyScale: 1.0,
    },
    {
      id: "calico",
      name: "三花猫",
      enName: "Calico Cat",
      species: "cat",
      word: "MEOW!",
      pitch: 1.12,
      fur: "#F5F1E7",
      rim: "#C8BFB0",
      patchColor: "#EB8B38",
      patchColor2: "#262324",
      eyeMode: "pupil",
      eyeColor: "#F5C651",
      pupilColor: "#1F1407",
      lidColor: "#5A4738",
      noseColor: "#EE8B92",
      mouthColor: "#B33949",
      earInner: "#F4BDC3",
      pattern: "calico",
      scale: 1.0,
      headScale: [26.5, 20.5, 22],
      earStyle: "cat",
      tailStyle: "cat",
      bodyScale: 1.0,
    },
    {
      id: "snow",
      name: "白猫",
      enName: "Snow Cat",
      species: "cat",
      word: "MEW~",
      pitch: 1.18,
      fur: "#F7F7F4",
      rim: "#C4C4BE",
      eyeMode: "pupil",
      eyeColor: "#7CC6FA",
      pupilColor: "#12263A",
      lidColor: "#6A7580",
      noseColor: "#F29BA5",
      mouthColor: "#C95264",
      earInner: "#F7C3CA",
      pattern: "solid",
      scale: 0.99,
      headScale: [26.5, 20.5, 22],
      earStyle: "cat",
      tailStyle: "cat",
      bodyScale: 0.98,
    },
    {
      id: "siamese",
      name: "暹罗猫",
      enName: "Siamese",
      species: "cat",
      word: "MEOW!",
      pitch: 0.96,
      fur: "#EFE4D1",
      rim: "#BDAE96",
      pointColor: "#3D2B22",
      eyeMode: "pupil",
      eyeColor: "#67B4F7",
      pupilColor: "#0F2038",
      lidColor: "#3D2B22",
      noseColor: "#3A261D",
      mouthColor: "#9B3141",
      earInner: "#574035",
      pattern: "siamese",
      scale: 0.99,
      headScale: [25.5, 20, 22],
      earStyle: "cat",
      tailStyle: "cat",
      bodyScale: 0.96,
    },
    {
      id: "shiba",
      name: "柴犬",
      enName: "Shiba Inu",
      species: "dog",
      word: "WOOF!",
      pitch: 0.72,
      fur: "#E18D3C",
      rim: "#AC5B16",
      patchColor: "#FAF2E1",
      eyeMode: "button",
      eyeColor: "#1B130C",
      pupilColor: "#FFFFFF",
      lidColor: "#693810",
      noseColor: "#1C1612",
      mouthColor: "#C04856",
      earInner: "#F5C6A8",
      pattern: "shiba",
      scale: 1.03,
      headScale: [27, 21.5, 23],
      earStyle: "shiba",
      tailStyle: "curled",
      bodyScale: 1.04,
    },
    {
      id: "hamster",
      name: "仓鼠",
      enName: "Hamster",
      species: "hamster",
      word: "SQUEAK!",
      pitch: 1.55,
      fur: "#E5AA62",
      rim: "#B57933",
      patchColor: "#FBF5E8",
      cheekColor: "#F49EA4",
      eyeMode: "button",
      eyeColor: "#16110C",
      pupilColor: "#FFFFFF",
      lidColor: "#754C1D",
      noseColor: "#EA8892",
      mouthColor: "#C04D5B",
      earInner: "#F4B8BE",
      pattern: "hamster",
      scale: 0.92,
      headScale: [27, 23, 24],
      earStyle: "round",
      tailStyle: "pom",
      bodyScale: 1.18,
    },
    {
      id: "bunny",
      name: "小兔",
      enName: "Bunny",
      species: "bunny",
      word: "HOP!",
      pitch: 1.38,
      fur: "#C5C3BE",
      rim: "#908E89",
      patchColor: "#F5F4F0",
      eyeMode: "button",
      eyeColor: "#1A1818",
      pupilColor: "#FFFFFF",
      lidColor: "#6A6865",
      noseColor: "#EF9CA6",
      mouthColor: "#C85A6A",
      earInner: "#F3C1C8",
      pattern: "bunny",
      scale: 0.98,
      headScale: [25, 21, 22],
      earStyle: "bunny",
      tailStyle: "pom",
      bodyScale: 1.05,
    },
  ];

  const PET_BY_ID = Object.fromEntries(PET_CATALOG.map((p) => [p.id, p]));

  function createRestPose() {
    return {
      root: { x: 0, y: 0, z: 0, yaw: 0, pitch: 0, roll: 0, pivotY: 18, squash: 1 },
      pelvis: { x: 0, y: 24, z: -15, roll: 0 },
      chest: { x: 0, y: 27, z: 13, roll: 0 },
      head: { x: 0, y: 50, z: 21, yaw: 0, pitch: 0, roll: 0 },
      earL: { tilt: 0, spread: 0 },
      earR: { tilt: 0, spread: 0 },
      legFL: { x: 10, y: 0, z: 16, curl: 0 },
      legFR: { x: -10, y: 0, z: 16, curl: 0 },
      legBL: { x: 10, y: 0, z: -16, curl: 0 },
      legBR: { x: -10, y: 0, z: -16, curl: 0 },
      tail: { lift: 38 * DEG, sway: 0, curl: 42 * DEG, wave: 0, phase: 0 },
      eyes: { open: 1, lookX: 0, lookY: 0, happy: 0, dizzy: 0, phase: 0 },
      mouth: { open: 0 },
      spinner: { alpha: 0, phase: 0 },
      shadow: { alpha: 1, scale: 1 },
      fx: { zzz: 0, hearts: 0, stars: 0, burstL: 0, burstR: 0, purr: 0, meow: 0, phase: 0 },
    };
  }

  const ANGLE_KEYS = new Set(["root.yaw", "root.pitch", "root.roll", "head.yaw", "tail.phase"]);

  function clonePose(src) {
    const out = {};
    for (const k in src) out[k] = Object.assign({}, src[k]);
    return out;
  }

  function mergePose(base, patch) {
    if (!patch) return base;
    for (const k in patch) {
      if (base[k]) Object.assign(base[k], patch[k]);
    }
    return base;
  }

  function lerpPose(a, b, t) {
    const out = {};
    for (const group in a) {
      out[group] = {};
      for (const prop in a[group]) {
        const av = a[group][prop];
        const bv = b[group][prop];
        const key = group + "." + prop;
        out[group][prop] = ANGLE_KEYS.has(key) ? av + wrapAngle(bv - av) * t : av + (bv - av) * t;
      }
    }
    return out;
  }

  // Build full 3D solved skeleton from pose + pet spec
  function solveSkeleton(pose, pet) {
    const p = pose;
    const spec = pet || PET_BY_ID.black;
    const bs = spec.bodyScale || 1.0;

    // Root squash & stretch transform
    const sq = clamp(p.root.squash ?? 1, 0.55, 1.55);
    const invSq = 1 / Math.sqrt(sq);
    const piv = p.root.pivotY ?? 18;
    const rotRoot = makeBasis(p.root.yaw, p.root.pitch, p.root.roll);

    const xformVec = (v) => rotRoot(v.x * invSq, v.y * sq, v.z * invSq);
    const xformDir = (v) => rotRoot(v.x, v.y, v.z);

    // First compute unlifted pelvis/chest to prevent sinking below floor
    const rawPelvis = v3(p.pelvis.x, p.pelvis.y, p.pelvis.z);
    const rawChest = v3(p.chest.x, p.chest.y, p.chest.z);
    const rawPt = (v) => {
      const r = rotRoot(v.x * invSq, v.y * sq - piv, v.z * invSq);
      return v3(r.x + p.root.x, r.y + piv + p.root.y, r.z + p.root.z);
    };
    const minBodyY = Math.min(rawPt(rawPelvis).y - p.root.y, rawPt(rawChest).y - p.root.y);
    const groundLift = Math.max(0, 9 - minBodyY);

    const xformPt = (v) => {
      const q = rawPt(v);
      return v3(q.x, q.y + groundLift, q.z);
    };

    // Spine curve (pelvis -> mid -> chest -> neck)
    const spineDelta = sub(rawChest, rawPelvis);
    const spineDir = norm(spineDelta, v3(0, 0, 1));
    const spineLen = len(spineDelta);
    const upTilt = smoothstep(0.05, 0.85, spineDir.y);
    const fwdFlat = norm(v3(spineDelta.x, 0, Math.max(spineDelta.z, -6) + 9 + 6 * upTilt), v3(0, 0, 1));
    const rightAxis = v3(fwdFlat.z, 0, -fwdFlat.x);
    let spineUp = v3(-fwdFlat.x * upTilt, 1 - upTilt, -fwdFlat.z * upTilt);
    spineUp = norm(add(spineUp, spineDir, -dot(spineUp, spineDir)), v3(0, 1, 0));

    const archLift = clamp(1.5 + (28 - spineLen) * 0.3, -2, 7.5);
    const midLocal = add(lerp3(rawPelvis, rawChest, 0.5), spineUp, archLift);
    const neckLocal = lerp3(rawChest, v3(p.head.x, p.head.y - 10, p.head.z - 2), 0.52);

    const pelvis = xformPt(rawPelvis);
    const mid = xformPt(midLocal);
    const chest = xformPt(rawChest);
    const neck = xformPt(neckLocal);

    // Head basis
    const headCenter = xformPt(v3(p.head.x, p.head.y, p.head.z));
    const rotHead = makeBasis(p.head.yaw, p.head.pitch, p.head.roll);
    const hRight = xformVec(rotHead(1, 0, 0));
    const hUp = xformVec(rotHead(0, 1, 0));
    const hFwd = xformVec(rotHead(0, 0, 1));

    const headPoint = (lx, ly, lz) => ({
      x: headCenter.x + hRight.x * lx + hUp.x * ly + hFwd.x * lz,
      y: headCenter.y + hRight.y * lx + hUp.y * ly + hFwd.y * lz,
      z: headCenter.z + hRight.z * lx + hUp.z * ly + hFwd.z * lz,
    });

    // Ears (with true 3D volume so side profiles remain wide chunky cat ears!)
    const [hx, hy, hz] = spec.headScale;
    function buildEar(side, earPose) {
      const s = side; // +1 left, -1 right
      const tilt = earPose.tilt || 0;
      const spr = earPose.spread || 0;
      if (spec.earStyle === "round") {
        // Hamster round ears
        const center = headPoint(s * (hx * 0.64), hy * 0.72, -1);
        return { kind: "round", side: s, center, r: 7.4 * spec.scale };
      }
      if (spec.earStyle === "bunny") {
        // Long bunny ears
        const base = headPoint(s * (hx * 0.34), hy * 0.78, -2);
        const midE = headPoint(
          s * (hx * 0.44 + spr * 10),
          hy * 1.48 - Math.abs(tilt) * 6,
          -4 + tilt * 10
        );
        const tip = headPoint(
          s * (hx * 0.56 + spr * 16),
          hy * 2.02 - Math.abs(tilt) * 14,
          -6 + tilt * 18
        );
        return { kind: "bunny", side: s, base, mid: midE, tip, rBase: 6.4, rTip: 4.5 };
      }
      // Cat or Shiba 3D pyramid ear (4 base anchors with real Z depth + rounded tip)
      const tall = spec.earStyle === "shiba" ? 1.44 : 1.56;
      const baseFrontOuter = headPoint(s * (hx * 0.76), hy * 0.24, hz * 0.28);
      const baseBackOuter = headPoint(s * (hx * 0.72), hy * 0.22, -hz * 0.48);
      const baseInnerFront = headPoint(s * (hx * 0.16), hy * 0.78, hz * 0.24);
      const baseInnerBack = headPoint(s * (hx * 0.18), hy * 0.76, -hz * 0.36);
      const tip = headPoint(
        s * (hx * 0.64 + spr * 8),
        hy * tall - Math.abs(tilt) * 5,
        -hz * 0.08 + tilt * 12
      );
      return {
        kind: "pointed",
        side: s,
        baseFrontOuter,
        baseBackOuter,
        baseInnerFront,
        baseInnerBack,
        tip,
      };
    }

    const earL = buildEar(1, p.earL);
    const earR = buildEar(-1, p.earR);

    // 4 Legs with 2-Bone IK
    const poleFront = xformDir(v3(0, 0.25, -1));
    const poleBack = xformDir(v3(0, 0.3, 1));
    const upperF = 11.2, lowerF = 10.8;
    const upperB = 12.2, lowerB = 11.4;

    const hipAnchor = (base, side, sx, sy, sz, rollAngle) => {
      const cr = Math.cos(rollAngle), sr = Math.sin(rollAngle);
      const rx = side * sx * cr + sy * sr;
      const ry = side * sx * sr - sy * cr;
      const loc = add(add(v3(base.x, base.y + ry, base.z), rightAxis, rx), fwdFlat, sz);
      return xformPt(loc);
    };

    const shFL = hipAnchor(rawChest, 1, 9.2 * bs, 5.5, 2.5, p.chest.roll);
    const shFR = hipAnchor(rawChest, -1, 9.2 * bs, 5.5, 2.5, p.chest.roll);
    const hipBL = hipAnchor(rawPelvis, 1, 9.5 * bs, 4.5, -2.0, p.pelvis.roll);
    const hipBR = hipAnchor(rawPelvis, -1, 9.5 * bs, 4.5, -2.0, p.pelvis.roll);

    const ikFL = solveIK2(shFL, xformPt(v3(p.legFL.x, p.legFL.y + 4.5, p.legFL.z)), upperF, lowerF, poleFront);
    const ikFR = solveIK2(shFR, xformPt(v3(p.legFR.x, p.legFR.y + 4.5, p.legFR.z)), upperF, lowerF, poleFront);
    const ikBL = solveIK2(hipBL, xformPt(v3(p.legBL.x, p.legBL.y + 4.5, p.legBL.z)), upperB, lowerB, poleBack);
    const ikBR = solveIK2(hipBR, xformPt(v3(p.legBR.x, p.legBR.y + 4.5, p.legBR.z)), upperB, lowerB, poleBack);

    const legs = [
      { id: "FL", front: true, side: 1, hip: shFL, knee: ikFL.knee, paw: ikFL.paw },
      { id: "FR", front: true, side: -1, hip: shFR, knee: ikFR.knee, paw: ikFR.paw },
      { id: "BL", front: false, side: 1, hip: hipBL, knee: ikBL.knee, paw: ikBL.paw },
      { id: "BR", front: false, side: -1, hip: hipBR, knee: ikBR.knee, paw: ikBR.paw },
    ];

    // Articulated Tail (10 segments)
    const tailPoints = [];
    const tailBaseLocal = add(rawPelvis, fwdFlat, -11 * bs);
    tailBaseLocal.y += 3.5;

    if (spec.tailStyle === "pom") {
      // Fluffy pom-pom tail (bunny / hamster)
      const pt = xformPt(add(tailBaseLocal, fwdFlat, -4.5));
      tailPoints.push({ p: pt, r: spec.species === "bunny" ? 7.2 : 4.2 });
    } else {
      const segCount = spec.tailStyle === "curled" ? 9 : 11;
      const segLen = (spec.tailStyle === "curled" ? 4.4 : 5.0) * (spec.scale || 1);
      let cur = v3(tailBaseLocal.x, tailBaseLocal.y, tailBaseLocal.z);
      let pitchA = p.tail.lift;
      let yawA = Math.PI + p.tail.sway;

      for (let i = 0; i <= segCount; i++) {
        const u = i / segCount;
        const r = lerp(4.6, spec.tailStyle === "curled" ? 3.2 : 2.2, u);
        const worldP = xformPt(cur);
        worldP.y = Math.max(worldP.y, r + 1.5);
        tailPoints.push({ p: worldP, r });

        const waveOffset = Math.sin(p.tail.phase + u * 3.8) * p.tail.wave * u;
        const curCurl = spec.tailStyle === "curled" ? 0.34 : p.tail.curl / segCount;
        pitchA += curCurl * (0.65 + 0.7 * u);
        const sideCurl = p.tail.lift < 0 ? u * 0.75 * Math.sign(p.tail.sway || 1) : 0;
        const segYaw = yawA + waveOffset + sideCurl;
        const dx = Math.sin(segYaw) * Math.cos(pitchA) * segLen;
        const dy = Math.sin(pitchA) * segLen;
        const dz = Math.cos(segYaw) * Math.cos(pitchA) * segLen;
        cur = v3(cur.x + dx, cur.y + dy, cur.z + dz);
      }
    }

    // Eye 3D surface points + outward normals
    const eyeAz = 0.48;
    const eyeEl = 0.08;
    const makeEye = (side) => {
      const az = side * eyeAz;
      const nx = Math.sin(az) * Math.cos(eyeEl);
      const ny = Math.sin(eyeEl);
      const nz = Math.cos(az) * Math.cos(eyeEl);
      const pos = headPoint(nx * hx * 0.94, ny * hy * 0.94, nz * hz * 0.94);
      const normal = norm({
        x: hRight.x * nx + hUp.x * ny + hFwd.x * nz,
        y: hRight.y * nx + hUp.y * ny + hFwd.y * nz,
        z: hRight.z * nx + hUp.z * ny + hFwd.z * nz,
      });
      return { side, pos, normal };
    };

    const eyeL = makeEye(1);
    const eyeR = makeEye(-1);
    const nosePos = headPoint(0, -hy * 0.14, hz * 0.98);
    const mouthPos = headPoint(0, -hy * 0.34, hz * 0.94);
    const foreheadPos = headPoint(0, hy * 0.56, hz * 0.85);
    const headTopPos = headPoint(0, hy * 1.18, 0);

    return {
      pelvis,
      mid,
      chest,
      neck,
      headCenter,
      hRight,
      hUp,
      hFwd,
      headPoint,
      earL,
      earR,
      legs,
      tailPoints,
      eyeL,
      eyeR,
      nosePos,
      mouthPos,
      foreheadPos,
      headTopPos,
      rootPos: v3(p.root.x, p.root.y, p.root.z),
      bodyScale: bs,
      groundLift,
    };
  }

  global.NekoRig = {
    DEG,
    SIN_E,
    COS_E,
    clamp,
    lerp,
    smoothstep,
    wrapAngle,
    v3,
    add,
    sub,
    dot,
    cross,
    len,
    norm,
    lerp3,
    project,
    makeBasis,
    solveIK2,
    PET_CATALOG,
    PET_BY_ID,
    createRestPose,
    clonePose,
    mergePose,
    lerpPose,
    solveSkeleton,
  };
})(window);
