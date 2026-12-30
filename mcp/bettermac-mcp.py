#!/usr/bin/env python3
"""
BetterMac MCP Server (JSON-RPC 2.0 over stdio, zero external dependencies).
Allows AI clients (Claude Desktop, Cursor, Antigravity, Codex) to list, create,
update, toggle, and delete BetterMac hybrid plugins in ~/Documents/BetterMac/plugins/.
"""

import json
import os
import re
import shutil
import sys
from pathlib import Path

PLUGINS_DIR = Path.home() / "Documents" / "BetterMac" / "plugins"
ID_RE = re.compile(r"^[a-zA-Z0-9._-]+$")

TOOLS = [
    {
        "name": "list_plugins",
        "description": "List all BetterMac plugins installed in ~/Documents/BetterMac/plugins/.",
        "inputSchema": {"type": "object", "properties": {}},
    },
    {
        "name": "create_plugin",
        "description": (
            "Create or update a BetterMac hybrid plugin (JSON manifest + optional HTML/JS popover). "
            "BetterMac watches ~/Documents/BetterMac/plugins/ and loads changes automatically."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "id": {"type": "string", "description": "Unique folder/plugin ID (letters, numbers, -, _, .)"},
                "name": {"type": "string", "description": "Display name shown in Dock/Top Bar/Settings"},
                "placement": {"type": "string", "enum": ["dock", "topbar"], "default": "dock"},
                "icon": {"type": "string", "description": "macOS SF Symbol name, e.g. 'shippingbox.fill', 'cloud.sun.fill'"},
                "command": {"type": "string", "description": "Optional shell command whose first stdout line is shown as the badge/value"},
                "interval": {"type": "integer", "description": "Refresh interval in seconds (min 5, default 30)", "default": 30},
                "onClick": {"type": "string", "description": "Optional shell command to run when clicked (used when no HTML popover)"},
                "html": {"type": "string", "description": "Optional HTML/CSS/JS content saved as index.html for a custom WebView popover"},
                "popoverWidth": {"type": "integer", "description": "Optional HTML popover width in pt (default 320)"},
                "popoverHeight": {"type": "integer", "description": "Optional HTML popover height in pt (default 280)"},
                "enabled": {"type": "boolean", "description": "Whether the plugin starts enabled (default true)", "default": True},
            },
            "required": ["id", "name"],
        },
    },
    {
        "name": "toggle_plugin",
        "description": "Enable or disable an existing BetterMac plugin by ID.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "id": {"type": "string"},
                "enabled": {"type": "boolean"},
            },
            "required": ["id", "enabled"],
        },
    },
    {
        "name": "delete_plugin",
        "description": "Delete a BetterMac plugin folder by ID.",
        "inputSchema": {
            "type": "object",
            "properties": {"id": {"type": "string"}},
            "required": ["id"],
        },
    },
]


def validate_id(plugin_id: str) -> str:
    pid = (plugin_id or "").strip()
    if not pid or not ID_RE.match(pid) or ".." in pid:
        raise ValueError("Invalid plugin id: use only letters, numbers, '.', '_', or '-'.")
    return pid


def handle_tool(name: str, args: dict) -> dict:
    PLUGINS_DIR.mkdir(parents=True, exist_ok=True)

    if name == "list_plugins":
        items = []
        for entry in sorted(PLUGINS_DIR.iterdir()):
            manifest = entry / "plugin.json"
            if entry.is_dir() and manifest.is_file():
                try:
                    data = json.loads(manifest.read_text(encoding="utf-8"))
                    data["_path"] = str(entry)
                    items.append(data)
                except Exception as exc:
                    items.append({"id": entry.name, "error": str(exc)})
        return {"plugins": items, "pluginsDir": str(PLUGINS_DIR)}

    if name == "create_plugin":
        pid = validate_id(args.get("id", ""))
        pname = (args.get("name") or "").strip()
        if not pname:
            raise ValueError("Plugin name cannot be empty.")
        placement = args.get("placement", "dock")
        if placement not in ("dock", "topbar"):
            raise ValueError("placement must be 'dock' or 'topbar'.")

        plugin_dir = PLUGINS_DIR / pid
        plugin_dir.mkdir(parents=True, exist_ok=True)

        manifest = {
            "id": pid,
            "name": pname,
            "placement": placement,
            "icon": (args.get("icon") or "puzzlepiece.extension.fill").strip(),
            "interval": max(5, min(int(args.get("interval", 30)), 3600)),
            "enabled": bool(args.get("enabled", True)),
        }
        if args.get("command"):
            manifest["command"] = args["command"]
        if args.get("onClick"):
            manifest["onClick"] = args["onClick"]
        if args.get("html"):
            (plugin_dir / "index.html").write_text(args["html"], encoding="utf-8")
            manifest["popover"] = "index.html"
        if args.get("popoverWidth"):
            manifest["popoverWidth"] = int(args["popoverWidth"])
        if args.get("popoverHeight"):
            manifest["popoverHeight"] = int(args["popoverHeight"])

        (plugin_dir / "plugin.json").write_text(
            json.dumps(manifest, indent=2, ensure_ascii=False) + "\n",
            encoding="utf-8",
        )
        # Touch plugins dir mtime so DispatchSourceFileSystemObject reloads immediately.
        os.utime(PLUGINS_DIR, None)
        return {"ok": True, "path": str(plugin_dir), "manifest": manifest}

    if name == "toggle_plugin":
        pid = validate_id(args.get("id", ""))
        manifest_path = PLUGINS_DIR / pid / "plugin.json"
        if not manifest_path.is_file():
            raise ValueError(f"Plugin '{pid}' not found.")
        data = json.loads(manifest_path.read_text(encoding="utf-8"))
        data["enabled"] = bool(args["enabled"])
        manifest_path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        os.utime(PLUGINS_DIR, None)
        return {"ok": True, "id": pid, "enabled": data["enabled"]}

    if name == "delete_plugin":
        pid = validate_id(args.get("id", ""))
        plugin_dir = PLUGINS_DIR / pid
        if not plugin_dir.exists():
            raise ValueError(f"Plugin '{pid}' not found.")
        shutil.rmtree(plugin_dir)
        os.utime(PLUGINS_DIR, None)
        return {"ok": True, "deleted": pid}

    raise ValueError(f"Unknown tool: {name}")


def send(msg: dict) -> None:
    sys.stdout.write(json.dumps(msg) + "\n")
    sys.stdout.flush()


def main() -> None:
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            req = json.loads(line)
        except Exception:
            continue

        req_id = req.get("id")
        method = req.get("method", "")
        params = req.get("params") or {}

        if method == "initialize":
            send({
                "jsonrpc": "2.0",
                "id": req_id,
                "result": {
                    "protocolVersion": "2024-11-05",
                    "capabilities": {"tools": {}},
                    "serverInfo": {"name": "bettermac-mcp", "version": "1.0.0"},
                },
            })
        elif method == "notifications/initialized":
            continue
        elif method == "tools/list":
            send({"jsonrpc": "2.0", "id": req_id, "result": {"tools": TOOLS}})
        elif method == "tools/call":
            tool_name = params.get("name", "")
            tool_args = params.get("arguments") or {}
            try:
                result = handle_tool(tool_name, tool_args)
                send({
                    "jsonrpc": "2.0",
                    "id": req_id,
                    "result": {
                        "content": [{"type": "text", "text": json.dumps(result, indent=2, ensure_ascii=False)}],
                    },
                })
            except Exception as exc:
                send({
                    "jsonrpc": "2.0",
                    "id": req_id,
                    "result": {
                        "isError": True,
                        "content": [{"type": "text", "text": f"Error: {exc}"}],
                    },
                })
        elif req_id is not None:
            send({
                "jsonrpc": "2.0",
                "id": req_id,
                "error": {"code": -32601, "message": f"Method not found: {method}"},
            })


if __name__ == "__main__":
    main()
