/**
 * NekoCursor — Procedural Animation Clips (16 clips) & Interactive Pet Brain
 * MIT License
 */
(function (global) {
  "use strict";

  const { DEG, clamp, lerp, smoothstep, wrapAngle, createRestPose, lerpPose } = global.NekoRig;
  const TAU = Math.PI * 2;
  const sin = Math.sin;
  const cos = Math.cos;

  const CLIPS = [
    { id: "idle", label: "Idle", cn: "待机", frames: 16, duration: 3.6, loop: true },
    { id: "walk", label: "Walk", cn: "走路", frames: 16, duration: 0.68, loop: true },
    { id: "run", label: "Run", cn: "狂奔", frames: 12, duration: 0.42, loop: true },
    { id: "sit", label: "Sit", cn: "坐下", frames: 16, duration: 3.2, loop: true },
    { id: "loading", label: "Loading", cn: "加载中", frames: 16, duration: 2.2, loop: true },
    { id: "lie_down", label: "Lie down", cn: "趴下", frames: 12, duration: 0.7, loop: false },
    { id: "sleep", label: "Sleep", cn: "打盹", frames: 16, duration: 3.6, loop: true },
    { id: "wake_up", label: "Wake up", cn: "惊醒", frames: 12, duration: 0.65, loop: false },
    { id: "paw_left", label: "Left paw", cn: "左爪拍", frames: 12, duration: 0.42, loop: false },
    { id: "paw_right", label: "Right paw", cn: "右爪拍", frames: 12, duration: 0.42, loop: false },
    { id: "pounce", label: "Both paws", cn: "双爪扑", frames: 14, duration: 0.56, loop: false },
    { id: "drag", label: "Drag yarn", cn: "扯毛线", frames: 12, duration: 0.6, loop: true },
    { id: "roll", label: "Roll", cn: "翻滚", frames: 16, duration: 0.85, loop: false },
    { id: "purr", label: "Purr", cn: "呼噜蹭", frames: 16, duration: 1.5, loop: true },
    { id: "dizzy", label: "Spin & fall", cn: "转晕倒", frames: 16, duration: 1.45, loop: false },
    { id: "stretch", label: "Stretch", cn: "伸懒腰", frames: 16, duration: 1.55, loop: false },
    { id: "meow", label: "Meow", cn: "喵喵叫", frames: 14, duration: 0.85, loop: false },
  ];

  const CLIP_BY_ID = Object.fromEntries(CLIPS.map((c) => [c.id, c]));

  // Smooth blink helper
  function blinkAmount(u, at = 0.72) {
    const d = Math.abs(u - at);
    return d < 0.045 ? 1 - sin(((0.045 - d) / 0.045) * (Math.PI / 2)) : 1;
  }

  function applySitPose(p, breath, u) {
    p.pelvis.y = 14;
    p.pelvis.z = -11;
    p.chest.y = 33 + breath * 1.1;
    p.chest.z = 6;
    p.head.y = 55 + breath * 1.4;
    p.head.z = 11;
    p.head.pitch = -3 * DEG + sin(u * TAU) * 2.5 * DEG;
    p.legFL.x = 7.2;
    p.legFL.z = 12;
    p.legFR.x = -7.2;
    p.legFR.z = 12;
    p.legBL.x = 12.2;
    p.legBL.z = -4;
    p.legBL.y = 0.5;
    p.legBR.x = -12.2;
    p.legBR.z = -4;
    p.legBR.y = 0.5;
    p.tail.lift = -34 * DEG;
    p.tail.sway = 64 * DEG + sin(u * TAU) * 12 * DEG;
    p.tail.curl = 34 * DEG;
    p.tail.wave = 0.25;
    p.tail.phase = u * TAU;
    p.shadow.scale = 0.94;
  }

  function applySleepPose(p, breath, u) {
    p.pelvis.y = 11.5 + breath * 0.9;
    p.pelvis.z = -10;
    p.chest.y = 13.5 + breath * 1.4;
    p.chest.z = 10;
    p.head.y = 19.5 + breath * 0.9;
    p.head.z = 21;
    p.head.pitch = 16 * DEG;
    p.head.yaw = 18 * DEG;
    p.head.roll = 12 * DEG;
    p.earL.tilt = 0.12;
    p.earR.tilt = 0.12;
    p.legFL.x = 9;
    p.legFL.z = 19;
    p.legFR.x = -8;
    p.legFR.z = 17;
    p.legBL.x = 12;
    p.legBL.z = -9;
    p.legBR.x = -12;
    p.legBR.z = -9;
    p.tail.lift = -12 * DEG;
    p.tail.sway = 72 * DEG;
    p.tail.curl = 10 * DEG;
    p.tail.wave = 0.08;
    p.tail.phase = u * TAU;
    p.eyes.open = 0;
    p.root.squash = 0.94 + breath * 0.04;
    p.shadow.scale = 1.06;
    p.fx.zzz = 1;
    p.fx.phase = u * TAU;
  }

  function evalClip(clipId, uRaw) {
    const u = ((uRaw % 1) + 1) % 1;
    const p = createRestPose();
    const ang = u * TAU;
    const breath = sin(ang);

    switch (clipId) {
      case "idle": {
        p.chest.y += breath * 1.2;
        p.pelvis.y += breath * 0.5;
        p.head.y += breath * 1.5;
        p.head.roll = sin(ang * 0.5) * 4 * DEG;
        p.head.yaw = sin(ang) * 7 * DEG;
        p.tail.lift = 42 * DEG + sin(ang) * 8 * DEG;
        p.tail.sway = sin(ang) * 18 * DEG;
        p.tail.wave = 0.32;
        p.tail.phase = ang;
        p.eyes.open = blinkAmount(u, 0.72);
        // Quick cute ear twitch
        const tw = smoothstep(0.28, 0.31, u) * (1 - smoothstep(0.32, 0.37, u));
        p.earR.tilt = tw * 0.45;
        p.earR.spread = tw * 0.35;
        break;
      }

      case "walk": {
        const stride = 12.5;
        const liftH = 7.5;
        const stepLeg = (leg, phase, baseX, baseZ) => {
          const ph = (u + phase) % 1;
          if (ph < 0.5) {
            // Swing phase (forward in air)
            const s = ph * 2;
            leg.z = baseZ + lerp(-stride, stride, s);
            leg.y = sin(s * Math.PI) * liftH;
          } else {
            // Stance phase (pushing backward on ground)
            const s = (ph - 0.5) * 2;
            leg.z = baseZ + lerp(stride, -stride, s);
            leg.y = 0;
          }
          leg.x = baseX;
        };

        stepLeg(p.legFL, 0.0, 9.5, 16);
        stepLeg(p.legBR, 0.1, -9.5, -16);
        stepLeg(p.legFR, 0.5, -9.5, 16);
        stepLeg(p.legBL, 0.6, 9.5, -16);

        const bob = Math.abs(sin(ang * 2));
        p.pelvis.y = 23.5 + bob * 2.2;
        p.chest.y = 26.5 + Math.abs(sin(ang * 2 + 0.5)) * 2.4;
        p.pelvis.roll = sin(ang) * 6 * DEG;
        p.chest.roll = -sin(ang) * 5 * DEG;
        p.head.y = 48.5 + bob * 1.8;
        p.head.z = 23;
        p.head.pitch = 5 * DEG + sin(ang * 2) * 3 * DEG;
        p.head.roll = sin(ang) * 4 * DEG;
        p.tail.lift = 46 * DEG + sin(ang * 2) * 7 * DEG;
        p.tail.sway = sin(ang) * 24 * DEG;
        p.tail.wave = 0.42;
        p.tail.phase = ang;
        break;
      }

      case "run": {
        const stride = 19;
        const liftH = 12;
        const frontPh = sin(ang);
        const backPh = sin(ang + Math.PI * 0.72);

        p.legFL.z = 18 + frontPh * stride;
        p.legFL.y = Math.max(0, cos(ang)) * liftH;
        p.legFR.z = 16 + sin(ang + 0.35) * stride;
        p.legFR.y = Math.max(0, cos(ang + 0.35)) * liftH;

        p.legBL.z = -16 + backPh * stride;
        p.legBL.y = Math.max(0, cos(ang + Math.PI * 0.72)) * liftH;
        p.legBR.z = -18 + sin(ang + Math.PI * 0.72 + 0.35) * stride;
        p.legBR.y = Math.max(0, cos(ang + Math.PI * 0.72 + 0.35)) * liftH;

        const hop = Math.max(0, sin(ang + 0.4));
        p.root.y = hop * 8;
        p.root.pitch = sin(ang) * 11 * DEG;
        p.root.squash = 1 + sin(ang * 2) * 0.08;
        p.pelvis.y = 22;
        p.pelvis.z = -17 - cos(ang) * 3;
        p.chest.y = 24;
        p.chest.z = 16 + cos(ang) * 3;
        p.head.y = 43;
        p.head.z = 27;
        p.head.pitch = 10 * DEG;
        p.earL.tilt = -0.22;
        p.earR.tilt = -0.22;
        p.tail.lift = 10 * DEG + sin(ang) * 10 * DEG;
        p.tail.curl = 12 * DEG;
        p.tail.wave = 0.5;
        p.tail.phase = ang;
        p.shadow.scale = 1 - hop * 0.16;
        p.shadow.alpha = 1 - hop * 0.25;
        break;
      }

      case "sit": {
        applySitPose(p, breath, u);
        p.eyes.open = blinkAmount(u, 0.65);
        break;
      }

      case "loading": {
        applySitPose(p, breath, u);
        p.head.pitch = -12 * DEG;
        p.head.roll = sin(ang) * 5 * DEG;
        p.eyes.lookY = 0.45;
        p.eyes.lookX = sin(ang) * 0.3;
        p.spinner.alpha = 1;
        p.spinner.phase = ang;
        break;
      }

      case "lie_down": {
        const sitP = createRestPose();
        applySitPose(sitP, 0, 0);
        const sleepP = createRestPose();
        applySleepPose(sleepP, 0, 0);
        sleepP.fx.zzz = 0;
        sleepP.eyes.open = 1 - smoothstep(0.4, 0.95, u);
        return lerpPose(sitP, sleepP, smoothstep(0, 1, u));
      }

      case "sleep": {
        applySleepPose(p, breath, u);
        break;
      }

      case "wake_up": {
        const sleepP = createRestPose();
        applySleepPose(sleepP, 0, 0);
        sleepP.fx.zzz = 0;
        const standP = createRestPose();
        const k = smoothstep(0.15, 0.85, u);
        const res = lerpPose(sleepP, standP, k);
        const hop = sin(clamp((u - 0.1) / 0.6, 0, 1) * Math.PI);
        res.root.y = hop * 9;
        res.root.squash = 1 + (hop - 0.3) * 0.16;
        res.eyes.open = smoothstep(0.05, 0.25, u);
        res.earL.spread = hop * 0.3;
        res.earR.spread = hop * 0.3;
        return res;
      }

      case "paw_left":
      case "paw_right": {
        const isL = clipId === "paw_left";
        const s = isL ? 1 : -1;
        const strike = sin(clamp(u / 0.72, 0, 1) * Math.PI);
        const snap = Math.pow(strike, 0.65);

        p.chest.y = 29 + snap * 5;
        p.chest.z = 11 - snap * 2;
        p.chest.roll = -s * snap * 12 * DEG;
        p.head.y = 52 + snap * 3;
        p.head.yaw = s * snap * 14 * DEG;
        p.head.roll = -s * snap * 10 * DEG;
        p.root.squash = 1 + snap * 0.08;

        const leg = isL ? p.legFL : p.legFR;
        leg.x = s * (12 + snap * 9);
        leg.y = snap * 25;
        leg.z = 18 + snap * 16;

        const burst = smoothstep(0.15, 0.35, u) * (1 - smoothstep(0.45, 0.85, u));
        if (isL) p.fx.burstL = burst;
        else p.fx.burstR = burst;
        p.fx.phase = u * TAU;
        p.tail.lift = 54 * DEG + snap * 16 * DEG;
        p.tail.sway = -s * snap * 20 * DEG;
        break;
      }

      case "pounce": {
        const crouch = smoothstep(0, 0.24, u) * (1 - smoothstep(0.24, 0.42, u));
        const air = smoothstep(0.22, 0.45, u) * (1 - smoothstep(0.62, 0.86, u));
        const slam = smoothstep(0.66, 0.78, u) * (1 - smoothstep(0.78, 1.0, u));

        p.root.y = air * 20;
        p.root.squash = 1 - crouch * 0.24 + air * 0.18 - slam * 0.2;
        p.chest.y = 27 - crouch * 7 + air * 9 - slam * 5;
        p.head.y = 50 - crouch * 6 + air * 7 - slam * 4;
        p.head.pitch = crouch * 14 * DEG - air * 14 * DEG;

        p.legFL.y = air * 26;
        p.legFL.z = 17 + air * 14 + slam * 6;
        p.legFL.x = 11 + air * 5;
        p.legFR.y = air * 26;
        p.legFR.z = 17 + air * 14 + slam * 6;
        p.legFR.x = -11 - air * 5;

        p.legBL.y = air * 8;
        p.legBR.y = air * 8;

        p.fx.burstL = slam;
        p.fx.burstR = slam;
        p.fx.phase = u * TAU;
        p.shadow.scale = 1 - air * 0.24 + slam * 0.14;
        break;
      }

      case "drag": {
        // Playful tug/walk pulling yarn
        const pull = sin(ang);
        p.pelvis.y = 21 + Math.abs(pull) * 2;
        p.chest.y = 23 + Math.abs(sin(ang + 0.6)) * 2;
        p.head.y = 42;
        p.head.z = 25;
        p.head.pitch = 16 * DEG + pull * 6 * DEG;
        p.head.yaw = sin(ang) * 14 * DEG;
        p.legFL.z = 20 + sin(ang) * 9;
        p.legFL.y = Math.max(0, cos(ang)) * 6;
        p.legFR.z = 20 + sin(ang + Math.PI) * 9;
        p.legFR.y = Math.max(0, cos(ang + Math.PI)) * 6;
        p.legBL.z = -17 + sin(ang + Math.PI) * 8;
        p.legBL.y = Math.max(0, cos(ang + Math.PI)) * 5;
        p.legBR.z = -17 + sin(ang) * 8;
        p.legBR.y = Math.max(0, cos(ang)) * 5;
        p.tail.lift = 60 * DEG;
        p.tail.sway = sin(ang * 2) * 28 * DEG;
        p.tail.wave = 0.55;
        p.tail.phase = ang;
        break;
      }

      case "roll": {
        const k = smoothstep(0.05, 0.95, u);
        p.root.roll = k * TAU;
        p.root.pivotY = 24;
        const hop = sin(k * Math.PI);
        p.root.y = hop * 10;
        p.pelvis.y = 22;
        p.chest.y = 24;
        p.head.y = 43;
        p.head.z = 16;
        p.head.pitch = 12 * DEG;
        p.legFL.y = hop * 9;
        p.legFR.y = hop * 9;
        p.legBL.y = hop * 9;
        p.legBR.y = hop * 9;
        p.eyes.happy = hop;
        p.tail.lift = 15 * DEG;
        p.tail.curl = 55 * DEG;
        p.shadow.scale = 1 - hop * 0.15;
        break;
      }

      case "purr": {
        applySitPose(p, breath * 0.7, u);
        const sway = sin(ang);
        p.head.roll = sway * 16 * DEG;
        p.head.yaw = sway * 18 * DEG;
        p.head.pitch = -5 * DEG + sin(ang * 2) * 4 * DEG;
        p.chest.roll = sway * 8 * DEG;
        p.root.squash = 0.96 + sin(ang * 4) * 0.03;
        p.eyes.happy = 1;
        p.fx.hearts = 1;
        p.fx.purr = 1;
        p.fx.phase = ang;
        p.tail.lift = 28 * DEG;
        p.tail.sway = sway * 35 * DEG;
        p.tail.wave = 0.45;
        break;
      }

      case "dizzy": {
        if (u < 0.42) {
          // Rapid spin phase
          const s = u / 0.42;
          p.root.yaw = s * TAU * 2;
          p.root.y = sin(s * Math.PI) * 14;
          p.root.roll = sin(s * TAU) * 18 * DEG;
          p.legFL.y = 10;
          p.legFR.y = 10;
          p.legBL.y = 8;
          p.legBR.y = 8;
          p.eyes.dizzy = 1;
          p.eyes.phase = ang * 3;
          p.fx.stars = s;
          p.fx.phase = ang * 2;
        } else if (u < 0.82) {
          // Flopped on side/back, paws wiggling, stars orbiting!
          const s = (u - 0.42) / 0.4;
          const settle = smoothstep(0, 0.25, s);
          p.root.roll = lerp(30 * DEG, 108 * DEG, settle);
          p.root.pivotY = 20;
          p.root.y = (1 - settle) * 6;
          const wig = sin(s * TAU * 3);
          p.legFL.y = 12 + wig * 4;
          p.legFR.y = 12 - wig * 4;
          p.legBL.y = 10 - wig * 4;
          p.legBR.y = 10 + wig * 4;
          p.head.roll = -14 * DEG;
          p.earL.spread = 0.45;
          p.earR.spread = 0.45;
          p.eyes.dizzy = 1;
          p.eyes.phase = ang * 4;
          p.fx.stars = 1;
          p.fx.phase = ang * 2;
        } else {
          // Bounce back up
          const s = (u - 0.82) / 0.18;
          p.root.roll = lerp(108 * DEG, 0, smoothstep(0, 1, s));
          p.root.pivotY = 20;
          p.root.y = sin(s * Math.PI) * 10;
          p.eyes.dizzy = 1 - s;
          p.eyes.phase = ang * 4;
          p.fx.stars = 1 - s;
          p.fx.phase = ang * 2;
        }
        break;
      }

      case "stretch": {
        const k = smoothstep(0.08, 0.35, u) * (1 - smoothstep(0.72, 0.96, u));
        p.pelvis.y = 24 + k * 10;
        p.pelvis.z = -15 - k * 4;
        p.chest.y = 27 - k * 13;
        p.chest.z = 13 + k * 7;
        p.head.y = 50 - k * 19;
        p.head.z = 21 + k * 11;
        p.head.pitch = -k * 16 * DEG;
        p.legFL.z = 16 + k * 18;
        p.legFR.z = 16 + k * 18;
        p.legFL.x = 9 - k * 2;
        p.legFR.x = -9 + k * 2;
        p.tail.lift = lerp(38 * DEG, 76 * DEG, k);
        p.tail.curl = lerp(42 * DEG, 26 * DEG, k);
        p.eyes.happy = k;
        p.root.squash = 1 - k * 0.08;
        break;
      }

      case "meow": {
        const k = smoothstep(0.08, 0.28, u) * (1 - smoothstep(0.68, 0.94, u));
        p.chest.y = 27 + k * 4;
        p.head.y = 50 + k * 6;
        p.head.z = 22 + k * 3;
        p.head.pitch = -k * 18 * DEG;
        p.earL.spread = k * 0.25;
        p.earR.spread = k * 0.25;
        p.mouth.open = k;
        p.root.squash = 1 + k * 0.08;
        p.tail.lift = 52 * DEG + k * 22 * DEG;
        p.fx.meow = k;
        p.fx.phase = ang;
        break;
      }
    }

    return p;
  }

  /**
   * Stateful interactive desktop/playground pet controller
   */
  class PetBrain {
    constructor(opts = {}) {
      this.x = opts.x ?? 400;
      this.y = opts.y ?? 300;
      this.tx = this.x;
      this.ty = this.y;
      this.vx = 0;
      this.vy = 0;
      this.yaw = 0.28; // slightly facing front-right
      this.clip = "idle";
      this.clipTime = 0;
      this.oneShot = null;
      this.idleSeconds = 0;
      this.dragging = false;
      this.forcedState = null; // e.g. 'loading'
      this.pose = createRestPose();
      this.lastPointerX = this.x;
      this.lastPointerY = this.y;
      this.lastDirX = 0;
      this.shakeFlips = 0;
      this.shakeSpeedSum = 0;
      this.shakeDecay = 0;
      this.shakeCooldown = 0;
      this.onSound = opts.onSound || (() => {});
      this.followOffset = opts.followOffset || { x: 0, y: 0 };
    }

    setTarget(x, y, nowDt = 0.016) {
      const dx = x - this.lastPointerX;
      const dy = y - this.lastPointerY;
      const dist = Math.hypot(dx, dy);
      this.lastPointerX = x;
      this.lastPointerY = y;
      this.tx = x + this.followOffset.x;
      this.ty = y + this.followOffset.y;

      if (dist > 2) {
        if (this.clip === "sleep" && !this.oneShot) {
          this.trigger("wake_up");
        }
        this.idleSeconds = 0;
        this.forcedState = null;

        // Shake detection: count rapid horizontal direction reversals
        const dirX = Math.sign(dx);
        if (dirX !== 0 && this.lastDirX !== 0 && dirX !== this.lastDirX && Math.abs(dx) > 6) {
          this.shakeFlips += 1;
          this.shakeSpeedSum += dist / Math.max(nowDt, 0.008);
          this.shakeDecay = 0.55;
        }
        if (dirX !== 0 && Math.abs(dx) > 4) this.lastDirX = dirX;

        if (this.shakeCooldown <= 0 && this.shakeFlips >= 5) {
          const avgSpeed = this.shakeSpeedSum / this.shakeFlips;
          this.shakeFlips = 0;
          this.shakeSpeedSum = 0;
          if (avgSpeed > 1850) {
            this.trigger("dizzy");
            this.shakeCooldown = 2.0;
          } else {
            this.trigger("purr", 1.8);
            this.shakeCooldown = 1.6;
          }
        }
      }
    }

    trigger(clipId, customDuration = null) {
      const meta = CLIP_BY_ID[clipId];
      if (!meta) return;
      this.forcedState = null;
      this.idleSeconds = 0;

      if (clipId === "loading" || clipId === "sleep" || clipId === "sit") {
        this.oneShot = null;
        this.forcedState = clipId;
        this.clip = clipId;
        this.clipTime = 0;
      } else {
        this.oneShot = {
          clip: clipId,
          duration: customDuration || meta.duration,
          elapsed: 0,
        };
        this.clip = clipId;
        this.clipTime = 0;
      }

      // Trigger corresponding sound
      if (clipId === "paw_left") this.onSound("swat", -1);
      else if (clipId === "paw_right") this.onSound("swat", 1);
      else if (clipId === "pounce") this.onSound("pounce");
      else if (clipId === "meow") this.onSound("meow");
      else if (clipId === "purr") this.onSound("purr");
      else if (clipId === "dizzy") this.onSound("dizzy");
      else if (clipId === "roll") this.onSound("roll");
      else if (clipId === "wake_up") this.onSound("chirp");
    }

    update(dtRaw) {
      const dt = clamp(dtRaw, 0.001, 0.05);

      if (this.shakeCooldown > 0) this.shakeCooldown -= dt;
      if (this.shakeDecay > 0) {
        this.shakeDecay -= dt;
        if (this.shakeDecay <= 0) {
          this.shakeFlips = 0;
          this.shakeSpeedSum = 0;
        }
      }

      // Smoothly chase pointer
      const dx = this.tx - this.x;
      const dy = this.ty - this.y;
      const dist = Math.hypot(dx, dy);

      const immobilized =
        this.oneShot && (this.oneShot.clip === "dizzy" || this.oneShot.clip === "stretch");

      if (!immobilized && dist > 1.5) {
        const followRate = dist > 140 ? 11.5 : 8.5;
        const step = 1 - Math.exp(-followRate * dt);
        const nx = this.x + dx * step;
        const ny = this.y + dy * step;
        this.vx = (nx - this.x) / dt;
        this.vy = (ny - this.y) / dt;
        this.x = nx;
        this.y = ny;
      } else {
        this.vx *= Math.exp(-14 * dt);
        this.vy *= Math.exp(-14 * dt);
      }

      const speed = Math.hypot(this.vx, this.vy);

      // Update facing yaw toward movement direction
      if (speed > 28 && !immobilized) {
        const desiredYaw = Math.atan2(this.vx, this.vy);
        this.yaw = wrapAngle(this.yaw + wrapAngle(desiredYaw - this.yaw) * (1 - Math.exp(-13 * dt)));
      }

      // Decide active clip
      if (this.oneShot) {
        this.oneShot.elapsed += dt;
        this.clip = this.oneShot.clip;
        this.clipTime = this.oneShot.elapsed;
        if (this.oneShot.elapsed >= this.oneShot.duration) {
          const finished = this.oneShot.clip;
          this.oneShot = null;
          if (finished === "lie_down") {
            this.forcedState = "sleep";
            this.clip = "sleep";
            this.clipTime = 0;
          }
        }
      } else if (this.dragging) {
        this.clip = "drag";
        this.clipTime += dt;
      } else if (speed > 340) {
        this.clip = "run";
        this.clipTime += dt * clamp(speed / 360, 0.9, 1.8);
        this.idleSeconds = 0;
      } else if (speed > 26) {
        this.clip = "walk";
        this.clipTime += dt * clamp(speed / 155, 0.7, 1.7);
        this.idleSeconds = 0;
      } else if (this.forcedState) {
        this.clip = this.forcedState;
        this.clipTime += dt;
      } else {
        this.idleSeconds += dt;
        if (this.idleSeconds < 3.6) {
          this.clip = "idle";
        } else if (this.idleSeconds < 10.0) {
          this.clip = "sit";
        } else if (this.clip !== "sleep") {
          this.oneShot = { clip: "lie_down", duration: CLIP_BY_ID.lie_down.duration, elapsed: 0 };
          this.clip = "lie_down";
          this.clipTime = 0;
        }
        this.clipTime += dt;
      }

      const meta = CLIP_BY_ID[this.clip] || CLIP_BY_ID.idle;
      const u = meta.loop
        ? (this.clipTime / meta.duration) % 1
        : clamp(this.clipTime / meta.duration, 0, 0.999);

      const targetPose = evalClip(this.clip, u);

      // Apply smooth pet orientation (preserving dizzy/roll internal root yaw offset)
      targetPose.root.yaw = wrapAngle(this.yaw + targetPose.root.yaw);

      // Subtle eye tracking toward cursor
      if (this.clip === "idle" || this.clip === "sit") {
        targetPose.eyes.lookX = clamp((this.tx - this.x) / 80, -0.5, 0.5);
        targetPose.eyes.lookY = clamp(-(this.ty - this.y) / 80, -0.4, 0.4);
      }

      // Crossfade pose smoothly
      const blend = 1 - Math.exp(-17 * dt);
      this.pose = lerpPose(this.pose, targetPose, blend);
      return this.pose;
    }
  }

  global.NekoAnim = {
    CLIPS,
    CLIP_BY_ID,
    evalClip,
    PetBrain,
  };
})(window);
