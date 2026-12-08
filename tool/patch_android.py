#!/usr/bin/env python3
"""Run after `flutter create --platforms android .` — wires Firebase, permissions, Maps key, notifications.
Works with both the Groovy and Kotlin-DSL Gradle templates. Env: MAPS_API_KEY (optional)."""
import os, re, pathlib

root = pathlib.Path('android')
def rw(path, fn):
    s = path.read_text(encoding='utf-8'); n = fn(s)
    if n != s: path.write_text(n, encoding='utf-8')

# 1) settings.gradle(.kts): declare the Google services plugin
for name in ('settings.gradle.kts', 'settings.gradle'):
    p = root / name
    if p.exists():
        kts = name.endswith('.kts')
        line = ('    id("com.google.gms.google-services") version "4.4.2" apply false\n' if kts
                else '    id "com.google.gms.google-services" version "4.4.2" apply false\n')
        rw(p, lambda s: s if 'google-services' in s else
           re.sub(r'(\n\s*id\s*\(?\s*"com\.android\.application"[^\n]*\n)', lambda m: m.group(1) + line, s, 1))

# 2) app/build.gradle(.kts): apply plugin, minSdk 23, desugaring (flutter_local_notifications)
for name in ('build.gradle.kts', 'build.gradle'):
    p = root / 'app' / name
    if not p.exists(): continue
    kts = name.endswith('.kts')
    def patch(s):
        if 'google-services' not in s:
            plug = '    id("com.google.gms.google-services")\n' if kts else '    id "com.google.gms.google-services"\n'
            s = re.sub(r'(\n\s*id\s*\(?\s*"com\.android\.application"\s*\)?[^\n]*\n)', lambda m: m.group(1) + plug, s, 1)
        s = re.sub(r'minSdk(Version)?\s*=?\s*flutter\.minSdkVersion', 'minSdk = 23', s)
        if 'oreLibraryDesugaring' not in s:
            flag = 'isCoreLibraryDesugaringEnabled = true' if kts else 'coreLibraryDesugaringEnabled true'
            s = re.sub(r'(compileOptions\s*\{)', lambda m: m.group(1) + '\n        ' + flag, s, 1)
            s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
        return s
    rw(p, patch)

# 3) AndroidManifest: permissions, Maps key, notification receivers, app label
mf = root / 'app/src/main/AndroidManifest.xml'
def manifest(s):
    if 'android.permission.INTERNET' not in s:
        perms = ''.join(f'    <uses-permission android:name="android.permission.{p}"/>\n' for p in
                        ['INTERNET', 'ACCESS_COARSE_LOCATION', 'ACCESS_FINE_LOCATION', 'POST_NOTIFICATIONS', 'RECEIVE_BOOT_COMPLETED', 'VIBRATE'])
        s = s.replace('<application', perms + '    <application', 1)
    if 'com.google.android.geo.API_KEY' not in s:
        key = os.environ.get('MAPS_API_KEY', '')
        extra = f'''
        <meta-data android:name="com.google.android.geo.API_KEY" android:value="{key}"/>
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"/>
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
            </intent-filter>
        </receiver>
'''
        s = re.sub(r'(<application[^>]*>)', lambda m: m.group(1) + extra, s, 1)
    return re.sub(r'android:label="[^"]*"', 'android:label="Dourak"', s, 1)
rw(mf, manifest)
print('Android project patched.')
