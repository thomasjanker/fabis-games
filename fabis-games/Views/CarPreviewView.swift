//
//  CarPreviewView.swift
//  fabis-games
//

import RealityKit
import SwiftUI

/// Shows the selected car slowly turning on a platform.
struct CarPreviewView: View {
    let car: CarSpec

    var body: some View {
        TurntablePreview(modelID: car.id) {
            CarFactory.build(car).root
        }
    }
}

/// Shows a 3D model slowly turning on a platform; swaps the model when `modelID` changes.
struct TurntablePreview: View {
    let modelID: String
    var cameraPosition: SIMD3<Float> = [6.2, 2.6, 7.2]
    var cameraTarget: SIMD3<Float> = [0, 0.6, 0]
    var modelHeight: Float = 0
    let makeModel: () -> Entity

    @State private var turntable = Entity()
    @State private var environmentLight = Entity()

    var body: some View {
        RealityView { content in
            content.camera = .virtual

            let camera = Entity()
            camera.components.set(PerspectiveCameraComponent(near: 0.1, far: 100, fieldOfViewInDegrees: 30))
            camera.look(at: cameraTarget, from: cameraPosition, relativeTo: nil)
            content.add(camera)

            // Sky reflections on the paint, without showing the sky as background.
            if let environment = try? await ProceduralTextures.environment(for: .forest) {
                environmentLight.components.set(ImageBasedLightComponent(source: .single(environment), intensityExponent: 0.6))
            }
            content.add(environmentLight)

            let sun = DirectionalLight()
            sun.light.intensity = 2600
            sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 25, depthBias: 1)
            sun.look(at: .zero, from: [3, 7, 5], relativeTo: nil)
            content.add(sun)

            let platform = ModelEntity(
                mesh: .generateCylinder(height: 0.08, radius: 3.3),
                materials: [TrackFactory.colorMaterial([0.13, 0.14, 0.16], roughness: 0.3, metallic: 0.7)]
            )
            platform.name = "platform"
            platform.position.y = -0.04
            receiveEnvironmentLight(platform)
            turntable.addChild(platform)
            content.add(turntable)

            showModel()

            let spin = SpinAction(revolutions: 1, localAxis: [0, 1, 0], timingFunction: .linear, isAdditive: false)
            if let animation = try? AnimationResource.makeActionAnimation(
                for: spin, duration: 16, bindTarget: .transform, repeatMode: .repeat
            ) {
                turntable.playAnimation(animation)
            }
        } update: { _ in
            showModel()
        }
    }

    private func showModel() {
        guard turntable.findEntity(named: modelID) == nil else { return }
        for child in turntable.children where child.name != "platform" {
            child.removeFromParent()
        }
        let holder = Entity()
        holder.name = modelID
        holder.position.y = modelHeight
        holder.addChild(makeModel())
        receiveEnvironmentLight(holder)
        turntable.addChild(holder)
    }

    /// Lets every model below `entity` be lit by the sky environment.
    private func receiveEnvironmentLight(_ entity: Entity) {
        entity.components.set(ImageBasedLightReceiverComponent(imageBasedLight: environmentLight))
        for child in entity.children {
            receiveEnvironmentLight(child)
        }
    }
}
