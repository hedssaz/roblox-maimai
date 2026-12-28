"""Upload the pictures and sounds in assets to the account that is signed in to Studio.

The numbers go to assets/ids.json and assets/sfx.json; whatever already has one is skipped.
Share the assets folder with the Assistant in Studio first (Assistant Settings, MCP Permissions).
usage: python tools/upload.py <user id>
"""
import json, os, sys, time
from push import ROOT, connect

ASSETS = os.path.join(ROOT, "assets")
JOBS = [("ids.json", "", ".png", "Image", "image/png"), ("sfx.json", "sfx", ".wav", "Audio", "audio/wav")]
studio, place = connect()


def cloud(**arguments):
    result = studio.call("open_cloud_invoke", {"studio_id": place, **arguments}, 60)
    text = "\n".join(part.get("text", "") for part in result.get("content", []))
    return json.loads(text[text.index("{"):]) if "{" in text else {"error": text}


def upload(kind, mime, path, name):
    request = {"assetType": kind, "displayName": "ring " + name.replace("_", " "), "description": "", "creationContext": {"creator": {"userId": sys.argv[1]}}}
    return cloud(endpoint="/assets/v1/assets", method="POST", scopes=["asset:write"], bodyEncoding="multipart",
                 body=json.dumps({"request": json.dumps(request)}), files=[{"name": "fileContent", "path": path, "contentType": mime}])


for table, folder, ending, kind, mime in JOBS:
    table = os.path.join(ASSETS, table)
    ids = json.load(open(table)) if os.path.exists(table) else {}
    waiting = {}
    for file in sorted(os.listdir(os.path.join(ASSETS, folder))):
        name, extension = os.path.splitext(file)
        if extension != ending or name in ids:
            continue
        answer = upload(kind, mime, os.path.join(ASSETS, folder, file), name)
        if "path" not in answer:
            print(name, "refused:", json.dumps(answer)[:300])
            break
        waiting[name] = answer["path"]
    for _ in range(20):
        for name, path in list(waiting.items()):
            answer = cloud(endpoint="/assets/v1/" + path, method="GET")
            if answer.get("done"):
                asset = answer.get("response", {})
                print(name, asset.get("moderationResult", {}).get("moderationState"), answer.get("error", ""))
                if asset.get("assetId"):
                    ids[name] = "rbxassetid://" + asset["assetId"]
                del waiting[name]
        if not waiting:
            break
        time.sleep(1.5)
    json.dump(ids, open(table, "w"), indent="\t", sort_keys=True)
    print(os.path.basename(table), len(ids), "numbers; still waiting:", list(waiting))
studio.close()
