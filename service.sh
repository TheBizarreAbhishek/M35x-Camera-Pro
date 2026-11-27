#!/system/bin/sh
MODDIR=${0%/*}
# Wait for boot + user unlock (/data/media/0/Android open triggers SUSFS fsnotify cleanup),
# then promote any SUSFS-tagged (mnt_id >= 2000000000) mounts to normal mnt_id without
# interrupting an active Camera session.
(
  t=0
  while [ "$(getprop sys.boot_completed)" != "1" ]; do
    sleep 2; t=$((t + 2))
    [ "$t" -ge 120 ] && exit 0
  done

  t=0
  while [ "$t" -lt 120 ]; do
    [ -d /data/media/0/Android ] && [ "$(getprop sys.user.0.ce_available)" = "true" ] && break
    sleep 2; t=$((t + 2))
  done

  missing_mnt=0
  susfs_mnt=0
  if ! grep -q " /vendor/lib64/hw/camera.s5e8835.so " /proc/1/mountinfo 2>/dev/null && ! grep -q " /vendor/lib64/hw/camera.s5e8835.so " /proc/self/mountinfo; then
    missing_mnt=1
  else
    while read -r mid _ _ _ mp _; do
      case "$mp" in
        /dev/bizarrecam|/system/cameradata/camera-feature.xml|/system/etc/floating_feature.xml|/vendor/lib64/hw/camera.s5e8835.so)
          [ "$mid" -ge 2000000000 ] 2>/dev/null && { susfs_mnt=1; break; }
          ;;
      esac
    done < /proc/1/mountinfo 2>/dev/null
  fi

  if [ "$missing_mnt" = "1" ]; then
    sh "$MODDIR/apply.sh" --live
  elif [ "$susfs_mnt" = "1" ]; then
    probe_ok=0
    t=0
    while [ "$t" -lt 120 ]; do
      # Touch /data/media/0/Android with readdir (not -d stat) so SUSFS fsnotify wakes up
      ls /data/media/0/Android >/dev/null 2>&1
      mkdir -p /dev/.bcam_probe 2>/dev/null
      if nsenter -t 1 -m -- mount -t tmpfs tmpfs /dev/.bcam_probe 2>/dev/null; then
        _mid=$(nsenter -t 1 -m -- sh -c 'while read -r mid _ _ _ mp _; do [ "$mp" = "/dev/.bcam_probe" ] && echo "$mid" && break; done < /proc/self/mountinfo')
        nsenter -t 1 -m -- umount -l /dev/.bcam_probe 2>/dev/null
        rmdir /dev/.bcam_probe 2>/dev/null
        if [ -n "$_mid" ] && [ "$_mid" -lt 2000000000 ] 2>/dev/null; then
          probe_ok=1
          break
        fi
      fi
      sleep 2; t=$((t + 2))
    done

    if [ "$probe_ok" = "1" ]; then
      # Never interrupt an active Camera open/session ("Warning: Camera failed")
      w=0
      while [ "$(getprop service.camera.running)" = "1" ] && [ "$w" -lt 60 ]; do
        sleep 2; w=$((w + 2))
      done
      sh "$MODDIR/apply.sh" --live
    fi
  elif [ -f "$MODDIR/cam_dvfs.sh" ]; then
    for _d in /proc/device-tree/exynos_is*/is_dvfs/table0/rear_single_video_uhd60_m2m; do
      [ -f "$_d" ] && exit 0
    done
    cp "$MODDIR/cam_dvfs.sh" /dev/bizarrecam/cam_dvfs.sh 2>/dev/null
    chmod 755 /dev/bizarrecam/cam_dvfs.sh 2>/dev/null
    sh /dev/bizarrecam/cam_dvfs.sh </dev/null >/dev/null 2>&1 &
  fi
) </dev/null >/dev/null 2>&1 &
