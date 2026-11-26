import SwiftUI

/// Compact panel shown from the menu bar icon.
struct MenuBarPanel: View {
    @Bindable var controller: MouseController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: controller.isEnabled ? "magicmouse.fill" : "magicmouse")
                        .font(.title3)
                        .frame(width: 36, height: 36)
                        .glassEffect(.regular.tint(controller.isEnabled ? .blue.opacity(0.4) : .clear), in: .circle)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("TouchPilot")
                            .font(.headline)
                        Text(statusText)
                            .font(.caption)
                            .foregroundStyle(controller.connectedMice > 0 ? .green : .orange)
                    }
                    Spacer()
                    Toggle("Gestos ativos", isOn: $controller.isEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }

                VStack(spacing: 10) {
                    SwitchRow(title: "Clique por toque (1 dedo)", isOn: $controller.oneFingerTap)
                    SwitchRow(title: "Toque com 2 dedos = clique direito", isOn: $controller.twoFingerTap)
                    SwitchRow(title: "Toque com 3 dedos = clique do meio", isOn: $controller.threeFingerTap)
                    SwitchRow(title: "Personalização de gestos", isOn: $controller.customGestures)
                    SwitchRow(title: "Iniciar com o macOS", isOn: Binding(get: { controller.launchAtLogin }, set: { controller.setLaunchAtLogin($0) }))
                }
                .controlSize(.small)
                .padding(14)
                .glassEffect(.regular, in: .rect(cornerRadius: 16))

                if !controller.hasAccessibility {
                    Button("Permitir Acessibilidade", systemImage: "lock.fill") {
                        controller.openAccessibilitySettings()
                    }
                    .buttonStyle(.glass)
                    .tint(.orange)
                }

                LastGestureView(gesture: controller.lastGesture)
                    .padding(.horizontal, 4)

                HStack {
                    Button("Abrir painel", systemImage: "macwindow") {
                        openWindow(id: MainWindow.id)
                        NSApp.activate()
                    }
                    .buttonStyle(.glassProminent)
                    Spacer()
                    Button("Sair", systemImage: "power") {
                        NSApp.terminate(nil)
                    }
                    .buttonStyle(.glass)
                }
            }
            .padding(16)
        }
        .frame(width: 340)
    }

    private var statusText: String {
        if !controller.isEnabled { return "Pausado" }
        return controller.connectedMice > 0 ? "Mouse conectado" : "Nenhum Magic Mouse"
    }
}

#Preview {
    MenuBarPanel(controller: MouseController())
}
