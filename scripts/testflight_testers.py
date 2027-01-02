#!/usr/bin/env python3
"""Inspect TestFlight and manage its internal testers via the App Store Connect API.

  status    read-only report (build state, groups, beta review readiness)
  internal  create the internal group if needed, then invite TESTER_EMAIL and
            the Apple account holder (re-sends an invite that is still pending)

This repository is public, so output never includes names, emails, phone
numbers or public beta links. Needs PyJWT + cryptography.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

API = "https://api.appstoreconnect.apple.com/v1/"
GROUP = "Team"


def token():
    import jwt
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["APP_STORE_CONNECT_ISSUER_ID"].strip(), "iat": now,
         "exp": now + 900, "aud": "appstoreconnect-v1"},
        os.environ["APP_STORE_CONNECT_PRIVATE_KEY"].strip() + "\n",
        algorithm="ES256",
        headers={"kid": os.environ["APP_STORE_CONNECT_KEY_IDENTIFIER"].strip()})


class ApiError(Exception):
    def __init__(self, status, codes):
        super().__init__(f"App Store Connect HTTP {status}: {', '.join(codes) or 'no code'}")
        self.status = status


class Client:
    def __init__(self, bearer):
        self.bearer = bearer

    def call(self, method, path, body=None, **query):
        url = API + path + ("?" + urllib.parse.urlencode(query) if query else "")
        request = urllib.request.Request(
            url, method=method, data=json.dumps(body).encode() if body else None,
            headers={"Authorization": f"Bearer {self.bearer}", "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                raw = response.read()
        except urllib.error.HTTPError as error:
            # Apple's "detail" text can quote an email address; keep only the codes.
            try:
                codes = [e.get("code", "") for e in json.loads(error.read()).get("errors", [])]
            except ValueError:
                codes = []
            raise ApiError(error.code, codes) from None
        return json.loads(raw) if raw else {}

    def get(self, path, **query):
        return self.call("GET", path, **query).get("data")


def find_app(client, bundle_id):
    apps = [a for a in client.get("apps", **{"filter[bundleId]": bundle_id})
            if a["attributes"]["bundleId"] == bundle_id]
    if len(apps) != 1:
        raise SystemExit("Expected exactly one app record for the bundle ID.")
    return apps[0]["id"]


def status(client, app):
    for build in client.get("builds", **{"filter[app]": app, "sort": "-uploadedDate", "limit": 5}):
        detail = client.get(f"builds/{build['id']}/buildBetaDetail")["attributes"]
        release = client.get(f"builds/{build['id']}/preReleaseVersion")["attributes"]["version"]
        print(f"build {release} ({build['attributes']['version']}): {build['attributes']['processingState']}, "
              f"internal={detail['internalBuildState']}, external={detail['externalBuildState']}")
    for number, group in enumerate(client.get(f"apps/{app}/betaGroups"), 1):
        a = group["attributes"]
        testers = client.get(f"betaGroups/{group['id']}/betaTesters", limit=200)
        states = sorted(str(t["attributes"].get("state")) for t in testers)
        print(f"group {number}: internal={a['isInternalGroup']}, all_builds={a.get('hasAccessToAllBuilds')}, "
              f"public_link={bool(a.get('publicLinkEnabled'))}, testers={states}")
    review = (client.get(f"apps/{app}/betaAppReviewDetail") or {}).get("attributes", {})
    print("beta review fields set:", {k: bool(v) for k, v in sorted(review.items())})
    for text in client.get(f"apps/{app}/betaAppLocalizations") or []:
        print("beta description fields set:", {k: bool(v) for k, v in sorted(text["attributes"].items())})
    email = os.environ.get("TESTER_EMAIL", "").strip()
    if email:
        print("tester is an App Store Connect user:",
              bool(client.get("users", **{"filter[username]": email})))


def internal(client, app):
    email = os.environ.get("TESTER_EMAIL", "").strip()
    if not email:
        raise SystemExit("TESTER_EMAIL is not set.")
    groups = [g for g in client.get(f"apps/{app}/betaGroups") if g["attributes"]["isInternalGroup"]]
    if groups:
        group = next((g for g in groups if g["attributes"]["name"] == GROUP), groups[0])
        print("using the existing internal group")
    else:
        group = client.call("POST", "betaGroups", {"data": {
            "type": "betaGroups",
            "attributes": {"name": GROUP, "isInternalGroup": True, "hasAccessToAllBuilds": True},
            "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]
        print("created the internal group")
    members = client.get(f"betaGroups/{group['id']}/betaTesters", limit=200)
    invite(client, app, group["id"], members, "tester", email)
    for user in client.get("users", **{"filter[roles]": "ACCOUNT_HOLDER"}):
        a = user["attributes"]
        invite(client, app, group["id"], members, "account holder", a["username"],
               firstName=a.get("firstName"), lastName=a.get("lastName"))


def invite(client, app, group_id, members, label, email, **names):
    member = next((t for t in members
                   if (t["attributes"].get("email") or "").lower() == email.lower()), None)
    if member is None:
        attributes = {"email": email, **{k: v for k, v in names.items() if v}}
        client.call("POST", "betaTesters", {"data": {
            "type": "betaTesters", "attributes": attributes,
            "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": group_id}]}}}})
        print(f"{label}: added; Apple emails the invite")
        return
    state = member["attributes"].get("state")
    print(f"{label}: already in the group, {state}")
    if state != "INSTALLED":
        client.call("POST", "betaTesterInvitations", {"data": {
            "type": "betaTesterInvitations", "relationships": {
                "app": {"data": {"type": "apps", "id": app}},
                "betaTester": {"data": {"type": "betaTesters", "id": member["id"]}}}}})
        print(f"{label}: invite sent again")


def main(argv):
    actions = {"status": status, "internal": internal}
    if len(argv) != 1 or argv[0] not in actions:
        raise SystemExit("usage: testflight_testers.py status|internal")
    client = Client(token())
    app = find_app(client, os.environ["BUNDLE_ID"])
    try:
        actions[argv[0]](client, app)
    except ApiError as error:
        raise SystemExit(f"::error::{error}") from None
    if argv[0] != "status":
        status(client, app)


if __name__ == "__main__":
    main(sys.argv[1:])
