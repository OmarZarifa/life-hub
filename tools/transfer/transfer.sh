# Run inside the phone's adb shell. No personal data is copied to the PC.
set -eu
old=com.omarzarifa.life_hub.preview03
new=com.omarzarifa.life_hub.preview04
fail() { echo "$1" >&2; exit 1; }
for app in "$old" "$new"; do
  run-as "$app" sh -c "test -d app_flutter" || fail "Open both LifeHub apps once, then close them before retrying."
  if pidof "$app" >/dev/null 2>&1; then
    fail "Save your work, then force-stop both apps in Android Settings."
  fi
done
# Only migrate the legacy organizer and explicitly saved voice notes.
files=$(run-as "$old" ls -1 app_flutter)
count=0
for name in $files; do
  case "$name" in
    organizer-v1.json) ;;
    note-*.m4a)
      digits=${name#note-}
      digits=${digits%.m4a}
      case "$digits" in ''|*[!0-9]*) continue ;; esac ;;
    *) continue ;;
  esac
  path=app_flutter/$name
  run-as "$old" sh -c "test -f $path" || continue
  if run-as "$new" sh -c "test -e $path"; then
    echo "Skipping an existing destination file."
    continue
  fi
  tmp=app_flutter/.transfer-$name.part
  run-as "$old" cat "$path" | run-as "$new" dd of="$tmp" bs=65536 2>/dev/null
  expected=$(run-as "$old" sha256sum "$path")
  actual=$(run-as "$new" sha256sum "$tmp")
  [ "${expected%% *}" = "${actual%% *}" ] || fail "Verification failed. The original data is safe."
  run-as "$new" mv -n "$tmp" "$path"
  count=$((count+1))
done
echo "Verified and copied $count files. Open LifeHub 0.4 and check your lists."
