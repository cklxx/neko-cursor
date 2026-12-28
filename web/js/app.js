/**
 * NekoCursor — Main Web Application (Playground + Yarn Physics + Sprite Sheet + Download Hero)
 * MIT License
 */
(function () {
  "use strict";

  const { PET_CATALOG, PET_BY_ID, clamp, lerp } = window.NekoRig;
  const { CLIPS, CLIP_BY_ID, evalClip, PetBrain } = window.NekoAnim;
  const { drawPet } = window.NekoRenderer;
  const audio = new window.NekoAudio();

  const state = {
    view: "play",
    petId: "black",
    cursorScale: 1.0,
    customAvatar: null,
    // Sheet inspector state
    sheetClip: "walk",
    sheetPlaying: true,
    sheetFrame: 0,
    sheetTime: 0,
    sheetDir: -Math.PI * 0.5, // Facing left by default so walk profile shines
    sheetSpeed: 1,
    showBones: false,
  };

  // DOM refs (all hoisted before init calls!)
  const stageCanvas = document.getElementById("stage-canvas");
  const stageCtx = stageCanvas.getContext("2d");
  const cursorDot = document.getElementById("cursor-dot");
  const desktopFile = document.getElementById("desktop-file");
  const petPicker = document.getElementById("pet-picker");
  const actionDock = document.getElementById("action-dock");
  const sheetStage = document.getElementById("sheet-stage");
  const sheetStageCtx = sheetStage.getContext("2d");
  const sheetMini = document.getElementById("sheet-mini");
  const sheetMiniCtx = sheetMini.getContext("2d");
  const clipPills = document.getElementById("clip-pills");
  const frameScrub = document.getElementById("frame-scrub");
  const frameLabel = document.getElementById("frame-label");
  const dirGrid = document.getElementById("dir-grid");
  const filmstripsEl = document.getElementById("filmstrips");
  const dlCanvas = document.getElementById("dl-canvas");
  const dlCtx = dlCanvas.getContext("2d");

  // Interactive Yarn Ball with trailing cord
  const yarn = {
    x: window.innerWidth * 0.72,
    y: window.innerHeight * 0.68,
    vx: 0,
    vy: 0,
    r: 18,
    rot: 0,
    dragging: false,
    cord: Array.from({ length: 10 }, (_, i) => ({
      x: window.innerWidth * 0.72 + i * 7,
      y: window.innerHeight * 0.68 + i * 2,
    })),
  };

  // Interactive Pet Brain
  const brain = new PetBrain({
    x: window.innerWidth * 0.5,
    y: window.innerHeight * 0.48,
    followOffset: { x: 0, y: 12 },
    onSound: (kind, arg) => {
      const pet = PET_BY_ID[state.petId];
      const pitch = pet ? pet.pitch : 1.0;
      if (kind === "meow") audio.playMeow(pitch);
      else if (kind === "purr") audio.playPurr();
      else if (kind === "swat") audio.playSwat(arg);
      else if (kind === "pounce") audio.playPounce();
      else if (kind === "dizzy") audio.playDizzy();
      else if (kind === "roll") audio.playRoll();
      else if (kind === "chirp") audio.playChirp(pitch);
    },
  });

  // Resize full-viewport play canvas with HiDPI
  function resizeStage() {
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    stageCanvas.width = Math.floor(window.innerWidth * dpr);
    stageCanvas.height = Math.floor(window.innerHeight * dpr);
    stageCtx.setTransform(dpr, 0, 0, dpr, 0, 0);
  }
  resizeStage();
  window.addEventListener("resize", resizeStage);

  // Build Pet Picker (9 unlocked pets rendered on tiny canvases!)
  function renderPetAvatars() {
    petPicker.innerHTML = "";
    const restPose = evalClip("sit", 0.25);
    restPose.root.yaw = 0.25;
    for (const pet of PET_CATALOG) {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "pet-btn" + (pet.id === state.petId ? " active" : "");
      btn.title = `${pet.name} (${pet.enName})`;
      btn.dataset.petId = pet.id;
      const cv = document.createElement("canvas");
      cv.width = 68;
      cv.height = 68;
      const c = cv.getContext("2d");
      drawPet(c, restPose, pet, 34, 54, 0.56, { shadow: false, dropShadow: false, fx: false, outlineWidth: 3.8 });
      btn.appendChild(cv);
      btn.addEventListener("click", () => {
        state.petId = pet.id;
        petPicker.querySelectorAll(".pet-btn").forEach((el) => el.classList.toggle("active", el.dataset.petId === pet.id));
        brain.trigger("meow");
        rebuildDockThumbs();
        rebuildFilmstrips();
      });
      petPicker.appendChild(btn);
    }
  }
  renderPetAvatars();

  // Build Action Dock in Play mode
  const DOCK_ACTIONS = [
    { id: "walk", label: "Move", clip: "walk", run: () => { brain.setTarget(window.innerWidth * 0.35 + Math.random() * window.innerWidth * 0.3, window.innerHeight * 0.35 + Math.random() * window.innerHeight * 0.25); } },
    { id: "paw_left", label: "Left click", clip: "paw_left", run: () => brain.trigger("paw_left") },
    { id: "paw_right", label: "Right click", clip: "paw_right", run: () => brain.trigger("paw_right") },
    { id: "pounce", label: "Middle click", clip: "pounce", run: () => brain.trigger("pounce") },
    { id: "drag", label: "Drag yarn", clip: "drag", run: () => {
      brain.setTarget(yarn.x, yarn.y);
      yarn.vx = (Math.random() - 0.5) * 420;
      yarn.vy = -180 - Math.random() * 140;
      brain.trigger("paw_left");
    }},
    { id: "loading", label: "Loading", clip: "loading", run: () => brain.trigger("loading") },
    { id: "roll", label: "Scroll", clip: "roll", run: () => brain.trigger("roll") },
    { id: "meow", label: "Meow", clip: "meow", run: () => brain.trigger("meow") },
    { id: "purr", label: "Purr", clip: "purr", run: () => brain.trigger("purr", 1.8) },
    { id: "dizzy", label: "Dizzy", clip: "dizzy", run: () => brain.trigger("dizzy") },
    { id: "stretch", label: "Stretch", clip: "stretch", run: () => brain.trigger("stretch") },
    { id: "sleep", label: "Sleep", clip: "sleep", run: () => brain.trigger("sleep") },
  ];

  const dockCanvases = [];
  function rebuildDockThumbs() {
    actionDock.innerHTML = "";
    dockCanvases.length = 0;
    for (const item of DOCK_ACTIONS) {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "dock-item";
      btn.dataset.clip = item.clip;
      const cv = document.createElement("canvas");
      cv.width = 96;
      cv.height = 88;
      const sp = document.createElement("span");
      sp.textContent = item.label;
      btn.appendChild(cv);
      btn.appendChild(sp);
      btn.addEventListener("click", (e) => {
        e.stopPropagation();
        item.run();
      });
      actionDock.appendChild(btn);
      dockCanvases.push({ item, cv, ctx: cv.getContext("2d"), btn });
    }
  }
  rebuildDockThumbs();

  // Custom Avatar Upload
  const avatarInput = document.getElementById("avatar-input");
  const avatarClear = document.getElementById("avatar-clear");
  const avatarLabel = document.getElementById("avatar-btn-label");
  avatarInput.addEventListener("change", (e) => {
    const file = e.target.files && e.target.files[0];
    if (!file) return;
    const url = URL.createObjectURL(file);
    const img = new Image();
    img.onload = () => {
      state.customAvatar = img;
      avatarClear.hidden = false;
      avatarLabel.textContent = "已换头像";
      brain.trigger("meow");
      rebuildFilmstrips();
    };
    img.src = url;
  });
  avatarClear.addEventListener("click", () => {
    state.customAvatar = null;
    avatarInput.value = "";
    avatarClear.hidden = true;
    avatarLabel.textContent = "换头像";
    rebuildFilmstrips();
  });

  // Sound toggle & Size controls
  const btnSound = document.getElementById("btn-sound");
  btnSound.addEventListener("click", () => {
    audio.enabled = !audio.enabled;
    btnSound.classList.toggle("active", audio.enabled);
    btnSound.setAttribute("aria-pressed", String(audio.enabled));
    if (audio.enabled) audio.playChirp(PET_BY_ID[state.petId].pitch);
  });

  document.querySelectorAll(".size-pills .pill").forEach((btn) => {
    btn.addEventListener("click", () => {
      state.cursorScale = parseFloat(btn.dataset.size) || 1.0;
      document.querySelectorAll(".size-pills .pill").forEach((b) => b.classList.toggle("active", b === btn));
    });
  });

  // View Switching
  function setView(view) {
    state.view = view;
    document.body.classList.toggle("mode-play", view === "play");
    document.documentElement.classList.toggle("live-cursor", view === "play");
    cursorDot.hidden = view !== "play";
    stageCanvas.hidden = view !== "play";

    document.getElementById("view-play").hidden = view !== "play";
    document.getElementById("view-sheet").hidden = view !== "sheet";
    document.getElementById("view-download").hidden = view !== "download";

    document.querySelectorAll(".tab").forEach((t) => {
      const act = t.dataset.view === view;
      t.classList.toggle("active", act);
      t.setAttribute("aria-selected", String(act));
    });

    if (view === "sheet") {
      rebuildFilmstrips();
    }
  }

  document.querySelectorAll(".tab").forEach((tab) => {
    tab.addEventListener("click", () => {
      const v = tab.dataset.view;
      if (location.hash !== "#" + v) history.replaceState(null, "", "#" + v);
      setView(v);
    });
  });

  window.addEventListener("hashchange", () => {
    const h = location.hash.replace("#", "");
    if (["play", "sheet", "download"].includes(h)) setView(h);
  });

  // Pointer & Mouse Interactions in Play Mode
  let draggingFile = false;
  let fileOffset = { x: 0, y: 0 };

  desktopFile.addEventListener("pointerdown", (e) => {
    if (e.button !== 0) return;
    e.stopPropagation();
    draggingFile = true;
    const rect = desktopFile.getBoundingClientRect();
    fileOffset.x = e.clientX - rect.left;
    fileOffset.y = e.clientY - rect.top;
    brain.dragging = true;
  });

  desktopFile.addEventListener("dblclick", (e) => {
    e.stopPropagation();
    brain.trigger("meow");
  });

  window.addEventListener("pointermove", (e) => {
    if (state.view !== "play") return;
    cursorDot.style.transform = `translate3d(${e.clientX}px, ${e.clientY}px, 0)`;
    brain.setTarget(e.clientX, e.clientY);

    if (yarn.dragging) {
      yarn.vx = (e.clientX - yarn.x) * 18;
      yarn.vy = (e.clientY - yarn.y) * 18;
      yarn.x = e.clientX;
      yarn.y = e.clientY;
    }

    if (draggingFile) {
      desktopFile.style.right = "auto";
      desktopFile.style.left = `${clamp(e.clientX - fileOffset.x, 8, window.innerWidth - 76)}px`;
      desktopFile.style.top = `${clamp(e.clientY - fileOffset.y, 70, window.innerHeight - 130)}px`;
    }
  });

  window.addEventListener("pointerdown", (e) => {
    if (state.view !== "play") return;
    // Check if clicking yarn ball
    const dy = Math.hypot(e.clientX - yarn.x, e.clientY - yarn.y);
    if (e.button === 0 && dy < yarn.r + 14) {
      yarn.dragging = true;
      brain.dragging = true;
      audio.playSwat(-1);
      return;
    }

    // Ignore triggers when clicking top bar buttons
    if (e.target.closest(".topbar") || e.target.closest(".action-dock")) return;

    if (e.button === 0) brain.trigger("paw_left");
    else if (e.button === 2) brain.trigger("paw_right");
    else if (e.button === 1) {
      e.preventDefault();
      brain.trigger("pounce");
    }
  });

  window.addEventListener("pointerup", () => {
    yarn.dragging = false;
    draggingFile = false;
    brain.dragging = false;
  });

  window.addEventListener("contextmenu", (e) => {
    if (state.view === "play" && !e.target.closest(".topbar")) {
      e.preventDefault();
    }
  });

  let scrollCooldown = 0;
  window.addEventListener("wheel", () => {
    if (state.view !== "play") return;
    if (scrollCooldown <= 0) {
      brain.trigger("roll");
      scrollCooldown = 0.7;
    }
  }, { passive: true });

  // Update & draw yarn ball physics
  function updateAndDrawYarn(ctx, dt) {
    if (!yarn.dragging) {
      // Cat gently bats yarn when close!
      const dx = yarn.x - brain.x;
      const dy = yarn.y - (brain.y - 8);
      const d = Math.hypot(dx, dy);
      if (d < yarn.r + 24 && d > 0.1) {
        const push = (yarn.r + 24 - d) * 16;
        yarn.vx += (dx / d) * push + brain.vx * 0.18;
        yarn.vy += (dy / d) * push + brain.vy * 0.18;
      }

      yarn.x += yarn.vx * dt;
      yarn.y += yarn.vy * dt;
      const damp = Math.exp(-3.5 * dt);
      yarn.vx *= damp;
      yarn.vy *= damp;
      yarn.rot += (yarn.vx * 0.025) * dt;

      // Soft viewport bounds
      const minX = 36, maxX = window.innerWidth - 36;
      const minY = 92, maxY = window.innerHeight - 115;
      if (yarn.x < minX) { yarn.x = minX; yarn.vx = Math.abs(yarn.vx) * 0.7; }
      if (yarn.x > maxX) { yarn.x = maxX; yarn.vx = -Math.abs(yarn.vx) * 0.7; }
      if (yarn.y < minY) { yarn.y = minY; yarn.vy = Math.abs(yarn.vy) * 0.7; }
      if (yarn.y > maxY) { yarn.y = maxY; yarn.vy = -Math.abs(yarn.vy) * 0.7; }
    }

    // Update cord trail
    yarn.cord[0].x = yarn.x;
    yarn.cord[0].y = yarn.y + yarn.r * 0.6;
    for (let i = 1; i < yarn.cord.length; i++) {
      const prev = yarn.cord[i - 1];
      const cur = yarn.cord[i];
      const dx = cur.x - prev.x;
      const dy = cur.y - prev.y;
      const d = Math.hypot(dx, dy) || 1;
      const seg = 7.5;
      if (d > seg) {
        cur.x = prev.x + (dx / d) * seg;
        cur.y = prev.y + (dy / d) * seg;
      }
    }

    // Draw cord
    ctx.save();
    ctx.beginPath();
    yarn.cord.forEach((pt, idx) => {
      if (idx === 0) ctx.moveTo(pt.x, pt.y);
      else ctx.lineTo(pt.x, pt.y);
    });
    ctx.strokeStyle = "#FAF9F5";
    ctx.lineWidth = 6.5;
    ctx.lineCap = "round";
    ctx.lineJoin = "round";
    ctx.stroke();
    ctx.strokeStyle = "#D8A12F";
    ctx.lineWidth = 2.6;
    ctx.stroke();

    // Draw yarn ball sticker
    ctx.translate(yarn.x, yarn.y);
    // Shadow
    ctx.fillStyle = "rgba(0,0,0,0.12)";
    ctx.beginPath();
    ctx.ellipse(0, yarn.r * 0.78, yarn.r * 0.95, yarn.r * 0.38, 0, 0, Math.PI * 2);
    ctx.fill();

    // White sticker rim
    ctx.fillStyle = "#FAF9F5";
    ctx.beginPath();
    ctx.arc(0, 0, yarn.r + 3.2, 0, Math.PI * 2);
    ctx.fill();

    ctx.rotate(yarn.rot);
    ctx.fillStyle = "#E6AD33";
    ctx.beginPath();
    ctx.arc(0, 0, yarn.r, 0, Math.PI * 2);
    ctx.fill();

    // Yarn strand grooves
    ctx.strokeStyle = "#B88118";
    ctx.lineWidth = 1.7;
    ctx.beginPath();
    ctx.arc(-4, -3, yarn.r * 0.75, -0.8, 1.4);
    ctx.stroke();
    ctx.beginPath();
    ctx.arc(5, 4, yarn.r * 0.7, 2.1, 4.3);
    ctx.stroke();
    ctx.beginPath();
    ctx.arc(-1, 6, yarn.r * 0.65, -2.5, -0.5);
    ctx.stroke();
    ctx.restore();
  }

  // =========================================================================
  // SPRITE SHEET & BONE MECHANISM INSPECTOR
  // =========================================================================

  // Build clip buttons
  function buildClipPills() {
    clipPills.innerHTML = "";
    for (const c of CLIPS) {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "clip-pill" + (c.id === state.sheetClip ? " active" : "");
      btn.textContent = c.label;
      btn.dataset.clip = c.id;
      btn.addEventListener("click", () => {
        state.sheetClip = c.id;
        state.sheetFrame = 0;
        state.sheetTime = 0;
        frameScrub.max = String(c.frames - 1);
        frameScrub.value = "0";
        clipPills.querySelectorAll(".clip-pill").forEach((b) => b.classList.toggle("active", b.dataset.clip === c.id));
      });
      clipPills.appendChild(btn);
    }
  }
  buildClipPills();

  // Build 8-direction compass
  const DIRS = [
    { icon: "↖", yaw: -Math.PI * 0.75 },
    { icon: "↑", yaw: Math.PI },
    { icon: "↗", yaw: Math.PI * 0.75 },
    { icon: "←", yaw: -Math.PI * 0.5 },
    null,
    { icon: "→", yaw: Math.PI * 0.5 },
    { icon: "↙", yaw: -Math.PI * 0.25 },
    { icon: "↓", yaw: 0 },
    { icon: "↘", yaw: Math.PI * 0.25 },
  ];
  DIRS.forEach((d) => {
    if (!d) {
      const dot = document.createElement("span");
      dot.className = "dir-center";
      dot.textContent = "•";
      dirGrid.appendChild(dot);
      return;
    }
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "dir-btn" + (Math.abs(d.yaw - state.sheetDir) < 0.05 ? " active" : "");
    btn.textContent = d.icon;
    btn.addEventListener("click", () => {
      state.sheetDir = d.yaw;
      dirGrid.querySelectorAll(".dir-btn").forEach((b) => b.classList.toggle("active", b === btn));
      rebuildFilmstrips();
    });
    dirGrid.appendChild(btn);
  });

  // Transport controls
  const btnPlay = document.getElementById("btn-play");
  btnPlay.addEventListener("click", () => {
    state.sheetPlaying = !state.sheetPlaying;
    btnPlay.textContent = state.sheetPlaying ? "⏸" : "▶";
  });
  document.getElementById("btn-prev").addEventListener("click", () => {
    state.sheetPlaying = false;
    btnPlay.textContent = "▶";
    const c = CLIP_BY_ID[state.sheetClip];
    state.sheetFrame = (state.sheetFrame - 1 + c.frames) % c.frames;
    frameScrub.value = String(state.sheetFrame);
  });
  document.getElementById("btn-next").addEventListener("click", () => {
    state.sheetPlaying = false;
    btnPlay.textContent = "▶";
    const c = CLIP_BY_ID[state.sheetClip];
    state.sheetFrame = (state.sheetFrame + 1) % c.frames;
    frameScrub.value = String(state.sheetFrame);
  });
  frameScrub.addEventListener("input", () => {
    state.sheetPlaying = false;
    btnPlay.textContent = "▶";
    state.sheetFrame = parseInt(frameScrub.value, 10) || 0;
  });

  document.querySelectorAll("#speed-group .pill").forEach((btn) => {
    btn.addEventListener("click", () => {
      state.sheetSpeed = parseFloat(btn.dataset.speed) || 1;
      document.querySelectorAll("#speed-group .pill").forEach((b) => b.classList.toggle("active", b === btn));
    });
  });

  const btnBones = document.getElementById("btn-bones");
  btnBones.addEventListener("click", () => {
    state.showBones = !state.showBones;
    btnBones.setAttribute("aria-pressed", String(state.showBones));
  });

  // Export transparent PNG Sprite Sheet for active clip!
  document.getElementById("btn-export").addEventListener("click", () => {
    const clip = CLIP_BY_ID[state.sheetClip];
    const cell = 128;
    const out = document.createElement("canvas");
    out.width = cell * clip.frames;
    out.height = cell;
    const oc = out.getContext("2d");
    for (let i = 0; i < clip.frames; i++) {
      const pose = evalClip(clip.id, i / clip.frames);
      pose.root.yaw += state.sheetDir;
      drawPet(oc, pose, state.petId, i * cell + cell / 2, cell * 0.78, 0.92, {
        customAvatar: state.customAvatar,
      });
    }
    const a = document.createElement("a");
    a.download = `nekocursor-${state.petId}-${clip.id}.png`;
    a.href = out.toDataURL("image/png");
    a.click();
  });

  function rebuildFilmstrips() {
    if (state.view !== "sheet") return;
    filmstripsEl.innerHTML = "";
    for (const clip of CLIPS) {
      const row = document.createElement("div");
      row.className = "strip-row";
      const head = document.createElement("div");
      head.className = "strip-head";
      head.innerHTML = `<h3>${clip.label} · ${clip.cn}</h3><span>${clip.frames} frames, ${clip.duration}s</span>`;
      const cv = document.createElement("canvas");
      const cellW = 72;
      const cellH = 82;
      cv.width = cellW * clip.frames;
      cv.height = cellH;
      cv.className = "strip-canvas";
      const c = cv.getContext("2d");
      for (let i = 0; i < clip.frames; i++) {
        const pose = evalClip(clip.id, i / clip.frames);
        pose.root.yaw += state.sheetDir;
        drawPet(c, pose, state.petId, i * cellW + cellW / 2, cellH * 0.76, 0.56, {
          dropShadow: false,
          customAvatar: state.customAvatar,
        });
      }
      cv.addEventListener("click", (e) => {
        const rect = cv.getBoundingClientRect();
        const fx = Math.floor(((e.clientX - rect.left) / rect.width) * clip.frames);
        state.sheetClip = clip.id;
        state.sheetFrame = clamp(fx, 0, clip.frames - 1);
        frameScrub.max = String(clip.frames - 1);
        frameScrub.value = String(state.sheetFrame);
        clipPills.querySelectorAll(".clip-pill").forEach((b) => b.classList.toggle("active", b.dataset.clip === clip.id));
        window.scrollTo({ top: 0, behavior: "smooth" });
      });
      row.appendChild(head);
      row.appendChild(cv);
      filmstripsEl.appendChild(row);
    }
  }

  // Initialize view from URL hash after all controls are built!
  const initialHash = location.hash.replace("#", "");
  if (["play", "sheet", "download"].includes(initialHash)) {
    setView(initialHash);
  } else {
    setView("play");
  }

  // =========================================================================
  // MAIN 60FPS ANIMATION LOOP
  // =========================================================================
  let lastT = performance.now();
  let dockClock = 0;

  function loop(now) {
    const dt = clamp((now - lastT) / 1000, 0.001, 0.05);
    lastT = now;
    dockClock += dt;
    if (scrollCooldown > 0) scrollCooldown -= dt;

    if (state.view === "play") {
      stageCtx.clearRect(0, 0, window.innerWidth, window.innerHeight);

      // Draw Yarn Ball
      updateAndDrawYarn(stageCtx, dt);

      // Update & Draw Live Cursor Pet
      const pose = brain.update(dt);
      drawPet(stageCtx, pose, state.petId, brain.x, brain.y, 0.96 * state.cursorScale, {
        customAvatar: state.customAvatar,
      });

      // Animate Dock Mini-Canvases (20fps throttled or smooth)
      for (const d of dockCanvases) {
        const meta = CLIP_BY_ID[d.item.clip];
        const u = (dockClock / meta.duration) % 1;
        const p = evalClip(d.item.clip, u);
        p.root.yaw += 0.35;
        d.ctx.clearRect(0, 0, 96, 88);
        drawPet(d.ctx, p, state.petId, 48, 68, 0.52, {
          dropShadow: false,
          customAvatar: state.customAvatar,
        });
        d.btn.classList.toggle("active", brain.clip === d.item.clip);
      }
    } else if (state.view === "sheet") {
      const clip = CLIP_BY_ID[state.sheetClip];
      if (state.sheetPlaying) {
        state.sheetTime += dt * state.sheetSpeed;
        state.sheetFrame = Math.floor(((state.sheetTime / clip.duration) % 1) * clip.frames);
        frameScrub.max = String(clip.frames - 1);
        frameScrub.value = String(state.sheetFrame);
      }
      frameLabel.textContent = `Frame ${state.sheetFrame + 1} / ${clip.frames}`;

      const u = state.sheetFrame / clip.frames;
      const pose = evalClip(clip.id, u);
      pose.root.yaw += state.sheetDir;

      // Big turntable stage
      sheetStageCtx.clearRect(0, 0, sheetStage.width, sheetStage.height);
      // Turntable disc
      sheetStageCtx.save();
      sheetStageCtx.fillStyle = "#E1E1DC";
      sheetStageCtx.beginPath();
      sheetStageCtx.ellipse(230, 275, 130, 44, 0, 0, Math.PI * 2);
      sheetStageCtx.fill();
      // Compass tick on turntable
      const tx = 230 + Math.sin(state.sheetDir) * 108;
      const ty = 275 + Math.cos(state.sheetDir) * 34;
      sheetStageCtx.fillStyle = "#E9B53A";
      sheetStageCtx.beginPath();
      sheetStageCtx.arc(tx, ty, 6, 0, Math.PI * 2);
      sheetStageCtx.fill();
      sheetStageCtx.restore();

      drawPet(sheetStageCtx, pose, state.petId, 230, 265, 2.25, {
        showBones: state.showBones,
        customAvatar: state.customAvatar,
      });

      // 1:1 cursor size preview
      sheetMiniCtx.clearRect(0, 0, sheetMini.width, sheetMini.height);
      drawPet(sheetMiniCtx, pose, state.petId, 48, 72, 0.72, {
        dropShadow: false,
        customAvatar: state.customAvatar,
      });
    } else if (state.view === "download") {
      dlCtx.clearRect(0, 0, 520, 520);
      // Warm amber mat ellipse
      dlCtx.fillStyle = "#E2B249";
      dlCtx.beginPath();
      dlCtx.ellipse(260, 365, 195, 76, 0, 0, Math.PI * 2);
      dlCtx.fill();

      const heroPose = evalClip("sit", (dockClock / 4.2) % 1);
      heroPose.root.yaw = -0.32 + Math.sin(dockClock * 0.6) * 0.16;
      drawPet(dlCtx, heroPose, state.petId, 260, 360, 2.9, {
        customAvatar: state.customAvatar,
      });
    }

    requestAnimationFrame(loop);
  }

  requestAnimationFrame(loop);
})();
