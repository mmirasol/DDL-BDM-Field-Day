#!/usr/bin/env python3
"""Set the BDM Field Day password.

Run:  python3 set_password.py
It asks for the new password twice (nothing is shown or saved), creates the
page's sign-in account on Supabase Other-Dashboard if it does not exist yet,
and sets its password. The page signs in as ACCOUNT behind the scenes, so
people only ever type the password.
"""
import getpass, json, ssl, sys, urllib.request

ACCOUNT = "bdm-field-day@digitaldoorlocks.com.au"
REF = "tfpgywqmwnjesesfcmcg"
ENV = "/Users/mark/Desktop/work/muhamed ali/n8n-automations/high_concurrency_n8n/.env"
CTX = ssl.create_default_context(cafile="/etc/ssl/cert.pem")

def env(key):
    for line in open(ENV):
        if line.startswith(key + "="):
            return line.split("=", 1)[1].strip().strip('"').replace("\r", "")
    sys.exit(key + " not found in " + ENV)

def req(method, url, token, body=None, apikey=None):
    h = {"Authorization": "Bearer " + token, "Content-Type": "application/json", "User-Agent": "cli"}
    if apikey: h["apikey"] = apikey
    r = urllib.request.Request(url, method=method, headers=h, data=json.dumps(body).encode() if body is not None else None)
    with urllib.request.urlopen(r, timeout=60, context=CTX) as resp:
        return json.loads(resp.read() or b"null")

pw = getpass.getpass("New BDM Field Day password: ")
if len(pw) < 8: sys.exit("Use at least 8 characters.")
if getpass.getpass("Again: ") != pw: sys.exit("The two entries differ. Nothing changed.")

keys = req("GET", f"https://api.supabase.com/v1/projects/{REF}/api-keys?reveal=true", env("SUPABASE_ACCESS_TOKEN"))
service = next(k["api_key"] for k in keys if k.get("name") == "service_role")
base = f"https://{REF}.supabase.co/auth/v1/admin/users"

users = req("GET", base + "?per_page=1000", service, apikey=service)["users"]
user = next((u for u in users if u["email"].lower() == ACCOUNT), None)
if user:
    req("PUT", f"{base}/{user['id']}", service, {"password": pw}, apikey=service)
    print("Password changed.")
else:
    req("POST", base, service, {"email": ACCOUNT, "password": pw, "email_confirm": True}, apikey=service)
    print("Sign-in created and password set.")
