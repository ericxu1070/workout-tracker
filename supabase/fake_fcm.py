"""A stand-in for Google's OAuth token endpoint and FCM's HTTP v1 send, for smoke.sh.

python3 supabase/fake_fcm.py <port> <RSA modulus, hex> <log file>

POST /token checks the service account's signed JWT (RS256, exponent 65537) and answers an access token. POST
/v1/projects/<id>/messages:send needs that token, appends the message to the log file as one JSON line, and answers
404 UNREGISTERED for a token that starts with "gone", as FCM does for an app that was removed.
"""
import base64, hashlib, json, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs

PORT, MODULUS, LOG = int(sys.argv[1]), int(sys.argv[2], 16), sys.argv[3]
SHA256_PREFIX = bytes.fromhex("3031300d060960864801650304020105000420")
ACCESS = "fake-access-token"


def unb64(s):
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


def signed(jwt):
    head, body, sig = jwt.split(".")
    size = (MODULUS.bit_length() + 7) // 8
    found = pow(int.from_bytes(unb64(sig), "big"), 65537, MODULUS).to_bytes(size, "big")
    info = SHA256_PREFIX + hashlib.sha256(f"{head}.{body}".encode()).digest()
    ok = found == b"\x00\x01" + b"\xff" * (size - 3 - len(info)) + b"\x00" + info
    claims = json.loads(unb64(body))
    return ok and claims.get("scope") == "https://www.googleapis.com/auth/firebase.messaging" and claims.get("aud", "").endswith("/token")


class Fake(BaseHTTPRequestHandler):
    def answer(self, code, body):
        out = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(out)))
        self.end_headers()
        self.wfile.write(out)

    def do_POST(self):
        raw = self.rfile.read(int(self.headers.get("Content-Length", 0))).decode()
        if self.path == "/token":
            form = parse_qs(raw)
            if form.get("grant_type") != ["urn:ietf:params:oauth:grant-type:jwt-bearer"] or not signed(form["assertion"][0]):
                return self.answer(400, {"error": "invalid_grant"})
            return self.answer(200, {"access_token": ACCESS, "expires_in": 3600, "token_type": "Bearer"})
        if not self.path.endswith("/messages:send") or self.headers.get("Authorization") != f"Bearer {ACCESS}":
            return self.answer(401, {"error": {"code": 401, "status": "UNAUTHENTICATED"}})
        message = json.loads(raw)["message"]
        with open(LOG, "a") as f:
            f.write(json.dumps({"path": self.path, **message}) + "\n")
        if message["token"].startswith("gone"):
            return self.answer(404, {"error": {"code": 404, "status": "NOT_FOUND", "details": [
                {"@type": "type.googleapis.com/google.firebase.fcm.v1.FcmError", "errorCode": "UNREGISTERED"}]}})
        return self.answer(200, {"name": "projects/repsilon-test/messages/1"})

    def log_message(self, *args):
        pass


ThreadingHTTPServer(("0.0.0.0", PORT), Fake).serve_forever()
