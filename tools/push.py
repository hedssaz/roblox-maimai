"""Put the game into the place that is open in Roblox Studio. Studio must allow "Enable Studio as MCP server".

usage: python tools/push.py
"""
import json, os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from studio import Studio

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SONG = dict(title="A Beginner's Artcore", artist="Xeolt", first=0, audio="rbxassetid://108138167621319")
CHARTS = [("MASTER 12", "client/artcore.txt"), ("Re:MASTER 14", "client/artcore-isophote.txt")]


def read(path):
    return open(os.path.join(ROOT, path), encoding="utf-8").read()


def connect():
    studio = Studio()
    for _ in range(12):
        found = json.loads(studio.call("list_roblox_studios", {})["content"][0]["text"]).get("studios", [])
        if found:
            return studio, found[0]["id"]
        time.sleep(1.5)
    sys.exit("no open Studio found")


def song():
    ids = json.loads(read("assets/ids.json"))
    lines = [f"\t{k} = {json.dumps(v)}," for k, v in SONG.items()]
    lines.append("\tsounds = {" + "".join(f' ["{k}"] = "{v}",' for k, v in json.loads(read("assets/sfx.json")).items()) + " },")
    sheets = ", ".join(f'{k} = "{v}"' for k, v in ids.items())
    charts = "".join(f"\t\t{{ level = {json.dumps(level)}, text = [[\n{read(path)}]] }},\n" for level, path in CHARTS)
    return "return {\n" + "\n".join(lines) + f"\n\tsheets = {{ {sheets} }},\n\tcharts = {{\n{charts}\t}},\n}}\n"


def main():
    studio, place = connect()

    def lua(code):
        result = studio.call("execute_luau", {"studio_id": place, "code": code, "datamodel_type": "Edit"}, 60)
        return "\n".join(part.get("text", "") for part in result.get("content", []))

    print(lua('''game.Players.CharacterAutoLoads = false
        if not game.ReplicatedStorage:FindFirstChild("Ring") then
            local folder = Instance.new("Folder") folder.Name = "Ring" folder.Parent = game.ReplicatedStorage
        end return "ready"'''))
    modules = {name: read(f"src/{name}.lua") for name in ("Chart", "Slides", "Sensors", "Judge")}
    modules |= {"Sprites": read("assets/Sprites.lua"), "Song": song()}
    jobs = [("game.ReplicatedStorage.Ring", "ModuleScript", n, s) for n, s in modules.items()]
    jobs.append(("game.StarterPlayer.StarterPlayerScripts", "LocalScript", "Ring", read("client/Client.lua")))
    jobs.append(("game.ServerScriptService", "Script", "Ring", read("client/Server.lua")))
    for parent, kind, name, source in jobs:
        answer = lua(f'''local parent = {parent} local script = parent:FindFirstChild("{name}")
            if not script then script = Instance.new("{kind}") script.Name = "{name}" script.Parent = parent end
            script.Source = [======[{source}]======] return #script.Source''').strip().strip('"')
        print(kind, name, answer, "ok" if answer == str(len(source.encode())) else "DIFFERENT, expected %d" % len(source.encode()))
    studio.close()


if __name__ == "__main__":
    main()
