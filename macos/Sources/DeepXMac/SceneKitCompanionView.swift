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
    static func material(_ color: NSColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = color
        m.lightingModel = .lambert
        m.isDoubleSided = true
        return m
    }

    static func orb(_ name: String, radius: CGFloat, color: NSColor,
                    scale: SCNVector3 = SCNVector3(1, 1, 1)) -> SCNNode {
        let geometry = SCNSphere(radius: radius)
        geometry.segmentCount = 14
        geometry.firstMaterial = material(color)
        let node = SCNNode(geometry: geometry)
        node.name = name
        node.scale = scale
        return node
    }

    static func makeScene(for id: String) -> SCNScene {
        let scene = SCNScene()
        let root = SCNNode()
        root.name = "characterRoot"
        scene.rootNode.addChildNode(root)

        let palettes: [String: [NSColor]] = [
            "aura": [.systemTeal, .systemBlue, .systemPink],
            "winged_visor": [.systemIndigo, .systemPurple, .systemCyan],
            "aero": [.systemCyan, .systemGray, .systemBlue],
            "nova": [.systemPink, .systemPurple, .systemOrange],
            "lumi": [.systemYellow, .systemTeal, .white],
            "pulse": [.systemGreen, .systemBlue, .systemRed]
        ]
        let colors = palettes[id] ?? palettes["aura"]!

        let torso = orb("torso", radius: 0.53, color: colors[0], scale: SCNVector3(0.78, 1.08, 0.50))
        torso.position = SCNVector3(0, -0.66, 0)
        root.addChildNode(torso)
        let neck = orb("neck", radius: 0.20, color: colors[1], scale: SCNVector3(0.72, 1.0, 0.8))
        neck.position = SCNVector3(0, 0.03, 0)
        root.addChildNode(neck)

        // Head pivot, facial features and jaw form a small articulated rig.
        let headPivot = SCNNode()
        headPivot.name = "headPivot"
        headPivot.position = SCNVector3(0, 0.58, 0)
        root.addChildNode(headPivot)
        let head = orb("head", radius: 0.66, color: NSColor(calibratedRed: 0.82, green: 0.73, blue: 0.68, alpha: 1),
                       scale: SCNVector3(0.92, 1.0, 0.78))
        head.position = SCNVector3(0, 0.14, 0)
        headPivot.addChildNode(head)
        let hair = orb("hair", radius: 0.68, color: colors[1], scale: SCNVector3(1.0, 0.43, 0.82))
        hair.position = SCNVector3(0, 0.55, -0.02)
        headPivot.addChildNode(hair)

        for x: Float in [-0.25, 0.25] {
            let eye = orb(x < 0 ? "leftEye" : "rightEye", radius: 0.075, color: .black,
                          scale: SCNVector3(1, 1.2, 0.5))
            eye.position = SCNVector3(x, 0.20, 0.49)
            headPivot.addChildNode(eye)
            let blink = SCNAction.sequence([
                .wait(duration: x < 0 ? 2.8 : 3.35),
                .customAction(duration: 0.075) { node, _ in node.scale.y = 0.12 },
                .customAction(duration: 0.10) { node, _ in node.scale.y = 1.2 },
                .wait(duration: 0.12)
            ])
            eye.runAction(.repeatForever(blink))
            let glint = orb("eyeGlint", radius: 0.022, color: .white)
            glint.position = SCNVector3(x - 0.018, 0.225, 0.535)
            headPivot.addChildNode(glint)
        }

        for x: Float in [-0.25, 0.25] {
            let brow = orb(x < 0 ? "leftBrow" : "rightBrow", radius: 0.09, color: colors[1],
                           scale: SCNVector3(1.65, 0.28, 0.38))
            brow.position = SCNVector3(x, 0.36, 0.49)
            headPivot.addChildNode(brow)
        }

        let jaw = SCNNode()
        jaw.name = "jaw"
        jaw.position = SCNVector3(0, -0.06, 0.48)
        headPivot.addChildNode(jaw)
        let mouth = orb("mouth", radius: 0.105,
                        color: NSColor(calibratedRed: 0.32, green: 0.07, blue: 0.12, alpha: 1),
                        scale: SCNVector3(1.55, 0.30, 0.35))
        mouth.position = SCNVector3(0, -0.02, 0.04)
        jaw.addChildNode(mouth)

        // Shoulder pivots allow arm motion around the shoulder instead of rotating in place.
        for side: Float in [-1, 1] {
            let shoulder = SCNNode()
            shoulder.name = side < 0 ? "leftShoulder" : "rightShoulder"
            shoulder.position = SCNVector3(side * 0.55, -0.32, 0)
            root.addChildNode(shoulder)
            let arm = orb(side < 0 ? "leftArm" : "rightArm", radius: 0.32, color: colors[0],
                          scale: SCNVector3(0.55, 1.65, 0.55))
            arm.position = SCNVector3(0, -0.28, 0)
            shoulder.addChildNode(arm)
            let hand = orb(side < 0 ? "leftHand" : "rightHand", radius: 0.16, color: colors[2])
            hand.position = SCNVector3(0, -0.56, 0)
            shoulder.addChildNode(hand)
            shoulder.eulerAngles.z = CGFloat(side * -0.25)
        }

        if id == "winged_visor" {
            for side: Float in [-1, 1] {
                let wing = orb("wing", radius: 0.38, color: colors[2], scale: SCNVector3(0.35, 1.6, 0.18))
                wing.position = SCNVector3(side * 0.72, 0.92, -0.12)
                wing.eulerAngles.z = CGFloat(side * -0.55)
                root.addChildNode(wing)
            }
            let visor = orb("visor", radius: 0.30, color: colors[2], scale: SCNVector3(2.0, 0.28, 0.35))
            visor.position = SCNVector3(0, 0.20, 0.55)
            headPivot.addChildNode(visor)
        } else {
            let crest = orb("crest", radius: 0.24, color: colors[2], scale: SCNVector3(0.42, 1.2, 0.45))
            crest.position = SCNVector3(0, 0.84, 0)
            headPivot.addChildNode(crest)
        }

        let cameraNode = SCNNode()
        let camera = SCNCamera()
        camera.fieldOfView = 42
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 0.20, 5.0)
        scene.rootNode.addChildNode(cameraNode)
        let keyNode = SCNNode()
        let key = SCNLight()
        key.type = .omni
        key.intensity = 550
        keyNode.light = key
        keyNode.position = SCNVector3(-2, 3, 4)
        scene.rootNode.addChildNode(keyNode)
        let ambientNode = SCNNode()
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 250
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)
        scene.background.contents = NSColor.clear
        return scene
    }
}
