"""Submit one approved three-view costume and resume the same Tencent job on rerun."""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import time
from urllib.parse import urlsplit

import requests


ENDPOINT = "https://api.ai3d.cloud.tencent.com/v1/ai3d"
HERE = Path(__file__).resolve().parent


def api_key():
    key = os.environ.get("HUNYUAN3D_API_KEY")
    if key:
        return key
    import win32cred
    blob = win32cred.CredRead("FuPai/Hunyuan3D", win32cred.CRED_TYPE_GENERIC)["CredentialBlob"]
    return blob.decode("utf-16le") if isinstance(blob, bytes) else blob


def write_json(path, obj):
    tmp = path.with_suffix(".partial")
    tmp.write_text(json.dumps(obj, indent=2, ensure_ascii=False), encoding="utf8")
    tmp.replace(path)


def call(action, payload, key):
    response = requests.post(f"{ENDPOINT}/{action}", json=payload, headers={"Authorization": key},
                             timeout=(12, 100), allow_redirects=False)
    response.raise_for_status()
    body = response.json()
    result = body.get("Response", body)
    if "Error" in result or "error" in result:
        error = result.get("Error") or result["error"]
        raise RuntimeError(f"Tencent {error.get('Code',error.get('code'))}: {str(error.get('Message',error.get('message')))[:240]} ({result.get('RequestId','')})")
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("role", choices=("rider", "hermit", "hero"))
    parser.add_argument("output", type=Path)
    parser.add_argument("--submit-only", action="store_true")
    args = parser.parse_args()
    dest = args.output/args.role
    dest.mkdir(parents=True, exist_ok=True)
    views = {name:(HERE/args.role/(name+".jpg")).read_bytes() for name in ("front","right","back")}
    fingerprint = {name:hashlib.sha256(data).hexdigest() for name,data in views.items()}
    ledger = dest/"job.json"
    key = api_key()
    if ledger.exists():
        job = json.loads(ledger.read_text(encoding="utf8"))
        if fingerprint != job["views"]:
            raise ValueError("These views differ from the submitted job. Use a new output directory.")
    else:
        encoded = {name:base64.b64encode(data).decode("ascii") for name,data in views.items()}
        payload = {"Model":"3.1", "ImageBase64":encoded["front"], "GenerateType":"Normal",
                   "EnablePBR":False,
                   "MultiViewImages":[{"ViewType":s,"ViewImageBase64":encoded[s]} for s in ("right","back")]}
        result = call("submit", payload, key)
        job = {"id":result["JobId"], "request_id":result.get("RequestId"), "views":fingerprint}
        write_json(ledger, job)
    print(args.role, "job", job["id"], flush=True)
    if args.submit_only or (dest/"source.glb").is_file():
        return
    old = None
    while True:
        result = call("query", {"JobId":job["id"]}, key)
        status = result["Status"]
        if status != old:
            print(args.role, status, result.get("RequestId",""), flush=True)
            old = status
        if status == "DONE":
            break
        if status not in ("WAIT", "RUN"):
            raise RuntimeError(f"{status}: {result.get('ErrorCode','')} {result.get('ErrorMessage','')}")
        time.sleep(12)
    model = next(f for f in result["ResultFile3Ds"] if f["Type"].lower()=="glb")
    if urlsplit(model["Url"]).scheme != "https":
        raise ValueError("Expected a signed HTTPS model download")
    temp = dest/"source.glb.partial"
    with requests.get(model["Url"], stream=True, timeout=(15,120)) as remote:
        remote.raise_for_status()
        with temp.open("wb") as out:
            for chunk in remote.iter_content(262144):
                out.write(chunk)
    with temp.open("rb") as downloaded:
        if downloaded.read(4) != b"glTF":
            raise ValueError("The downloaded file is not a GLB")
    temp.replace(dest/"source.glb")
    print(args.role, "downloaded", (dest/"source.glb").stat().st_size, flush=True)


if __name__ == "__main__":
    main()
