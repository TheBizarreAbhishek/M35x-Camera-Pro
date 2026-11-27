#!/system/bin/sh
MODDIR=${0%/*}
# Wait for boot + /data/media/0 decryption, then promote any SUSFS-tagged (mnt_id >= 2000000000)
# pre-decrypt mounts to normal mnt_id so Camera & YouTube see all overlays with kernel_umount=1.
(
  t=0
  while [ "$(getprop sys.boot_completed)" != "1" ]; do
    sleep 2; t=$((t + 2))
    [ "$t" -ge 120 ] && exit 0
  done

  t=0
  while [ ! -d /data/media/0/Android ] && [ "$t" -lt 90 ]; do
    sleep 2; t=$((t + 2))
  done
  ls -d /data/media/0/Android >/dev/null 2>&1

  need_live=0
  if ! grep -q " /vendor/lib64/hw/camera.s5e8835.so " /proc/1/mountinfo 2>/dev/null && ! grep -q " /vendor/lib64/hw/camera.s5e8835.so " /proc/self/mountinfo; then
    need_live=1
  else
    while read -r mid _ _ _ mp _; do
      case "$mp" in
        /dev/bizarrecam|/system/cameradata/camera-feature.xml|/system/etc/floating_feature.xml)
          [ "$mid" -ge 2000000000 ] 2>/dev/null && { need_live=1; break; }
          ;;
      esac
    done < /proc/1/mountinfo 2>/dev/null
  fi

  if [ "$need_live" = "1" ]; then
    # Wait up to 15s for SUSFS fsnotify delayed_work (5s after /data/media/0/Android touch)
    # so new mounts get normal mnt_id (< 2000000000).
    t=0
    while [ "$t" -lt 16 ]; do
      mkdir -p /dev/.bcam_probe 2>/dev/null
      if nsenter -t 1 -m -- mount -t tmpfs tmpfs /dev/.bcam_probe 2>/dev/null; then
        _mid=$(nsenter -t 1 -m -- sh -c 'while read -r mid _ _ _ mp _; do [ "$mp" = "/dev/.bcam_probe" ] && echo "$mid" && break; done < /proc/self/mountinfo')
        nsenter -t 1 -m -- umount -l /dev/.bcam_probe 2>/dev/null
        rmdir /dev/.bcam_probe 2>/dev/null
        [ -n "$_mid" ] && [ "$_mid" -lt 2000000000 ] 2>/dev/null && break
      fi
      sleep 2; t=$((t + 2))
    done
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
