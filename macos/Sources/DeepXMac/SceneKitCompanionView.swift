import AppKit
import SceneKit
import SwiftUI

/// Lightweight articulated SceneKit companion for Intel integrated graphics.
/// The hierarchy is a procedural rig (pivots/joints), not a skinned Blender mesh.
struct SceneKitCompanionView: NSViewRepresentable {
    let companionID: String
    let state: String
    let audioLevel: Float

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.scene = CompanionSceneFactory.makeScene(for: companionID)
        view.backgroundColor = .clear
        view.antialiasingMode = .none
        view.preferredFramesPerSecond = 30
        view.rendersContinuously = true
        view.allowsCameraControl = false
        context.coordinator.view = view
        context.coordinator.apply(state: state)
        context.coordinator.updateAudioLevel(audioLevel)
        return view
    }

    func updateNSView(_ view: SCNView, context: Context) {
        if context.coordinator.companionID != companionID {
            view.scene = CompanionSceneFactory.makeScene(for: companionID)
            context.coordinator.companionID = companionID
            context.coordinator.lastState = ""
        }
        context.coordinator.view = view
        context.coordinator.apply(state: state)
        context.coordinator.updateAudioLevel(audioLevel)
    }

    func makeCoordinator() -> Coordinator { Coordinator(companionID: companionID) }

    final class Coordinator {
        weak var view: SCNView?
        var companionID: String
        var lastState = ""
        var currentState = "idle"
        init(companionID: String) { self.companionID = companionID }

        func updateAudioLevel(_ level: Float) {
            guard currentState == "speaking",
                  let jaw = view?.scene?.rootNode.childNode(withName: "jaw", recursively: true) else { return }
            jaw.eulerAngles.x = -0.035 - CGFloat(max(0, min(1, level))) * 0.62
        }

        func apply(state: String) {
            guard state != lastState,
                  let root = view?.scene?.rootNode.childNode(withName: "characterRoot", recursively: false) else { return }
            lastState = state
            currentState = state
            let head = root.childNode(withName: "headPivot", recursively: true)
            let jaw = root.childNode(withName: "jaw", recursively: true)
            let rightArm = root.childNode(withName: "rightShoulder", recursively: true)
            let leftBrow = root.childNode(withName: "leftBrow", recursively: true)
            let rightBrow = root.childNode(withName: "rightBrow", recursively: true)
            jaw?.removeAllActions()
            rightArm?.removeAllActions()
            head?.removeAction(forKey: "headMotion")
            root.removeAction(forKey: "bodyMotion")
            leftBrow?.removeAllActions()
            rightBrow?.removeAllActions()
            root.position = SCNVector3Zero
            head?.eulerAngles = SCNVector3Zero
            jaw?.eulerAngles = SCNVector3Zero
            rightArm?.eulerAngles = SCNVector3(0, 0, -0.25)
            leftBrow?.position.y = 0.36
            rightBrow?.position.y = 0.36

            switch state {
            case "speaking":
                jaw?.eulerAngles.x = -0.035
                head?.runAction(.repeatForever(.sequence([
                    .rotateTo(x: 0.015, y: 0.055, z: 0, duration: 0.35),
                    .rotateTo(x: -0.015, y: -0.055, z: 0, duration: 0.70),
                    .rotateTo(x: 0, y: 0, z: 0, duration: 0.35)
                ])), forKey: "headMotion")
            case "listening":
                head?.runAction(.repeatForever(.sequence([
                    .rotateTo(x: -0.045, y: 0.14, z: 0.035, duration: 0.55),
                    .rotateTo(x: 0.025, y: -0.10, z: -0.02, duration: 0.75),
                    .rotateTo(x: 0, y: 0, z: 0, duration: 0.55)
                ])), forKey: "headMotion")
                leftBrow?.runAction(.moveBy(x: 0, y: 0.025, z: 0, duration: 0.18))
                rightBrow?.runAction(.moveBy(x: 0, y: 0.025, z: 0, duration: 0.18))
            case "thinking":
                head?.runAction(.repeatForever(.sequence([
                    .rotateTo(x: 0.12, y: 0.24, z: 0.08, duration: 0.45),
                    .rotateTo(x: 0.10, y: -0.08, z: 0.08, duration: 0.80)
                ])), forKey: "headMotion")
                leftBrow?.runAction(.moveBy(x: 0, y: 0.035, z: 0, duration: 0.2))
            case "wave":
                rightArm?.runAction(.repeatForever(.sequence([
                    .rotateTo(x: 0, y: 0, z: -1.05, duration: 0.25),
                    .rotateTo(x: 0, y: 0, z: -0.38, duration: 0.25)
                ])))
            default:
                root.runAction(.repeatForever(.sequence([
                    .moveBy(x: 0, y: 0.035, z: 0, duration: 1.1),
                    .moveBy(x: 0, y: -0.035, z: 0, duration: 1.1)
                ])), forKey: "bodyMotion")
            }
        }
    }
}

private enum CompanionSceneFactory {
    static func material(_ color: NSColor, metallic: CGFloat = 0.08, emission: NSColor? = nil) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = color
        m.metalness.contents = metallic
        m.roughness.contents = 0.32
        m.lightingModel = .physicallyBased
        if let emission { m.emission.contents = emission }
        return m
    }

    static func sphere(_ name: String, radius: CGFloat, color: NSColor,
                       scale: SCNVector3 = SCNVector3(1, 1, 1), emission: NSColor? = nil) -> SCNNode {
        let g = SCNSphere(radius: radius)
        g.segmentCount = 20
        g.firstMaterial = material(color, emission: emission)
        let n = SCNNode(geometry: g); n.name = name; n.scale = scale
        return n
    }

    static func roundedBox(_ name: String, size: SCNVector3, radius: CGFloat, color: NSColor) -> SCNNode {
        let g = SCNBox(width: CGFloat(size.x), height: CGFloat(size.y), length: CGFloat(size.z), chamferRadius: radius)
        g.chamferSegmentCount = 5
        g.firstMaterial = material(color, metallic: 0.18)
        let n = SCNNode(geometry: g); n.name = name
        return n
    }

    static func capsule(_ name: String, radius: CGFloat, height: CGFloat, color: NSColor) -> SCNNode {
        let g = SCNCapsule(capRadius: radius, height: height)
        g.radialSegmentCount = 12
        g.firstMaterial = material(color)
        let n = SCNNode(geometry: g); n.name = name
        return n
    }

    static func makeScene(for id: String) -> SCNScene {
        let scene = SCNScene()
        let root = SCNNode(); root.name = "characterRoot"
        scene.rootNode.addChildNode(root)

        let cyan = NSColor(calibratedRed: 0.24, green: 0.91, blue: 1.0, alpha: 1)
        let pearl = NSColor(calibratedRed: 0.88, green: 0.94, blue: 0.98, alpha: 1)
        let navy = NSColor(calibratedRed: 0.018, green: 0.045, blue: 0.09, alpha: 1)
        let palettes: [String: (NSColor, NSColor, NSColor)] = [
            "aura": (NSColor(calibratedRed: 0.12, green: 0.72, blue: 0.86, alpha: 1), cyan, .systemBlue),
            "winged_visor": (.systemIndigo, .systemPurple, cyan),
            "aero": (.systemTeal, cyan, .systemBlue),
            "nova": (.systemPurple, .systemPink, NSColor(calibratedRed: 1, green: 0.55, blue: 0.78, alpha: 1)),
            "lumi": (.systemOrange, .systemYellow, .white),
            "pulse": (.systemGreen, cyan, .systemMint)
        ]
        let p = palettes[id] ?? palettes["aura"]!
        let shell = pearl

        // Compact floating robot body, with rounded shell and a glowing chest core.
        let body = sphere("torso", radius: 0.43, color: shell, scale: SCNVector3(0.88, 1.18, 0.62))
        body.position = SCNVector3(0, -0.66, 0); root.addChildNode(body)
        let chest = sphere("chestCore", radius: 0.105, color: p.1, scale: SCNVector3(1, 1, 0.35), emission: p.1)
        chest.position = SCNVector3(0, -0.68, 0.39); root.addChildNode(chest)
        let neck = sphere("neck", radius: 0.14, color: p.0, scale: SCNVector3(1, 0.8, 0.8))
        neck.position = SCNVector3(0, -0.12, 0); root.addChildNode(neck)

        // Oversized dark glass face visor; this is the common DeepX visual language.
        let headPivot = SCNNode(); headPivot.name = "headPivot"
        headPivot.position = SCNVector3(0, 0.42, 0); root.addChildNode(headPivot)
        let head = roundedBox("head", size: SCNVector3(1.22, 0.92, 0.72), radius: 0.27, color: shell)
        head.position = SCNVector3(0, 0.18, 0); headPivot.addChildNode(head)
        let visor = roundedBox("visor", size: SCNVector3(1.04, 0.62, 0.12), radius: 0.20, color: navy)
        visor.position = SCNVector3(0, 0.19, 0.365); headPivot.addChildNode(visor)

        for x: Float in [-0.245, 0.245] {
            let eye = sphere(x < 0 ? "leftEye" : "rightEye", radius: 0.105, color: cyan,
                             scale: SCNVector3(0.82, 1.16, 0.42), emission: cyan)
            eye.position = SCNVector3(x, 0.22, 0.445); headPivot.addChildNode(eye)
            let blink = SCNAction.sequence([
                .wait(duration: x < 0 ? 2.7 : 3.05),
                .customAction(duration: 0.075) { node, _ in node.scale = SCNVector3(0.82, 0.12, 0.42) },
                .customAction(duration: 0.10) { node, _ in node.scale = SCNVector3(0.82, 1.16, 0.42) },
                .wait(duration: 0.12)
            ])
            eye.runAction(.repeatForever(blink))
        }
        for x: Float in [-0.245, 0.245] {
            let brow = sphere(x < 0 ? "leftBrow" : "rightBrow", radius: 0.06, color: p.1,
                              scale: SCNVector3(1.5, 0.22, 0.3), emission: p.1)
            brow.position = SCNVector3(x, 0.46, 0.445); headPivot.addChildNode(brow)
        }
        let jaw = SCNNode(); jaw.name = "jaw"; jaw.position = SCNVector3(0, -0.10, 0.46)
        headPivot.addChildNode(jaw)
        let mouth = roundedBox("mouth", size: SCNVector3(0.22, 0.045, 0.025), radius: 0.02, color: p.1)
        mouth.position = SCNVector3(0, 0, 0); jaw.addChildNode(mouth)

        // Short articulated arms and tiny floating feet.
        for side: Float in [-1, 1] {
            let shoulder = SCNNode()
            shoulder.name = side < 0 ? "leftShoulder" : "rightShoulder"
            shoulder.position = SCNVector3(side * 0.53, -0.38, 0); root.addChildNode(shoulder)
            let arm = capsule(side < 0 ? "leftArm" : "rightArm", radius: 0.105, height: 0.43, color: shell)
            arm.position = SCNVector3(0, -0.20, 0); shoulder.addChildNode(arm)
            let hand = sphere(side < 0 ? "leftHand" : "rightHand", radius: 0.12, color: p.0)
            hand.position = SCNVector3(0, -0.43, 0.02); shoulder.addChildNode(hand)
            shoulder.eulerAngles.z = CGFloat(side * -0.18)

            let leg = capsule(side < 0 ? "leftLeg" : "rightLeg", radius: 0.095, height: 0.25, color: p.0)
            leg.position = SCNVector3(side * 0.19, -1.17, 0.02); root.addChildNode(leg)
            let foot = sphere(side < 0 ? "leftFoot" : "rightFoot", radius: 0.13, color: shell,
                              scale: SCNVector3(1.25, 0.62, 1.0))
            foot.position = SCNVector3(side * 0.19, -1.30, 0.06); root.addChildNode(foot)
        }

        // Six silhouettes: each identity gets its own recognizable silhouette and signature ornament.
        switch id {
        case "winged_visor":
            for side: Float in [-1, 1] {
                let wing = roundedBox("wing", size: SCNVector3(0.22, 0.76, 0.13), radius: 0.10, color: p.1)
                wing.position = SCNVector3(side * 0.82, 0.86, -0.03)
                wing.eulerAngles.z = CGFloat(side * -0.62); root.addChildNode(wing)
                let tip = sphere("wingTip", radius: 0.12, color: p.2)
                tip.position = SCNVector3(side * 1.02, 1.20, -0.02); root.addChildNode(tip)
            }
        case "aero":
            for side: Float in [-1, 1] {
                let fin = sphere("aeroFin", radius: 0.36, color: p.1, scale: SCNVector3(0.32, 1.45, 0.18))
                fin.position = SCNVector3(side * 0.78, 0.42, -0.05)
                fin.eulerAngles.z = CGFloat(side * -0.48); root.addChildNode(fin)
            }
            let antenna = capsule("aeroAntenna", radius: 0.035, height: 0.30, color: p.2)
            antenna.position = SCNVector3(0, 1.02, 0); root.addChildNode(antenna)
        case "nova":
            let halo = SCNTorus(ringRadius: 0.78, pipeRadius: 0.035)
            halo.firstMaterial = material(p.1, metallic: 0.5, emission: p.1)
            let ring = SCNNode(geometry: halo); ring.name = "novaHalo"
            ring.position = SCNVector3(0, 0.57, -0.20); ring.eulerAngles.x = 0.25
            root.addChildNode(ring)
            let jewel = sphere("novaJewel", radius: 0.13, color: p.2, emission: p.2)
            jewel.position = SCNVector3(0, 1.25, 0); root.addChildNode(jewel)
        case "lumi":
            for side: Float in [-1, 1] {
                let ear = sphere("lumiEar", radius: 0.24, color: p.1, scale: SCNVector3(0.55, 1.5, 0.35))
                ear.position = SCNVector3(side * 0.73, 0.62, 0); root.addChildNode(ear)
                let inner = sphere("lumiEarGlow", radius: 0.08, color: p.2, emission: p.2)
                inner.position = SCNVector3(side * 0.75, 0.64, 0.12); root.addChildNode(inner)
            }
            let star = sphere("lumiStar", radius: 0.12, color: p.2, emission: p.2)
            star.position = SCNVector3(0, 1.18, 0); root.addChildNode(star)
        case "pulse":
            let antenna = capsule("pulseAntenna", radius: 0.035, height: 0.28, color: p.1)
            antenna.position = SCNVector3(0, 1.02, 0); root.addChildNode(antenna)
            let beacon = sphere("pulseBeacon", radius: 0.12, color: p.2, emission: p.2)
            beacon.position = SCNVector3(0, 1.18, 0); root.addChildNode(beacon)
            let chestRing = SCNTorus(ringRadius: 0.19, pipeRadius: 0.025)
            chestRing.firstMaterial = material(p.1, emission: p.1)
            let ringNode = SCNNode(geometry: chestRing); ringNode.position = SCNVector3(0, -0.68, 0.39)
            root.addChildNode(ringNode)
        default: // AURA: the central flagship companion, with paired side sensors.
            for side: Float in [-1, 1] {
                let sensor = capsule("auraSensor", radius: 0.055, height: 0.34, color: p.1)
                sensor.position = SCNVector3(side * 0.66, 0.20, 0)
                sensor.eulerAngles.z = CGFloat(side * -0.28); headPivot.addChildNode(sensor)
                let tip = sphere("auraSensorTip", radius: 0.075, color: p.2, emission: p.2)
                tip.position = SCNVector3(side * 0.70, 0.40, 0); headPivot.addChildNode(tip)
            }
        }

        let cameraNode = SCNNode()
        let camera = SCNCamera(); camera.fieldOfView = 42
        cameraNode.camera = camera; cameraNode.position = SCNVector3(0, 0.02, 5.1)
        scene.rootNode.addChildNode(cameraNode)
        let keyNode = SCNNode(); let key = SCNLight()
        key.type = .omni; key.intensity = 650
        keyNode.light = key; keyNode.position = SCNVector3(-2, 3, 4); scene.rootNode.addChildNode(keyNode)
        let fillNode = SCNNode(); let fill = SCNLight()
        fill.type = .ambient; fill.intensity = 280; fillNode.light = fill; scene.rootNode.addChildNode(fillNode)
        scene.background.contents = NSColor.clear
        return scene
    }
}
