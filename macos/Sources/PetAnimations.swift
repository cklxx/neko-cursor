import Foundation

enum ClipID: String, CaseIterable {
    case idle, walk, run, sit, loading, lieDown, sleep, wakeUp
    case pawLeft, pawRight, pounce, drag, roll, purr, dizzy, stretch, meow

    var duration: Double {
        switch self {
        case .idle: return 3.6
        case .walk: return 0.68
        case .run: return 0.42
        case .sit: return 3.2
        case .loading: return 2.2
        case .lieDown: return 0.70
        case .sleep: return 3.6
        case .wakeUp: return 0.65
        case .pawLeft, .pawRight: return 0.42
        case .pounce: return 0.56
        case .drag: return 0.60
        case .roll: return 0.85
        case .purr: return 1.50
        case .dizzy: return 1.45
        case .stretch: return 1.55
        case .meow: return 0.85
        }
    }

    var loops: Bool {
        switch self {
        case .idle, .walk, .run, .sit, .loading, .sleep, .drag, .purr:
            return true
        default:
            return false
        }
    }
}

private func blinkAmount(_ u: Double, at: Double = 0.72) -> Double {
    let d = abs(u - at)
    return d < 0.045 ? 1.0 - sin(((0.045 - d) / 0.045) * (.pi / 2.0)) : 1.0
}

private func applySitPose(_ p: inout PetPose, breath: Double, u: Double) {
    p.pelvisY = 14.0; p.pelvisZ = -11.0
    p.chestY = 33.0 + breath * 1.1; p.chestZ = 6.0
    p.headY = 55.0 + breath * 1.4; p.headZ = 11.0
    p.headPitch = -3.0 * kDeg + sin(u * kTau) * 2.5 * kDeg
    p.legFLX = 7.2; p.legFLZ = 12.0
    p.legFRX = -7.2; p.legFRZ = 12.0
    p.legBLX = 12.2; p.legBLZ = -4.0; p.legBLY = 0.5
    p.legBRX = -12.2; p.legBRZ = -4.0; p.legBRY = 0.5
    p.tailLift = -34.0 * kDeg
    p.tailSway = 64.0 * kDeg + sin(u * kTau) * 12.0 * kDeg
    p.tailCurl = 34.0 * kDeg
    p.tailWave = 0.25
    p.tailPhase = u * kTau
    p.shadowScale = 0.94
}

private func applySleepPose(_ p: inout PetPose, breath: Double, u: Double) {
    p.pelvisY = 11.5 + breath * 0.9; p.pelvisZ = -10.0
    p.chestY = 13.5 + breath * 1.4; p.chestZ = 10.0
    p.headY = 19.5 + breath * 0.9; p.headZ = 21.0
    p.headPitch = 16.0 * kDeg; p.headYaw = 18.0 * kDeg; p.headRoll = 12.0 * kDeg
    p.earLTilt = 0.12; p.earRTilt = 0.12
    p.legFLX = 9.0; p.legFLZ = 19.0
    p.legFRX = -8.0; p.legFRZ = 17.0
    p.legBLX = 12.0; p.legBLZ = -9.0
    p.legBRX = -12.0; p.legBRZ = -9.0
    p.tailLift = -12.0 * kDeg; p.tailSway = 72.0 * kDeg; p.tailCurl = 10.0 * kDeg
    p.tailWave = 0.08; p.tailPhase = u * kTau
    p.eyeOpen = 0.0
    p.rootSquash = 0.94 + breath * 0.04
    p.shadowScale = 1.06
    p.fxZzz = 1.0
    p.fxPhase = u * kTau
}

func evalClip(_ clip: ClipID, uRaw: Double) -> PetPose {
    let u = ((uRaw.truncatingRemainder(dividingBy: 1.0)) + 1.0).truncatingRemainder(dividingBy: 1.0)
    var p = PetPose()
    let ang = u * kTau
    let breath = sin(ang)

    switch clip {
    case .idle:
        p.chestY += breath * 1.2
        p.pelvisY += breath * 0.5
        p.headY += breath * 1.5
        p.headRoll = sin(ang * 0.5) * 4.0 * kDeg
        p.headYaw = sin(ang) * 7.0 * kDeg
        p.tailLift = 42.0 * kDeg + sin(ang) * 8.0 * kDeg
        p.tailSway = sin(ang) * 18.0 * kDeg
        p.tailWave = 0.32
        p.tailPhase = ang
        p.eyeOpen = blinkAmount(u, at: 0.72)
        let tw = smoothstep(0.28, 0.31, u) * (1.0 - smoothstep(0.32, 0.37, u))
        p.earRTilt = tw * 0.45
        p.earRSpread = tw * 0.35

    case .walk:
        let stride = 12.5
        let liftH = 7.5
        func step(_ x: inout Double, _ y: inout Double, _ z: inout Double, phase: Double, bx: Double, bz: Double) {
            let ph = (u + phase).truncatingRemainder(dividingBy: 1.0)
            if ph < 0.5 {
                let s = ph * 2.0
                z = bz + lerp(-stride, stride, s)
                y = sin(s * .pi) * liftH
            } else {
                let s = (ph - 0.5) * 2.0
                z = bz + lerp(stride, -stride, s)
                y = 0.0
            }
            x = bx
        }
        step(&p.legFLX, &p.legFLY, &p.legFLZ, phase: 0.0, bx: 9.5, bz: 16.0)
        step(&p.legBRX, &p.legBRY, &p.legBRZ, phase: 0.1, bx: -9.5, bz: -16.0)
        step(&p.legFRX, &p.legFRY, &p.legFRZ, phase: 0.5, bx: -9.5, bz: 16.0)
        step(&p.legBLX, &p.legBLY, &p.legBLZ, phase: 0.6, bx: 9.5, bz: -16.0)

        let bob = abs(sin(ang * 2.0))
        p.pelvisY = 23.5 + bob * 2.2
        p.chestY = 26.5 + abs(sin(ang * 2.0 + 0.5)) * 2.4
        p.pelvisRoll = sin(ang) * 6.0 * kDeg
        p.chestRoll = -sin(ang) * 5.0 * kDeg
        p.headY = 48.5 + bob * 1.8
        p.headZ = 23.0
        p.headPitch = 5.0 * kDeg + sin(ang * 2.0) * 3.0 * kDeg
        p.headRoll = sin(ang) * 4.0 * kDeg
        p.tailLift = 46.0 * kDeg + sin(ang * 2.0) * 7.0 * kDeg
        p.tailSway = sin(ang) * 24.0 * kDeg
        p.tailWave = 0.42
        p.tailPhase = ang

    case .run:
        let stride = 19.0, liftH = 12.0
        p.legFLZ = 18.0 + sin(ang) * stride
        p.legFLY = max(0.0, cos(ang)) * liftH
        p.legFRZ = 16.0 + sin(ang + 0.35) * stride
        p.legFRY = max(0.0, cos(ang + 0.35)) * liftH
        p.legBLZ = -16.0 + sin(ang + .pi * 0.72) * stride
        p.legBLY = max(0.0, cos(ang + .pi * 0.72)) * liftH
        p.legBRZ = -18.0 + sin(ang + .pi * 0.72 + 0.35) * stride
        p.legBRY = max(0.0, cos(ang + .pi * 0.72 + 0.35)) * liftH

        let hop = max(0.0, sin(ang + 0.4))
        p.rootY = hop * 8.0
        p.rootPitch = sin(ang) * 11.0 * kDeg
        p.rootSquash = 1.0 + sin(ang * 2.0) * 0.08
        p.pelvisY = 22.0; p.pelvisZ = -17.0 - cos(ang) * 3.0
        p.chestY = 24.0; p.chestZ = 16.0 + cos(ang) * 3.0
        p.headY = 43.0; p.headZ = 27.0; p.headPitch = 10.0 * kDeg
        p.earLTilt = -0.22; p.earRTilt = -0.22
        p.tailLift = 10.0 * kDeg + sin(ang) * 10.0 * kDeg
        p.tailCurl = 12.0 * kDeg; p.tailWave = 0.5; p.tailPhase = ang
        p.shadowScale = 1.0 - hop * 0.16; p.shadowAlpha = 1.0 - hop * 0.25

    case .sit:
        applySitPose(&p, breath: breath, u: u)
        p.eyeOpen = blinkAmount(u, at: 0.65)

    case .loading:
        applySitPose(&p, breath: breath, u: u)
        p.headPitch = -12.0 * kDeg
        p.headRoll = sin(ang) * 5.0 * kDeg
        p.eyeLookY = 0.45
        p.eyeLookX = sin(ang) * 0.3
        p.spinnerAlpha = 1.0
        p.spinnerPhase = ang

    case .lieDown:
        var sitP = PetPose(); applySitPose(&sitP, breath: 0, u: 0)
        var slpP = PetPose(); applySleepPose(&slpP, breath: 0, u: 0)
        slpP.fxZzz = 0; slpP.eyeOpen = 1.0 - smoothstep(0.4, 0.95, u)
        return lerpPose(sitP, slpP, smoothstep(0.0, 1.0, u))

    case .sleep:
        applySleepPose(&p, breath: breath, u: u)

    case .wakeUp:
        var slpP = PetPose(); applySleepPose(&slpP, breath: 0, u: 0); slpP.fxZzz = 0
        let standP = PetPose()
        var res = lerpPose(slpP, standP, smoothstep(0.15, 0.85, u))
        let hop = sin(clamp((u - 0.1) / 0.6, 0.0, 1.0) * .pi)
        res.rootY = hop * 9.0
        res.rootSquash = 1.0 + (hop - 0.3) * 0.16
        res.eyeOpen = smoothstep(0.05, 0.25, u)
        res.earLSpread = hop * 0.3; res.earRSpread = hop * 0.3
        return res

    case .pawLeft, .pawRight:
        let isL = clip == .pawLeft
        let s = isL ? 1.0 : -1.0
        let snap = pow(sin(clamp(u / 0.72, 0.0, 1.0) * .pi), 0.65)
        p.chestY = 29.0 + snap * 5.0; p.chestZ = 11.0 - snap * 2.0
        p.chestRoll = -s * snap * 12.0 * kDeg
        p.headY = 52.0 + snap * 3.0; p.headYaw = s * snap * 14.0 * kDeg; p.headRoll = -s * snap * 10.0 * kDeg
        p.rootSquash = 1.0 + snap * 0.08
        if isL {
            p.legFLX = 12.0 + snap * 9.0; p.legFLY = snap * 25.0; p.legFLZ = 18.0 + snap * 16.0
        } else {
            p.legFRX = -(12.0 + snap * 9.0); p.legFRY = snap * 25.0; p.legFRZ = 18.0 + snap * 16.0
        }
        let burst = smoothstep(0.15, 0.35, u) * (1.0 - smoothstep(0.45, 0.85, u))
        if isL { p.fxBurstL = burst } else { p.fxBurstR = burst }
        p.fxPhase = ang
        p.tailLift = 54.0 * kDeg + snap * 16.0 * kDeg
        p.tailSway = -s * snap * 20.0 * kDeg

    case .pounce:
        let crouch = smoothstep(0.0, 0.24, u) * (1.0 - smoothstep(0.24, 0.42, u))
        let air = smoothstep(0.22, 0.45, u) * (1.0 - smoothstep(0.62, 0.86, u))
        let slam = smoothstep(0.66, 0.78, u) * (1.0 - smoothstep(0.78, 1.0, u))
        p.rootY = air * 20.0
        p.rootSquash = 1.0 - crouch * 0.24 + air * 0.18 - slam * 0.2
        p.chestY = 27.0 - crouch * 7.0 + air * 9.0 - slam * 5.0
        p.headY = 50.0 - crouch * 6.0 + air * 7.0 - slam * 4.0
        p.headPitch = crouch * 14.0 * kDeg - air * 14.0 * kDeg
        p.legFLY = air * 26.0; p.legFLZ = 17.0 + air * 14.0 + slam * 6.0; p.legFLX = 11.0 + air * 5.0
        p.legFRY = air * 26.0; p.legFRZ = 17.0 + air * 14.0 + slam * 6.0; p.legFRX = -(11.0 + air * 5.0)
        p.legBLY = air * 8.0; p.legBRY = air * 8.0
        p.fxBurstL = slam; p.fxBurstR = slam; p.fxPhase = ang
        p.shadowScale = 1.0 - air * 0.24 + slam * 0.14

    case .drag:
        let pull = sin(ang)
        p.pelvisY = 21.0 + abs(pull) * 2.0
        p.chestY = 23.0 + abs(sin(ang + 0.6)) * 2.0
        p.headY = 42.0; p.headZ = 25.0
        p.headPitch = 16.0 * kDeg + pull * 6.0 * kDeg; p.headYaw = sin(ang) * 14.0 * kDeg
        p.legFLZ = 20.0 + sin(ang) * 9.0; p.legFLY = max(0.0, cos(ang)) * 6.0
        p.legFRZ = 20.0 + sin(ang + .pi) * 9.0; p.legFRY = max(0.0, cos(ang + .pi)) * 6.0
        p.legBLZ = -17.0 + sin(ang + .pi) * 8.0; p.legBLY = max(0.0, cos(ang + .pi)) * 5.0
        p.legBRZ = -17.0 + sin(ang) * 8.0; p.legBRY = max(0.0, cos(ang)) * 5.0
        p.tailLift = 60.0 * kDeg; p.tailSway = sin(ang * 2.0) * 28.0 * kDeg
        p.tailWave = 0.55; p.tailPhase = ang

    case .roll:
        let k = smoothstep(0.05, 0.95, u)
        p.rootRoll = k * kTau; p.rootPivotY = 24.0
        let hop = sin(k * .pi)
        p.rootY = hop * 10.0; p.pelvisY = 22.0; p.chestY = 24.0; p.headY = 43.0; p.headZ = 16.0; p.headPitch = 12.0 * kDeg
        p.legFLY = hop * 9.0; p.legFRY = hop * 9.0; p.legBLY = hop * 9.0; p.legBRY = hop * 9.0
        p.eyeHappy = hop; p.tailLift = 15.0 * kDeg; p.tailCurl = 55.0 * kDeg
        p.shadowScale = 1.0 - hop * 0.15

    case .purr:
        applySitPose(&p, breath: breath * 0.7, u: u)
        let sway = sin(ang)
        p.headRoll = sway * 16.0 * kDeg; p.headYaw = sway * 18.0 * kDeg
        p.headPitch = -5.0 * kDeg + sin(ang * 2.0) * 4.0 * kDeg
        p.chestRoll = sway * 8.0 * kDeg
        p.rootSquash = 0.96 + sin(ang * 4.0) * 0.03
        p.eyeHappy = 1.0; p.fxHearts = 1.0; p.fxPurr = 1.0; p.fxPhase = ang
        p.tailLift = 28.0 * kDeg; p.tailSway = sway * 35.0 * kDeg; p.tailWave = 0.45

    case .dizzy:
        if u < 0.42 {
            let s = u / 0.42
            p.rootYaw = s * kTau * 2.0
            p.rootY = sin(s * .pi) * 14.0
            p.rootRoll = sin(s * kTau) * 18.0 * kDeg
            p.legFLY = 10; p.legFRY = 10; p.legBLY = 8; p.legBRY = 8
            p.eyeDizzy = 1.0; p.eyePhase = ang * 3.0; p.fxStars = s; p.fxPhase = ang * 2.0
        } else if u < 0.82 {
            let s = (u - 0.42) / 0.40
            let settle = smoothstep(0.0, 0.25, s)
            p.rootRoll = lerp(30.0 * kDeg, 108.0 * kDeg, settle)
            p.rootPivotY = 20.0; p.rootY = (1.0 - settle) * 6.0
            let wig = sin(s * kTau * 3.0)
            p.legFLY = 12 + wig * 4; p.legFRY = 12 - wig * 4
            p.legBLY = 10 - wig * 4; p.legBRY = 10 + wig * 4
            p.headRoll = -14.0 * kDeg; p.earLSpread = 0.45; p.earRSpread = 0.45
            p.eyeDizzy = 1.0; p.eyePhase = ang * 4.0; p.fxStars = 1.0; p.fxPhase = ang * 2.0
        } else {
            let s = (u - 0.82) / 0.18
            p.rootRoll = lerp(108.0 * kDeg, 0.0, smoothstep(0.0, 1.0, s))
            p.rootPivotY = 20.0; p.rootY = sin(s * .pi) * 10.0
            p.eyeDizzy = 1.0 - s; p.eyePhase = ang * 4.0; p.fxStars = 1.0 - s; p.fxPhase = ang * 2.0
        }

    case .stretch:
        let k = smoothstep(0.08, 0.35, u) * (1.0 - smoothstep(0.72, 0.96, u))
        p.pelvisY = 24.0 + k * 10.0; p.pelvisZ = -15.0 - k * 4.0
        p.chestY = 27.0 - k * 13.0; p.chestZ = 13.0 + k * 7.0
        p.headY = 50.0 - k * 19.0; p.headZ = 21.0 + k * 11.0; p.headPitch = -k * 16.0 * kDeg
        p.legFLZ = 16.0 + k * 18.0; p.legFRZ = 16.0 + k * 18.0
        p.legFLX = 9.0 - k * 2.0; p.legFRX = -9.0 + k * 2.0
        p.tailLift = lerp(38.0 * kDeg, 76.0 * kDeg, k)
        p.tailCurl = lerp(42.0 * kDeg, 26.0 * kDeg, k)
        p.eyeHappy = k; p.rootSquash = 1.0 - k * 0.08

    case .meow:
        let k = smoothstep(0.08, 0.28, u) * (1.0 - smoothstep(0.68, 0.94, u))
        p.chestY = 27.0 + k * 4.0; p.headY = 50.0 + k * 6.0; p.headZ = 22.0 + k * 3.0
        p.headPitch = -k * 18.0 * kDeg
        p.earLSpread = k * 0.25; p.earRSpread = k * 0.25
        p.mouthOpen = k; p.rootSquash = 1.0 + k * 0.08
        p.tailLift = 52.0 * kDeg + k * 22.0 * kDeg
        p.fxMeow = k; p.fxPhase = ang
    }

    return p
}

// MARK: - Stateful Desktop Pet Brain (macOS Screen Coordinates: +Y is UP)

final class PetBrain {
    var x: Double
    var y: Double
    var tx: Double
    var ty: Double
    var vx = 0.0
    var vy = 0.0
    var yaw = 0.25
    var clip: ClipID = .idle
    var clipTime = 0.0
    var pose = PetPose()
    var dragging = false

    private var oneShot: (clip: ClipID, duration: Double, elapsed: Double)? = nil
    private var forcedState: ClipID? = nil
    private var idleSeconds = 0.0
    private var lastPX: Double
    private var lastPY: Double
    private var lastDirX = 0.0
    private var shakeFlips = 0
    private var shakeSpeedSum = 0.0
    private var shakeDecay = 0.0
    private var shakeCooldown = 0.0

    var onSound: ((String) -> Void)?

    init(x: Double, y: Double) {
        self.x = x; self.y = y; self.tx = x; self.ty = y
        self.lastPX = x; self.lastPY = y
    }

    func setTarget(x: Double, y: Double, offsetX: Double, offsetY: Double, dt: Double) {
        let dx = x - lastPX
        let dy = y - lastPY
        let dist = hypot(dx, dy)
        lastPX = x; lastPY = y
        tx = x + offsetX
        ty = y + offsetY

        if dist > 2.0 {
            if clip == .sleep && oneShot == nil {
                trigger(.wakeUp)
            }
            idleSeconds = 0
            forcedState = nil

            let dirX = dx > 0 ? 1.0 : (dx < 0 ? -1.0 : 0.0)
            if dirX != 0 && lastDirX != 0 && dirX != lastDirX && abs(dx) > 6.0 {
                shakeFlips += 1
                shakeSpeedSum += dist / max(dt, 0.008)
                shakeDecay = 0.55
            }
            if dirX != 0 && abs(dx) > 4.0 { lastDirX = dirX }

            if shakeCooldown <= 0 && shakeFlips >= 5 {
                let avgSpeed = shakeSpeedSum / Double(shakeFlips)
                shakeFlips = 0
                shakeSpeedSum = 0
                if avgSpeed > 1850.0 {
                    trigger(.dizzy)
                    shakeCooldown = 2.0
                } else {
                    trigger(.purr, customDuration: 1.8)
                    shakeCooldown = 1.6
                }
            }
        }
    }

    func trigger(_ clipId: ClipID, customDuration: Double? = nil) {
        forcedState = nil
        idleSeconds = 0
        if clipId == .loading || clipId == .sleep || clipId == .sit {
            oneShot = nil
            forcedState = clipId
            clip = clipId
            clipTime = 0
        } else {
            oneShot = (clipId, customDuration ?? clipId.duration, 0.0)
            clip = clipId
            clipTime = 0
        }

        switch clipId {
        case .pawLeft: onSound?("swatL")
        case .pawRight: onSound?("swatR")
        case .pounce: onSound?("pounce")
        case .meow: onSound?("meow")
        case .purr: onSound?("purr")
        case .dizzy: onSound?("dizzy")
        case .roll: onSound?("roll")
        case .wakeUp: onSound?("chirp")
        default: break
        }
    }

    func update(dt dtRaw: Double) -> PetPose {
        let dt = clamp(dtRaw, 0.001, 0.05)
        if shakeCooldown > 0 { shakeCooldown -= dt }
        if shakeDecay > 0 {
            shakeDecay -= dt
            if shakeDecay <= 0 { shakeFlips = 0; shakeSpeedSum = 0 }
        }

        let dx = tx - x
        let dy = ty - y
        let dist = hypot(dx, dy)
        let immobilized = (oneShot?.clip == .dizzy || oneShot?.clip == .stretch)

        if !immobilized && dist > 1.2 {
            let followRate = dist > 140 ? 12.0 : 9.0
            let step = 1.0 - exp(-followRate * dt)
            let nx = x + dx * step
            let ny = y + dy * step
            vx = (nx - x) / dt
            vy = (ny - y) / dt
            x = nx; y = ny
        } else {
            let damp = exp(-14.0 * dt)
            vx *= damp; vy *= damp
        }

        let speed = hypot(vx, vy)
        if speed > 28.0 && !immobilized {
            // Note: on macOS screen coords +Y is UP, so downward screen motion is -vy
            let desiredYaw = atan2(vx, -vy)
            yaw = wrapAngle(yaw + wrapAngle(desiredYaw - yaw) * (1.0 - exp(-13.0 * dt)))
        }

        if var os = oneShot {
            os.elapsed += dt
            clip = os.clip
            clipTime = os.elapsed
            if os.elapsed >= os.duration {
                let finished = os.clip
                oneShot = nil
                if finished == .lieDown {
                    forcedState = .sleep
                    clip = .sleep
                    clipTime = 0
                }
            } else {
                oneShot = os
            }
        } else if dragging {
            clip = .drag
            clipTime += dt
        } else if speed > 360.0 {
            clip = .run
            clipTime += dt * clamp(speed / 360.0, 0.9, 1.8)
            idleSeconds = 0
        } else if speed > 28.0 {
            clip = .walk
            clipTime += dt * clamp(speed / 155.0, 0.7, 1.7)
            idleSeconds = 0
        } else if let fs = forcedState {
            clip = fs
            clipTime += dt
        } else {
            idleSeconds += dt
            if idleSeconds < 3.6 {
                clip = .idle
            } else if idleSeconds < 10.5 {
                clip = .sit
            } else if clip != .sleep {
                oneShot = (.lieDown, ClipID.lieDown.duration, 0.0)
                clip = .lieDown
                clipTime = 0
            }
            clipTime += dt
        }

        let u: Double = clip.loops
            ? (clipTime / clip.duration).truncatingRemainder(dividingBy: 1.0)
            : clamp(clipTime / clip.duration, 0.0, 0.999)

        var targetPose = evalClip(clip, uRaw: u)
        targetPose.rootYaw = wrapAngle(yaw + targetPose.rootYaw)

        if clip == .idle || clip == .sit {
            targetPose.eyeLookX = clamp((tx - x) / 80.0, -0.5, 0.5)
            targetPose.eyeLookY = clamp((ty - y) / 80.0, -0.4, 0.4)
        }

        let blend = 1.0 - exp(-17.0 * dt)
        pose = lerpPose(pose, targetPose, blend)
        return pose
    }
}
