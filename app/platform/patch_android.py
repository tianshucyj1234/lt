#!/usr/bin/env python3
"""在 flutter create 之后注入原生能力：
- 权限：INTERNET / RECORD_AUDIO / POST_NOTIFICATIONS / SYSTEM_ALERT_WINDOW / FOREGROUND_SERVICE
- 服务：通知监听、悬浮球
- 分享接收：ACTION_SEND text/plain
- 拷贝 Kotlin 源码（MainActivity / ZyNotificationListener / ZyFloatingService）
- minSdk 24 / compileSdk 36
"""
import glob
import os
import re
import shutil


def patch_manifest():
    path = 'android/app/src/main/AndroidManifest.xml'
    s = open(path, encoding='utf-8').read()
    for perm in ['INTERNET', 'RECORD_AUDIO', 'POST_NOTIFICATIONS',
                 'SYSTEM_ALERT_WINDOW', 'FOREGROUND_SERVICE', 'NFC']:
        if 'android.permission.' + perm not in s:
            s = s.replace('<application',
                          '<uses-permission android:name="android.permission.%s"/>\n    <application' % perm,
                          1)
    s = re.sub(r'android:label="[^"]*"', 'android:label="知忆"', s)
    if 'android:roundIcon=' not in s:
        s = s.replace('<application',
                      '<application android:roundIcon="@mipmap/ic_launcher_round"', 1)

    services = '''
        <service android:name=".ZyNotificationListener"
            android:label="知忆通知监听"
            android:permission="android.permission.BIND_NOTIFICATION_LISTENER_SERVICE"
            android:exported="true">
            <intent-filter>
                <action android:name="android.service.notification.NotificationListenerService" />
            </intent-filter>
        </service>
        <service android:name=".ZyFloatingService" android:exported="false" />
'''
    if 'ZyNotificationListener' not in s:
        s = s.replace('</application>', services + '    </application>', 1)

    widget = '''
        <receiver android:name=".ZyWidgetProvider" android:exported="true">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data
                android:name="android.appwidget.provider"
                android:resource="@xml/zy_widget_info" />
        </receiver>
'''
    if 'ZyWidgetProvider' not in s:
        s = s.replace('</application>', widget + '    </application>', 1)

    if 'android.intent.action.SEND' not in s:
        s = re.sub(
            r'(<activity[^>]*?android:name="\.MainActivity".*?</activity>)',
            lambda m: m.group(1).replace(
                '</activity>',
                '''            <intent-filter>
                <action android:name="android.intent.action.SEND" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="text/plain" />
                <data android:mimeType="image/*" />
                <data android:mimeType="application/pdf" />
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.SEND_MULTIPLE" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="image/*" />
                <data android:mimeType="application/pdf" />
            </intent-filter>
            <intent-filter>
                <action android:name="android.nfc.action.NDEF_DISCOVERED" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="text/plain" />
            </intent-filter>
        </activity>'''),
            s, count=1, flags=re.S)
    shizuku = '''
        <provider
            android:name="rikka.shizuku.ShizukuProvider"
            android:authorities="${applicationId}.shizuku"
            android:multiprocess="false"
            android:enabled="true"
            android:exported="true"
            android:permission="android.permission.INTERACT_ACROSS_USERS_FULL" />
'''
    if 'ShizukuProvider' not in s:
        s = s.replace('</application>', shizuku + '    </application>', 1)
    if 'moe.shizuku.privileged.api' not in s:
        s = s.replace('<application>',
            '<queries><package android:name="moe.shizuku.privileged.api"/></queries>\n    <application>', 1)
    open(path, 'w', encoding='utf-8').write(s)
    print('manifest patched')


def patch_gradle():
    for f in glob.glob('android/app/build.gradle*'):
        s = open(f, encoding='utf-8').read()
        if f.endswith('.kts'):
            # 逐行替换，避免误伤 flutter.compileSdkVersion / flutter.minSdkVersion
            s = re.sub(r'(?m)^(\s*)minSdk\s*=\s*.*$',
                       r'\g<1>minSdk = 24', s)
            s = re.sub(r'(?m)^(\s*)compileSdk\s*=\s*.*$',
                       r'\g<1>compileSdk = 36', s)
        else:
            s = re.sub(r'(?m)^(\s*)minSdkVersion\s+.*$',
                       r'\g<1>minSdkVersion 24', s)
            s = re.sub(r'(?m)^(\s*)compileSdkVersion\s+.*$',
                       r'\g<1>compileSdkVersion 36', s)
        open(f, 'w', encoding='utf-8').write(s)
        print('gradle patched', f)


def copy_res():
    src = os.path.join('platform', 'android', 'res')
    if not os.path.isdir(src):
        return
    for root, dirs, files in os.walk(src):
        for f in files:
            if not f.endswith(('.xml', '.png')):
                continue
            rel = os.path.relpath(root, src)
            dest_dir = os.path.join('android', 'app', 'src', 'main', 'res', rel)
            os.makedirs(dest_dir, exist_ok=True)
            shutil.copy(os.path.join(root, f), os.path.join(dest_dir, f))
            print('copied res', rel, f)


def copy_kotlin():
    dest = os.path.join('android', 'app', 'src', 'main', 'kotlin',
                        'top', 'zhiyicy', 'zhiyi')
    os.makedirs(dest, exist_ok=True)
    for f in glob.glob('platform/android/*.kt'):
        shutil.copy(f, os.path.join(dest, os.path.basename(f)))
        print('copied', os.path.basename(f))


if __name__ == '__main__':
    patch_manifest()
    patch_gradle()
    copy_kotlin()
    copy_res()
    print('android patch done')
