/**
 * NekoCursor — Die-cut Sticker 2.5D Canvas2D Renderer + Bones Inspector + FX
 * Unified seamless limbs, 3D volumetric ears, zero-banding smooth tail!
 * MIT License
 */
(function (global) {
  "use strict";

  const { project, lerp, clamp, PET_BY_ID, solveSkeleton } = global.NekoRig;
  const STICKER_WHITE = "#FAF9F5";

  // Helper: draw a rounded tapered capsule between 2D points p0(r0) and p1(r1)
  function fillCapsule(ctx, x0, y0, r0, x1, y1, r1) {
    const dx = x1 - x0;
    const dy = y1 - y0;
    const d = Math.hypot(dx, dy);
    if (d < 0.001 || d <= Math.abs(r0 - r1)) {
      const r = Math.max(r0, r1);
      ctx.beginPath();
      ctx.arc(r0 >= r1 ? x0 : x1, r0 >= r1 ? y0 : y1, r, 0, Math.PI * 2);
      ctx.fill();
      return;
    }
    const baseA = Math.atan2(dy, dx);
    const cosT = clamp((r0 - r1) / d, -1, 1);
    const spread = Math.acos(cosT);
    const a1 = baseA + spread;
    const a2 = baseA - spread;

    ctx.beginPath();
    ctx.arc(x0, y0, r0, a1, a2 + Math.PI * 2, false);
    ctx.arc(x1, y1, r1, a2, a1, false);
    ctx.closePath();
    ctx.fill();
  }

  // Compute 2D convex hull (Monotone Chain) for 3D volumetric ear silhouette
  function convexHull2D(pts) {
    const sorted = pts.slice().sort((a, b) => (a.x !== b.x ? a.x - b.x : a.y - b.y));
    const cross2 = (o, a, b) => (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);
    const lower = [];
    for (const p of sorted) {
      while (lower.length >= 2 && cross2(lower[lower.length - 2], lower[lower.length - 1], p) <= 0) {
        lower.pop();
      }
      lower.push(p);
    }
    const upper = [];
    for (let i = sorted.length - 1; i >= 0; i--) {
      const p = sorted[i];
      while (upper.length >= 2 && cross2(upper[upper.length - 2], upper[upper.length - 1], p) <= 0) {
        upper.pop();
      }
      upper.push(p);
    }
    upper.pop();
    lower.pop();
    return lower.concat(upper);
  }

  function fillRoundedPolygon(ctx, pts, expand = 0) {
    if (pts.length < 3) return;
    ctx.beginPath();
    ctx.moveTo(pts[0].x, pts[0].y);
    for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i].x, pts[i].y);
    ctx.closePath();
    ctx.lineJoin = "round";
    ctx.lineCap = "round";
    if (expand > 0) {
      ctx.lineWidth = expand * 2;
      ctx.stroke();
    }
    ctx.fill();
  }

  function drawEllipse(ctx, cx, cy, rx, ry, rot, fill, stroke, lineWidth = 0) {
    ctx.save();
    ctx.translate(cx, cy);
    ctx.rotate(rot);
    ctx.beginPath();
    ctx.ellipse(0, 0, Math.max(0.5, rx), Math.max(0.5, ry), 0, 0, Math.PI * 2);
    if (stroke && lineWidth > 0) {
      ctx.strokeStyle = stroke;
      ctx.lineWidth = lineWidth;
      ctx.stroke();
    }
    if (fill) {
      ctx.fillStyle = fill;
      ctx.fill();
    }
    ctx.restore();
  }

  // Draw an entire unified smooth tail (zero internal seam lines!)
  function drawTailChain(ctx, tPts, expand = 0) {
    if (tPts.length === 1) {
      ctx.beginPath();
      ctx.arc(tPts[0].x, tPts[0].y, tPts[0].r + expand, 0, Math.PI * 2);
      ctx.fill();
      return;
    }
    for (let i = 0; i < tPts.length - 1; i++) {
      const a = tPts[i];
      const b = tPts[i + 1];
      fillCapsule(ctx, a.x, a.y, a.r + expand, b.x, b.y, b.r + expand);
    }
  }

  // Draw an entire unified 2-segment leg (zero knee seam!)
  function drawLegChain(ctx, leg, expand = 0) {
    fillCapsule(ctx, leg.pH.x, leg.pH.y, leg.rUpper + expand, leg.pK.x, leg.pK.y, leg.rKnee + expand);
    fillCapsule(ctx, leg.pK.x, leg.pK.y, leg.rKnee + expand, leg.pP.x, leg.pP.y, leg.rPaw + expand);
  }

  // Draw an entire unified torso (pelvis -> mid -> chest -> neck)
  function drawTorsoChain(ctx, torso, expand = 0) {
    fillCapsule(ctx, torso.pPel.x, torso.pPel.y, torso.rPel + expand, torso.pMid.x, torso.pMid.y, torso.rMid + expand);
    fillCapsule(ctx, torso.pMid.x, torso.pMid.y, torso.rMid + expand, torso.pCh.x, torso.pCh.y, torso.rCh + expand);
    fillCapsule(ctx, torso.pCh.x, torso.pCh.y, torso.rCh * 0.9 + expand, torso.pNk.x, torso.pNk.y, torso.rNk + expand);
  }

  function drawEarGeom(ctx, ear, expand = 0) {
    if (ear.kind === "round") {
      ctx.beginPath();
      ctx.arc(ear.c.x, ear.c.y, ear.r + expand, 0, Math.PI * 2);
      ctx.fill();
    } else if (ear.kind === "bunny") {
      fillCapsule(ctx, ear.b.x, ear.b.y, ear.rBase + expand, ear.m.x, ear.m.y, ear.rBase * 0.92 + expand);
      fillCapsule(ctx, ear.m.x, ear.m.y, ear.rBase * 0.92 + expand, ear.t.x, ear.t.y, ear.rTip + expand);
    } else {
      fillRoundedPolygon(ctx, ear.hull, 3.4 + expand);
    }
  }

  function buildCompositeGroups(skel, spec) {
    const bs = skel.bodyScale;
    const groups = [];

    // 1. Tail group (drawn as one seamless unit!)
    const tPts = skel.tailPoints.map((tp) => ({ ...project(tp.p), r: tp.r }));
    const tailAvgDepth = tPts.reduce((s, q) => s + q.depth, 0) / tPts.length;
    groups.push({ kind: "tail", depth: tailAvgDepth - 1.2, tPts });

    // 2. Torso group (drawn as one seamless unit!)
    const pPel = project(skel.pelvis);
    const pMid = project(skel.mid);
    const pCh = project(skel.chest);
    const pNk = project(skel.neck);
    groups.push({
      kind: "torso",
      depth: (pPel.depth + pMid.depth + pCh.depth) / 3,
      pPel,
      pMid,
      pCh,
      pNk,
      rPel: 15.6 * bs,
      rMid: 16.4 * bs,
      rCh: 15.2 * bs,
      rNk: 11.4 * bs,
    });

    // 3. Four unified Leg groups
    for (const leg of skel.legs) {
      const pH = project(leg.hip);
      const pK = project(leg.knee);
      const pP = project(leg.paw);
      groups.push({
        kind: "leg",
        legId: leg.id,
        front: leg.front,
        side: leg.side,
        depth: (pH.depth * 0.25 + pK.depth * 0.35 + pP.depth * 0.4) + 1.2,
        pH,
        pK,
        pP,
        rUpper: (leg.front ? 6.8 : 8.1) * bs,
        rKnee: (leg.front ? 5.6 : 6.4) * bs,
        rPaw: 5.3 * bs,
      });
    }

    // 4. Unified Head + Ears group (so ears melt smoothly into skull with ZERO inner notch!)
    const [hx, hy, hz] = spec.headScale;
    const pHead = project(skel.headCenter);
    const pRight = project(skel.headPoint(hx, 0, 0));
    const pUp = project(skel.headPoint(0, hy, 0));
    const pFwd = project(skel.headPoint(0, 0, hz));

    const rx = Math.hypot(pRight.x - pHead.x, pRight.y - pHead.y);
    const ry = Math.hypot(pUp.x - pHead.x, pUp.y - pHead.y);
    const rz = Math.hypot(pFwd.x - pHead.x, pFwd.y - pHead.y);
    const headRx = Math.max(rx, rz * 0.9, 19.5);
    const headRy = Math.max(ry, 18.8);
    const headTilt = Math.atan2(pRight.y - pHead.y, pRight.x - pHead.x) * 0.45;

    const projectEar = (ear) => {
      if (ear.kind === "round") {
        const c = project(ear.center);
        return { kind: "round", side: ear.side, c, r: ear.r, depth: c.depth };
      }
      if (ear.kind === "bunny") {
        const b = project(ear.base);
        const m = project(ear.mid);
        const t = project(ear.tip);
        return { kind: "bunny", side: ear.side, b, m, t, rBase: ear.rBase, rTip: ear.rTip, depth: (b.depth + m.depth + t.depth) / 3 };
      }
      const pts = [
        project(ear.baseFrontOuter),
        project(ear.baseBackOuter),
        project(ear.baseInnerFront),
        project(ear.baseInnerBack),
        project(ear.tip),
      ];
      const hull = convexHull2D(pts);
      return {
        kind: "pointed",
        side: ear.side,
        hull,
        bFO: pts[0],
        bIF: pts[2],
        tip: pts[4],
        depth: (pts[0].depth + pts[1].depth + pts[4].depth) / 3,
      };
    };

    const ears = [projectEar(skel.earL), projectEar(skel.earR)].sort((a, b) => a.depth - b.depth);
    groups.push({
      kind: "headGroup",
      depth: pHead.depth + 3.2,
      head: { x: pHead.x, y: pHead.y, rx: headRx, ry: headRy, rot: headTilt },
      ears,
    });

    groups.sort((a, b) => a.depth - b.depth);
    return groups;
  }

  function drawGroupSilhouette(ctx, grp, expand = 0) {
    if (grp.kind === "tail") {
      drawTailChain(ctx, grp.tPts, expand);
    } else if (grp.kind === "torso") {
      drawTorsoChain(ctx, grp, expand);
    } else if (grp.kind === "leg") {
      drawLegChain(ctx, grp, expand);
    } else if (grp.kind === "headGroup") {
      for (const ear of grp.ears) drawEarGeom(ctx, ear, expand);
      drawEllipse(ctx, grp.head.x, grp.head.y, grp.head.rx + expand, grp.head.ry + expand, grp.head.rot, ctx.fillStyle);
    }
  }

  function drawGroupFillAndPattern(ctx, grp, spec, skel) {
    const rimW = 1.05;

    if (grp.kind === "tail") {
      if (spec.rim) {
        ctx.fillStyle = spec.rim;
        drawTailChain(ctx, grp.tPts, rimW);
      }
      const baseCol = spec.pattern === "bunny" ? spec.patchColor : spec.fur;
      ctx.fillStyle = baseCol;
      drawTailChain(ctx, grp.tPts, 0);

      // Tail coat patterns
      if (grp.tPts.length > 1) {
        if (spec.pattern === "tabby") {
          ctx.fillStyle = spec.stripeColor;
          for (let i = 1; i < grp.tPts.length - 1; i += 2) {
            const a = grp.tPts[i], b = grp.tPts[i + 1];
            fillCapsule(ctx, a.x, a.y, a.r * 0.94, b.x, b.y, b.r * 0.94);
          }
        } else if (spec.pattern === "siamese") {
          ctx.fillStyle = spec.pointColor;
          for (let i = Math.max(0, grp.tPts.length - 5); i < grp.tPts.length - 1; i++) {
            const a = grp.tPts[i], b = grp.tPts[i + 1];
            fillCapsule(ctx, a.x, a.y, a.r, b.x, b.y, b.r);
          }
        } else if (spec.pattern === "calico") {
          ctx.fillStyle = spec.patchColor2;
          for (let i = 4; i < grp.tPts.length - 1; i++) {
            const a = grp.tPts[i], b = grp.tPts[i + 1];
            fillCapsule(ctx, a.x, a.y, a.r, b.x, b.y, b.r);
          }
        }
      }
      return;
    }

    if (grp.kind === "torso") {
      ctx.fillStyle = spec.fur;
      drawTorsoChain(ctx, grp, 0);

      // Torso markings
      if (spec.pattern === "tabby") {
        const mx = (grp.pPel.x + grp.pCh.x) * 0.5;
        const my = (grp.pPel.y + grp.pCh.y) * 0.5 - 4;
        drawEllipse(ctx, mx - 4, my, 3.6, 8.5, 0.2, spec.stripeColor);
        drawEllipse(ctx, mx + 5, my - 1, 3.4, 8.0, -0.15, spec.stripeColor);
      } else if (spec.pattern === "tuxedo" && skel.hFwd.z > -0.3) {
        drawEllipse(ctx, grp.pCh.x, grp.pCh.y + 4, 9.5, 10.5, 0, spec.patchColor);
      } else if (spec.pattern === "calico") {
        drawEllipse(ctx, grp.pPel.x, grp.pPel.y - 3, 10.5, 8.5, -0.25, spec.patchColor);
      } else if ((spec.pattern === "shiba" || spec.pattern === "hamster") && skel.hFwd.z > -0.35) {
        drawEllipse(ctx, grp.pCh.x, grp.pCh.y + 4, 10.5, 11, 0, spec.patchColor);
      }
      return;
    }

    if (grp.kind === "leg") {
      if (spec.rim) {
        ctx.fillStyle = spec.rim;
        drawLegChain(ctx, grp, rimW);
      }
      ctx.fillStyle = spec.fur;
      drawLegChain(ctx, grp, 0);

      // Cute socks/points on lower paw
      if (spec.pattern === "tuxedo") {
        ctx.fillStyle = spec.patchColor;
        ctx.beginPath();
        ctx.arc(grp.pP.x, grp.pP.y, grp.rPaw * 1.02, 0, Math.PI * 2);
        ctx.fill();
      } else if (spec.pattern === "siamese") {
        ctx.fillStyle = spec.pointColor;
        fillCapsule(ctx, lerp(grp.pK.x, grp.pP.x, 0.35), lerp(grp.pK.y, grp.pP.y, 0.35), grp.rKnee * 0.9, grp.pP.x, grp.pP.y, grp.rPaw);
      }
      return;
    }

    if (grp.kind === "headGroup") {
      // Rim pass for fused head + ears FIRST, then fill both seamlessly!
      if (spec.rim) {
        ctx.fillStyle = spec.rim;
        ctx.strokeStyle = spec.rim;
        for (const ear of grp.ears) drawEarGeom(ctx, ear, rimW);
        drawEllipse(ctx, grp.head.x, grp.head.y, grp.head.rx + rimW, grp.head.ry + rimW, grp.head.rot, spec.rim);
      }

      // Ears fur fill
      for (const ear of grp.ears) {
        let earCol = spec.fur;
        if (spec.pattern === "siamese") earCol = spec.pointColor;
        else if (spec.pattern === "calico") earCol = ear.side === 1 ? spec.patchColor : spec.patchColor2;
        ctx.fillStyle = earCol;
        ctx.strokeStyle = earCol;
        drawEarGeom(ctx, ear, 0);

        // Inner ear blush/tint
        if (spec.earInner && skel.hFwd.z > -0.1) {
          if (ear.kind === "pointed") {
            const cx = (ear.bFO.x + ear.bIF.x + ear.tip.x) / 3;
            const cy = (ear.bFO.y + ear.bIF.y + ear.tip.y) / 3;
            const sh = 0.52;
            const inner = [
              { x: lerp(cx, ear.bFO.x, sh), y: lerp(cy, ear.bFO.y, sh) },
              { x: lerp(cx, ear.bIF.x, sh), y: lerp(cy, ear.bIF.y, sh) },
              { x: lerp(cx, ear.tip.x, sh), y: lerp(cy, ear.tip.y, sh) },
            ];
            ctx.fillStyle = spec.earInner;
            ctx.strokeStyle = spec.earInner;
            fillRoundedPolygon(ctx, inner, 0.8);
          } else if (ear.kind === "bunny") {
            ctx.fillStyle = spec.earInner;
            fillCapsule(
              ctx,
              lerp(ear.b.x, ear.m.x, 0.25),
              lerp(ear.b.y, ear.m.y, 0.25),
              2.6,
              lerp(ear.m.x, ear.t.x, 0.7),
              lerp(ear.m.y, ear.t.y, 0.7),
              2.1
            );
          }
        }
      }

      // Head fur fill (seamlessly covers ear base joins!)
      drawEllipse(ctx, grp.head.x, grp.head.y, grp.head.rx, grp.head.ry, grp.head.rot, spec.fur);

      // Head coat patterns
      if (spec.pattern === "tabby" && skel.hFwd.z > -0.35) {
        const fCenter = project(skel.headPoint(0, spec.headScale[1] * 0.54, spec.headScale[2] * 0.58));
        const fL = project(skel.headPoint(6.2, spec.headScale[1] * 0.48, spec.headScale[2] * 0.54));
        const fR = project(skel.headPoint(-6.2, spec.headScale[1] * 0.48, spec.headScale[2] * 0.54));
        ctx.strokeStyle = spec.stripeColor;
        ctx.lineCap = "round";
        ctx.lineWidth = 2.5;
        for (const pt of [fCenter, fL, fR]) {
          ctx.beginPath();
          ctx.moveTo(pt.x, pt.y - 4.2);
          ctx.lineTo(pt.x, pt.y + 3.2);
          ctx.stroke();
        }
      } else if (spec.pattern === "tuxedo" && skel.hFwd.z > -0.2) {
        const muz = project(skel.headPoint(0, -spec.headScale[1] * 0.36, spec.headScale[2] * 0.78));
        drawEllipse(ctx, muz.x, muz.y, 11.2, 7.2, grp.head.rot, spec.patchColor);
      } else if (spec.pattern === "calico") {
        const p1 = project(skel.headPoint(10, 11, 2));
        const p2 = project(skel.headPoint(-11, 10, -3));
        drawEllipse(ctx, p1.x, p1.y, 9.0, 7.2, 0.2, spec.patchColor);
        drawEllipse(ctx, p2.x, p2.y, 8.2, 6.8, -0.2, spec.patchColor2);
      } else if (spec.pattern === "siamese" && skel.hFwd.z > -0.25) {
        const mask = project(skel.headPoint(0, -1, spec.headScale[2] * 0.8));
        drawEllipse(ctx, mask.x, mask.y, 14.5, 11.2, grp.head.rot, spec.pointColor);
      } else if ((spec.pattern === "shiba" || spec.pattern === "hamster") && skel.hFwd.z > -0.2) {
        const cheek = project(skel.headPoint(0, -spec.headScale[1] * 0.28, spec.headScale[2] * 0.76));
        drawEllipse(ctx, cheek.x, cheek.y, 16.5, 9.8, grp.head.rot, spec.patchColor);
      }
    }
  }

  function drawEyesAndFace(ctx, skel, pose, spec, customAvatar) {
    const eyes = pose.eyes;
    const hFwdZ = skel.hFwd.z;

    // Optional Custom Avatar Photo Face
    if (customAvatar && customAvatar.complete && customAvatar.naturalWidth > 0 && hFwdZ > -0.25) {
      const faceP = project(skel.headPoint(0, 0, spec.headScale[2] * 0.72));
      const r = 18.5;
      const sx = clamp(0.45 + 0.55 * Math.max(0, hFwdZ), 0.35, 1.0);
      ctx.save();
      ctx.translate(faceP.x, faceP.y);
      ctx.scale(sx, 1);
      ctx.beginPath();
      ctx.arc(0, 0, r + 2.2, 0, Math.PI * 2);
      ctx.fillStyle = STICKER_WHITE;
      ctx.fill();
      ctx.beginPath();
      ctx.arc(0, 0, r, 0, Math.PI * 2);
      ctx.clip();
      const iw = customAvatar.naturalWidth;
      const ih = customAvatar.naturalHeight;
      const sc = Math.max((r * 2) / iw, (r * 2) / ih);
      ctx.drawImage(customAvatar, (-iw * sc) / 2, (-ih * sc) / 2, iw * sc, ih * sc);
      ctx.restore();
      return;
    }

    // Draw each visible eye
    for (const eye of [skel.eyeL, skel.eyeR]) {
      const facing = eye.normal.z;
      if (facing < -0.05) continue;

      const pe = project(eye.pos);
      const foreshorten = clamp(facing * 1.15, 0.28, 1.0);
      const baseR = spec.eyeMode === "button" ? 4.2 : 5.5;
      const rx = baseR * foreshorten;
      const ry = baseR;

      ctx.save();
      ctx.translate(pe.x, pe.y);

      if (eyes.dizzy > 0.35) {
        ctx.strokeStyle = spec.eyeMode === "ring" ? spec.eyeColor : (spec.lidColor || "#222");
        ctx.lineWidth = 1.9;
        ctx.lineCap = "round";
        ctx.beginPath();
        for (let a = 0; a < Math.PI * 3.5; a += 0.25) {
          const rad = (a / (Math.PI * 3.5)) * baseR * 1.05;
          const x = Math.cos(a + eyes.phase * 2) * rad * foreshorten;
          const y = Math.sin(a + eyes.phase * 2) * rad;
          if (a === 0) ctx.moveTo(x, y);
          else ctx.lineTo(x, y);
        }
        ctx.stroke();
      } else if (eyes.happy > 0.45) {
        ctx.strokeStyle = spec.eyeMode === "ring" ? spec.eyeColor : (spec.lidColor || "#222");
        ctx.lineWidth = 2.4;
        ctx.lineCap = "round";
        ctx.beginPath();
        ctx.arc(0, 1.8, rx * 0.95, Math.PI * 1.12, Math.PI * 1.88);
        ctx.stroke();
      } else if (eyes.open < 0.22) {
        ctx.strokeStyle = spec.eyeMode === "ring" ? spec.eyeColor : (spec.lidColor || "#222");
        ctx.lineWidth = 2.1;
        ctx.lineCap = "round";
        ctx.beginPath();
        ctx.arc(0, -1.2, rx * 0.9, Math.PI * 0.14, Math.PI * 0.86);
        ctx.stroke();
      } else {
        const openRy = Math.max(1.2, ry * eyes.open);
        const lx = eyes.lookX * 1.7 * foreshorten;
        const ly = -eyes.lookY * 1.5;

        if (spec.eyeMode === "ring") {
          ctx.strokeStyle = spec.eyeColor;
          ctx.lineWidth = 2.45;
          ctx.beginPath();
          ctx.ellipse(lx * 0.5, ly * 0.5, rx, openRy, 0, 0, Math.PI * 2);
          ctx.stroke();
        } else if (spec.eyeMode === "button") {
          ctx.fillStyle = spec.eyeColor;
          ctx.beginPath();
          ctx.ellipse(0, 0, rx, openRy, 0, 0, Math.PI * 2);
          ctx.fill();
          ctx.fillStyle = spec.pupilColor || "#FFFFFF";
          ctx.beginPath();
          ctx.arc(lx * 0.4 - rx * 0.25, ly * 0.4 - openRy * 0.28, Math.max(1.1, rx * 0.32), 0, Math.PI * 2);
          ctx.fill();
        } else {
          ctx.fillStyle = spec.eyeColor;
          ctx.beginPath();
          ctx.ellipse(0, 0, rx, openRy, 0, 0, Math.PI * 2);
          ctx.fill();
          ctx.fillStyle = spec.pupilColor;
          ctx.beginPath();
          ctx.ellipse(lx, ly, rx * 0.48, openRy * 0.66, 0, 0, Math.PI * 2);
          ctx.fill();
          ctx.fillStyle = "rgba(255,255,255,0.9)";
          ctx.beginPath();
          ctx.arc(lx - rx * 0.22, ly - openRy * 0.26, Math.max(0.9, rx * 0.22), 0, Math.PI * 2);
          ctx.fill();
        }
      }
      ctx.restore();
    }

    if (spec.cheekColor && hFwdZ > 0.15) {
      for (const s of [-1, 1]) {
        const ch = project(skel.headPoint(s * 14, -4, spec.headScale[2] * 0.72));
        drawEllipse(ctx, ch.x, ch.y, 4.2, 2.7, 0, spec.cheekColor);
      }
    }

    if (spec.noseColor && hFwdZ > 0.08) {
      const pn = project(skel.nosePos);
      drawEllipse(ctx, pn.x, pn.y, 2.8 * clamp(hFwdZ + 0.3, 0.4, 1), 2.1, 0, spec.noseColor);
    }

    if (pose.mouth.open > 0.08 && hFwdZ > -0.1) {
      const pm = project(skel.mouthPos);
      const mo = pose.mouth.open;
      drawEllipse(ctx, pm.x, pm.y, 3.6 * mo + 1.2, 4.6 * mo + 0.8, 0, spec.mouthColor || "#B23244");
      if (mo > 0.4) {
        drawEllipse(ctx, pm.x, pm.y + 1.8 * mo, 2.1 * mo, 1.5 * mo, 0, "#F18C99");
      }
    }
  }

  function drawFX(ctx, skel, pose, spec) {
    if (pose.spinner.alpha > 0.02) {
      const pf = project(skel.foreheadPos);
      const spokes = 8;
      const rad = 6.2;
      ctx.save();
      ctx.translate(pf.x, pf.y);
      ctx.globalAlpha = pose.spinner.alpha;
      for (let i = 0; i < spokes; i++) {
        const a = (i / spokes) * Math.PI * 2;
        const wave = ((i / spokes - pose.spinner.phase / (Math.PI * 2)) % 1 + 1) % 1;
        const bright = 0.25 + 0.75 * Math.pow(1 - wave, 2.2);
        const col = spec.id === "snow" || spec.id === "calico" ? `rgba(25,25,28,${bright})` : `rgba(255,255,255,${bright})`;
        ctx.strokeStyle = col;
        ctx.lineWidth = 2.4;
        ctx.lineCap = "round";
        ctx.beginPath();
        ctx.moveTo(Math.cos(a) * (rad * 0.45), Math.sin(a) * (rad * 0.45));
        ctx.lineTo(Math.cos(a) * rad, Math.sin(a) * rad);
        ctx.stroke();
      }
      ctx.restore();
    }

    const drawBurst = (legIdx, amt) => {
      if (amt <= 0.03) return;
      const paw = project(skel.legs[legIdx].paw);
      ctx.save();
      ctx.translate(paw.x, paw.y);
      ctx.globalAlpha = amt;
      ctx.strokeStyle = "#E9B53A";
      ctx.lineWidth = 2.4;
      ctx.lineCap = "round";
      const rays = 6;
      for (let i = 0; i < rays; i++) {
        const a = (i / rays) * Math.PI * 2 + 0.25;
        const r0 = 7 + (1 - amt) * 4;
        const r1 = 14 + (1 - amt) * 6;
        ctx.beginPath();
        ctx.moveTo(Math.cos(a) * r0, Math.sin(a) * r0);
        ctx.lineTo(Math.cos(a) * r1, Math.sin(a) * r1);
        ctx.stroke();
      }
      ctx.restore();
    };
    drawBurst(0, pose.fx.burstL);
    drawBurst(1, pose.fx.burstR);

    if (pose.fx.zzz > 0.05) {
      const top = project(skel.headTopPos);
      ctx.save();
      ctx.font = "700 13px -apple-system, system-ui, sans-serif";
      ctx.textAlign = "center";
      ctx.textBaseline = "middle";
      for (let i = 0; i < 3; i++) {
        const u = ((pose.fx.phase / (Math.PI * 2) + i / 3) % 1 + 1) % 1;
        const alpha = Math.sin(u * Math.PI) * pose.fx.zzz;
        const zx = top.x + 12 + u * 16 + Math.sin(u * Math.PI * 2) * 3;
        const zy = top.y - 6 - u * 30;
        const sc = 0.72 + u * 0.5;
        ctx.save();
        ctx.translate(zx, zy);
        ctx.scale(sc, sc);
        ctx.globalAlpha = alpha;
        ctx.lineWidth = 3.5;
        ctx.strokeStyle = STICKER_WHITE;
        ctx.strokeText("Z", 0, 0);
        ctx.fillStyle = "#202024";
        ctx.fillText("Z", 0, 0);
        ctx.restore();
      }
      ctx.restore();
    }

    if (pose.fx.hearts > 0.05) {
      const top = project(skel.headTopPos);
      for (let i = 0; i < 2; i++) {
        const u = ((pose.fx.phase / (Math.PI * 2) + i * 0.5) % 1 + 1) % 1;
        const alpha = Math.sin(u * Math.PI) * pose.fx.hearts;
        const hx = top.x + (i === 0 ? -16 : 16) + Math.sin(u * Math.PI * 2) * 4;
        const hy = top.y - 4 - u * 26;
        ctx.save();
        ctx.translate(hx, hy);
        ctx.scale(0.65 + u * 0.35, 0.65 + u * 0.35);
        ctx.globalAlpha = alpha;
        ctx.fillStyle = "#E85D75";
        ctx.strokeStyle = STICKER_WHITE;
        ctx.lineWidth = 2.5;
        ctx.beginPath();
        ctx.moveTo(0, 4);
        ctx.bezierCurveTo(-7, -2, -7, -8, -3.5, -8);
        ctx.bezierCurveTo(-1, -8, 0, -5.5, 0, -4.5);
        ctx.bezierCurveTo(0, -5.5, 1, -8, 3.5, -8);
        ctx.bezierCurveTo(7, -8, 7, -2, 0, 4);
        ctx.closePath();
        ctx.stroke();
        ctx.fill();
        ctx.restore();
      }
      ctx.save();
      ctx.globalAlpha = pose.fx.purr * 0.65;
      ctx.strokeStyle = "#4A4A4F";
      ctx.lineWidth = 1.8;
      ctx.lineCap = "round";
      const ph = project(skel.headCenter);
      for (const s of [-1, 1]) {
        ctx.beginPath();
        ctx.arc(ph.x + s * 28, ph.y + 4, 8, s > 0 ? -0.55 : Math.PI - 0.55, s > 0 ? 0.55 : Math.PI + 0.55);
        ctx.stroke();
      }
      ctx.restore();
    }

    if (pose.fx.stars > 0.05) {
      const top = project(skel.headTopPos);
      ctx.save();
      ctx.globalAlpha = pose.fx.stars;
      for (let i = 0; i < 3; i++) {
        const a = pose.fx.phase + (i * Math.PI * 2) / 3;
        const sx = top.x + Math.cos(a) * 24;
        const sy = top.y - 10 + Math.sin(a) * 7.5;
        ctx.save();
        ctx.translate(sx, sy);
        ctx.rotate(a);
        ctx.fillStyle = "#F0B93A";
        ctx.strokeStyle = STICKER_WHITE;
        ctx.lineWidth = 2.2;
        ctx.beginPath();
        for (let k = 0; k < 10; k++) {
          const r = k % 2 === 0 ? 5.6 : 2.5;
          const ka = (k * Math.PI) / 5;
          if (k === 0) ctx.moveTo(Math.cos(ka) * r, Math.sin(ka) * r);
          else ctx.lineTo(Math.cos(ka) * r, Math.sin(ka) * r);
        }
        ctx.closePath();
        ctx.stroke();
        ctx.fill();
        ctx.restore();
      }
      ctx.restore();
    }

    if (pose.fx.meow > 0.08) {
      const top = project(skel.headTopPos);
      const word = spec.word || "MEOW!";
      const sc = 0.72 + pose.fx.meow * 0.28;
      ctx.save();
      ctx.translate(top.x - 16, top.y - 24 - pose.fx.meow * 5);
      ctx.scale(sc, sc);
      ctx.globalAlpha = clamp(pose.fx.meow * 1.4, 0, 1);
      ctx.font = "800 11.5px -apple-system, system-ui, sans-serif";
      const tw = ctx.measureText(word).width;
      const pw = tw + 16;
      const ph = 22;

      ctx.fillStyle = STICKER_WHITE;
      ctx.strokeStyle = "#121215";
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.roundRect(-pw / 2, -ph / 2, pw, ph, 11);
      ctx.fill();
      ctx.stroke();

      ctx.beginPath();
      ctx.moveTo(4, ph / 2 - 1);
      ctx.lineTo(10, ph / 2 + 5);
      ctx.lineTo(11, ph / 2 - 1);
      ctx.fill();
      ctx.stroke();

      ctx.fillStyle = "#121215";
      ctx.textAlign = "center";
      ctx.textBaseline = "middle";
      ctx.fillText(word, 0, 0.5);
      ctx.restore();
    }
  }

  function drawBonesOverlay(ctx, skel) {
    const pts = (p) => project(p);
    const pPel = pts(skel.pelvis);
    const pMid = pts(skel.mid);
    const pCh = pts(skel.chest);
    const pNk = pts(skel.neck);
    const pHd = pts(skel.headCenter);

    ctx.save();
    ctx.lineCap = "round";
    ctx.lineJoin = "round";

    ctx.strokeStyle = "#E9B53A";
    ctx.lineWidth = 2.4;
    ctx.beginPath();
    ctx.moveTo(pPel.x, pPel.y);
    ctx.lineTo(pMid.x, pMid.y);
    ctx.lineTo(pCh.x, pCh.y);
    ctx.lineTo(pNk.x, pNk.y);
    ctx.lineTo(pHd.x, pHd.y);
    ctx.stroke();

    ctx.strokeStyle = "#48C78E";
    ctx.lineWidth = 2;
    ctx.beginPath();
    skel.tailPoints.forEach((tp, idx) => {
      const q = pts(tp.p);
      if (idx === 0) ctx.moveTo(q.x, q.y);
      else ctx.lineTo(q.x, q.y);
    });
    ctx.stroke();

    for (const leg of skel.legs) {
      const h = pts(leg.hip);
      const k = pts(leg.knee);
      const p = pts(leg.paw);
      ctx.strokeStyle = leg.front ? "#4DA3FF" : "#F26D85";
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.moveTo(h.x, h.y);
      ctx.lineTo(k.x, k.y);
      ctx.lineTo(p.x, p.y);
      ctx.stroke();
      for (const j of [h, k, p]) {
        ctx.fillStyle = "#FFFFFF";
        ctx.strokeStyle = "#111";
        ctx.lineWidth = 1.4;
        ctx.beginPath();
        ctx.arc(j.x, j.y, 2.8, 0, Math.PI * 2);
        ctx.fill();
        ctx.stroke();
      }
    }

    for (const j of [pPel, pMid, pCh, pNk, pHd]) {
      ctx.fillStyle = "#E9B53A";
      ctx.strokeStyle = "#111";
      ctx.lineWidth = 1.5;
      ctx.beginPath();
      ctx.arc(j.x, j.y, 3.6, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
    }
    ctx.restore();
  }

  function drawPet(ctx, pose, petIdOrSpec, cx, cy, scale = 1.0, opts = {}) {
    const spec = typeof petIdOrSpec === "string" ? (PET_BY_ID[petIdOrSpec] || PET_BY_ID.black) : petIdOrSpec;
    const skel = solveSkeleton(pose, spec);
    const groups = buildCompositeGroups(skel, spec);
    const outline = opts.outlineWidth ?? 4.6;

    ctx.save();
    ctx.translate(cx, cy);
    ctx.scale(scale * (spec.scale || 1), scale * (spec.scale || 1));

    // Ground soft shadow
    if (opts.shadow !== false) {
      const shR = 29 * (pose.shadow?.scale ?? 1) * skel.bodyScale;
      const shA = 0.14 * (pose.shadow?.alpha ?? 1);
      const grad = ctx.createRadialGradient(0, 4, 4, 0, 4, shR);
      grad.addColorStop(0, `rgba(0,0,0,${shA})`);
      grad.addColorStop(0.65, `rgba(0,0,0,${shA * 0.45})`);
      grad.addColorStop(1, "rgba(0,0,0,0)");
      ctx.save();
      ctx.scale(1.15, 0.46);
      ctx.fillStyle = grad;
      ctx.beginPath();
      ctx.arc(0, 10, shR, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
    }

    // PASS 1: Unified die-cut sticker white outline with soft elevation shadow
    ctx.save();
    if (opts.dropShadow !== false) {
      ctx.shadowColor = "rgba(0, 0, 0, 0.14)";
      ctx.shadowBlur = 7 * scale;
      ctx.shadowOffsetY = 2.5 * scale;
    }
    ctx.fillStyle = STICKER_WHITE;
    ctx.strokeStyle = STICKER_WHITE;
    for (const grp of groups) drawGroupSilhouette(ctx, grp, outline);
    ctx.restore();

    // Crisp unblurred white sticker border pass
    ctx.fillStyle = STICKER_WHITE;
    ctx.strokeStyle = STICKER_WHITE;
    for (const grp of groups) drawGroupSilhouette(ctx, grp, outline);

    // PASS 2: Depth-sorted unified groups (zero knee/tail banding!)
    for (const grp of groups) {
      drawGroupFillAndPattern(ctx, grp, spec, skel);
    }

    // PASS 3: Expressive face / custom user avatar
    drawEyesAndFace(ctx, skel, pose, spec, opts.customAvatar || null);

    // PASS 4: Vector FX
    if (opts.fx !== false) drawFX(ctx, skel, pose, spec);

    if (opts.showBones) drawBonesOverlay(ctx, skel);

    ctx.restore();
    return skel;
  }

  global.NekoRenderer = {
    drawPet,
    STICKER_WHITE,
  };
})(window);
