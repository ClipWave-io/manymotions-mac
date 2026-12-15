<div align="center">

# ManyMotions for Mac

**The video editor built for AI.**

<a href="https://manymotions.com/mac/download">
  <img src="./assets/macos-badge.png" alt="Download ManyMotions for macOS" width="180" />
</a>

<sub><i>Requires macOS 26 (Tahoe) on Apple Silicon</i></sub>

</div>

---

ManyMotions for Mac is a macOS video editor with built-in AI generation and MCP support, allowing agents to create and edit directly on the timeline. AI generation, the built-in agent, and cloud transcription run on your [ManyMotions](https://manymotions.com) account.

Documentation: <https://manymotions.com/mac>

## MCP server

When the app is open, it exposes an MCP server at `http://127.0.0.1:19790/mcp` via HTTP. To connect:

**Claude Code**
```bash
claude mcp add --transport http manymotions http://127.0.0.1:19790/mcp
```

**Codex**
```bash
codex mcp add manymotions --url http://127.0.0.1:19790/mcp
```

**Cursor**

Inside the app go to `Help` -> `MCP Instructions` -> `Install in Cursor`, or add this to `~/.cursor/mcp.json`:

```
{
  "mcpServers": {
    "manymotions": {
      "type": "http",
      "url": "http://127.0.0.1:19790/mcp"
    }
  }
}
```

**Claude Desktop**

The app bundles an [mcpb](https://github.com/modelcontextprotocol/mcpb) Desktop Extension. Go to `Help` -> `MCP Instructions` -> `Install in Claude Desktop`.

## Build

```bash
swift build
swift test
scripts/bundle.sh debug --fast
```

## License and attribution

ManyMotions for Mac is a modified version of Palmier Pro (https://github.com/palmier-io/palmier-pro), using the source published under the GNU General Public License v3.

Original work Copyright (C) 2026 Palmier, Inc.
Modified by ManyMotions (Maracuya Labs), 2026.

This program is free software: you can redistribute it and/or modify it under the terms of the [GNU General Public License v3](LICENSE). The corresponding source of every ManyMotions for Mac release is available at <https://manymotions.com/mac/source>.
