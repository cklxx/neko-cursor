import Foundation
import CoreGraphics

// MARK: - 3D Math & Projection

let kDeg: Double = .pi / 180.0
let kTau: Double = .pi * 2.0
let kCamElev: Double = 23.0 * kDeg
let kSinE: Double = sin(kCamElev)
let kCosE: Double = cos(kCamElev)

@inline(__always)
func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
    v < lo ? lo : (v > hi ? hi : v)
}

@inline(__always)
func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
    a + (b - a) * t
}

@inline(__always)
func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
    let t = clamp((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)
}

@inline(__always)
func wrapAngle(_ a: Double) -> Double {
    atan2(sin(a), cos(a))
}

struct Vec3 {
    var x: Double
    var y: Double
    var z: Double

    static let zero = Vec3(x: 0, y: 0, z: 0)

    func adding(_ o: Vec3, scale s: Double = 1.0) -> Vec3 {
        Vec3(x: x + o.x * s, y: y + o.y * s, z: z + o.z * s)
    }
    func sub(_ o: Vec3) -> Vec3 {
        Vec3(x: x - o.x, y: y - o.y, z: z - o.z)
    }
    func dot(_ o: Vec3) -> Double {
        x * o.x + y * o.y + z * o.z
    }
    var length: Double {
        sqrt(x * x + y * y + z * z)
    }
    func normalized(fallback: Vec3 = Vec3(x: 0, y: 1, z: 0)) -> Vec3 {
        let l = length
        return l > 1e-6 ? Vec3(x: x / l, y: y / l, z: z / l) : fallback
    }
    func lerped(to o: Vec3, t: Double) -> Vec3 {
        Vec3(x: lerp(x, o.x, t), y: lerp(y, o.y, t), z: lerp(z, o.z, t))
    }
}

struct Proj2D {
    var x: Double
    var y: Double
    var depth: Double
}

@inline(__always)
func project(_ p: Vec3) -> Proj2D {
    // Returns screen coords where +x right, +y DOWN (matching Canvas2D; CGContext flips Y once)
    Proj2D(
        x: p.x,
        y: p.z * kSinE - p.y * kCosE,
        depth: p.z * kCosE + p.y * kSinE
    )
}

struct EulerBasis {
    let cy, sy, cp, sp, cr, sr: Double
    init(yaw: Double, pitch: Double, roll: Double) {
        cy = cos(yaw); sy = sin(yaw)
        cp = cos(pitch); sp = sin(pitch)
        cr = cos(roll); sr = sin(roll)
    }
    func apply(_ x: Double, _ y: Double, _ z: Double) -> Vec3 {
        let rx = x * cr - y * sr
        let ry = x * sr + y * cr
        let py = ry * cp - z * sp
        let pz = ry * sp + z * cp
        return Vec3(
            x: rx * cy + pz * sy,
            y: py,
            z: -rx * sy + pz * cy
        )
    }
}

func solveIK2(origin: Vec3, target: Vec3, upperLen: Double, lowerLen: Double, poleDir: Vec3) -> (knee: Vec3, paw: Vec3) {
    var delta = target.sub(origin)
    var dist = delta.length
    let maxReach = (upperLen + lowerLen) * 0.99
    var clampedTarget = target
    var uL = upperLen
    var lL = lowerLen

    if dist > maxReach {
        let stretch = min(dist / maxReach, 1.35)
        uL *= stretch
        lL *= stretch
        if dist > maxReach * 1.35 {
            clampedTarget = origin.adding(delta, scale: (maxReach * 1.35) / dist)
            delta = clampedTarget.sub(origin)
            dist = delta.length
        }
    }

    let dir = delta.normalized(fallback: Vec3(x: 0, y: -1, z: 0))
    let safeDist = max(dist, abs(uL - lL) + 0.4)
    var bend = poleDir.adding(dir, scale: -poleDir.dot(dir))
    if bend.length < 0.04 {
        bend = Vec3(x: 0, y: 1, z: 0).adding(dir, scale: -dir.y)
    }
    bend = bend.normalized(fallback: Vec3(x: 0, y: 1, z: 0))

    let along = clamp((uL * uL - lL * lL + safeDist * safeDist) / (2.0 * safeDist), -uL, uL)
    let out = sqrt(max(0.0, uL * uL - along * along))
    let knee = origin.adding(dir, scale: along).adding(bend, scale: out)
    return (knee, clampedTarget)
}

// MARK: - RGBA Color Helper

struct RGBA {
    let r: CGFloat
    let g: CGFloat
    let b: CGFloat
    let a: CGFloat

    init(hex: UInt32, alpha: CGFloat = 1.0) {
        self.r = CGFloat((hex >> 16) & 0xFF) / 255.0
        self.g = CGFloat((hex >> 8) & 0xFF) / 255.0
        self.b = CGFloat(hex & 0xFF) / 255.0
        self.a = alpha
    }

    var cgColor: CGColor {
        CGColor(srgbRed: r, green: g, blue: b, alpha: a)
    }
}

let kStickerWhite = RGBA(hex: 0xFAF9F5)

// MARK: - Pet Catalog (9 Unlocked Pets)

enum EyeMode { case ring, pupil, button }
enum EarStyle { case cat, shiba, round, bunny }
enum TailStyle { case cat, curled, pom }
enum CoatPattern { case solid, tabby, tuxedo, calico, siamese, shiba, hamster, bunny }

struct PetSpec {
    let id: String
    let name: String
    let enName: String
    let word: String
    let pitch: Double
    let fur: RGBA
    let rim: RGBA
    let stripeColor: RGBA?
    let patchColor: RGBA?
    let patchColor2: RGBA?
    let pointColor: RGBA?
    let cheekColor: RGBA?
    let eyeMode: EyeMode
    let eyeColor: RGBA
    let pupilColor: RGBA?
    let lidColor: RGBA
    let noseColor: RGBA?
    let mouthColor: RGBA
    let earInner: RGBA?
    let pattern: CoatPattern
    let scale: Double
    let headScale: (Double, Double, Double)
    let earStyle: EarStyle
    let tailStyle: TailStyle
    let bodyScale: Double
}

let kPetCatalog: [PetSpec] = [
    PetSpec(
        id: "black", name: "黑猫", enName: "Black Cat", word: "MEOW!", pitch: 1.0,
        fur: RGBA(hex: 0x0B0B0E), rim: RGBA(hex: 0x3F3F46),
        stripeColor: nil, patchColor: nil, patchColor2: nil, pointColor: nil, cheekColor: nil,
        eyeMode: .ring, eyeColor: RGBA(hex: 0xF0B93A), pupilColor: nil, lidColor: RGBA(hex: 0xF0B93A),
        noseColor: nil, mouthColor: RGBA(hex: 0xB23244), earInner: nil,
        pattern: .solid, scale: 1.0, headScale: (26.5, 20.5, 22.0),
        earStyle: .cat, tailStyle: .cat, bodyScale: 1.0
    ),
    PetSpec(
        id: "orange", name: "橘猫", enName: "Orange Tabby", word: "MEOW!", pitch: 0.92,
        fur: RGBA(hex: 0xEE8E36), rim: RGBA(hex: 0xB85512),
        stripeColor: RGBA(hex: 0xC55C14), patchColor: nil, patchColor2: nil, pointColor: nil, cheekColor: nil,
        eyeMode: .pupil, eyeColor: RGBA(hex: 0xFFF6DF), pupilColor: RGBA(hex: 0x1D0E05), lidColor: RGBA(hex: 0x5C2A09),
        noseColor: RGBA(hex: 0xE06B68), mouthColor: RGBA(hex: 0x7E1B28), earInner: RGBA(hex: 0xF5B89E),
        pattern: .tabby, scale: 1.02, headScale: (27.5, 21.0, 22.5),
        earStyle: .cat, tailStyle: .cat, bodyScale: 1.05
    ),
    PetSpec(
        id: "tuxedo", name: "奶牛猫", enName: "Tuxedo Cat", word: "MEOW!", pitch: 1.06,
        fur: RGBA(hex: 0x15151A), rim: RGBA(hex: 0x43434C),
        stripeColor: nil, patchColor: RGBA(hex: 0xF6F6F2), patchColor2: nil, pointColor: nil, cheekColor: nil,
        eyeMode: .pupil, eyeColor: RGBA(hex: 0xC9EC76), pupilColor: RGBA(hex: 0x12170C), lidColor: RGBA(hex: 0x33333A),
        noseColor: RGBA(hex: 0xE88794), mouthColor: RGBA(hex: 0xA83042), earInner: RGBA(hex: 0x4A3A3E),
        pattern: .tuxedo, scale: 1.0, headScale: (26.5, 20.5, 22.0),
        earStyle: .cat, tailStyle: .cat, bodyScale: 1.0
    ),
    PetSpec(
        id: "calico", name: "三花猫", enName: "Calico Cat", word: "MEOW!", pitch: 1.12,
        fur: RGBA(hex: 0xF5F1E7), rim: RGBA(hex: 0xC8BFB0),
        stripeColor: nil, patchColor: RGBA(hex: 0xEB8B38), patchColor2: RGBA(hex: 0x262324), pointColor: nil, cheekColor: nil,
        eyeMode: .pupil, eyeColor: RGBA(hex: 0xF5C651), pupilColor: RGBA(hex: 0x1F1407), lidColor: RGBA(hex: 0x5A4738),
        noseColor: RGBA(hex: 0xEE8B92), mouthColor: RGBA(hex: 0xB33949), earInner: RGBA(hex: 0xF4BDC3),
        pattern: .calico, scale: 1.0, headScale: (26.5, 20.5, 22.0),
        earStyle: .cat, tailStyle: .cat, bodyScale: 1.0
    ),
    PetSpec(
        id: "snow", name: "白猫", enName: "Snow Cat", word: "MEW~", pitch: 1.18,
        fur: RGBA(hex: 0xF7F7F4), rim: RGBA(hex: 0xC4C4BE),
        stripeColor: nil, patchColor: nil, patchColor2: nil, pointColor: nil, cheekColor: nil,
        eyeMode: .pupil, eyeColor: RGBA(hex: 0x7CC6FA), pupilColor: RGBA(hex: 0x12263A), lidColor: RGBA(hex: 0x6A7580),
        noseColor: RGBA(hex: 0xF29BA5), mouthColor: RGBA(hex: 0xC95264), earInner: RGBA(hex: 0xF7C3CA),
        pattern: .solid, scale: 0.99, headScale: (26.5, 20.5, 22.0),
        earStyle: .cat, tailStyle: .cat, bodyScale: 0.98
    ),
    PetSpec(
        id: "siamese", name: "暹罗猫", enName: "Siamese", word: "MEOW!", pitch: 0.96,
        fur: RGBA(hex: 0xEFE4D1), rim: RGBA(hex: 0xBDAE96),
        stripeColor: nil, patchColor: nil, patchColor2: nil, pointColor: RGBA(hex: 0x3D2B22), cheekColor: nil,
        eyeMode: .pupil, eyeColor: RGBA(hex: 0x67B4F7), pupilColor: RGBA(hex: 0x0F2038), lidColor: RGBA(hex: 0x3D2B22),
        noseColor: RGBA(hex: 0x3A261D), mouthColor: RGBA(hex: 0x9B3141), earInner: RGBA(hex: 0x574035),
        pattern: .siamese, scale: 0.99, headScale: (25.5, 20.0, 22.0),
        earStyle: .cat, tailStyle: .cat, bodyScale: 0.96
    ),
    PetSpec(
        id: "shiba", name: "柴犬", enName: "Shiba Inu", word: "WOOF!", pitch: 0.72,
        fur: RGBA(hex: 0xE18D3C), rim: RGBA(hex: 0xAC5B16),
        stripeColor: nil, patchColor: RGBA(hex: 0xFAF2E1), patchColor2: nil, pointColor: nil, cheekColor: nil,
        eyeMode: .button, eyeColor: RGBA(hex: 0x1B130C), pupilColor: RGBA(hex: 0xFFFFFF), lidColor: RGBA(hex: 0x693810),
        noseColor: RGBA(hex: 0x1C1612), mouthColor: RGBA(hex: 0xC04856), earInner: RGBA(hex: 0xF5C6A8),
        pattern: .shiba, scale: 1.03, headScale: (27.0, 21.5, 23.0),
        earStyle: .shiba, tailStyle: .curled, bodyScale: 1.04
    ),
    PetSpec(
        id: "hamster", name: "仓鼠", enName: "Hamster", word: "SQUEAK!", pitch: 1.55,
        fur: RGBA(hex: 0xE5AA62), rim: RGBA(hex: 0xB57933),
        stripeColor: nil, patchColor: RGBA(hex: 0xFBF5E8), patchColor2: nil, pointColor: nil, cheekColor: RGBA(hex: 0xF49EA4),
        eyeMode: .button, eyeColor: RGBA(hex: 0x16110C), pupilColor: RGBA(hex: 0xFFFFFF), lidColor: RGBA(hex: 0x754C1D),
        noseColor: RGBA(hex: 0xEA8892), mouthColor: RGBA(hex: 0xC04D5B), earInner: RGBA(hex: 0xF4B8BE),
        pattern: .hamster, scale: 0.92, headScale: (27.0, 23.0, 24.0),
        earStyle: .round, tailStyle: .pom, bodyScale: 1.18
    ),
    PetSpec(
        id: "bunny", name: "小兔", enName: "Bunny", word: "HOP!", pitch: 1.38,
        fur: RGBA(hex: 0xC5C3BE), rim: RGBA(hex: 0x908E89),
        stripeColor: nil, patchColor: RGBA(hex: 0xF5F4F0), patchColor2: nil, pointColor: nil, cheekColor: nil,
        eyeMode: .button, eyeColor: RGBA(hex: 0x1A1818), pupilColor: RGBA(hex: 0xFFFFFF), lidColor: RGBA(hex: 0x6A6865),
        noseColor: RGBA(hex: 0xEF9CA6), mouthColor: RGBA(hex: 0xC85A6A), earInner: RGBA(hex: 0xF3C1C8),
        pattern: .bunny, scale: 0.98, headScale: (25.0, 21.0, 22.0),
        earStyle: .bunny, tailStyle: .pom, bodyScale: 1.05
    ),
]

func petSpec(for id: String) -> PetSpec {
    kPetCatalog.first(where: { $0.id == id }) ?? kPetCatalog[0]
}

// MARK: - Pose Structure

struct PetPose {
    var rootX = 0.0, rootY = 0.0, rootZ = 0.0
    var rootYaw = 0.0, rootPitch = 0.0, rootRoll = 0.0, rootPivotY = 18.0, rootSquash = 1.0

    var pelvisX = 0.0, pelvisY = 24.0, pelvisZ = -15.0, pelvisRoll = 0.0
    var chestX = 0.0, chestY = 27.0, chestZ = 13.0, chestRoll = 0.0
    var headX = 0.0, headY = 50.0, headZ = 21.0, headYaw = 0.0, headPitch = 0.0, headRoll = 0.0

    var earLTilt = 0.0, earLSpread = 0.0
    var earRTilt = 0.0, earRSpread = 0.0

    var legFLX = 10.0, legFLY = 0.0, legFLZ = 16.0
    var legFRX = -10.0, legFRY = 0.0, legFRZ = 16.0
    var legBLX = 10.0, legBLY = 0.0, legBLZ = -16.0
    var legBRX = -10.0, legBRY = 0.0, legBRZ = -16.0

    var tailLift = 38.0 * kDeg, tailSway = 0.0, tailCurl = 42.0 * kDeg, tailWave = 0.0, tailPhase = 0.0
    var eyeOpen = 1.0, eyeLookX = 0.0, eyeLookY = 0.0, eyeHappy = 0.0, eyeDizzy = 0.0, eyePhase = 0.0
    var mouthOpen = 0.0
    var spinnerAlpha = 0.0, spinnerPhase = 0.0
    var shadowAlpha = 1.0, shadowScale = 1.0
    var fxZzz = 0.0, fxHearts = 0.0, fxStars = 0.0, fxBurstL = 0.0, fxBurstR = 0.0, fxPurr = 0.0, fxMeow = 0.0, fxPhase = 0.0
}

func lerpPose(_ a: PetPose, _ b: PetPose, _ t: Double) -> PetPose {
    var o = PetPose()
    o.rootX = lerp(a.rootX, b.rootX, t)
    o.rootY = lerp(a.rootY, b.rootY, t)
    o.rootZ = lerp(a.rootZ, b.rootZ, t)
    o.rootYaw = a.rootYaw + wrapAngle(b.rootYaw - a.rootYaw) * t
    o.rootPitch = a.rootPitch + wrapAngle(b.rootPitch - a.rootPitch) * t
    o.rootRoll = a.rootRoll + wrapAngle(b.rootRoll - a.rootRoll) * t
    o.rootPivotY = lerp(a.rootPivotY, b.rootPivotY, t)
    o.rootSquash = lerp(a.rootSquash, b.rootSquash, t)

    o.pelvisX = lerp(a.pelvisX, b.pelvisX, t)
    o.pelvisY = lerp(a.pelvisY, b.pelvisY, t)
    o.pelvisZ = lerp(a.pelvisZ, b.pelvisZ, t)
    o.pelvisRoll = lerp(a.pelvisRoll, b.pelvisRoll, t)

    o.chestX = lerp(a.chestX, b.chestX, t)
    o.chestY = lerp(a.chestY, b.chestY, t)
    o.chestZ = lerp(a.chestZ, b.chestZ, t)
    o.chestRoll = lerp(a.chestRoll, b.chestRoll, t)

    o.headX = lerp(a.headX, b.headX, t)
    o.headY = lerp(a.headY, b.headY, t)
    o.headZ = lerp(a.headZ, b.headZ, t)
    o.headYaw = a.headYaw + wrapAngle(b.headYaw - a.headYaw) * t
    o.headPitch = lerp(a.headPitch, b.headPitch, t)
    o.headRoll = lerp(a.headRoll, b.headRoll, t)

    o.earLTilt = lerp(a.earLTilt, b.earLTilt, t)
    o.earLSpread = lerp(a.earLSpread, b.earLSpread, t)
    o.earRTilt = lerp(a.earRTilt, b.earRTilt, t)
    o.earRSpread = lerp(a.earRSpread, b.earRSpread, t)

    o.legFLX = lerp(a.legFLX, b.legFLX, t); o.legFLY = lerp(a.legFLY, b.legFLY, t); o.legFLZ = lerp(a.legFLZ, b.legFLZ, t)
    o.legFRX = lerp(a.legFRX, b.legFRX, t); o.legFRY = lerp(a.legFRY, b.legFRY, t); o.legFRZ = lerp(a.legFRZ, b.legFRZ, t)
    o.legBLX = lerp(a.legBLX, b.legBLX, t); o.legBLY = lerp(a.legBLY, b.legBLY, t); o.legBLZ = lerp(a.legBLZ, b.legBLZ, t)
    o.legBRX = lerp(a.legBRX, b.legBRX, t); o.legBRY = lerp(a.legBRY, b.legBRY, t); o.legBRZ = lerp(a.legBRZ, b.legBRZ, t)

    o.tailLift = lerp(a.tailLift, b.tailLift, t)
    o.tailSway = lerp(a.tailSway, b.tailSway, t)
    o.tailCurl = lerp(a.tailCurl, b.tailCurl, t)
    o.tailWave = lerp(a.tailWave, b.tailWave, t)
    o.tailPhase = a.tailPhase + wrapAngle(b.tailPhase - a.tailPhase) * t

    o.eyeOpen = lerp(a.eyeOpen, b.eyeOpen, t)
    o.eyeLookX = lerp(a.eyeLookX, b.eyeLookX, t)
    o.eyeLookY = lerp(a.eyeLookY, b.eyeLookY, t)
    o.eyeHappy = lerp(a.eyeHappy, b.eyeHappy, t)
    o.eyeDizzy = lerp(a.eyeDizzy, b.eyeDizzy, t)
    o.eyePhase = lerp(a.eyePhase, b.eyePhase, t)

    o.mouthOpen = lerp(a.mouthOpen, b.mouthOpen, t)
    o.spinnerAlpha = lerp(a.spinnerAlpha, b.spinnerAlpha, t)
    o.spinnerPhase = lerp(a.spinnerPhase, b.spinnerPhase, t)
    o.shadowAlpha = lerp(a.shadowAlpha, b.shadowAlpha, t)
    o.shadowScale = lerp(a.shadowScale, b.shadowScale, t)

    o.fxZzz = lerp(a.fxZzz, b.fxZzz, t)
    o.fxHearts = lerp(a.fxHearts, b.fxHearts, t)
    o.fxStars = lerp(a.fxStars, b.fxStars, t)
    o.fxBurstL = lerp(a.fxBurstL, b.fxBurstL, t)
    o.fxBurstR = lerp(a.fxBurstR, b.fxBurstR, t)
    o.fxPurr = lerp(a.fxPurr, b.fxPurr, t)
    o.fxMeow = lerp(a.fxMeow, b.fxMeow, t)
    o.fxPhase = lerp(a.fxPhase, b.fxPhase, t)
    return o
}

// MARK: - Solved 3D Skeleton

enum SolvedEar {
    case round(side: Double, center: Vec3, r: Double)
    case bunny(side: Double, base: Vec3, mid: Vec3, tip: Vec3, rBase: Double, rTip: Double)
    case pointed(side: Double, bFO: Vec3, bBO: Vec3, bIF: Vec3, bIB: Vec3, tip: Vec3)
}

struct SolvedLeg {
    let front: Bool
    let side: Double
    let hip: Vec3
    let knee: Vec3
    let paw: Vec3
}

struct SolvedEye {
    let side: Double
    let pos: Vec3
    let normal: Vec3
}

struct SolvedSkeleton {
    let pelvis, mid, chest, neck, headCenter: Vec3
    let hRight, hUp, hFwd: Vec3
    let earL, earR: SolvedEar
    let legs: [SolvedLeg]
    let tailPoints: [(p: Vec3, r: Double)]
    let eyeL, eyeR: SolvedEye
    let nosePos, mouthPos, foreheadPos, headTopPos: Vec3
    let bodyScale: Double

    func headPoint(_ lx: Double, _ ly: Double, _ lz: Double) -> Vec3 {
        Vec3(
            x: headCenter.x + hRight.x * lx + hUp.x * ly + hFwd.x * lz,
            y: headCenter.y + hRight.y * lx + hUp.y * ly + hFwd.y * lz,
            z: headCenter.z + hRight.z * lx + hUp.z * ly + hFwd.z * lz
        )
    }
}

func solveSkeleton(pose p: PetPose, spec: PetSpec) -> SolvedSkeleton {
    let bs = spec.bodyScale
    let sq = clamp(p.rootSquash, 0.55, 1.55)
    let invSq = 1.0 / sqrt(sq)
    let piv = p.rootPivotY
    let rotRoot = EulerBasis(yaw: p.rootYaw, pitch: p.rootPitch, roll: p.rootRoll)

    func xformVec(_ v: Vec3) -> Vec3 { rotRoot.apply(v.x * invSq, v.y * sq, v.z * invSq) }
    func xformDir(_ v: Vec3) -> Vec3 { rotRoot.apply(v.x, v.y, v.z) }
    func rawPt(_ v: Vec3) -> Vec3 {
        let r = rotRoot.apply(v.x * invSq, v.y * sq - piv, v.z * invSq)
        return Vec3(x: r.x + p.rootX, y: r.y + piv + p.rootY, z: r.z + p.rootZ)
    }

    let rawPelvis = Vec3(x: p.pelvisX, y: p.pelvisY, z: p.pelvisZ)
    let rawChest = Vec3(x: p.chestX, y: p.chestY, z: p.chestZ)
    let minBodyY = min(rawPt(rawPelvis).y - p.rootY, rawPt(rawChest).y - p.rootY)
    let groundLift = max(0.0, 9.0 - minBodyY)

    func xformPt(_ v: Vec3) -> Vec3 {
        let q = rawPt(v)
        return Vec3(x: q.x, y: q.y + groundLift, z: q.z)
    }

    let spineDelta = rawChest.sub(rawPelvis)
    let spineDir = spineDelta.normalized(fallback: Vec3(x: 0, y: 0, z: 1))
    let spineLen = spineDelta.length
    let upTilt = smoothstep(0.05, 0.85, spineDir.y)
    let fwdFlat = Vec3(x: spineDelta.x, y: 0, z: max(spineDelta.z, -6.0) + 9.0 + 6.0 * upTilt)
        .normalized(fallback: Vec3(x: 0, y: 0, z: 1))
    let rightAxis = Vec3(x: fwdFlat.z, y: 0, z: -fwdFlat.x)
    var spineUp = Vec3(x: -fwdFlat.x * upTilt, y: 1.0 - upTilt, z: -fwdFlat.z * upTilt)
    spineUp = spineUp.adding(spineDir, scale: -spineUp.dot(spineDir)).normalized()

    let archLift = clamp(1.5 + (28.0 - spineLen) * 0.3, -2.0, 7.5)
    let midLocal = rawPelvis.lerped(to: rawChest, t: 0.5).adding(spineUp, scale: archLift)
    let neckLocal = rawChest.lerped(to: Vec3(x: p.headX, y: p.headY - 10.0, z: p.headZ - 2.0), t: 0.52)

    let pelvis = xformPt(rawPelvis)
    let mid = xformPt(midLocal)
    let chest = xformPt(rawChest)
    let neck = xformPt(neckLocal)

    let headCenter = xformPt(Vec3(x: p.headX, y: p.headY, z: p.headZ))
    let rotHead = EulerBasis(yaw: p.headYaw, pitch: p.headPitch, roll: p.headRoll)
    let hRight = xformVec(rotHead.apply(1, 0, 0))
    let hUp = xformVec(rotHead.apply(0, 1, 0))
    let hFwd = xformVec(rotHead.apply(0, 0, 1))

    func headPoint(_ lx: Double, _ ly: Double, _ lz: Double) -> Vec3 {
        Vec3(
            x: headCenter.x + hRight.x * lx + hUp.x * ly + hFwd.x * lz,
            y: headCenter.y + hRight.y * lx + hUp.y * ly + hFwd.y * lz,
            z: headCenter.z + hRight.z * lx + hUp.z * ly + hFwd.z * lz
        )
    }

    let (hx, hy, hz) = spec.headScale
    func buildEar(side s: Double, tilt: Double, spr: Double) -> SolvedEar {
        switch spec.earStyle {
        case .round:
            return .round(side: s, center: headPoint(s * hx * 0.64, hy * 0.72, -1), r: 7.4 * spec.scale)
        case .bunny:
            let base = headPoint(s * hx * 0.34, hy * 0.78, -2)
            let midE = headPoint(s * (hx * 0.44 + spr * 10), hy * 1.48 - abs(tilt) * 6, -4 + tilt * 10)
            let tip = headPoint(s * (hx * 0.56 + spr * 16), hy * 2.02 - abs(tilt) * 14, -6 + tilt * 18)
            return .bunny(side: s, base: base, mid: midE, tip: tip, rBase: 6.4, rTip: 4.5)
        case .cat, .shiba:
            let tall = spec.earStyle == .shiba ? 1.44 : 1.56
            let bFO = headPoint(s * hx * 0.76, hy * 0.24, hz * 0.28)
            let bBO = headPoint(s * hx * 0.72, hy * 0.22, -hz * 0.48)
            let bIF = headPoint(s * hx * 0.16, hy * 0.78, hz * 0.24)
            let bIB = headPoint(s * hx * 0.18, hy * 0.76, -hz * 0.36)
            let tip = headPoint(s * (hx * 0.64 + spr * 8), hy * tall - abs(tilt) * 5, -hz * 0.08 + tilt * 12)
            return .pointed(side: s, bFO: bFO, bBO: bBO, bIF: bIF, bIB: bIB, tip: tip)
        }
    }

    let earL = buildEar(side: 1, tilt: p.earLTilt, spr: p.earLSpread)
    let earR = buildEar(side: -1, tilt: p.earRTilt, spr: p.earRSpread)

    let poleFront = xformDir(Vec3(x: 0, y: 0.25, z: -1))
    let poleBack = xformDir(Vec3(x: 0, y: 0.3, z: 1))

    func hipAnchor(_ base: Vec3, side: Double, sx: Double, sy: Double, sz: Double, rollAngle: Double) -> Vec3 {
        let cr = cos(rollAngle), sr = sin(rollAngle)
        let rx = side * sx * cr + sy * sr
        let ry = side * sx * sr - sy * cr
        let loc = Vec3(x: base.x, y: base.y + ry, z: base.z)
            .adding(rightAxis, scale: rx)
            .adding(fwdFlat, scale: sz)
        return xformPt(loc)
    }

    let shFL = hipAnchor(rawChest, side: 1, sx: 9.2 * bs, sy: 5.5, sz: 2.5, rollAngle: p.chestRoll)
    let shFR = hipAnchor(rawChest, side: -1, sx: 9.2 * bs, sy: 5.5, sz: 2.5, rollAngle: p.chestRoll)
    let hipBL = hipAnchor(rawPelvis, side: 1, sx: 9.5 * bs, sy: 4.5, sz: -2.0, rollAngle: p.pelvisRoll)
    let hipBR = hipAnchor(rawPelvis, side: -1, sx: 9.5 * bs, sy: 4.5, sz: -2.0, rollAngle: p.pelvisRoll)

    let ikFL = solveIK2(origin: shFL, target: xformPt(Vec3(x: p.legFLX, y: p.legFLY + 4.5, z: p.legFLZ)), upperLen: 11.2, lowerLen: 10.8, poleDir: poleFront)
    let ikFR = solveIK2(origin: shFR, target: xformPt(Vec3(x: p.legFRX, y: p.legFRY + 4.5, z: p.legFRZ)), upperLen: 11.2, lowerLen: 10.8, poleDir: poleFront)
    let ikBL = solveIK2(origin: hipBL, target: xformPt(Vec3(x: p.legBLX, y: p.legBLY + 4.5, z: p.legBLZ)), upperLen: 12.2, lowerLen: 11.4, poleDir: poleBack)
    let ikBR = solveIK2(origin: hipBR, target: xformPt(Vec3(x: p.legBRX, y: p.legBRY + 4.5, z: p.legBRZ)), upperLen: 12.2, lowerLen: 11.4, poleDir: poleBack)

    let legs = [
        SolvedLeg(front: true, side: 1, hip: shFL, knee: ikFL.knee, paw: ikFL.paw),
        SolvedLeg(front: true, side: -1, hip: shFR, knee: ikFR.knee, paw: ikFR.paw),
        SolvedLeg(front: false, side: 1, hip: hipBL, knee: ikBL.knee, paw: ikBL.paw),
        SolvedLeg(front: false, side: -1, hip: hipBR, knee: ikBR.knee, paw: ikBR.paw),
    ]

    // Articulated Tail
    var tailPoints: [(p: Vec3, r: Double)] = []
    var tailBaseLocal = rawPelvis.adding(fwdFlat, scale: -11.0 * bs)
    tailBaseLocal.y += 3.5

    if spec.tailStyle == .pom {
        let pt = xformPt(tailBaseLocal.adding(fwdFlat, scale: -4.5))
        tailPoints.append((pt, spec.id == "bunny" ? 7.2 : 4.2))
    } else {
        let segCount = spec.tailStyle == .curled ? 9 : 11
        let segLen = (spec.tailStyle == .curled ? 4.4 : 5.0) * spec.scale
        var cur = tailBaseLocal
        var pitchA = p.tailLift
        let yawA = .pi + p.tailSway
        for i in 0...segCount {
            let u = Double(i) / Double(segCount)
            let r = lerp(4.6, spec.tailStyle == .curled ? 3.2 : 2.2, u)
            var wp = xformPt(cur)
            wp.y = max(wp.y, r + 1.5)
            tailPoints.append((wp, r))

            let waveOff = sin(p.tailPhase + u * 3.8) * p.tailWave * u
            let curCurl = spec.tailStyle == .curled ? 0.34 : p.tailCurl / Double(segCount)
            pitchA += curCurl * (0.65 + 0.7 * u)
            let sideSign = p.tailSway < 0 ? -1.0 : 1.0
            let sideCurl = p.tailLift < 0 ? u * 0.75 * sideSign : 0.0
            let segYaw = yawA + waveOff + sideCurl
            cur = Vec3(
                x: cur.x + sin(segYaw) * cos(pitchA) * segLen,
                y: cur.y + sin(pitchA) * segLen,
                z: cur.z + cos(segYaw) * cos(pitchA) * segLen
            )
        }
    }

    func makeEye(side s: Double) -> SolvedEye {
        let az = s * 0.48
        let el = 0.08
        let nx = sin(az) * cos(el)
        let ny = sin(el)
        let nz = cos(az) * cos(el)
        let pos = headPoint(nx * hx * 0.94, ny * hy * 0.94, nz * hz * 0.94)
        let normal = Vec3(
            x: hRight.x * nx + hUp.x * ny + hFwd.x * nz,
            y: hRight.y * nx + hUp.y * ny + hFwd.y * nz,
            z: hRight.z * nx + hUp.z * ny + hFwd.z * nz
        ).normalized()
        return SolvedEye(side: s, pos: pos, normal: normal)
    }

    return SolvedSkeleton(
        pelvis: pelvis, mid: mid, chest: chest, neck: neck, headCenter: headCenter,
        hRight: hRight, hUp: hUp, hFwd: hFwd,
        earL: earL, earR: earR, legs: legs, tailPoints: tailPoints,
        eyeL: makeEye(side: 1), eyeR: makeEye(side: -1),
        nosePos: headPoint(0, -hy * 0.14, hz * 0.98),
        mouthPos: headPoint(0, -hy * 0.34, hz * 0.94),
        foreheadPos: headPoint(0, hy * 0.56, hz * 0.85),
        headTopPos: headPoint(0, hy * 1.18, 0),
        bodyScale: bs
    )
}
