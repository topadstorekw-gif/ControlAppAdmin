"""حالة نسخ التطبيق في App Store Connect (TestFlight) — يطبع الحالة فقط بدون أي مفتاح."""
import json, os, time, urllib.request, urllib.error
import jwt  # PyJWT

KEY_ID = os.environ['ASC_KEY_ID'].strip()
ISSUER = os.environ['ASC_ISSUER_ID'].strip()
P8 = os.environ['ASC_KEY_P8'].replace('\r', '')
BUNDLE = 'com.topadstore.admin'
now = int(time.time())
TOKEN = jwt.encode({'iss': ISSUER, 'iat': now, 'exp': now + 900, 'aud': 'appstoreconnect-v1'}, P8, algorithm='ES256', headers={'kid': KEY_ID, 'typ': 'JWT'})


def get(path):
    req = urllib.request.Request('https://api.appstoreconnect.apple.com' + path, headers={'Authorization': 'Bearer ' + TOKEN})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        body = e.read().decode()[:600]
        print(f'HTTP {e.code} {path}: {body}')
        return {}


apps = get(f'/v1/apps?filter[bundleId]={BUNDLE}').get('data', [])
print('apps with bundle', BUNDLE, '=', len(apps))
for a in apps:
    print('app:', a['id'], a['attributes'].get('name'), a['attributes'].get('bundleId'))
    builds = get(f"/v1/builds?filter[app]={a['id']}&sort=-uploadedDate&limit=5").get('data', [])
    print('builds:', len(builds))
    for b in builds:
        at = b['attributes']
        print(' build', at.get('version'), at.get('processingState'), at.get('uploadedDate'), 'expired' if at.get('expired') else '')
    ups = get(f"/v1/buildUploads?filter[app]={a['id']}&limit=5")
    for u in ups.get('data', []):
        at = u['attributes']
        print(' upload', at.get('cfBundleVersion'), at.get('cfBundleShortVersionString'), json.dumps(at.get('state'), ensure_ascii=False)[:900], at.get('uploadedDate'))
