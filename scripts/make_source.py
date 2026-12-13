#!/usr/bin/env python3
"""Write a SideStore / AltStore source (apps.json) for a freshly built IPA.

Used by .github/workflows/build.yml. Includes both the modern `versions` array and
the legacy top-level fields so older SideStore builds can read it too.
"""
import argparse
import datetime
import json
import os

p = argparse.ArgumentParser()
p.add_argument("--ipa", required=True)
p.add_argument("--version", required=True)
p.add_argument("--build", required=True)
p.add_argument("--download-url", required=True)
p.add_argument("--icon-url", required=True)
p.add_argument("--repo", required=True)
p.add_argument("--notes", default="")
p.add_argument("--out", required=True)
a = p.parse_args()

size = os.path.getsize(a.ipa)
date = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
owner = a.repo.split("/")[0]
desc = (
    "A lifelike cassette player built for the iPhone Duo (and any iPhone or iPad). "
    "Load a tape on the big inner screen and play it right there, or fold the phone and "
    "carry a pocket tape player on the cover screen. Real reel physics, mechanical keys, "
    "auto-reverse, tape hiss, wow & flutter, and your own audio files or music library."
)
notes = a.notes or f"Build {a.build}"

version = {
    "version": a.version,
    "buildVersion": a.build,
    "date": date,
    "localizedDescription": notes,
    "downloadURL": a.download_url,
    "size": size,
    "minOSVersion": "17.0",
}

source = {
    "name": "Spindle",
    "identifier": "com.micallb.spindle.source",
    "subtitle": "Cassette player for iPhone Duo",
    "description": desc,
    "iconURL": a.icon_url,
    "website": f"https://github.com/{a.repo}",
    "tintColor": "#E96C2E",
    "featuredApps": ["com.micallb.spindle"],
    "apps": [
        {
            "name": "Spindle",
            "bundleIdentifier": "com.micallb.spindle",
            "developerName": owner,
            "subtitle": "A cassette deck you can hold.",
            "localizedDescription": desc,
            "iconURL": a.icon_url,
            "tintColor": "#E96C2E",
            "category": "entertainment",
            "screenshots": [],
            "versions": [version],
            "appPermissions": {
                "entitlements": [],
                "privacy": {
                    "NSAppleMusicUsageDescription": "Spindle can turn albums and playlists from your music library into cassettes."
                },
            },
            # legacy (AltStore 1.x / older SideStore) fields
            "version": a.version,
            "versionDate": date,
            "versionDescription": notes,
            "downloadURL": a.download_url,
            "size": size,
        }
    ],
    "news": [],
}

with open(a.out, "w") as f:
    json.dump(source, f, indent=2)
print(json.dumps(source["apps"][0]["versions"][0], indent=2))
