#!/system/bin/sh
MODDIR=${0%/*}
# Ensure late-boot prop + verify mounts (no forced sleep/restart if post-fs-data succeeded).
(
  t=0
  while [ "$(getprop sys.boot_completed)" != "1" ]; do
    sleep 2; t=$((t + 2))
    [ "$t" -ge 120 ] && exit 0
  done
  if ! grep -q " /vendor/lib64/hw/camera.s5e8835.so " /proc/self/mountinfo; then
    sh "$MODDIR/apply.sh" --live
  elif [ -f "$MODDIR/cam_dvfs.sh" ]; then
    for _d in /proc/device-tree/exynos_is*/is_dvfs/table0/rear_single_video_uhd60_m2m; do
      [ -f "$_d" ] && exit 0
    done
    cp "$MODDIR/cam_dvfs.sh" /dev/bizarrecam/cam_dvfs.sh 2>/dev/null
    chmod 755 /dev/bizarrecam/cam_dvfs.sh 2>/dev/null
    sh /dev/bizarrecam/cam_dvfs.sh </dev/null >/dev/null 2>&1 &
  fi
) </dev/null >/dev/null 2>&1 &
