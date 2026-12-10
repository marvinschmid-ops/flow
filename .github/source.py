"""Write an AltStore source (apps.json) for the ipa. Usage: source.py <ipa> <out> <owner/repo> <tag>"""
import datetime, json, os, plistlib, sys, zipfile

ipa, out, repo, tag = sys.argv[1:5]
with zipfile.ZipFile(ipa) as z:  # AltStore checks version + build against the ipa's own Info.plist
    info = plistlib.loads(z.read("Payload/Flow.app/Info.plist"))
ver, build = info["CFBundleShortVersionString"], info["CFBundleVersion"]
now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
dl = f"https://github.com/{repo}/releases/download/{tag}/flow.ipa"
icon = f"https://raw.githubusercontent.com/{repo}/main/Flow/Assets.xcassets/AppIcon.appiconset/icon-1024.png"
size, desc = os.path.getsize(ipa), f"Flow {ver} ({build})"
app = {
    "name": "Flow", "bundleIdentifier": info["CFBundleIdentifier"], "developerName": "me",
    "subtitle": "Meditate, stretch, lift", "localizedDescription": "Personal workout app. Unsigned sideload build.",
    "iconURL": icon, "tintColor": "1E2430", "screenshotURLs": [], "size": size,
    "version": ver, "versionDate": now, "downloadURL": dl, "versionDescription": desc,
    "versions": [{"version": ver, "buildVersion": build, "date": now, "localizedDescription": desc,
                  "downloadURL": dl, "size": size, "minOSVersion": info.get("MinimumOSVersion", "17.0")}],
    "permissions": [], "appPermissions": {"entitlements": [], "privacy": {}},
}
src = {"name": "Flow", "identifier": "ch.homelab.flow.source", "iconURL": icon, "news": [],
       "sourceURL": f"https://github.com/{repo}/releases/latest/download/apps.json", "apps": [app]}
json.dump(src, open(out, "w"), indent=2)
