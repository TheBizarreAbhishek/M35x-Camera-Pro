#!/system/bin/sh
# Dynamic camera DVFS boost for Samsung M35 5G (Exynos 1380 s5e8835)
# Stock DTS lacks rear_single_video_uhd60 DVFS & gdc@12D00000 has no QoS request,
# leaving devfreq_m2m0 at 266 MHz and devfreq_mfc0 at 333 MHz during 4K60 VDIS.
# Uses resetprop -w (0% idle CPU) to boost ONLY while Samsung Camera is active.

export PATH=/data/adb/ksu/bin:/data/adb/magisk:/system/bin:/system/xbin:$PATH
PIDFILE=/dev/m35cam_dvfs.pid
STOPFLAG=0

find_resetprop() {
  for c in /data/adb/ksu/bin/resetprop /data/adb/magisk/resetprop "$(command -v resetprop 2>/dev/null)"; do
    [ -x "$c" ] && { echo "$c"; return 0; }
  done
  return 1
}

N0=/sys/devices/platform/17000030.devfreq_m2m0/devfreq/17000030.devfreq_m2m0/scaling_devfreq_min
N1=/sys/devices/platform/17000010.devfreq_mif/devfreq/17000010.devfreq_mif/scaling_devfreq_min
N2=/sys/devices/platform/17000020.devfreq_int/devfreq/17000020.devfreq_int/scaling_devfreq_min
N3=/sys/devices/platform/17000070.devfreq_cam/devfreq/17000070.devfreq_cam/scaling_devfreq_min
N4=/sys/devices/platform/17000090.devfreq_isp/devfreq/17000090.devfreq_isp/scaling_devfreq_min
N5=/sys/devices/platform/170000a0.devfreq_mfc0/devfreq/170000a0.devfreq_mfc0/scaling_devfreq_min
N6=/sys/devices/system/cpu/cpufreq/policy0/scaling_min_freq
N7=/sys/devices/system/cpu/cpufreq/policy4/scaling_min_freq

B0=800000; B1=2093000; B2=666000; B3=666000; B4=666000; B5=666000; B6=1536000; B7=1824000
D0=80000;  D1=421000;  D2=50000;  D3=50000;  D4=50000;  D5=80000;  D6=533000;  D7=533000

read_def() {
  v=$(cat "$1" 2>/dev/null)
  case "$v" in ''|*[!0-9]*) echo "$2"; return ;; esac
  # Avoid latching an already-boosted min value as default
  if [ "$v" -ge "$3" ] 2>/dev/null; then
    echo "$2"
  else
    echo "$v"
  fi
}

D0=$(read_def "$N0" "$D0" "$B0")
D1=$(read_def "$N1" "$D1" "$B1")
D2=$(read_def "$N2" "$D2" "$B2")
D3=$(read_def "$N3" "$D3" "$B3")
D4=$(read_def "$N4" "$D4" "$B4")
D5=$(read_def "$N5" "$D5" "$B5")
D6=$(read_def "$N6" "$D6" "$B6")
D7=$(read_def "$N7" "$D7" "$B7")

set_vals() {
  [ -w "$N0" ] && echo "$1" > "$N0" 2>/dev/null
  [ -w "$N1" ] && echo "$2" > "$N1" 2>/dev/null
  [ -w "$N2" ] && echo "$3" > "$N2" 2>/dev/null
  [ -w "$N3" ] && echo "$4" > "$N3" 2>/dev/null
  [ -w "$N4" ] && echo "$5" > "$N4" 2>/dev/null
  [ -w "$N5" ] && echo "$6" > "$N5" 2>/dev/null
  [ -w "$N6" ] && echo "$7" > "$N6" 2>/dev/null
  [ -w "$N7" ] && echo "$8" > "$N7" 2>/dev/null
}

BOOSTED=0
apply_boost() {
  [ "$BOOSTED" = 1 ] && return
  set_vals "$B0" "$B1" "$B2" "$B3" "$B4" "$B5" "$B6" "$B7"
  BOOSTED=1
}
restore_def() {
  [ "$BOOSTED" = 0 ] && [ "$1" != force ] && return
  set_vals "$D0" "$D1" "$D2" "$D3" "$D4" "$D5" "$D6" "$D7"
  BOOSTED=0
}

RP_PID=""

wait_prop() {
  "$@" </dev/null >/dev/null 2>&1 &
  RP_PID=$!
  wait "$RP_PID"
  rc=$?
  RP_PID=""
  return "$rc"
}

if [ "$1" = "--restore" ]; then
  if [ -f "$PIDFILE" ]; then
    op=$(cat "$PIDFILE" 2>/dev/null)
    if [ -n "$op" ]; then
      pkill -P "$op" 2>/dev/null
      kill "$op" 2>/dev/null
    fi
    rm -f "$PIDFILE"
  fi
  pkill -f "[r]esetprop -w service\.camera\.running" 2>/dev/null
  restore_def force
  exit 0
fi

if [ -f "$PIDFILE" ]; then
  op=$(cat "$PIDFILE" 2>/dev/null)
  if [ -n "$op" ] && [ "$op" != "$$" ] && kill -0 "$op" 2>/dev/null; then
    pkill -P "$op" 2>/dev/null
    kill "$op" 2>/dev/null
    w=0
    while kill -0 "$op" 2>/dev/null && [ "$w" -lt 20 ]; do
      sleep 0.05
      w=$((w + 1))
    done
    kill -9 "$op" 2>/dev/null
  fi
fi
pkill -f "[r]esetprop -w service\.camera\.running" 2>/dev/null
echo "$$" > "$PIDFILE"

trap 'STOPFLAG=1; [ -n "$RP_PID" ] && kill "$RP_PID" 2>/dev/null; if [ "$(cat "$PIDFILE" 2>/dev/null)" = "$$" ]; then restore_def force; rm -f "$PIDFILE"; fi; exit 0' INT TERM HUP

RP=$(find_resetprop)
if [ -z "$RP" ]; then
  # Cannot block on property changes cleanly; exit without draining CPU
  rm -f "$PIDFILE"
  exit 1
fi

while [ "$STOPFLAG" = 0 ]; do
  cur=$(getprop service.camera.running 2>/dev/null)
  if [ "$cur" = "1" ]; then
    cli=$(getprop service.camera.client 2>/dev/null)
    if [ -z "$cli" ]; then
      sleep 0.05
      cli=$(getprop service.camera.client 2>/dev/null)
    fi
    case "$cli" in
      com.sec.android.app.camera*) apply_boost ;;
      *) restore_def ;;
    esac
    wait_prop "$RP" -w service.camera.running 1
    rc=$?
  elif [ -z "$cur" ]; then
    restore_def
    wait_prop "$RP" -w service.camera.running
    rc=$?
  else
    restore_def
    wait_prop "$RP" -w service.camera.running "$cur"
    rc=$?
  fi
  [ "$STOPFLAG" = 1 ] && break
  [ "$rc" -ne 0 ] && sleep 1
done
