#!/usr/bin/env python3
"""Compare the live MCP interface of Palmier Pro (port 19789) with ManyMotions (port 19790).

Both apps must be running. Prints tools, parameters and enum values Palmier has and we do not.
Usage: python3 docs/parity/bench/diff-tools.py [palmier_port] [ours_port]
"""
import json
import sys
import urllib.request


def tools(port):
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/list"}).encode()
    req = urllib.request.Request(
        f"http://127.0.0.1:{port}/mcp", data=body,
        headers={"content-type": "application/json", "accept": "application/json, text/event-stream"})
    text = urllib.request.urlopen(req, timeout=30).read().decode()
    for line in text.splitlines():
        line = line[5:].strip() if line.startswith("data:") else line
        if line.startswith("{"):
            return {t["name"]: t for t in json.loads(line)["result"]["tools"]}
    raise SystemExit(f"no tools/list reply on port {port}")


def enums(schema):
    out = set()

    def walk(x):
        if isinstance(x, dict):
            if "enum" in x:
                out.update(map(str, x["enum"]))
            for v in x.values():
                walk(v)
        elif isinstance(x, list):
            for v in x:
                walk(v)

    walk(schema)
    return out


def main():
    p_port = int(sys.argv[1]) if len(sys.argv) > 1 else 19789
    o_port = int(sys.argv[2]) if len(sys.argv) > 2 else 19790
    theirs, ours = tools(p_port), tools(o_port)
    gaps = 0
    missing = sorted(set(theirs) - set(ours))
    if missing:
        gaps += len(missing)
        print("missing tools:", ", ".join(missing))
    for name in sorted(set(theirs) & set(ours)):
        t, o = theirs[name]["inputSchema"], ours[name]["inputSchema"]
        params = sorted(set(t.get("properties", {})) - set(o.get("properties", {})))
        values = sorted(enums(t) - enums(o))
        if params:
            gaps += len(params)
            print(f"{name}: missing params {', '.join(params)}")
        if values:
            gaps += len(values)
            print(f"{name}: missing enum values {', '.join(values)}")
    extra = sorted(set(ours) - set(theirs))
    print(f"\n{gaps} gaps. Ours only: {', '.join(extra) or 'none'}")
    sys.exit(1 if gaps else 0)


if __name__ == "__main__":
    main()
