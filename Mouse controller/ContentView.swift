import SwiftUI

/// Main window: status, live touch preview, gesture customization, and general settings.
struct ContentView: View {
    @Bindable var controller: MouseController

    var body: some View {
        ZStack {
            GlassBackdrop()

            ScrollView {
                GlassEffectContainer(spacing: 8) {
                    VStack(spacing: 16) {
                        header
                        if !controller.hasAccessibility {
                            accessibilityBanner
                        }
                        HStack(alignment: .top, spacing: 16) {
                            liveCard
                            gesturesCard
                        }
                        sensitivityCard
                        generalCard
                    }
                    .padding(24)
                }
            }
        }
        .frame(minWidth: 720, minHeight: 640)
        .animation(.snappy, value: controller.hasAccessibility)
    }

    // MARK: Sections

    private var header: some View {
        HStack(spacing: 16) {
            Image(systemName: controller.isEnabled ? "magicmouse.fill" : "magicmouse")
                .font(.system(size: 30))
                .frame(width: 64, height: 64)
                .glassEffect(.regular.tint(controller.isEnabled ? .blue.opacity(0.4) : .clear), in: .circle)
                .contentTransition(.symbolEffect(.replace))

            VStack(alignment: .leading, spacing: 6) {
                Text("TouchPilot")
                    .font(.title2.bold())
                connectionStatus
            }

            Spacer()

            Toggle("Gestos ativos", isOn: $controller.isEnabled)
                .toggleStyle(.switch)
                .controlSize(.large)
        }
        .padding(18)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }

    @ViewBuilder
    private var connectionStatus: some View {
        if !controller.frameworkAvailable {
            StatusPill(text: "Multitoque indisponível neste macOS", systemImage: "exclamationmark.triangle.fill", color: .red)
        } else if controller.connectedMice > 0 {
            StatusPill(text: "Magic Mouse conectado", systemImage: "checkmark.circle.fill", color: .green)
        } else {
            HStack {
                StatusPill(text: "Nenhum Magic Mouse encontrado", systemImage: "magicmouse", color: .orange)
                Button("Procurar") { controller.reconnect() }
                    .buttonStyle(.glass)
            }
        }
    }

    private var accessibilityBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.title2)
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Permissão de Acessibilidade necessária")
                    .font(.headline)
                Text("Sem ela, os toques são detectados mas não geram cliques.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Abrir Ajustes") { controller.openAccessibilitySettings() }
                .buttonStyle(.glassProminent)
                .tint(.orange)
        }
        .padding(18)
        .glassEffect(.regular.tint(.orange.opacity(0.15)), in: .rect(cornerRadius: 22))
        .transition(.opacity.combined(with: .scale(scale: 0.97)))
    }

    private var liveCard: some View {
        GlassCard(title: "Ao vivo", systemImage: "dot.radiowaves.left.and.right") {
            TouchSurfaceView(controller: controller)
                .frame(maxWidth: .infinity)
                .frame(height: 220)
            LastGestureView(gesture: controller.lastGesture)
            Divider()
            HStack {
                Text("Toques reconhecidos")
                    .foregroundStyle(.secondary)
                Spacer()
                Text(controller.totalTaps, format: .number)
                    .font(.title3.bold())
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy, value: controller.totalTaps)
            }
            Button("Zerar contagem") { controller.resetStatistics() }
                .buttonStyle(.glass)
                .controlSize(.small)
        }
        .frame(width: 250)
    }

    private var gesturesCard: some View {
        GlassCard(title: "Gestos", systemImage: "hand.tap") {
            GestureRow(fingers: 1, title: "Clique por toque", isOn: $controller.oneFingerTap, action: $controller.oneFingerAction, isCustomizable: controller.customGestures, defaultAction: .leftClick)
            Divider()
            GestureRow(fingers: 2, title: "Toque com 2 dedos", isOn: $controller.twoFingerTap, action: $controller.twoFingerAction, isCustomizable: controller.customGestures, defaultAction: .rightClick)
            Divider()
            GestureRow(fingers: 3, title: "Toque com 3 dedos", isOn: $controller.threeFingerTap, action: $controller.threeFingerAction, isCustomizable: controller.customGestures, defaultAction: .middleClick)
            Divider()
            SwitchRow(title: "Personalização de gestos", subtitle: "Escolha qual ação cada toque executa", isOn: $controller.customGestures)
        }
        .disabled(!controller.isEnabled)
        .opacity(controller.isEnabled ? 1 : 0.6)
    }

    private var sensitivityCard: some View {
        GlassCard(title: "Sensibilidade", systemImage: "slider.horizontal.3") {
            HStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Duração máxima do toque")
                        Spacer()
                        Text("\(controller.maxTapDuration, format: .number.precision(.fractionLength(2))) s")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $controller.maxTapDuration, in: 0.10...0.50)
                    Text("Toques mais longos que isso são ignorados.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Tolerância de movimento")
                    Slider(value: $controller.movementTolerance, in: 0.01...0.10) {
                        EmptyView()
                    } minimumValueLabel: {
                        Text("Baixa").font(.caption)
                    } maximumValueLabel: {
                        Text("Alta").font(.caption)
                    }
                    Text("Quanto o dedo pode deslizar durante um toque.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var generalCard: some View {
        GlassCard(title: "Geral", systemImage: "gearshape") {
            SwitchRow(
                title: "Iniciar com o macOS",
                subtitle: "Abre automaticamente quando você faz login",
                isOn: Binding(get: { controller.launchAtLogin }, set: { controller.setLaunchAtLogin($0) })
            )

            if controller.loginItemNeedsApproval {
                HStack {
                    Label("Aprove o app em Ajustes › Geral › Itens de Início", systemImage: "exclamationmark.circle")
                        .font(.callout)
                        .foregroundStyle(.orange)
                    Spacer()
                    Button("Abrir") { controller.openLoginItemsSettings() }
                        .buttonStyle(.glass)
                }
            }
            if let error = controller.loginItemError {
                Label(error, systemImage: "xmark.octagon")
                    .font(.callout)
                    .foregroundStyle(.red)
            }

            Divider()

            HStack {
                Button("Procurar Magic Mouse", systemImage: "arrow.clockwise") { controller.reconnect() }
                    .buttonStyle(.glass)
                Spacer()
                Button("Sair do app", systemImage: "power") { NSApp.terminate(nil) }
                    .buttonStyle(.glass)
            }
        }
    }
}

/// One tap gesture: on/off switch plus the action it performs.
private struct GestureRow: View {
    let fingers: Int
    let title: String
    @Binding var isOn: Bool
    @Binding var action: GestureAction
    let isCustomizable: Bool
    let defaultAction: GestureAction

    var body: some View {
        HStack(spacing: 12) {
            FingerBadge(fingers: fingers, tint: isOn ? .blue : .gray)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                if isCustomizable {
                    Picker("Ação", selection: $action) {
                        ForEach(GestureAction.allCases) { option in
                            Label(option.title, systemImage: option.systemImage).tag(option)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .disabled(!isOn)
                } else {
                    Label(defaultAction.title, systemImage: defaultAction.systemImage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }
}

#Preview {
    ContentView(controller: MouseController())
}
