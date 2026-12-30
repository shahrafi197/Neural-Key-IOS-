"""Fills App Store Connect for Neural Key from metadata.json, with the App Store Connect API key of
Codemagic's integration (APP_STORE_CONNECT_PRIVATE_KEY, _KEY_IDENTIFIER, _ISSUER_ID).

  python3 fill_app_store.py --parts version,subscriptions   (or: check, to only print the state)

newversion:    a new version (APP_VERSION, such as 2.0) after the live one, released by hand.
version:       the version page (texts, URLs, screenshots, build, review details), category,
               privacy policy URL and age rating.
subscriptions: the three Premium subscriptions (availability, price, languages, free trial,
               review screenshot and note) and the group's languages.

The review contact comes from REVIEW_FIRST_NAME, REVIEW_LAST_NAME, REVIEW_PHONE and REVIEW_EMAIL
(given when the build is started, never kept in the repo). Each step is skipped when App Store
Connect already has it, so the script can run again.

submit:        sends the version being prepared to review, only when it is APP_VERSION and its
               selected build is REVIEW_BUILD. No other part submits anything.
"""
import argparse
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt

HERE = os.path.dirname(os.path.abspath(__file__))
API = "https://api.appstoreconnect.apple.com"
META = json.load(open(os.path.join(HERE, "metadata.json"), encoding="utf-8"))

_token = {"value": None, "at": 0}
problems = []


def private_key():
    key = os.environ.get("APP_STORE_CONNECT_PRIVATE_KEY", "").strip()
    for prefix in ("@file:", ""):
        path = key[len(prefix):] if key.startswith(prefix) else ""
        if path and os.path.isfile(os.path.expanduser(path)):
            return open(os.path.expanduser(path)).read().strip()
    if key.startswith("@env:"):
        key = os.environ.get(key[5:], "").strip()
    return key.replace("\\n", "\n")


def token():
    if not _token["value"] or time.time() - _token["at"] > 600:
        now = int(time.time())
        _token["value"] = jwt.encode(
            {"iss": os.environ["APP_STORE_CONNECT_ISSUER_ID"], "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
            private_key(), algorithm="ES256",
            headers={"kid": os.environ["APP_STORE_CONNECT_KEY_IDENTIFIER"], "typ": "JWT"})
        _token["at"] = now
    return _token["value"]


def call(method, path, body=None, params=None, quiet=False):
    url = path if path.startswith("http") else API + path
    if params:
        url += ("&" if "?" in url else "?") + urllib.parse.urlencode(params)
    data = json.dumps(body).encode() if body is not None else None
    for attempt in range(5):
        req = urllib.request.Request(url, data=data, method=method, headers={
            "Authorization": "Bearer " + token(), "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                raw = r.read()
                return r.status, (json.loads(raw) if raw else {})
        except urllib.error.HTTPError as e:
            raw = e.read().decode(errors="replace")
            if e.code in (429, 500, 502, 503, 504) and attempt < 4:
                time.sleep(3 * (attempt + 1))
                continue
            try:
                errors = json.loads(raw).get("errors", [])
                text = "; ".join(f"{x.get('code')}: {x.get('detail')}" for x in errors)
            except ValueError:
                text = raw[:300]
            if not quiet:
                print(f"  ! {method} {path.split('?')[0]} -> {e.code} {text[:400]}")
            return e.code, {"errors_text": text}
        except urllib.error.URLError:
            if attempt < 4:
                time.sleep(3)
                continue
            raise


def get(path, params=None):
    status, body = call("GET", path, params=params)
    if status != 200:
        raise SystemExit(f"GET {path} failed ({status})")
    return body


def get_all(path, params=None):
    items, included = [], []
    body = get(path, params)
    while True:
        items += body.get("data", [])
        included += body.get("included", [])
        nxt = body.get("links", {}).get("next")
        if not nxt:
            return items, included
        body = get(nxt)


def ref(kind, ident):
    return {"data": {"type": kind, "id": ident}}


def upload(kind, attributes_relationships, path):
    """Reserves an asset (appScreenshots, subscriptionAppStoreReviewScreenshots), sends its bytes, commits it."""
    blob = open(path, "rb").read()
    attributes, relationships = attributes_relationships
    status, body = call("POST", f"/v1/{kind}", {"data": {"type": kind, "attributes": {
        "fileName": os.path.basename(path), "fileSize": len(blob), **attributes}, "relationships": relationships}})
    if status != 201:
        problems.append(f"upload {os.path.basename(path)}")
        return False
    asset = body["data"]
    for op in asset["attributes"]["uploadOperations"]:
        part = blob[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], data=part, method=op["method"],
                                     headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
        urllib.request.urlopen(req, timeout=120).read()
    status, _ = call("PATCH", f"/v1/{kind}/{asset['id']}", {"data": {"type": kind, "id": asset["id"], "attributes": {
        "uploaded": True, "sourceFileChecksum": hashlib.md5(blob).hexdigest()}}})
    ok = status == 200
    print(f"  {'uploaded' if ok else 'NOT committed'}: {os.path.basename(path)}")
    if not ok:
        problems.append(f"commit {os.path.basename(path)}")
    return ok


def the_app():
    data = get("/v1/apps", {"filter[bundleId]": META["app"]["bundle_id"]})["data"]
    if not data:
        raise SystemExit("App not found for the bundle ID")
    return data[0]


# ---------------------------------------------------------------- version page

def editable_version(app_id):
    versions, _ = get_all(f"/v1/apps/{app_id}/appStoreVersions", {"filter[platform]": "IOS", "limit": 50})
    for v in versions:
        a = v["attributes"]
        state = a.get("appVersionState") or a.get("appStoreState")
        if state in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"):
            return v
    raise SystemExit("No version in Prepare for Submission")


def new_version(app):
    """Adds APP_VERSION after the live version (App Store Connect copies its texts and review
    details), unless a version is already being prepared."""
    wanted = os.environ.get("APP_VERSION", "").strip()
    if not wanted:
        raise SystemExit("APP_VERSION is not given")
    try:
        version = editable_version(app["id"])
        print(f"Version {version['attributes']['versionString']} is already being prepared")
        if version["attributes"]["versionString"] != wanted:
            status, _ = call("PATCH", f"/v1/appStoreVersions/{version['id']}", {"data": {
                "type": "appStoreVersions", "id": version["id"], "attributes": {"versionString": wanted}}})
            print(f"  renamed to {wanted}: {'ok' if status == 200 else 'failed'}")
        return
    except SystemExit:
        pass
    status, body = call("POST", "/v1/appStoreVersions", {"data": {"type": "appStoreVersions", "attributes": {
        "platform": "IOS", "versionString": wanted, "releaseType": "MANUAL"},
        "relationships": {"app": ref("apps", app["id"])}}})
    print(f"New version {wanted}: {'created' if status == 201 else 'failed'}")
    if status != 201:
        problems.append(f"could not create version {wanted}: {body}")


def fill_version(app, only_whats_new=False):
    """The whole version page from metadata.json; with only_whats_new, just the newest build
    and "What's New" (the rest, which may have been edited in App Store Connect, is left)."""
    app_id = app["id"]
    version = editable_version(app_id)
    vid = version["id"]
    print(f"Version {version['attributes']['versionString']} ({vid})")

    if not only_whats_new:
        call("PATCH", f"/v1/appStoreVersions/{vid}", {"data": {"type": "appStoreVersions", "id": vid, "attributes": {
            "copyright": META["app"]["copyright"]}}})

    # Newest processed build of this version.
    builds, _ = get_all("/v1/builds", {"filter[app]": app_id, "filter[preReleaseVersion.version]": version["attributes"]["versionString"],
                                       "filter[processingState]": "VALID", "sort": "-uploadedDate", "limit": 1})
    if builds:
        b = builds[0]
        status, _ = call("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build", ref("builds", b["id"]))
        print(f"  build {b['attributes']['version']}: {'selected' if status == 204 else 'not selected'}")
    else:
        problems.append("no processed build to select")

    # Texts in each English localization the version has, and en-US.
    locs, _ = get_all(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations")
    by_locale = {l["attributes"]["locale"]: l for l in locs}
    print("  version languages:", ", ".join(sorted(by_locale)) or "-")
    en = META["localizations"]["en-US"]
    texts = {"description": en["description"], "keywords": en["keywords"], "promotionalText": en["promotional_text"],
             "supportUrl": META["app"]["support_url"]}
    # "What's New" is only for updates (the first version has none).
    if version["attributes"]["versionString"] != "1.0":
        texts["whatsNew"] = en["whats_new"]
    if only_whats_new:
        texts = {"whatsNew": en["whats_new"]}
    targets = sorted({"en-US", *[l for l in by_locale if l.startswith("en")]})
    for locale in targets:
        if locale in by_locale:
            lid = by_locale[locale]["id"]
            status, _ = call("PATCH", f"/v1/appStoreVersionLocalizations/{lid}", {"data": {
                "type": "appStoreVersionLocalizations", "id": lid, "attributes": texts}})
        else:
            status, body = call("POST", "/v1/appStoreVersionLocalizations", {"data": {
                "type": "appStoreVersionLocalizations", "attributes": {"locale": locale, **texts},
                "relationships": {"appStoreVersion": ref("appStoreVersions", vid)}}})
            if status == 201:
                by_locale[locale] = body["data"]
        print(f"  texts {locale}: {'ok' if status in (200, 201) else 'failed'}" + (" (What's New only)" if only_whats_new else ""))
        if status in (200, 201) and not only_whats_new:
            fill_screenshots(by_locale[locale]["id"], locale)

    # What's New in the page's other languages (Apple wants it in each one).
    if texts.get("whatsNew"):
        translated = json.load(open(os.path.join(HERE, "whats_new.json"), encoding="utf-8"))
        for locale in sorted(set(by_locale) - set(targets)):
            text = translated.get(locale)
            if not text:
                problems.append(f"no What's New in {locale}")
                continue
            lid = by_locale[locale]["id"]
            status, _ = call("PATCH", f"/v1/appStoreVersionLocalizations/{lid}", {"data": {
                "type": "appStoreVersionLocalizations", "id": lid, "attributes": {"whatsNew": text}}})
            print(f"  What's New {locale}: {'ok' if status == 200 else 'failed'}")
            if status != 200:
                problems.append(f"What's New {locale}")

    if not only_whats_new:
        fill_review_detail(vid)
        fill_app_info(app)


def fill_screenshots(localization_id, locale):
    folder = os.path.join(HERE, "screenshots", "en-US")
    files = sorted(f for f in os.listdir(folder) if f.lower().endswith(".png")) if os.path.isdir(folder) else []
    if not files:
        print("  no screenshots in the repo")
        return
    display = META["app"]["screenshot_display_type"]
    sets, _ = get_all(f"/v1/appStoreVersionLocalizations/{localization_id}/appScreenshotSets")
    target = next((s for s in sets if s["attributes"]["screenshotDisplayType"] == display), None)
    if target is None:
        status, body = call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {
            "screenshotDisplayType": display}, "relationships": {
            "appStoreVersionLocalization": ref("appStoreVersionLocalizations", localization_id)}}})
        if status != 201:
            problems.append(f"screenshot set {locale}")
            return
        target = body["data"]
    existing, _ = get_all(f"/v1/appScreenshotSets/{target['id']}/appScreenshots")
    names = [s["attributes"].get("fileName") for s in existing]
    if names == files:
        print(f"  screenshots {locale}: already there ({len(files)})")
        return
    for s in existing:
        call("DELETE", f"/v1/appScreenshots/{s['id']}")
    for f in files:
        upload("appScreenshots", ({}, {"appScreenshotSet": ref("appScreenshotSets", target["id"])}), os.path.join(folder, f))


def fill_review_detail(vid):
    contact = {k: os.environ.get(v, "").strip() for k, v in {
        "contactFirstName": "REVIEW_FIRST_NAME", "contactLastName": "REVIEW_LAST_NAME",
        "contactPhone": "REVIEW_PHONE", "contactEmail": "REVIEW_EMAIL"}.items()}
    attributes = {"notes": META["review"]["notes"], "demoAccountRequired": META["review"]["demo_account_required"]}
    attributes.update({k: v for k, v in contact.items() if v})
    if not all(contact.values()):
        problems.append("review contact not given (REVIEW_* variables)")
    status, body = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail", quiet=True)
    detail = body.get("data") if status == 200 else None
    if detail:
        status, _ = call("PATCH", f"/v1/appStoreReviewDetails/{detail['id']}", {"data": {
            "type": "appStoreReviewDetails", "id": detail["id"], "attributes": attributes}})
    else:
        status, _ = call("POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": attributes,
                                                                        "relationships": {"appStoreVersion": ref("appStoreVersions", vid)}}})
    print(f"  review details: {'ok' if status in (200, 201) else 'failed'}")


def fill_app_info(app):
    infos, _ = get_all(f"/v1/apps/{app['id']}/appInfos")
    info = next((i for i in infos if (i["attributes"].get("appStoreState") or i["attributes"].get("state"))
                 not in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION", "REPLACED_WITH_NEW_INFO")), infos[0])
    iid = info["id"]
    status, _ = call("PATCH", f"/v1/appInfos/{iid}", {"data": {"type": "appInfos", "id": iid, "relationships": {
        "primaryCategory": ref("appCategories", META["app"]["primary_category"]),
        "secondaryCategory": ref("appCategories", META["app"]["secondary_category"])}}})
    print(f"  category: {'ok' if status == 200 else 'failed'}")

    locs, _ = get_all(f"/v1/appInfos/{iid}/appInfoLocalizations")
    by_locale = {l["attributes"]["locale"]: l for l in locs}
    print("  app info languages:", ", ".join(sorted(by_locale)) or "-")
    url = META["app"]["privacy_policy_url"]
    for locale, loc in by_locale.items():
        attributes = {"privacyPolicyUrl": url}
        if locale.startswith("en"):
            attributes["subtitle"] = META["localizations"]["en-US"]["subtitle"]
        call("PATCH", f"/v1/appInfoLocalizations/{loc['id']}", {"data": {"type": "appInfoLocalizations", "id": loc["id"], "attributes": attributes}})
    if "en-US" not in by_locale:
        name = next(iter(by_locale.values()))["attributes"].get("name") if by_locale else app["attributes"]["name"]
        call("POST", "/v1/appInfoLocalizations", {"data": {"type": "appInfoLocalizations", "attributes": {
            "locale": "en-US", "name": name, "subtitle": META["localizations"]["en-US"]["subtitle"], "privacyPolicyUrl": url},
            "relationships": {"appInfo": ref("appInfos", iid)}}})
    print("  privacy policy URL and subtitle: done")

    status, body = call("GET", f"/v1/appInfos/{iid}/ageRatingDeclaration", quiet=True)
    decl = body.get("data") if status == 200 else None
    if not decl:
        problems.append("age rating declaration not found")
        return
    # A keyboard with AI rewriting and ads: nothing of these, ads yes. Sent one by one, so a name
    # Apple does not know only skips that answer.
    answers = {k: "NONE" for k in (
        "alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "gunsOrOtherWeapons", "horrorOrFearThemes",
        "matureOrSuggestiveThemes", "medicalOrTreatmentInformation", "profanityOrCrudeHumor", "sexualContentGraphicAndNudity",
        "sexualContentOrNudity", "violenceCartoonOrFantasy", "violenceRealistic", "violenceRealisticProlongedGraphicOrSadistic")}
    answers.update({k: False for k in ("gambling", "lootBox", "unrestrictedWebAccess", "messagingAndChat", "userGeneratedContent",
                                         "parentalControls", "ageAssurance", "healthOrWellnessTopics")})
    answers["advertising"] = True
    done, skipped = 0, []
    for k, v in answers.items():
        status, _ = call("PATCH", f"/v1/ageRatingDeclarations/{decl['id']}", {"data": {
            "type": "ageRatingDeclarations", "id": decl["id"], "attributes": {k: v}}}, quiet=True)
        if status == 200:
            done += 1
        else:
            skipped.append(k)
    print(f"  age rating: {done} answers set" + (f", not known to Apple: {', '.join(skipped)}" if skipped else ""))


# ---------------------------------------------------------------- subscriptions

def fill_subscriptions():
    conf = META["subscriptions"]
    gid = conf["group_id"]
    glocs, _ = get_all(f"/v1/subscriptionGroups/{gid}/subscriptionGroupLocalizations")
    have = {l["attributes"]["locale"] for l in glocs}
    for locale, name in conf["group_localizations"].items():
        if locale not in have:
            status, _ = call("POST", "/v1/subscriptionGroupLocalizations", {"data": {"type": "subscriptionGroupLocalizations",
                             "attributes": {"locale": locale, "name": name}, "relationships": {"subscriptionGroup": ref("subscriptionGroups", gid)}}})
            print(f"Group language {locale}: {'added' if status == 201 else 'failed'}")

    territories = [t["id"] for t in get_all("/v1/territories", {"limit": 200})[0]]
    print(f"{len(territories)} territories")
    subs, _ = get_all(f"/v1/subscriptionGroups/{gid}/subscriptions", {"limit": 50})
    by_product = {s["attributes"]["productId"]: s for s in subs}
    review_shot = os.path.join(HERE, "screenshots", "subscription-review.png")

    for product_id, plan in conf["plans"].items():
        sub = by_product.get(product_id)
        if not sub:
            problems.append(f"subscription {product_id} not found in the group")
            continue
        sid = sub["id"]
        print(f"{product_id} ({sub['attributes'].get('state')})")

        call("PATCH", f"/v1/subscriptions/{sid}", {"data": {"type": "subscriptions", "id": sid, "attributes": {
            "reviewNote": conf["review_note"]}}})

        status, body = call("GET", f"/v1/subscriptions/{sid}/subscriptionAvailability", quiet=True)
        if status == 200 and body.get("data"):
            print("  availability: already set")
        else:
            status, _ = call("POST", "/v1/subscriptionAvailabilities", {"data": {"type": "subscriptionAvailabilities",
                             "attributes": {"availableInNewTerritories": True}, "relationships": {
                                 "subscription": ref("subscriptions", sid),
                                 "availableTerritories": {"data": [{"type": "territories", "id": t} for t in territories]}}}})
            print(f"  availability: {'all territories' if status == 201 else 'failed'}")

        fill_prices(sid, plan["usd"])

        slocs, _ = get_all(f"/v1/subscriptions/{sid}/subscriptionLocalizations")
        existing = {l["attributes"]["locale"]: l for l in slocs}
        made = 0
        for locale, (name, description) in plan["names"].items():
            attributes = {"name": name, "description": description}
            if locale in existing:
                l = existing[locale]
                if l["attributes"].get("name") != name or l["attributes"].get("description") != description:
                    call("PATCH", f"/v1/subscriptionLocalizations/{l['id']}", {"data": {"type": "subscriptionLocalizations", "id": l["id"], "attributes": attributes}})
                    made += 1
            else:
                status, _ = call("POST", "/v1/subscriptionLocalizations", {"data": {"type": "subscriptionLocalizations",
                                 "attributes": {"locale": locale, **attributes}, "relationships": {"subscription": ref("subscriptions", sid)}}})
                made += status == 201
        print(f"  languages: {made} added or updated, {len(plan['names'])} in all")

        fill_trial(sid, plan["trial"], territories)

        status, body = call("GET", f"/v1/subscriptions/{sid}/appStoreReviewScreenshot", quiet=True)
        if status == 200 and body.get("data"):
            print("  review screenshot: already there")
        elif os.path.isfile(review_shot):
            upload("subscriptionAppStoreReviewScreenshots", ({}, {"subscription": ref("subscriptions", sid)}), review_shot)
        else:
            problems.append("subscription-review.png missing")

    print("States now:")
    for s in get_all(f"/v1/subscriptionGroups/{gid}/subscriptions", {"limit": 50})[0]:
        print(f"  {s['attributes']['productId']}: {s['attributes'].get('state')}")


def fill_prices(sid, usd):
    prices, included = get_all(f"/v1/subscriptions/{sid}/prices", {"include": "territory,subscriptionPricePoint", "limit": 200})
    if prices:
        print(f"  prices: already set in {len(prices)} territories")
        return
    point = None
    points, _ = get_all(f"/v1/subscriptions/{sid}/pricePoints", {"filter[territory]": "USA", "limit": 200})
    for p in points:
        if p["attributes"].get("customerPrice") == usd:
            point = p
            break
    if not point:
        problems.append(f"no USD {usd} price point")
        return
    equal, _ = get_all(f"/v1/subscriptionPricePoints/{point['id']}/equalizations", {"include": "territory", "limit": 200})
    pairs = [("USA", point["id"])] + [(e["relationships"]["territory"]["data"]["id"], e["id"]) for e in equal
                                      if e.get("relationships", {}).get("territory", {}).get("data")]
    ok = 0
    for territory, pp in pairs:
        status, _ = call("POST", "/v1/subscriptionPrices", {"data": {"type": "subscriptionPrices", "attributes": {"preserveCurrentPrice": False},
                         "relationships": {"subscription": ref("subscriptions", sid), "subscriptionPricePoint": ref("subscriptionPricePoints", pp),
                                           "territory": ref("territories", territory)}}}, quiet=territory != "USA")
        ok += status == 201
    print(f"  prices: USD {usd}, set in {ok} of {len(pairs)} territories")
    if ok < len(pairs):
        problems.append(f"price not set in {len(pairs) - ok} territories")


def fill_trial(sid, duration, territories):
    offers, _ = get_all(f"/v1/subscriptions/{sid}/introductoryOffers", {"limit": 200})
    if offers:
        print(f"  free trial: already set ({len(offers)} territories)")
        return
    ok = 0
    for t in territories:
        status, _ = call("POST", "/v1/subscriptionIntroductoryOffers", {"data": {"type": "subscriptionIntroductoryOffers", "attributes": {
            "duration": duration, "offerMode": "FREE_TRIAL", "numberOfPeriods": 1}, "relationships": {
            "subscription": ref("subscriptions", sid), "territory": ref("territories", t)}}}, quiet=ok > 0 or t != territories[0])
        ok += status == 201
    print(f"  free trial {duration}: set in {ok} of {len(territories)} territories")
    if ok < len(territories):
        problems.append(f"free trial not set in {len(territories) - ok} territories")


def check(app):
    version = editable_version(app["id"])
    print(f"Version {version['attributes']['versionString']}: {version['attributes'].get('appVersionState') or version['attributes'].get('appStoreState')}")
    locs, _ = get_all(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations")
    for l in locs:
        a = l["attributes"]
        sets, _ = get_all(f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets")
        shots = {s["attributes"]["screenshotDisplayType"]: len(get_all(f"/v1/appScreenshotSets/{s['id']}/appScreenshots")[0]) for s in sets}
        print(f"  {a['locale']}: description {len(a.get('description') or '')} chars, What's New {len(a.get('whatsNew') or '')} chars, keywords {bool(a.get('keywords'))}, screenshots {shots}")
    status, body = call("GET", f"/v1/appStoreVersions/{version['id']}/build", quiet=True)
    print("  build:", (body.get("data") or {}).get("attributes", {}).get("version") if status == 200 else "-")
    for s in get_all(f"/v1/subscriptionGroups/{META['subscriptions']['group_id']}/subscriptions", {"limit": 50})[0]:
        prices, included = get_all(f"/v1/subscriptions/{s['id']}/prices", {"include": "subscriptionPricePoint", "filter[territory]": "USA", "limit": 50})
        points = {i["id"]: i["attributes"].get("customerPrice") for i in included if i["type"] == "subscriptionPricePoints"}
        usd = sorted({points.get(p["relationships"]["subscriptionPricePoint"]["data"]["id"]) for p in prices
                      if p.get("relationships", {}).get("subscriptionPricePoint", {}).get("data")} - {None})
        offers, _ = get_all(f"/v1/subscriptions/{s['id']}/introductoryOffers", {"limit": 200})
        trial = sorted({o["attributes"].get("duration") for o in offers})
        print(f"  {s['attributes']['productId']}: {s['attributes'].get('state')}, USA price {usd}, trial {trial} in {len(offers)} territories")


def builds(app):
    """Prints the latest uploads: version (build), processing state, upload time."""
    items, included = get_all("/v1/builds", {"filter[app]": app["id"], "sort": "-uploadedDate", "limit": 8,
                                             "include": "preReleaseVersion"})
    versions = {i["id"]: i["attributes"].get("version") for i in included if i["type"] == "preReleaseVersions"}
    for b in items:
        a = b["attributes"]
        pre = (b.get("relationships", {}).get("preReleaseVersion", {}).get("data") or {}).get("id")
        print(f"  build {versions.get(pre, '?')} ({a.get('version')}): {a.get('processingState')}, uploaded {a.get('uploadedDate')}, expired {a.get('expired')}")
    # Uploads that Apple is still processing or has refused never show up above; here they do, with the reason.
    status, body = call("GET", f"/v1/apps/{app['id']}/buildUploads", params={"sort": "-uploadedDate", "limit": 50}, quiet=True)
    if status != 200:
        print(f"  uploads: not readable ({status}) {json.dumps(body)[:300]}")
    # Abandoned uploads have no date, and Apple puts them first.
    for u in [u for u in body.get("data", []) if u["attributes"].get("uploadedDate")][:3] if status == 200 else []:
        print("  upload:", json.dumps(u["attributes"]))


def submissions(app):
    """Prints the app's review submissions (drafts too) and what each one holds."""
    subs, _ = get_all("/v1/reviewSubmissions", {"filter[app]": app["id"], "limit": 50})
    for s in subs:
        a = s["attributes"]
        items, _ = get_all(f"/v1/reviewSubmissions/{s['id']}/items", {"limit": 50})
        kinds = []
        for it in items:
            rel = [k for k, v in it.get("relationships", {}).items() if isinstance(v, dict) and v.get("data")]
            kinds.append(f"{it['attributes'].get('state')}:{'/'.join(rel) or '?'}")
        print(f"  submission {s['id']} state {a.get('state')} platform {a.get('platform')} submitted {a.get('submittedDate')} items {kinds}")
    for path in ("subscriptionGroups", "subscriptions"):
        pass
    versions, _ = get_all(f"/v1/apps/{app['id']}/appStoreVersions", {"filter[platform]": "IOS", "limit": 10})
    for v in versions:
        a = v["attributes"]
        print(f"  version {a['versionString']}: {a.get('appVersionState') or a.get('appStoreState')}, release {a.get('releaseType')} {a.get('earliestReleaseDate') or ''}")


def first_ok(paths, params=None):
    for path in paths:
        status, body = call("GET", path, params=params, quiet=True)
        if status == 200:
            return path, body.get("data")
        print(f"  (GET {path} -> {status} {body.get('errors_text', '')[:160]})")
    return None, None


def prepare_submission(app):
    """One draft review submission holding the app version, the subscription group and its
    subscriptions, for the person to check and submit in App Store Connect (not submitted here)."""
    version = editable_version(app["id"])
    subs, _ = get_all("/v1/reviewSubmissions", {"filter[app]": app["id"], "limit": 50})
    draft = next((s for s in subs if s["attributes"].get("state") == "READY_FOR_REVIEW"), None)
    if draft:
        print(f"Using the draft {draft['id']}")
    else:
        status, body = call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
                            "relationships": {"app": ref("apps", app["id"])}}})
        if status != 201:
            raise SystemExit("Could not make a draft submission")
        draft = body["data"]
        print(f"New draft {draft['id']}")
    did = draft["id"]

    def add(relationship, kind, ident, label):
        status, body = call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": ref("reviewSubmissions", did), relationship: ref(kind, ident)}}})
        print(f"  {label}: {'added' if status == 201 else 'NOT added'}")

    gid = META["subscriptions"]["group_id"]
    _, gversions = first_ok([f"/v1/subscriptionGroups/{gid}/subscriptionGroupVersions", f"/v1/subscriptionGroups/{gid}/versions"])
    if gversions:
        gv = gversions[0] if isinstance(gversions, list) else gversions
        print(f"  group version {gv['id']} {gv['attributes']}")
        add("subscriptionGroupVersion", "subscriptionGroupVersions", gv["id"], "subscription group")
    else:
        status, body = call("POST", "/v1/subscriptionGroupVersions", {"data": {"type": "subscriptionGroupVersions",
                            "relationships": {"subscriptionGroup": ref("subscriptionGroups", gid)}}})
        if status == 201:
            add("subscriptionGroupVersion", "subscriptionGroupVersions", body["data"]["id"], "subscription group (new version)")

    for s in get_all(f"/v1/subscriptionGroups/{gid}/subscriptions", {"limit": 50})[0]:
        _, versions = first_ok([f"/v1/subscriptions/{s['id']}/subscriptionVersions", f"/v1/subscriptions/{s['id']}/versions"])
        if versions:
            v = versions[0] if isinstance(versions, list) else versions
            print(f"  {s['attributes']['productId']} version {v['id']} {v['attributes']}")
            add("subscriptionVersion", "subscriptionVersions", v["id"], s["attributes"]["productId"])
        else:
            status, body = call("POST", "/v1/subscriptionVersions", {"data": {"type": "subscriptionVersions",
                                "relationships": {"subscription": ref("subscriptions", s["id"])}}})
            if status == 201:
                add("subscriptionVersion", "subscriptionVersions", body["data"]["id"], s["attributes"]["productId"] + " (new version)")

    add("appStoreVersion", "appStoreVersions", version["id"], f"app version {version['attributes']['versionString']}")
    submissions(app)


def submit(app):
    """Sends the version being prepared, with its selected build, to App Store review. The
    subscriptions stay as they are."""
    version = editable_version(app["id"])
    name = version["attributes"]["versionString"]
    status, body = call("GET", f"/v1/appStoreVersions/{version['id']}/build", quiet=True)
    build = (body.get("data") or {}).get("attributes", {}).get("version") if status == 200 else None
    wanted = os.environ.get("REVIEW_BUILD", "").strip()
    if name != os.environ.get("APP_VERSION", "").strip() or not wanted or build != wanted:
        raise SystemExit(f"Not submitted: version {name} has build {build}, asked for {wanted or 'none'}")
    subs, _ = get_all("/v1/reviewSubmissions", {"filter[app]": app["id"], "limit": 50})
    draft = next((s for s in subs if s["attributes"].get("state") == "READY_FOR_REVIEW"), None)
    if draft:
        items, _ = get_all(f"/v1/reviewSubmissions/{draft['id']}/items", {"limit": 50})
        if items:
            raise SystemExit(f"Not submitted: the draft {draft['id']} already holds {len(items)} item(s), look at it first")
    else:
        status, body = call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
                            "relationships": {"app": ref("apps", app["id"])}}})
        if status != 201:
            raise SystemExit("Could not make a review submission")
        draft = body["data"]
    status, body = call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
        "reviewSubmission": ref("reviewSubmissions", draft["id"]), "appStoreVersion": ref("appStoreVersions", version["id"])}}})
    if status != 201:
        raise SystemExit("Not submitted: the version could not be added")
    status, body = call("PATCH", f"/v1/reviewSubmissions/{draft['id']}", {"data": {
        "type": "reviewSubmissions", "id": draft["id"], "attributes": {"submitted": True}}})
    if status != 200:
        raise SystemExit("Not submitted: Apple refused it")
    print(f"SUBMITTED for review: version {name} ({build}), state {body['data']['attributes'].get('state')}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--parts", default="check")
    parts = set(parser.parse_args().parts.split(","))
    app = the_app()
    print(f"App: {app['attributes']['name']} ({app['id']}), primary language {app['attributes'].get('primaryLocale')}")
    if "newversion" in parts:
        new_version(app)
    if "version" in parts or "all" in parts:
        fill_version(app)
    elif "whatsnew" in parts:
        fill_version(app, only_whats_new=True)
    if "subscriptions" in parts or "all" in parts:
        fill_subscriptions()
    if "prepare" in parts:
        prepare_submission(app)
    try:
        check(app)
    except SystemExit as e:
        print(f"(check skipped: {e})")
    if "submit" in parts:
        submit(app)
    if "submissions" in parts:
        submissions(app)
    if "builds" in parts:
        builds(app)
    if problems:
        print("\nTo look at:\n- " + "\n- ".join(problems))


if __name__ == "__main__":
    main()
