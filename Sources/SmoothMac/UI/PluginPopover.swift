import AppKit
import SmoothMacCore
import SwiftUI
import WebKit

struct PluginPopoverView: View {
    let plugin: LoadedPlugin
    @ObservedObject var store: SmoothStore
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label(plugin.manifest.name, systemImage: plugin.manifest.icon)
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                if plugin.manifest.command != nil {
                    Button {
                        store.plugins.refreshPlugin(plugin.id)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .semibold))
                            .frame(width: 22, height: 22)
                            .background(store.theme.chipBackground, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Refresh")
                }
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 22, height: 22)
                        .background(store.theme.chipBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }

            if let htmlURL = plugin.popoverURL {
                PluginWebView(
                    fileURL: htmlURL,
                    readAccessDir: plugin.directoryURL,
                    onNotify: { title, body in
                        store.recordNotification(appName: plugin.manifest.name, title: title, body: body)
                    },
                    onOpenURL: { url in
                        NSWorkspace.shared.open(url)
                    }
                )
                .frame(height: CGFloat(min(max(plugin.manifest.popoverHeight ?? 240, 120), 420)))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                let output = store.plugins.outputs[plugin.id] ?? ""
                ScrollView {
                    Text(output.isEmpty ? "No output yet." : output)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 200)
                .padding(10)
                .background(store.theme.chipBackground.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                if plugin.manifest.onClick != nil {
                    Button {
                        store.plugins.runAction(for: plugin)
                    } label: {
                        Label("Run Action", systemImage: "play.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(Color.accentColor.opacity(0.32), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct PluginWebView: NSViewRepresentable {
    let fileURL: URL
    let readAccessDir: URL
    let onNotify: (String, String) -> Void
    let onOpenURL: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onNotify: onNotify, onOpenURL: onOpenURL)
    }

    func makeNSView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        let bridgeJS = """
        window.bettermac = {
          notify: function(title, body) {
            window.webkit.messageHandlers.bettermac.postMessage({action: 'notify', title: String(title || ''), body: String(body || '')});
          },
          openURL: function(url) {
            window.webkit.messageHandlers.bettermac.postMessage({action: 'openURL', url: String(url || '')});
          }
        };
        """
        controller.addUserScript(WKUserScript(source: bridgeJS, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        controller.add(context.coordinator, name: "bettermac")

        let config = WKWebViewConfiguration()
        config.userContentController = controller
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        webView.loadFileURL(fileURL, allowingReadAccessTo: readAccessDir)
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKScriptMessageHandler {
        let onNotify: (String, String) -> Void
        let onOpenURL: (URL) -> Void

        init(onNotify: @escaping (String, String) -> Void, onOpenURL: @escaping (URL) -> Void) {
            self.onNotify = onNotify
            self.onOpenURL = onOpenURL
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let dict = message.body as? [String: Any],
                  let action = dict["action"] as? String else { return }
            if action == "notify" {
                let title = (dict["title"] as? String) ?? "Plugin"
                let body = (dict["body"] as? String) ?? ""
                Task { @MainActor in onNotify(title, body) }
            } else if action == "openURL",
                      let raw = dict["url"] as? String,
                      let url = URL(string: raw),
                      url.scheme == "https" || url.scheme == "http" {
                Task { @MainActor in onOpenURL(url) }
            }
        }
    }
}
