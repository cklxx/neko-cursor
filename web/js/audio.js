/**
 * NekoCursor — Procedural Zero-Asset Web Audio Sound Synthesizer
 * MIT License
 */
(function (global) {
  "use strict";

  class NekoAudio {
    constructor() {
      this.ctx = null;
      this.enabled = true;
      this.volume = 0.65;
    }

    _ensure() {
      if (!this.enabled || this.volume <= 0.01) return null;
      if (!this.ctx) {
        const AC = window.AudioContext || window.webkitAudioContext;
        if (!AC) return null;
        this.ctx = new AC();
      }
      if (this.ctx.state === "suspended") {
        this.ctx.resume().catch(() => {});
      }
      return this.ctx;
    }

    playMeow(pitchMul = 1.0) {
      const ctx = this._ensure();
      if (!ctx) return;
      const now = ctx.currentTime;
      const dur = 0.36;

      const osc = ctx.createOscillator();
      const osc2 = ctx.createOscillator();
      const filter = ctx.createBiquadFilter();
      const gain = ctx.createGain();

      osc.type = "triangle";
      osc2.type = "sawtooth";

      const base = 520 * pitchMul;
      osc.frequency.setValueAtTime(base * 0.88, now);
      osc.frequency.exponentialRampToValueAtTime(base * 1.48, now + 0.11);
      osc.frequency.exponentialRampToValueAtTime(base * 1.32, now + 0.22);
      osc.frequency.exponentialRampToValueAtTime(base * 0.78, now + dur);

      osc2.frequency.setValueAtTime(base * 1.76, now);
      osc2.frequency.exponentialRampToValueAtTime(base * 2.96, now + 0.11);
      osc2.frequency.exponentialRampToValueAtTime(base * 1.56, now + dur);

      const mix2 = ctx.createGain();
      mix2.gain.value = 0.16;

      filter.type = "bandpass";
      filter.frequency.setValueAtTime(1100 * pitchMul, now);
      filter.frequency.exponentialRampToValueAtTime(1750 * pitchMul, now + 0.13);
      filter.frequency.exponentialRampToValueAtTime(950 * pitchMul, now + dur);
      filter.Q.value = 2.4;

      const peak = 0.22 * this.volume;
      gain.gain.setValueAtTime(0.0001, now);
      gain.gain.linearRampToValueAtTime(peak, now + 0.045);
      gain.gain.setValueAtTime(peak * 0.88, now + 0.21);
      gain.gain.exponentialRampToValueAtTime(0.0001, now + dur);

      osc.connect(filter);
      osc2.connect(mix2);
      mix2.connect(filter);
      filter.connect(gain);
      gain.connect(ctx.destination);

      osc.start(now);
      osc2.start(now);
      osc.stop(now + dur + 0.02);
      osc2.stop(now + dur + 0.02);
    }

    playPurr() {
      const ctx = this._ensure();
      if (!ctx) return;
      const now = ctx.currentTime;
      const dur = 0.85;

      const osc = ctx.createOscillator();
      const lfo = ctx.createOscillator();
      const lfoGain = ctx.createGain();
      const filter = ctx.createBiquadFilter();
      const gain = ctx.createGain();

      osc.type = "sawtooth";
      osc.frequency.setValueAtTime(54, now);
      lfo.type = "sine";
      lfo.frequency.setValueAtTime(25, now);
      lfoGain.gain.setValueAtTime(0.06 * this.volume, now);

      filter.type = "lowpass";
      filter.frequency.setValueAtTime(210, now);

      gain.gain.setValueAtTime(0.0001, now);
      gain.gain.linearRampToValueAtTime(0.14 * this.volume, now + 0.15);
      gain.gain.setValueAtTime(0.12 * this.volume, now + dur - 0.2);
      gain.gain.exponentialRampToValueAtTime(0.0001, now + dur);

      lfo.connect(lfoGain);
      lfoGain.connect(gain.gain);
      osc.connect(filter);
      filter.connect(gain);
      gain.connect(ctx.destination);

      osc.start(now);
      lfo.start(now);
      osc.stop(now + dur + 0.02);
      lfo.stop(now + dur + 0.02);
    }

    playSwat(side = 0) {
      const ctx = this._ensure();
      if (!ctx) return;
      const now = ctx.currentTime;
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = "sine";
      const startF = side < 0 ? 290 : 340;
      osc.frequency.setValueAtTime(startF, now);
      osc.frequency.exponentialRampToValueAtTime(95, now + 0.065);

      gain.gain.setValueAtTime(0.0001, now);
      gain.gain.linearRampToValueAtTime(0.16 * this.volume, now + 0.008);
      gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.075);

      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(now);
      osc.stop(now + 0.08);
    }

    playPounce() {
      const ctx = this._ensure();
      if (!ctx) return;
      const now = ctx.currentTime;
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = "triangle";
      osc.frequency.setValueAtTime(220, now);
      osc.frequency.exponentialRampToValueAtTime(480, now + 0.12);
      osc.frequency.exponentialRampToValueAtTime(110, now + 0.26);

      gain.gain.setValueAtTime(0.0001, now);
      gain.gain.linearRampToValueAtTime(0.17 * this.volume, now + 0.02);
      gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.28);

      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(now);
      osc.stop(now + 0.3);
    }

    playDizzy() {
      const ctx = this._ensure();
      if (!ctx) return;
      const now = ctx.currentTime;
      const osc = ctx.createOscillator();
      const lfo = ctx.createOscillator();
      const lfoG = ctx.createGain();
      const gain = ctx.createGain();

      osc.type = "sine";
      osc.frequency.setValueAtTime(640, now);
      osc.frequency.exponentialRampToValueAtTime(260, now + 0.55);

      lfo.frequency.value = 14;
      lfoG.gain.value = 65;
      lfo.connect(lfoG);
      lfoG.connect(osc.frequency);

      gain.gain.setValueAtTime(0.0001, now);
      gain.gain.linearRampToValueAtTime(0.14 * this.volume, now + 0.03);
      gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.58);

      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(now);
      lfo.start(now);
      osc.stop(now + 0.6);
      lfo.stop(now + 0.6);
    }

    playRoll() {
      const ctx = this._ensure();
      if (!ctx) return;
      const now = ctx.currentTime;
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = "sine";
      osc.frequency.setValueAtTime(280, now);
      osc.frequency.exponentialRampToValueAtTime(560, now + 0.18);
      osc.frequency.exponentialRampToValueAtTime(340, now + 0.34);

      gain.gain.setValueAtTime(0.0001, now);
      gain.gain.linearRampToValueAtTime(0.12 * this.volume, now + 0.03);
      gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.36);

      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(now);
      osc.stop(now + 0.38);
    }

    playChirp(pitchMul = 1.0) {
      const ctx = this._ensure();
      if (!ctx) return;
      const now = ctx.currentTime;
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = "sine";
      osc.frequency.setValueAtTime(520 * pitchMul, now);
      osc.frequency.exponentialRampToValueAtTime(980 * pitchMul, now + 0.13);

      gain.gain.setValueAtTime(0.0001, now);
      gain.gain.linearRampToValueAtTime(0.14 * this.volume, now + 0.02);
      gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.16);

      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(now);
      osc.stop(now + 0.18);
    }
  }

  global.NekoAudio = NekoAudio;
})(window);
