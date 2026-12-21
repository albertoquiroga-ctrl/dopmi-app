#!/usr/bin/env bash
set -euo pipefail

adb reverse tcp:54321 tcp:54321
adb install apps/mobile/build/app/outputs/flutter-apk/app-debug.apk
adb logcat -c
adb shell am start -W -n com.mycompany.dopmi/.MainActivity

for attempt in $(seq 1 45); do
  verdict="$(adb logcat -d -s flutter | sed -n 's/^.* DOPMI_QA_ALTA /DOPMI_QA_ALTA /p' | tail -n 1)"
  case "$verdict" in
    'DOPMI_QA_ALTA PASS on=1 off=0 early=0 replay=0')
      printf '%s\n' "$verdict" | tee -a "$GITHUB_STEP_SUMMARY"
      exit 0
      ;;
    'DOPMI_QA_ALTA FAIL '*)
      printf '%s\n' "$verdict"
      exit 1
      ;;
  esac
  sleep 2
done

echo 'QA timed out without the installed app verdict'
exit 1
