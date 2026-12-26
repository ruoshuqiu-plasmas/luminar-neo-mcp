"""Local protocol checks. No access to the library or editing unless --read-current is requested (read-only)."""
from pathlib import Path
import argparse
import json
import subprocess

installed = Path.home()/"Library/Application Support/Codex/LuminarNeoMCP/luminar-neo-mcp"
parser = argparse.ArgumentParser()
parser.add_argument("binary", nargs="?", default=str(installed))
parser.add_argument("--read-current", action="store_true", help="Read status only from the running Luminar process.")
args = parser.parse_args()
p = subprocess.Popen([str(Path(args.binary).absolute())], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
def send(method, num=None, **params):
    obj = {"jsonrpc":"2.0", "method":method, "params":params}
    if num is not None:
        obj["id"] = num
    p.stdin.write(json.dumps(obj)+"\n")
    p.stdin.flush()
    if num is None:
        return
    data = json.loads(p.stdout.readline())
    assert data["id"] == num and data["jsonrpc"] == "2.0" and "result" in data, data
    return data["result"]
try:
    init = send("initialize", 1, protocolVersion="2025-11-25", clientInfo={"name":"smoke","version":"1"}, capabilities={})
    assert init["serverInfo"]["name"] == "luminar_neo"
    send("notifications/initialized")
    assert send("ping", 2) == {}
    tools = {t["name"]: t["inputSchema"] for t in send("tools/list", 3)["tools"]}
    assert len(tools)==13 and all(t.startswith("luminar_") and not r["additionalProperties"] for t,r in tools.items())
    assert send("tools/call", 4, name="luminar_adjust", arguments={"photo":"x.jpg","tool":"develop","values":{"exposure":"NaN"}})["isError"]
    assert send("tools/call", 5, name="luminar_recipe", arguments={"photo":"x.jpg","steps":[]})["isError"]
    assert send("tools/call", 6, name="not_a_tool", arguments={})["isError"]
    assert send("tools/call", 7, name="luminar_adjust", arguments={"photo":"x.jpg","tool":"invalid","values":{"amount":1}})["isError"]
    for f in (Path(__file__).resolve().parents[1]/"Recipes").glob("*.json"):
        payload = json.loads(f.read_text())
        assert 0 < len(payload["steps"]) <= 6
        for step in payload["steps"]:
            assert step["tool"] in tools["luminar_adjust"]["properties"]["tool"]["enum"]
            assert step["values"] and all(type(v) in (int,float) for v in step["values"].values())
    if args.read_current:
        result=send("tools/call", 8, name="luminar_status", arguments={})
        assert not result.get("isError"),result
        print(result["content"][0]["text"])
    print("PASS",init["serverInfo"],"13 tools, input validation, recipes")
finally:
    p.stdin.close()
    p.wait(timeout=5)
