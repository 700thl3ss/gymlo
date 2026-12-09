import SwiftUI

struct GymloLogoView: View {
    var size: CGFloat = 24
    var color: Color = Color(hex: 0xFDFBF7)

    var body: some View {
        Canvas { context, canvasSize in
            let scaleX = canvasSize.width / 64.0
            let scaleY = canvasSize.height / 64.0
            let scale = min(scaleX, scaleY)

            context.translateBy(
                x: (canvasSize.width - 64.0 * scale) / 2.0,
                y: (canvasSize.height - 64.0 * scale) / 2.0
            )
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: 32.0, y: 32.0)
            context.rotate(by: .degrees(-45.0))
            context.translateBy(x: -32.0, y: -32.0)

            let fullShading = GraphicsContext.Shading.color(color)
            let collarShading = GraphicsContext.Shading.color(color.opacity(0.8))

            // Handle
            fillRoundedRect(
                in: &context,
                rect: CGRect(x: 26.0, y: 30.0, width: 12.0, height: 4.0),
                cornerRadius: 2.0,
                shading: fullShading
            )

            // Left Plates
            fillRoundedRect(
                in: &context,
                rect: CGRect(x: 23.5, y: 27.0, width: 2.0, height: 10.0),
                cornerRadius: 1.0,
                shading: collarShading
            )
            fillRoundedRect(
                in: &context,
                rect: CGRect(x: 17.5, y: 22.0, width: 5.5, height: 20.0),
                cornerRadius: 2.5,
                shading: fullShading
            )
            fillRoundedRect(
                in: &context,
                rect: CGRect(x: 13.5, y: 25.0, width: 3.5, height: 14.0),
                cornerRadius: 1.5,
                shading: fullShading
            )

            // Right Plates
            fillRoundedRect(
                in: &context,
                rect: CGRect(x: 38.5, y: 27.0, width: 2.0, height: 10.0),
                cornerRadius: 1.0,
                shading: collarShading
            )
            fillRoundedRect(
                in: &context,
                rect: CGRect(x: 41.0, y: 22.0, width: 5.5, height: 20.0),
                cornerRadius: 2.5,
                shading: fullShading
            )
            fillRoundedRect(
                in: &context,
                rect: CGRect(x: 47.0, y: 25.0, width: 3.5, height: 14.0),
                cornerRadius: 1.5,
                shading: fullShading
            )
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Gymlo Dumbbell")
    }

    private func fillRoundedRect(
        in context: inout GraphicsContext,
        rect: CGRect,
        cornerRadius: CGFloat,
        shading: GraphicsContext.Shading
    ) {
        let path = Path(roundedRect: rect, cornerRadius: cornerRadius, style: .continuous)
        context.fill(path, with: shading)
    }
}
