import Foundation
import CoreGraphics
import AppKit

// MARK: - 2D Geometry Helpers

private func fillCapsule(_ ctx: CGContext, _ x0: Double, _ y0: Double, _ r0: Double, _ x1: Double, _ y1: Double, _ r1: Double) {
    let dx = x1 - x0
    let dy = y1 - y0
    let d = hypot(dx, dy)
    if d < 0.001 || d <= abs(r0 - r1) {
        let r = max(r0, r1)
        let cx = r0 >= r1 ? x0 : x1
        let cy = r0 >= r1 ? y0 : y1
        ctx.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        return
    }
    let baseA = atan2(dy, dx)
    let spread = acos(clamp((r0 - r1) / d, -1.0, 1.0))
    let a1 = baseA + spread
    let a2 = baseA - spread

    let path = CGMutablePath()
    path.addArc(center: CGPoint(x: x0, y: y0), radius: r0, startAngle: a1, endAngle: a2 + .pi * 2.0, clockwise: false)
    path.addArc(center: CGPoint(x: x1, y: y1), radius: r1, startAngle: a2, endAngle: a1, clockwise: false)
    path.closeSubpath()
    ctx.addPath(path)
    ctx.fillPath()
}

private func convexHull2D(_ pts: [CGPoint]) -> [CGPoint] {
    let sorted = pts.sorted { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }
    func cross2(_ o: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
    }
    var lower: [CGPoint] = []
    for p in sorted {
        while lower.count >= 2 && cross2(lower[lower.count - 2], lower[lower.count - 1], p) <= 0 {
            lower.removeLast()
        }
        lower.append(p)
    }
    var upper: [CGPoint] = []
    for p in sorted.reversed() {
        while upper.count >= 2 && cross2(upper[upper.count - 2], upper[upper.count - 1], p) <= 0 {
            upper.removeLast()
        }
        upper.append(p)
    }
    if !lower.isEmpty { lower.removeLast() }
    if !upper.isEmpty { upper.removeLast() }
    return lower + upper
}

private func fillRoundedPolygon(_ ctx: CGContext, _ pts: [CGPoint], expand: Double = 0) {
    guard pts.count >= 3 else { return }
    let path = CGMutablePath()
    path.move(to: pts[0])
    for i in 1..<pts.count { path.addLine(to: pts[i]) }
    path.closeSubpath()

    if expand > 0 {
        ctx.addPath(path)
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        ctx.setLineWidth(expand * 2.0)
        ctx.strokePath()
    }
    ctx.addPath(path)
    ctx.fillPath()
}

private func fillEllipse(_ ctx: CGContext, cx: Double, cy: Double, rx: Double, ry: Double, rot: Double, color: CGColor) {
    ctx.saveGState()
    ctx.translateBy(x: cx, y: cy)
    ctx.rotate(by: rot)
    ctx.setFillColor(color)
    let rrx = max(0.5, rx), rry = max(0.5, ry)
    ctx.fillEllipse(in: CGRect(x: -rrx, y: -rry, width: rrx * 2, height: rry * 2))
    ctx.restoreGState()
}

// MARK: - Composite Depth-Sorted Primitives

private enum ProjectedEar {
    case round(side: Double, c: Proj2D, r: Double)
    case bunny(side: Double, b: Proj2D, m: Proj2D, t: Proj2D, rBase: Double, rTip: Double)
    case pointed(side: Double, hull: [CGPoint], bFO: Proj2D, bIF: Proj2D, tip: Proj2D, depth: Double)

    var depth: Double {
        switch self {
        case .round(_, let c, _): return c.depth
        case .bunny(_, let b, let m, let t, _, _): return (b.depth + m.depth + t.depth) / 3.0
        case .pointed(_, _, _, _, _, let d): return d
        }
    }
}

private enum RenderGroup {
    case tail(depth: Double, pts: [(p: Proj2D, r: Double)])
    case torso(depth: Double, pPel: Proj2D, pMid: Proj2D, pCh: Proj2D, pNk: Proj2D, rPel: Double, rMid: Double, rCh: Double, rNk: Double)
    case leg(depth: Double, front: Bool, pH: Proj2D, pK: Proj2D, pP: Proj2D, rUpper: Double, rKnee: Double, rPaw: Double)
    case headGroup(depth: Double, hx: Double, hy: Double, rx: Double, ry: Double, rot: Double, ears: [ProjectedEar])

    var depth: Double {
        switch self {
        case .tail(let d, _): return d
        case .torso(let d, _, _, _, _, _, _, _, _): return d
        case .leg(let d, _, _, _, _, _, _, _): return d
        case .headGroup(let d, _, _, _, _, _, _): return d
        }
    }
}

private func buildRenderGroups(_ skel: SolvedSkeleton, _ spec: PetSpec) -> [RenderGroup] {
    let bs = skel.bodyScale
    var groups: [RenderGroup] = []

    let tPts = skel.tailPoints.map { (p: project($0.p), r: $0.r) }
    let tailDepth = tPts.reduce(0.0) { $0 + $1.p.depth } / Double(max(1, tPts.count))
    groups.append(.tail(depth: tailDepth - 1.2, pts: tPts))

    let pPel = project(skel.pelvis)
    let pMid = project(skel.mid)
    let pCh = project(skel.chest)
    let pNk = project(skel.neck)
    groups.append(.torso(
        depth: (pPel.depth + pMid.depth + pCh.depth) / 3.0,
        pPel: pPel, pMid: pMid, pCh: pCh, pNk: pNk,
        rPel: 15.6 * bs, rMid: 16.4 * bs, rCh: 15.2 * bs, rNk: 11.4 * bs
    ))

    for leg in skel.legs {
        let pH = project(leg.hip), pK = project(leg.knee), pP = project(leg.paw)
        groups.append(.leg(
            depth: pH.depth * 0.25 + pK.depth * 0.35 + pP.depth * 0.4 + 1.2,
            front: leg.front, pH: pH, pK: pK, pP: pP,
            rUpper: (leg.front ? 6.8 : 8.1) * bs,
            rKnee: (leg.front ? 5.6 : 6.4) * bs,
            rPaw: 5.3 * bs
        ))
    }

    let (hx, hy, hz) = spec.headScale
    let pHead = project(skel.headCenter)
    let pRight = project(skel.headPoint(hx, 0, 0))
    let pUp = project(skel.headPoint(0, hy, 0))
    let pFwd = project(skel.headPoint(0, 0, hz))
    let rx = hypot(pRight.x - pHead.x, pRight.y - pHead.y)
    let ry = hypot(pUp.x - pHead.x, pUp.y - pHead.y)
    let rz = hypot(pFwd.x - pHead.x, pFwd.y - pHead.y)
    let headRx = max(rx, rz * 0.9, 19.5)
    let headRy = max(ry, 18.8)
    let headTilt = atan2(pRight.y - pHead.y, pRight.x - pHead.x) * 0.45

    func projectEar(_ e: SolvedEar) -> ProjectedEar {
        switch e {
        case .round(let s, let c, let r):
            return .round(side: s, c: project(c), r: r)
        case .bunny(let s, let b, let m, let t, let rB, let rT):
            return .bunny(side: s, b: project(b), m: project(m), t: project(t), rBase: rB, rTip: rT)
        case .pointed(let s, let bFO, let bBO, let bIF, let bIB, let tip):
            let p0 = project(bFO), p1 = project(bBO), p2 = project(bIF), p3 = project(bIB), p4 = project(tip)
            let hull = convexHull2D([p0, p1, p2, p3, p4].map { CGPoint(x: $0.x, y: $0.y) })
            return .pointed(side: s, hull: hull, bFO: p0, bIF: p2, tip: p4, depth: (p0.depth + p1.depth + p4.depth) / 3.0)
        }
    }

    let ears = [projectEar(skel.earL), projectEar(skel.earR)].sorted { $0.depth < $1.depth }
    groups.append(.headGroup(
        depth: pHead.depth + 3.2,
        hx: pHead.x, hy: pHead.y, rx: headRx, ry: headRy, rot: headTilt, ears: ears
    ))

    groups.sort { $0.depth < $1.depth }
    return groups
}

private func drawTailChain(_ ctx: CGContext, _ pts: [(p: Proj2D, r: Double)], expand: Double) {
    if pts.count == 1 {
        let r = pts[0].r + expand
        ctx.fillEllipse(in: CGRect(x: pts[0].p.x - r, y: pts[0].p.y - r, width: r * 2, height: r * 2))
        return
    }
    for i in 0..<(pts.count - 1) {
        let a = pts[i], b = pts[i + 1]
        fillCapsule(ctx, a.p.x, a.p.y, a.r + expand, b.p.x, b.p.y, b.r + expand)
    }
}

private func drawEarGeom(_ ctx: CGContext, _ ear: ProjectedEar, expand: Double) {
    switch ear {
    case .round(_, let c, let r):
        let rr = r + expand
        ctx.fillEllipse(in: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2))
    case .bunny(_, let b, let m, let t, let rB, let rT):
        fillCapsule(ctx, b.x, b.y, rB + expand, m.x, m.y, rB * 0.92 + expand)
        fillCapsule(ctx, m.x, m.y, rB * 0.92 + expand, t.x, t.y, rT + expand)
    case .pointed(_, let hull, _, _, _, _):
        fillRoundedPolygon(ctx, hull, expand: 3.4 + expand)
    }
}

private func drawSilhouette(_ ctx: CGContext, _ grp: RenderGroup, color: CGColor, expand: Double) {
    ctx.setFillColor(color)
    ctx.setStrokeColor(color)
    switch grp {
    case .tail(_, let pts):
        drawTailChain(ctx, pts, expand: expand)
    case .torso(_, let pPel, let pMid, let pCh, let pNk, let rPel, let rMid, let rCh, let rNk):
        fillCapsule(ctx, pPel.x, pPel.y, rPel + expand, pMid.x, pMid.y, rMid + expand)
        fillCapsule(ctx, pMid.x, pMid.y, rMid + expand, pCh.x, pCh.y, rCh + expand)
        fillCapsule(ctx, pCh.x, pCh.y, rCh * 0.9 + expand, pNk.x, pNk.y, rNk + expand)
    case .leg(_, _, let pH, let pK, let pP, let rU, let rK, let rP):
        fillCapsule(ctx, pH.x, pH.y, rU + expand, pK.x, pK.y, rK + expand)
        fillCapsule(ctx, pK.x, pK.y, rK + expand, pP.x, pP.y, rP + expand)
    case .headGroup(_, let hx, let hy, let rx, let ry, let rot, let ears):
        for ear in ears { drawEarGeom(ctx, ear, expand: expand) }
        fillEllipse(ctx, cx: hx, cy: hy, rx: rx + expand, ry: ry + expand, rot: rot, color: color)
    }
}

private func drawFillAndMarkings(_ ctx: CGContext, _ grp: RenderGroup, _ spec: PetSpec, _ skel: SolvedSkeleton) {
    let rimW = 1.05
    let furCG = spec.fur.cgColor
    let rimCG = spec.rim.cgColor

    switch grp {
    case .tail(_, let pts):
        ctx.setFillColor(rimCG)
        drawTailChain(ctx, pts, expand: rimW)
        let baseCol = (spec.pattern == .bunny ? (spec.patchColor ?? spec.fur) : spec.fur).cgColor
        ctx.setFillColor(baseCol)
        drawTailChain(ctx, pts, expand: 0)

        if pts.count > 1 {
            if spec.pattern == .tabby, let sc = spec.stripeColor {
                ctx.setFillColor(sc.cgColor)
                for i in stride(from: 1, to: pts.count - 1, by: 2) {
                    fillCapsule(ctx, pts[i].p.x, pts[i].p.y, pts[i].r * 0.94, pts[i+1].p.x, pts[i+1].p.y, pts[i+1].r * 0.94)
                }
            } else if spec.pattern == .siamese, let pc = spec.pointColor {
                ctx.setFillColor(pc.cgColor)
                for i in max(0, pts.count - 5)..<(pts.count - 1) {
                    fillCapsule(ctx, pts[i].p.x, pts[i].p.y, pts[i].r, pts[i+1].p.x, pts[i+1].p.y, pts[i+1].r)
                }
            } else if spec.pattern == .calico, let pc = spec.patchColor2 {
                ctx.setFillColor(pc.cgColor)
                for i in min(4, pts.count - 1)..<(pts.count - 1) {
                    fillCapsule(ctx, pts[i].p.x, pts[i].p.y, pts[i].r, pts[i+1].p.x, pts[i+1].p.y, pts[i+1].r)
                }
            }
        }

    case .torso(_, let pPel, let pMid, let pCh, let pNk, let rPel, let rMid, let rCh, let rNk):
        ctx.setFillColor(furCG)
        fillCapsule(ctx, pPel.x, pPel.y, rPel, pMid.x, pMid.y, rMid)
        fillCapsule(ctx, pMid.x, pMid.y, rMid, pCh.x, pCh.y, rCh)
        fillCapsule(ctx, pCh.x, pCh.y, rCh * 0.9, pNk.x, pNk.y, rNk)

        if spec.pattern == .tabby, let sc = spec.stripeColor {
            let mx = (pPel.x + pCh.x) * 0.5, my = (pPel.y + pCh.y) * 0.5 - 4.0
            fillEllipse(ctx, cx: mx - 4, cy: my, rx: 3.6, ry: 8.5, rot: 0.2, color: sc.cgColor)
            fillEllipse(ctx, cx: mx + 5, cy: my - 1, rx: 3.4, ry: 8.0, rot: -0.15, color: sc.cgColor)
        } else if spec.pattern == .tuxedo && skel.hFwd.z > -0.3, let pc = spec.patchColor {
            fillEllipse(ctx, cx: pCh.x, cy: pCh.y + 4, rx: 9.5, ry: 10.5, rot: 0, color: pc.cgColor)
        } else if spec.pattern == .calico, let pc = spec.patchColor {
            fillEllipse(ctx, cx: pPel.x, cy: pPel.y - 3, rx: 10.5, ry: 8.5, rot: -0.25, color: pc.cgColor)
        } else if (spec.pattern == .shiba || spec.pattern == .hamster) && skel.hFwd.z > -0.35, let pc = spec.patchColor {
            fillEllipse(ctx, cx: pCh.x, cy: pCh.y + 4, rx: 10.5, ry: 11.0, rot: 0, color: pc.cgColor)
        }

    case .leg(_, _, let pH, let pK, let pP, let rU, let rK, let rP):
        ctx.setFillColor(rimCG)
        fillCapsule(ctx, pH.x, pH.y, rU + rimW, pK.x, pK.y, rK + rimW)
        fillCapsule(ctx, pK.x, pK.y, rK + rimW, pP.x, pP.y, rP + rimW)
        ctx.setFillColor(furCG)
        fillCapsule(ctx, pH.x, pH.y, rU, pK.x, pK.y, rK)
        fillCapsule(ctx, pK.x, pK.y, rK, pP.x, pP.y, rP)

        if spec.pattern == .tuxedo, let pc = spec.patchColor {
            ctx.setFillColor(pc.cgColor)
            let rr = rP * 1.02
            ctx.fillEllipse(in: CGRect(x: pP.x - rr, y: pP.y - rr, width: rr * 2, height: rr * 2))
        } else if spec.pattern == .siamese, let pc = spec.pointColor {
            ctx.setFillColor(pc.cgColor)
            fillCapsule(ctx, lerp(pK.x, pP.x, 0.35), lerp(pK.y, pP.y, 0.35), rK * 0.9, pP.x, pP.y, rP)
        }

    case .headGroup(_, let hx, let hy, let rx, let ry, let rot, let ears):
        // Rim for ears + head
        ctx.setFillColor(rimCG); ctx.setStrokeColor(rimCG)
        for ear in ears { drawEarGeom(ctx, ear, expand: rimW) }
        fillEllipse(ctx, cx: hx, cy: hy, rx: rx + rimW, ry: ry + rimW, rot: rot, color: rimCG)

        // Ears fur
        for ear in ears {
            var eCol = furCG
            if spec.pattern == .siamese, let pc = spec.pointColor { eCol = pc.cgColor }
            else if spec.pattern == .calico {
                switch ear {
                case .pointed(let s, _, _, _, _, _):
                    eCol = (s > 0 ? spec.patchColor : spec.patchColor2)?.cgColor ?? furCG
                default: break
                }
            }
            ctx.setFillColor(eCol); ctx.setStrokeColor(eCol)
            drawEarGeom(ctx, ear, expand: 0)

            if let innerCol = spec.earInner, skel.hFwd.z > -0.1 {
                switch ear {
                case .pointed(_, _, let bFO, let bIF, let tip, _):
                    let cx = (bFO.x + bIF.x + tip.x) / 3.0
                    let cy = (bFO.y + bIF.y + tip.y) / 3.0
                    let sh = 0.52
                    let pts = [
                        CGPoint(x: lerp(cx, bFO.x, sh), y: lerp(cy, bFO.y, sh)),
                        CGPoint(x: lerp(cx, bIF.x, sh), y: lerp(cy, bIF.y, sh)),
                        CGPoint(x: lerp(cx, tip.x, sh), y: lerp(cy, tip.y, sh)),
                    ]
                    ctx.setFillColor(innerCol.cgColor); ctx.setStrokeColor(innerCol.cgColor)
                    fillRoundedPolygon(ctx, pts, expand: 0.8)
                case .bunny(_, let b, let m, let t, _, _):
                    ctx.setFillColor(innerCol.cgColor)
                    fillCapsule(ctx, lerp(b.x, m.x, 0.25), lerp(b.y, m.y, 0.25), 2.6, lerp(m.x, t.x, 0.7), lerp(m.y, t.y, 0.7), 2.1)
                default: break
                }
            }
        }

        // Head fur fill
        fillEllipse(ctx, cx: hx, cy: hy, rx: rx, ry: ry, rot: rot, color: furCG)

        // Head coat markings
        let (hsx, hsy, hsz) = spec.headScale
        if spec.pattern == .tabby && skel.hFwd.z > -0.35, let sc = spec.stripeColor {
            let pts = [
                project(skel.headPoint(0, hsy * 0.54, hsz * 0.58)),
                project(skel.headPoint(6.2, hsy * 0.48, hsz * 0.54)),
                project(skel.headPoint(-6.2, hsy * 0.48, hsz * 0.54)),
            ]
            ctx.setStrokeColor(sc.cgColor)
            ctx.setLineCap(.round)
            ctx.setLineWidth(2.5)
            for pt in pts {
                ctx.move(to: CGPoint(x: pt.x, y: pt.y - 4.2))
                ctx.addLine(to: CGPoint(x: pt.x, y: pt.y + 3.2))
                ctx.strokePath()
            }
        } else if spec.pattern == .tuxedo && skel.hFwd.z > -0.2, let pc = spec.patchColor {
            let muz = project(skel.headPoint(0, -hsy * 0.36, hsz * 0.78))
            fillEllipse(ctx, cx: muz.x, cy: muz.y, rx: 11.2, ry: 7.2, rot: rot, color: pc.cgColor)
        } else if spec.pattern == .calico, let p1c = spec.patchColor, let p2c = spec.patchColor2 {
            let p1 = project(skel.headPoint(10, 11, 2))
            let p2 = project(skel.headPoint(-11, 10, -3))
            fillEllipse(ctx, cx: p1.x, cy: p1.y, rx: 9.0, ry: 7.2, rot: 0.2, color: p1c.cgColor)
            fillEllipse(ctx, cx: p2.x, cy: p2.y, rx: 8.2, ry: 6.8, rot: -0.2, color: p2c.cgColor)
        } else if spec.pattern == .siamese && skel.hFwd.z > -0.25, let pc = spec.pointColor {
            let mask = project(skel.headPoint(0, -1, hsz * 0.8))
            fillEllipse(ctx, cx: mask.x, cy: mask.y, rx: 14.5, ry: 11.2, rot: rot, color: pc.cgColor)
        } else if (spec.pattern == .shiba || spec.pattern == .hamster) && skel.hFwd.z > -0.2, let pc = spec.patchColor {
            let ch = project(skel.headPoint(0, -hsy * 0.28, hsz * 0.76))
            fillEllipse(ctx, cx: ch.x, cy: ch.y, rx: 16.5, ry: 9.8, rot: rot, color: pc.cgColor)
        }
        _ = hsx
    }
}

private func drawFace(_ ctx: CGContext, _ skel: SolvedSkeleton, _ pose: PetPose, _ spec: PetSpec, customAvatar: CGImage?) {
    let hFwdZ = skel.hFwd.z

    if let avatar = customAvatar, hFwdZ > -0.25 {
        let faceP = project(skel.headPoint(0, 0, spec.headScale.2 * 0.72))
        let r = 18.5
        let sx = clamp(0.45 + 0.55 * max(0.0, hFwdZ), 0.35, 1.0)
        ctx.saveGState()
        ctx.translateBy(x: faceP.x, y: faceP.y)
        ctx.scaleBy(x: sx, y: 1.0)
        ctx.setFillColor(kStickerWhite.cgColor)
        ctx.fillEllipse(in: CGRect(x: -(r + 2.2), y: -(r + 2.2), width: (r + 2.2) * 2, height: (r + 2.2) * 2))
        ctx.addEllipse(in: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
        ctx.clip()
        // Flip Y locally because outer renderer flips Y down for canvas coords
        ctx.scaleBy(x: 1.0, y: -1.0)
        let iw = Double(avatar.width), ih = Double(avatar.height)
        let sc = max((r * 2) / iw, (r * 2) / ih)
        ctx.draw(avatar, in: CGRect(x: -iw * sc / 2, y: -ih * sc / 2, width: iw * sc, height: ih * sc))
        ctx.restoreGState()
        return
    }

    for eye in [skel.eyeL, skel.eyeR] {
        let facing = eye.normal.z
        if facing < -0.05 { continue }
        let pe = project(eye.pos)
        let fore = clamp(facing * 1.15, 0.28, 1.0)
        let baseR = spec.eyeMode == .button ? 4.2 : 5.5
        let rx = baseR * fore
        let ry = baseR

        ctx.saveGState()
        ctx.translateBy(x: pe.x, y: pe.y)

        if pose.eyeDizzy > 0.35 {
            ctx.setStrokeColor((spec.eyeMode == .ring ? spec.eyeColor : spec.lidColor).cgColor)
            ctx.setLineWidth(1.9); ctx.setLineCap(.round)
            let path = CGMutablePath()
            var first = true
            var a = 0.0
            while a < .pi * 3.5 {
                let rad = (a / (.pi * 3.5)) * baseR * 1.05
                let pt = CGPoint(x: cos(a + pose.eyePhase * 2) * rad * fore, y: sin(a + pose.eyePhase * 2) * rad)
                if first { path.move(to: pt); first = false } else { path.addLine(to: pt) }
                a += 0.25
            }
            ctx.addPath(path); ctx.strokePath()
        } else if pose.eyeHappy > 0.45 {
            ctx.setStrokeColor((spec.eyeMode == .ring ? spec.eyeColor : spec.lidColor).cgColor)
            ctx.setLineWidth(2.4); ctx.setLineCap(.round)
            let path = CGMutablePath()
            path.addArc(center: CGPoint(x: 0, y: 1.8), radius: rx * 0.95, startAngle: .pi * 1.12, endAngle: .pi * 1.88, clockwise: false)
            ctx.addPath(path); ctx.strokePath()
        } else if pose.eyeOpen < 0.22 {
            ctx.setStrokeColor((spec.eyeMode == .ring ? spec.eyeColor : spec.lidColor).cgColor)
            ctx.setLineWidth(2.1); ctx.setLineCap(.round)
            let path = CGMutablePath()
            path.addArc(center: CGPoint(x: 0, y: -1.2), radius: rx * 0.9, startAngle: .pi * 0.14, endAngle: .pi * 0.86, clockwise: false)
            ctx.addPath(path); ctx.strokePath()
        } else {
            let openRy = max(1.2, ry * pose.eyeOpen)
            let lx = pose.eyeLookX * 1.7 * fore
            let ly = -pose.eyeLookY * 1.5
            switch spec.eyeMode {
            case .ring:
                ctx.setStrokeColor(spec.eyeColor.cgColor)
                ctx.setLineWidth(2.45)
                ctx.strokeEllipse(in: CGRect(x: lx * 0.5 - rx, y: ly * 0.5 - openRy, width: rx * 2, height: openRy * 2))
            case .button:
                ctx.setFillColor(spec.eyeColor.cgColor)
                ctx.fillEllipse(in: CGRect(x: -rx, y: -openRy, width: rx * 2, height: openRy * 2))
                ctx.setFillColor((spec.pupilColor ?? RGBA(hex: 0xFFFFFF)).cgColor)
                let sr = max(1.1, rx * 0.32)
                ctx.fillEllipse(in: CGRect(x: lx * 0.4 - rx * 0.25 - sr, y: ly * 0.4 - openRy * 0.28 - sr, width: sr * 2, height: sr * 2))
            case .pupil:
                ctx.setFillColor(spec.eyeColor.cgColor)
                ctx.fillEllipse(in: CGRect(x: -rx, y: -openRy, width: rx * 2, height: openRy * 2))
                if let pCol = spec.pupilColor {
                    ctx.setFillColor(pCol.cgColor)
                    let prx = rx * 0.48, pry = openRy * 0.66
                    ctx.fillEllipse(in: CGRect(x: lx - prx, y: ly - pry, width: prx * 2, height: pry * 2))
                }
                ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.9))
                let sr = max(0.9, rx * 0.22)
                ctx.fillEllipse(in: CGRect(x: lx - rx * 0.22 - sr, y: ly - openRy * 0.26 - sr, width: sr * 2, height: sr * 2))
            }
        }
        ctx.restoreGState()
    }

    if let chCol = spec.cheekColor, hFwdZ > 0.15 {
        for s in [-1.0, 1.0] {
            let ch = project(skel.headPoint(s * 14, -4, spec.headScale.2 * 0.72))
            fillEllipse(ctx, cx: ch.x, cy: ch.y, rx: 4.2, ry: 2.7, rot: 0, color: chCol.cgColor)
        }
    }
    if let nCol = spec.noseColor, hFwdZ > 0.08 {
        let pn = project(skel.nosePos)
        fillEllipse(ctx, cx: pn.x, cy: pn.y, rx: 2.8 * clamp(hFwdZ + 0.3, 0.4, 1.0), ry: 2.1, rot: 0, color: nCol.cgColor)
    }
    if pose.mouthOpen > 0.08 && hFwdZ > -0.1 {
        let pm = project(skel.mouthPos)
        let mo = pose.mouthOpen
        fillEllipse(ctx, cx: pm.x, cy: pm.y, rx: 3.6 * mo + 1.2, ry: 4.6 * mo + 0.8, rot: 0, color: spec.mouthColor.cgColor)
        if mo > 0.4 {
            fillEllipse(ctx, cx: pm.x, cy: pm.y + 1.8 * mo, rx: 2.1 * mo, ry: 1.5 * mo, rot: 0, color: RGBA(hex: 0xF18C99).cgColor)
        }
    }
}

private func drawTextFlipped(_ ctx: CGContext, _ text: String, at pt: CGPoint, font: NSFont, fill: NSColor, stroke: NSColor? = nil, strokeWidth: CGFloat = 0) {
    ctx.saveGState()
    ctx.translateBy(x: pt.x, y: pt.y)
    // Undo outer Y-flip so AppKit text draws right-side up!
    ctx.scaleBy(x: 1.0, y: -1.0)
    let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: fill]
    let size = (text as NSString).size(withAttributes: attrs)
    let drawRect = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
    if let st = stroke, strokeWidth > 0 {
        let stAttrs: [NSAttributedString.Key: Any] = [
            .font: font, .strokeColor: st, .strokeWidth: strokeWidth * 2.0, .foregroundColor: fill
        ]
        (text as NSString).draw(in: drawRect, withAttributes: stAttrs)
    }
    (text as NSString).draw(in: drawRect, withAttributes: attrs)
    NSGraphicsContext.restoreGraphicsState()
    ctx.restoreGState()
}

private func drawFX(_ ctx: CGContext, _ skel: SolvedSkeleton, _ pose: PetPose, _ spec: PetSpec) {
    // 1. Forehead loading spinner
    if pose.spinnerAlpha > 0.02 {
        let pf = project(skel.foreheadPos)
        let spokes = 8
        let rad = 6.2
        ctx.saveGState()
        ctx.translateBy(x: pf.x, y: pf.y)
        ctx.setAlpha(pose.spinnerAlpha)
        ctx.setLineWidth(2.4); ctx.setLineCap(.round)
        let dark = (spec.id == "snow" || spec.id == "calico")
        for i in 0..<spokes {
            let a = (Double(i) / Double(spokes)) * kTau
            let wave = (((Double(i) / Double(spokes) - pose.spinnerPhase / kTau).truncatingRemainder(dividingBy: 1.0)) + 1.0).truncatingRemainder(dividingBy: 1.0)
            let bright = 0.25 + 0.75 * pow(1.0 - wave, 2.2)
            ctx.setStrokeColor(dark ? CGColor(srgbRed: 0.1, green: 0.1, blue: 0.12, alpha: bright)
                                    : CGColor(srgbRed: 1, green: 1, blue: 1, alpha: bright))
            ctx.move(to: CGPoint(x: cos(a) * rad * 0.45, y: sin(a) * rad * 0.45))
            ctx.addLine(to: CGPoint(x: cos(a) * rad, y: sin(a) * rad))
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    // 2. Paw swat starbursts
    func drawBurst(_ legIdx: Int, _ amt: Double) {
        guard amt > 0.03 else { return }
        let paw = project(skel.legs[legIdx].paw)
        ctx.saveGState()
        ctx.translateBy(x: paw.x, y: paw.y)
        ctx.setAlpha(amt)
        ctx.setStrokeColor(RGBA(hex: 0xE9B53A).cgColor)
        ctx.setLineWidth(2.4); ctx.setLineCap(.round)
        for i in 0..<6 {
            let a = (Double(i) / 6.0) * kTau + 0.25
            let r0 = 7.0 + (1.0 - amt) * 4.0
            let r1 = 14.0 + (1.0 - amt) * 6.0
            ctx.move(to: CGPoint(x: cos(a) * r0, y: sin(a) * r0))
            ctx.addLine(to: CGPoint(x: cos(a) * r1, y: sin(a) * r1))
            ctx.strokePath()
        }
        ctx.restoreGState()
    }
    drawBurst(0, pose.fxBurstL)
    drawBurst(1, pose.fxBurstR)

    // 3. Sleeping Zzz
    if pose.fxZzz > 0.05 {
        let top = project(skel.headTopPos)
        let font = NSFont.systemFont(ofSize: 13, weight: .bold)
        for i in 0..<3 {
            let u = (((pose.fxPhase / kTau + Double(i) / 3.0).truncatingRemainder(dividingBy: 1.0)) + 1.0).truncatingRemainder(dividingBy: 1.0)
            let alpha = sin(u * .pi) * pose.fxZzz
            let zx = top.x + 12.0 + u * 16.0 + sin(u * kTau) * 3.0
            let zy = top.y - 6.0 - u * 30.0
            let sc = 0.72 + u * 0.5
            ctx.saveGState()
            ctx.translateBy(x: zx, y: zy)
            ctx.scaleBy(x: sc, y: sc)
            ctx.setAlpha(alpha)
            drawTextFlipped(ctx, "Z", at: .zero, font: font, fill: NSColor(srgbRed: 0.12, green: 0.12, blue: 0.14, alpha: 1), stroke: NSColor(srgbRed: 0.98, green: 0.98, blue: 0.96, alpha: 1), strokeWidth: 3.0)
            ctx.restoreGState()
        }
    }

    // 4. Purr hearts
    if pose.fxHearts > 0.05 {
        let top = project(skel.headTopPos)
        for i in 0..<2 {
            let u = (((pose.fxPhase / kTau + Double(i) * 0.5).truncatingRemainder(dividingBy: 1.0)) + 1.0).truncatingRemainder(dividingBy: 1.0)
            let alpha = sin(u * .pi) * pose.fxHearts
            let hx = top.x + (i == 0 ? -16.0 : 16.0) + sin(u * kTau) * 4.0
            let hy = top.y - 4.0 - u * 26.0
            let sc = 0.65 + u * 0.35
            ctx.saveGState()
            ctx.translateBy(x: hx, y: hy)
            ctx.scaleBy(x: sc, y: sc)
            ctx.setAlpha(alpha)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: 4))
            path.addCurve(to: CGPoint(x: -3.5, y: -8), control1: CGPoint(x: -7, y: -2), control2: CGPoint(x: -7, y: -8))
            path.addCurve(to: CGPoint(x: 0, y: -4.5), control1: CGPoint(x: -1, y: -8), control2: CGPoint(x: 0, y: -5.5))
            path.addCurve(to: CGPoint(x: 3.5, y: -8), control1: CGPoint(x: 0, y: -5.5), control2: CGPoint(x: 1, y: -8))
            path.addCurve(to: CGPoint(x: 0, y: 4), control1: CGPoint(x: 7, y: -8), control2: CGPoint(x: 7, y: -2))
            path.closeSubpath()
            ctx.addPath(path); ctx.setStrokeColor(kStickerWhite.cgColor); ctx.setLineWidth(2.5); ctx.strokePath()
            ctx.addPath(path); ctx.setFillColor(RGBA(hex: 0xE85D75).cgColor); ctx.fillPath()
            ctx.restoreGState()
        }
    }

    // 5. Dizzy orbiting stars
    if pose.fxStars > 0.05 {
        let top = project(skel.headTopPos)
        ctx.saveGState()
        ctx.setAlpha(pose.fxStars)
        for i in 0..<3 {
            let a = pose.fxPhase + Double(i) * kTau / 3.0
            let sx = top.x + cos(a) * 24.0
            let sy = top.y - 10.0 + sin(a) * 7.5
            ctx.saveGState()
            ctx.translateBy(x: sx, y: sy)
            ctx.rotate(by: a)
            let path = CGMutablePath()
            for k in 0..<10 {
                let r = k % 2 == 0 ? 5.6 : 2.5
                let ka = Double(k) * .pi / 5.0
                let pt = CGPoint(x: cos(ka) * r, y: sin(ka) * r)
                if k == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            path.closeSubpath()
            ctx.addPath(path); ctx.setStrokeColor(kStickerWhite.cgColor); ctx.setLineWidth(2.2); ctx.strokePath()
            ctx.addPath(path); ctx.setFillColor(RGBA(hex: 0xF0B93A).cgColor); ctx.fillPath()
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }

    // 6. Comic MEOW! pill bubble
    if pose.fxMeow > 0.08 {
        let top = project(skel.headTopPos)
        let sc = 0.72 + pose.fxMeow * 0.28
        ctx.saveGState()
        ctx.translateBy(x: top.x - 16.0, y: top.y - 24.0 - pose.fxMeow * 5.0)
        ctx.scaleBy(x: sc, y: sc)
        ctx.setAlpha(clamp(pose.fxMeow * 1.4, 0.0, 1.0))
        let font = NSFont.systemFont(ofSize: 11.0, weight: .heavy)
        let tw = (spec.word as NSString).size(withAttributes: [.font: font]).width
        let pw = tw + 16.0, ph: CGFloat = 22.0
        let pill = CGPath(roundedRect: CGRect(x: -pw / 2, y: -ph / 2, width: pw, height: ph), cornerWidth: 11, cornerHeight: 11, transform: nil)
        ctx.addPath(pill); ctx.setFillColor(kStickerWhite.cgColor); ctx.fillPath()
        ctx.addPath(pill); ctx.setStrokeColor(RGBA(hex: 0x121215).cgColor); ctx.setLineWidth(2.0); ctx.strokePath()
        drawTextFlipped(ctx, spec.word, at: CGPoint(x: 0, y: 0.5), font: font, fill: NSColor(srgbRed: 0.07, green: 0.07, blue: 0.08, alpha: 1))
        ctx.restoreGState()
    }
}

// MARK: - Public Entry Point

func drawPet(
    in ctx: CGContext,
    pose: PetPose,
    spec: PetSpec,
    center: CGPoint,
    scale: Double = 1.0,
    outlineWidth: Double = 4.6,
    customAvatar: CGImage? = nil
) {
    let skel = solveSkeleton(pose: pose, spec: spec)
    let groups = buildRenderGroups(skel, spec)
    let totalScale = scale * spec.scale

    ctx.saveGState()
    // Flip Y around center so coordinates match Canvas2D (+y down) cleanly!
    ctx.translateBy(x: center.x, y: center.y)
    ctx.scaleBy(x: totalScale, y: -totalScale)

    // Ground soft shadow
    let shR = 29.0 * pose.shadowScale * skel.bodyScale
    let shA = 0.14 * pose.shadowAlpha
    ctx.saveGState()
    ctx.scaleBy(x: 1.15, y: 0.46)
    if let grad = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [
            CGColor(srgbRed: 0, green: 0, blue: 0, alpha: shA),
            CGColor(srgbRed: 0, green: 0, blue: 0, alpha: shA * 0.4),
            CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0),
        ] as CFArray,
        locations: [0.0, 0.65, 1.0]
    ) {
        ctx.drawRadialGradient(grad, startCenter: CGPoint(x: 0, y: 10), startRadius: 3, endCenter: CGPoint(x: 0, y: 10), endRadius: shR, options: [])
    }
    ctx.restoreGState()

    // PASS 1: Die-cut sticker white outline with subtle drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -2.5 * totalScale), blur: 6.5 * totalScale, color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.15))
    for g in groups { drawSilhouette(ctx, g, color: kStickerWhite.cgColor, expand: outlineWidth) }
    ctx.restoreGState()

    // Crisp unblurred white sticker border
    for g in groups { drawSilhouette(ctx, g, color: kStickerWhite.cgColor, expand: outlineWidth) }

    // PASS 2: Depth-sorted fur & coat markings
    for g in groups { drawFillAndMarkings(ctx, g, spec, skel) }

    // PASS 3: Expressive face or custom user avatar
    drawFace(ctx, skel, pose, spec, customAvatar: customAvatar)

    // PASS 4: Expressive vector FX
    drawFX(ctx, skel, pose, spec)

    ctx.restoreGState()
}
