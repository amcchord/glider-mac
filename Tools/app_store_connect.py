#!/usr/bin/env python3
"""App Store Connect client for Glider's release workflow.

Use the normal AustinLand connection, or set ASC_KEY_PATH (with optional
ASC_KEY_ID and ASC_ISSUER_ID) or GLIDER_ASC_RELEASE_KEY=1 to use the same
project-specific release key as testflight.sh. Never logs tokens.
"""

import argparse
import base64
import json
import os
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature

DEFAULT_ASC_ISSUER_ID = "69a6de74-3671-47e3-e053-5b8c7c11a4d1"
DEFAULT_PROVISION_URL = "http://127.0.0.1:8472/api/keys/provision"


class AppStoreConnect:
    def __init__(self):
        key_path = os.environ.get("ASC_KEY_PATH")
        if key_path or os.environ.get("GLIDER_ASC_RELEASE_KEY") == "1":
            if key_path:
                path = Path(key_path)
            else:
                keys = list((Path(__file__).resolve().parent.parent / "Reference").glob("AuthKey_*.p8"))
                if len(keys) != 1:
                    raise RuntimeError("Specify the Glider release key with ASC_KEY_PATH.")
                path = keys[0]
            self.key_id = (
                os.environ.get("ASC_KEY_ID")
                or os.environ.get("APP_STORE_CONNECT_KEY_ID")
                or path.stem.removeprefix("AuthKey_")
            )
            self.issuer = (
                os.environ.get("ASC_ISSUER_ID")
                or os.environ.get("APP_STORE_CONNECT_ISSUER_ID")
                or DEFAULT_ASC_ISSUER_ID
            )
            self.private_key = serialization.load_pem_private_key(path.read_bytes(), password=None)
            return

        provision_url = os.environ.get("GLIDER_ASC_PROVISION_URL", DEFAULT_PROVISION_URL)
        request = urllib.request.Request(
            provision_url,
            data=json.dumps({"service": "app-store-connect", "project": "glider-mac"}).encode(),
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                secrets = json.load(response)["entry"]["secrets"]
        except (urllib.error.URLError, TimeoutError, OSError) as error:
            raise RuntimeError(
                f"Could not reach the local key provisioning service at {provision_url} ({error}). "
                "Start the AustinLand daemon, or set ASC_KEY_PATH (plus ASC_KEY_ID and ASC_ISSUER_ID) "
                "or GLIDER_ASC_RELEASE_KEY=1 to authenticate directly with an App Store Connect .p8 key."
            ) from None
        self.key_id = secrets["APP_STORE_CONNECT_KEY_ID"]
        self.issuer = secrets["APP_STORE_CONNECT_ISSUER_ID"]
        self.private_key = serialization.load_pem_private_key(
            secrets["APP_STORE_CONNECT_PRIVATE_KEY"].encode(), password=None
        )

    def token(self):
        def encode(value):
            return base64.urlsafe_b64encode(value).rstrip(b"=")

        now = int(time.time())
        header = {"alg": "ES256", "kid": self.key_id, "typ": "JWT"}
        payload = {"iss": self.issuer, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"}
        signing_input = encode(json.dumps(header).encode()) + b"." + encode(json.dumps(payload).encode())
        signature = self.private_key.sign(signing_input, ec.ECDSA(hashes.SHA256()))
        r, s = decode_dss_signature(signature)
        return (signing_input + b"." + encode(r.to_bytes(32, "big") + s.to_bytes(32, "big"))).decode()

    def request(self, method, path, data=None, params=None):
        url = "https://api.appstoreconnect.apple.com" + path
        if params:
            url += "?" + urllib.parse.urlencode(params)
        body = None
        if data is not None:
            body = json.dumps(data).encode()
        request = urllib.request.Request(url, data=body, method=method, headers={
            "Authorization": "Bearer " + self.token(), "Content-Type": "application/json"
        })
        try:
            with urllib.request.urlopen(request, timeout=90) as response:
                raw = response.read()
                if raw:
                    return json.loads(raw)
                return {}
        except urllib.error.HTTPError as error:
            # Apple's JSON error payload does not contain request credentials.
            raise RuntimeError(f"{method} {path}: HTTP {error.code}: {error.read().decode()}") from None

    def get(self, path, **params):
        return self.request("GET", path, params=params)

    def patch(self, resource_type, resource_id, attributes=None, relationships=None):
        data = {"type": resource_type, "id": resource_id}
        if attributes is not None:
            data["attributes"] = attributes
        if relationships is not None:
            data["relationships"] = relationships
        return self.request("PATCH", f"/v1/{resource_type}/{resource_id}", {"data": data})


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("path", help="Read-only API path, for example /v1/apps")
    parser.add_argument("--params", default="{}", help="JSON query parameters")
    parser.add_argument("--output", type=Path, help="Save the non-secret JSON response")
    args = parser.parse_args()
    result = AppStoreConnect().get(args.path, **json.loads(args.params))
    text = json.dumps(result, indent=2)
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(text + "\n")
        print(args.output)
    else:
        print(text)


if __name__ == "__main__":
    main()
