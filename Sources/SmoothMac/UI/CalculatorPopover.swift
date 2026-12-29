import AppKit
import SmoothMacCore
import SwiftUI

extension SmoothPopoverOverlayView {
    var calculatorPopover: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: 4)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label("Calculator", systemImage: "plus.forwardslash.minus")
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(calc.display, forType: .string)
                    calcCopied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                        calcCopied = false
                    }
                } label: {
                    Image(systemName: calcCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(calcCopied ? Color.green : store.theme.secondaryText)
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Copy result")

                Button {
                    store.closePopover()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .frame(width: 24, height: 24)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .trailing, spacing: 2) {
                Text(calc.expression.isEmpty ? " " : calc.expression)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(store.theme.secondaryText)
                    .lineLimit(1)
                Text(calc.display)
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                store.theme == .dark ? Color.black.opacity(0.28) : Color.white.opacity(0.65),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )

            LazyVGrid(columns: columns, spacing: 7) {
                calcKey(calc.isAllClear ? "AC" : "C", style: .utility) { calc.clear() }
                calcKey("±", style: .utility) { calc.toggleSign() }
                calcKey("%", style: .utility) { calc.percent() }
                calcKey("÷", style: .op(calc.pendingOp == .divide)) { calc.selectOperator(.divide) }

                calcKey("7") { calc.inputDigit("7") }
                calcKey("8") { calc.inputDigit("8") }
                calcKey("9") { calc.inputDigit("9") }
                calcKey("×", style: .op(calc.pendingOp == .multiply)) { calc.selectOperator(.multiply) }

                calcKey("4") { calc.inputDigit("4") }
                calcKey("5") { calc.inputDigit("5") }
                calcKey("6") { calc.inputDigit("6") }
                calcKey("−", style: .op(calc.pendingOp == .subtract)) { calc.selectOperator(.subtract) }

                calcKey("1") { calc.inputDigit("1") }
                calcKey("2") { calc.inputDigit("2") }
                calcKey("3") { calc.inputDigit("3") }
                calcKey("+", style: .op(calc.pendingOp == .add)) { calc.selectOperator(.add) }

                calcKey("⌫", style: .utility) { calc.backspace() }
                calcKey("0") { calc.inputDigit("0") }
                calcKey(".") { calc.inputDecimal() }
                calcKey("=", style: .equals) { calc.evaluate() }
            }
        }
        .onAppear {
            installCalculatorKeyMonitor()
        }
        .onDisappear {
            removeCalculatorKeyMonitor()
        }
    }

    private func installCalculatorKeyMonitor() {
        removeCalculatorKeyMonitor()
        calcKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard store.activePopover == .calculator else { return event }
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            // Cmd+C copies the current calculator result
            if mods == .command, event.charactersIgnoringModifiers?.lowercased() == "c" {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(calc.display, forType: .string)
                calcCopied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    calcCopied = false
                }
                return nil
            }
            // Escape: clear if non-empty, or close popover if already AC
            if event.keyCode == 53 {
                if calc.isAllClear {
                    store.closePopover()
                } else {
                    calc.clearAll()
                }
                return nil
            }
            // Backspace (keyCode 51) or Forward Delete (117)
            if event.keyCode == 51 || event.keyCode == 117 {
                calc.backspace()
                return nil
            }
            // Return (36) or Numpad Enter (76)
            if event.keyCode == 36 || event.keyCode == 76 {
                calc.evaluate()
                return nil
            }
            if let chars = event.characters, !chars.isEmpty, calc.handleKey(chars) {
                return nil
            }
            return event
        }
    }

    private func removeCalculatorKeyMonitor() {
        if let monitor = calcKeyMonitor {
            NSEvent.removeMonitor(monitor)
            calcKeyMonitor = nil
        }
    }

    private enum CalcKeyStyle {
        case digit
        case utility
        case op(Bool)
        case equals
    }

    private func calcKey(_ title: String, style: CalcKeyStyle = .digit, action: @escaping () -> Void) -> some View {
        let bg: Color
        let fg: Color
        switch style {
        case .digit:
            bg = store.theme.chipBackground
            fg = store.theme.primaryText
        case .utility:
            bg = store.theme.chipBackground.opacity(store.theme == .dark ? 1.35 : 0.9)
            fg = store.theme.secondaryText
        case .op(let active):
            bg = active ? Color.white.opacity(0.9) : Color.orange.opacity(0.85)
            fg = active ? Color.orange : Color.white
        case .equals:
            bg = Color.accentColor
            fg = Color.white
        }

        return Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(fg)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(bg, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
