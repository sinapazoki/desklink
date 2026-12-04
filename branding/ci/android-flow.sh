#!/usr/bin/env bash
# DeskLink Android flow test (runs inside the emulator step). Takes screenshots of:
# start sharing (warning + system prompts), connecting to the Linux desktop peer,
# the remote screen over time, a one-finger drag, and chat with the keyboard open.
set -x
ID=${PEER_ID:?}; PW=${PEER_PW:?}
mkdir -p shots
n=0
shot() { sleep "${2:-2}"; n=$((n+1)); f=$(printf 'shots/a%02d-%s' $n "$1"); adb exec-out screencap -p > "$f.png"
         adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1 && adb shell cat /sdcard/u.xml > "$f.xml"; }
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > /tmp/u.xml; }
# tap the smallest element whose text/content-desc contains one of the given strings
tapt() {
  dump
  python3 - "$@" <<'PY'
import re, sys, subprocess
x = open('/tmp/u.xml', encoding='utf-8', errors='ignore').read()
best = None
for exact in (True, False):
  for t in sys.argv[1:]:
    for m in re.finditer(r'<node [^>]*?/?>', x):
        n = m.group(0)
        vals = re.findall(r'(?:text|content-desc)="([^"]*)"', n)
        b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
        hit = (t in vals) if exact else any(t in v for v in vals)
        if hit and b:
            x1, y1, x2, y2 = map(int, b.groups())
            a = (x2 - x1) * (y2 - y1)
            if a > 0 and (best is None or a < best[0]):
                best = (a, (x1 + x2) // 2, (y1 + y2) // 2, t)
    if best: break
  if best: break
if not best:
    print('NOT FOUND', sys.argv[1:]); sys.exit(1)
print('tap', best[3], best[1], best[2])
subprocess.run(['adb', 'shell', 'input', 'tap', str(best[1]), str(best[2])])
PY
}
# tap at an offset (px) from the centre of the element whose text is exactly $1
tapnear() {
  dump
  python3 - "$1" "$2" <<'PY'
import re, sys, subprocess
x = open('/tmp/u.xml', encoding='utf-8', errors='ignore').read()
for m in re.finditer(r'<node [^>]*?/?>', x):
    n = m.group(0)
    if sys.argv[1] in re.findall(r'(?:text|content-desc)="([^"]*)"', n):
        x1, y1, x2, y2 = map(int, re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n).groups())
        subprocess.run(['adb', 'shell', 'input', 'tap', str((x1 + x2) // 2), str((y1 + y2) // 2 + int(sys.argv[2]))]); sys.exit(0)
print('NOT FOUND', sys.argv[1]); sys.exit(1)
PY
}
tapclass() {  # tap the first node of a class (e.g. android.widget.EditText)
  dump
  python3 - "$1" <<'PY'
import re, sys, subprocess
x = open('/tmp/u.xml', encoding='utf-8', errors='ignore').read()
for m in re.finditer(r'<node [^>]*?/?>', x):
    n = m.group(0)
    if 'class="%s"' % sys.argv[1] in n:
        x1, y1, x2, y2 = map(int, re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n).groups())
        subprocess.run(['adb', 'shell', 'input', 'tap', str((x1 + x2) // 2), str((y1 + y2) // 2)]); sys.exit(0)
sys.exit(1)
PY
}

adb shell wm size
adb shell settings put secure immersive_mode_confirmations confirmed
adb install -r -g app.apk
adb shell monkey -p ir.desklink.app -c android.intent.category.LAUNCHER 1
shot start 12
tapt 'بعداً' 'Later' && shot update-later 2
# first-run system prompts, if any
for i in 1 2; do tapt 'Allow' 'اجازه' 'ALLOW' && shot prompt 3; done

# ---- connect to the desktop
tapt 'اتصال' 'Connect'; shot connect-page 3
tapclass android.widget.EditText; sleep 1
adb shell input text "$ID"; shot id-typed 1
adb shell input keyevent 66; shot connecting 6
DISPLAY=:99 import -window root shots/d10-desktop-incoming.png || true
DISPLAY=:99 xdotool search --name '' getwindowname %@ 2>/dev/null | sort -u | head -20 > shots/d10-windows.txt || true
tapt 'متوجه شدم' 'Got it' 'GOT IT'; sleep 2
tapclass android.widget.EditText && { sleep 1; adb shell input text "$PW"; sleep 1; }
shot password 2
tapt 'قبول' 'OK' 'تأیید'; shot remote-3s 3
shot remote-8s 5
DISPLAY=:99 import -window root shots/d20-desktop-during.png || true
shot remote-15s 7
adb shell input swipe 300 900 700 1300 900; shot after-drag 3
adb shell input swipe 700 1300 300 900 900; shot after-drag2 3

# ---- chat with keyboard
tapt 'چت' 'Chat' 'Message' 'پیام'; shot chat-open 3
tapclass android.widget.EditText; shot chat-keyboard 3
adb shell input text "salam"; shot chat-typed 2
adb shell input keyevent 4; shot back 2
# leave the remote session: the X at the right end of the bottom toolbar, then confirm
read W H < <(adb shell wm size | grep -o '[0-9]*x[0-9]*' | tail -1 | tr x ' ')
adb shell input tap $((W*92/100)) $((H*972/1000)); sleep 2; shot close-session 1
tapt 'تأیید' 'OK' 'بله' 'Yes' 'قبول'; sleep 2
adb shell monkey -p ir.desklink.app -c android.intent.category.LAUNCHER 1; sleep 5
# ---- share this phone's screen
tapt 'اشتراک' 'Share'; shot share 3
tapnear 'اشتراک صفحه خاموش است' -200; shot after-start 3
tapt 'شروع اشتراک' 'Start sharing' 'موافقم' 'I Agree'; shot after-agree 4
# every extra prompt on the way: screenshot it, then accept/skip it
for i in 1 2 3 4 5 6; do
  tapt 'Start now' 'START NOW' 'Allow' 'ALLOW' 'اجازه دادن' 'شروع کنید' 'OK' 'تأیید' 'رد کردن' 'Skip' 'لغو' 'Cancel' && shot share-step-$i 4 || { adb shell input keyevent 4; shot share-back-$i 3; }
done
shot sharing 3

adb logcat -d > shots/logcat.txt 2>/dev/null || true
adb shell "find /data/user/0/ir.desklink.app /storage/emulated/0/Android/data/ir.desklink.app -name '*.log' 2>/dev/null" > shots/applogs.txt
for f in $(cat shots/applogs.txt | tr -d '\r'); do echo "=== $f"; adb shell "tail -300 '$f'"; done > shots/app-rust.log 2>&1 || true
