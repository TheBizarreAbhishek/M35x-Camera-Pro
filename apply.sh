#!/system/bin/sh
# Standalone Camera Pro applier (supports --early in post-fs-data and --live at runtime).
export PATH=/system/bin:/system/xbin:$PATH
MODE="${1:---live}"
P=${0%/*}; case "$P" in /*) ;; *) P=$(pwd);; esac
LOG="$P/apply.log"; : > "$LOG"
say() { echo "$*"; echo "$*" >> "$LOG"; }

STG=/dev/bizarrecam
FF=/system/etc/floating_feature.xml
NS="/system/bin/nsenter -t 1 -m --"; [ -x /system/bin/nsenter ] || NS=""
[ "$(id -u)" = 0 ] || { say "ERR: not root"; exit 1; }

ctxof() { c=$(ls -Z "$1" 2>/dev/null | cut -d' ' -f1); case "$c" in u:object_r:*) echo "$c";; *) echo "$2";; esac; }
ismnt() { $NS grep -q " $1 " /proc/self/mountinfo; }
put() { if [ -f "$2" ]; then cat "$1" > "$2"; else cp "$1" "$2"; fi; }

bind_file() {
  src="$1"; dst="$2"; ctx="$3"
  [ -f "$dst" ] || { say "SKIP missing $dst"; return 0; }
  chcon "$(ctxof "$dst" "$ctx")" "$src" 2>>"$LOG"
  if ismnt "$dst" && [ "$($NS md5sum "$src" | cut -d' ' -f1)" != "$($NS md5sum "$dst" | cut -d' ' -f1)" ]; then
    for _i in 1 2 3 4 5; do $NS umount "$dst" 2>/dev/null; done
  fi
  if ismnt "$dst"; then
    say "  (already bound) $dst"
  else
    $NS mount --bind "$src" "$dst" 2>>"$LOG" || { say "BIND_FAIL $dst"; return 1; }
  fi
}

# Wait: if running --live and existing mounts were flagged with SUSFS DEFAULT_KSU_MNT_ID (>= 2000000000)
# during early pre-decrypt boot, lazily replace them once new mounts get normal IDs (< 2000000000)
# so apps aren't silently bypassed by SUSFS __lookup_mnt() even with kernel_umount=1.
TARGETS="/vendor/lib64/libExynosC2H264Enc.so /vendor/lib64/libExynosC2HevcEnc.so /vendor/lib64/libExynosC2H264Dec.so /vendor/lib64/libExynosC2HevcDec.so /vendor/lib64/libExynosC2Vp9Dec.so /vendor/lib64/libexynosv4l2.so /vendor/lib64/libExynosC2ComponentStore.so /vendor/lib64/hw/camera.s5e8835.so /vendor/lib64/libsamsungcamerahwl_impl.so /vendor/etc/media_codecs_c2.xml /vendor/etc/media_codecs_performance_c2.xml /system/cameradata/camera-feature.xml /system/cameradata/logCubefiles /system/etc/floating_feature.xml /system/lib64/libauto-reframing-arm64-v8a.so"

has_susfs_mnt() {
  $NS sh -c '
    while read -r mid _ _ _ mp _; do
      case "$mp" in
        /dev/bizarrecam|/system/cameradata/camera-feature.xml|/system/etc/floating_feature.xml|/vendor/etc/media_codecs_c2.xml|/vendor/lib64/hw/camera.s5e8835.so)
          [ "$mid" -ge 2000000000 ] 2>/dev/null && exit 0
          ;;
      esac
    done < /proc/self/mountinfo
    exit 1
  '
}

probe_normal_mnt() {
  _pb=/dev/.bcam_probe
  $NS sh -c "mkdir -p $_pb && mount -t tmpfs tmpfs $_pb" 2>/dev/null || return 1
  _ok=1
  _mid=$($NS sh -c "while read -r mid _ _ _ mp _; do [ \"\$mp\" = \"$_pb\" ] && echo \"\$mid\" && break; done < /proc/self/mountinfo")
  [ -n "$_mid" ] && [ "$_mid" -lt 2000000000 ] 2>/dev/null && _ok=0
  $NS umount -l "$_pb" 2>/dev/null
  rmdir "$_pb" 2>/dev/null
  return $_ok
}

if [ "$MODE" = "--live" ] && has_susfs_mnt && probe_normal_mnt; then
  pkill -f 'samsung.hardware.media.c2' 2>/dev/null
  pkill -f 'android.hardware.media.omx' 2>/dev/null
  pkill -f '[m]ediaserver' 2>/dev/null
  pkill -f '[v]endor.samsung.hardware.camera.provider' 2>/dev/null
  pkill -f '[c]ameraserver' 2>/dev/null
  am force-stop com.sec.android.app.camera 2>/dev/null
  am force-stop com.google.android.youtube 2>/dev/null
  sleep 1
  Z=$(ps -A | grep -E ' zygote64$' | head -1 | awk '{print $2}')
  for t in $TARGETS /dev/bizarrecam; do
    $NS umount -l "$t" 2>/dev/null
    [ -n "$Z" ] && /system/bin/nsenter -t "$Z" -m -- umount -l "$t" 2>/dev/null
  done
  say SUSFS_REMOUNT_OK
fi

# Bounded 80M tmpfs so permanent root never triggers bogus 2GB/RAM storage full bugs.
ismnt "$STG" || $NS sh -c "mkdir -p $STG && mount -t tmpfs -o size=80M,mode=755 tmpfs $STG" 2>>"$LOG"
ismnt "$STG" || { say "ERR: tmpfs failed"; exit 1; }

for f in libExynosC2H264Enc.so libExynosC2HevcEnc.so libExynosC2H264Dec.so libExynosC2HevcDec.so libExynosC2Vp9Dec.so libexynosv4l2.so libExynosC2ComponentStore.so camera.s5e8835.so libsamsungcamerahwl_impl.so camera-feature.xml media_codecs_c2.xml media_codecs_performance_c2.xml 3DLUT.cube; do
  [ -f "$P/cam/$f" ] || { say "ERR: missing payload $f"; exit 1; }
  put "$P/cam/$f" "$STG/$f" || { say "ERR: copy $f"; exit 1; }
done
chmod 644 "$STG"/*.so "$STG"/*.xml "$STG/3DLUT.cube"

ok=1
for f in libExynosC2H264Enc.so libExynosC2HevcEnc.so libExynosC2H264Dec.so libExynosC2HevcDec.so libExynosC2Vp9Dec.so libexynosv4l2.so libExynosC2ComponentStore.so; do
  bind_file "$STG/$f" "/vendor/lib64/$f" u:object_r:vendor_file:s0 || ok=0
done
[ "$ok" = 1 ] && say LIBS_OK || say LIBS_FAIL

mc_ok=1
for f in media_codecs_c2.xml media_codecs_performance_c2.xml; do
  bind_file "$STG/$f" "/vendor/etc/$f" u:object_r:vendor_configs_file:s0 || mc_ok=0
done
[ "$mc_ok" = 1 ] && say CODECS_OK || say CODECS_FAIL

bind_file "$STG/camera.s5e8835.so" /vendor/lib64/hw/camera.s5e8835.so u:object_r:vendor_file:s0 && say HAL_OK || say HAL_FAIL
bind_file "$STG/libsamsungcamerahwl_impl.so" /vendor/lib64/libsamsungcamerahwl_impl.so u:object_r:vendor_file:s0 && say HWL_OK || say HWL_FAIL
bind_file "$STG/camera-feature.xml" /system/cameradata/camera-feature.xml u:object_r:system_file:s0 && say XML_OK || say XML_FAIL

# Optional Auto-Framing library (bind if already present, otherwise KSU overlays system/lib64 on reboot)
if [ -f "$P/system/lib64/libauto-reframing-arm64-v8a.so" ]; then
  if [ -f /system/lib64/libauto-reframing-arm64-v8a.so ]; then
    put "$P/system/lib64/libauto-reframing-arm64-v8a.so" "$STG/libauto-reframing-arm64-v8a.so"
    chmod 644 "$STG/libauto-reframing-arm64-v8a.so"
    bind_file "$STG/libauto-reframing-arm64-v8a.so" /system/lib64/libauto-reframing-arm64-v8a.so u:object_r:system_lib_file:s0 && say REFRAME_OK || say REFRAME_FAIL
  else
    say REFRAME_OVERLAY
  fi
fi

# LOG 3D LUT cube folder
C=/system/cameradata/logCubefiles
if [ -d "$C" ]; then
  if ! ismnt "$C"; then
    mkdir -p "$STG/lcf"
    cp -a "$C/." "$STG/lcf/" 2>>"$LOG"
  fi
  mkdir -p "$STG/lcf"
  put "$STG/3DLUT.cube" "$STG/lcf/3DLUT.cube"
  chmod 644 "$STG/lcf/3DLUT.cube"
  chcon -R "$(ls -dZ "$C" 2>/dev/null | cut -d' ' -f1)" "$STG/lcf" 2>>"$LOG"
  ismnt "$C" || $NS mount --bind "$STG/lcf" "$C" 2>>"$LOG"
  ismnt "$C" && say CUBE_OK || say CUBE_FAIL
fi

# Patch ONLY camera floating_feature keys on top of existing/stock file.
if [ -f "$FF" ]; then
  if ! ismnt "$FF"; then
    cp "$FF" "$STG/ff.new"
  elif [ -f "$STG/ff.stock" ]; then
    cp "$STG/ff.stock" "$STG/ff.new"
  else
    cp "$FF" "$STG/ff.new"
  fi
  [ -f "$STG/ff.stock" ] || cp "$STG/ff.new" "$STG/ff.stock"

  for K in CAMERA_CONFIG_LOG_VIDEO CAMERA_SUPPORT_AUTO_EXPOSURE_LIMIT CAMERA_SUPPORT_PICTURE_SOFTENING CAMERA_SUPPORT_VIDEO_SOFTENING CAMERA_SUPPORT_AI_HIGH_RESOLUTION; do
    sed -i "/<SEC_FLOATING_FEATURE_$K>/d" "$STG/ff.new"
  done
  sed -i "s#<SEC_FLOATING_FEATURE_MMFW_SUPPORT_PHOTOHDR>TRUE<#<SEC_FLOATING_FEATURE_MMFW_SUPPORT_PHOTOHDR>FALSE<#" "$STG/ff.new"
  sed -i "s#^</SecFloatingFeatureSet>#    <SEC_FLOATING_FEATURE_CAMERA_CONFIG_LOG_VIDEO>2</SEC_FLOATING_FEATURE_CAMERA_CONFIG_LOG_VIDEO>\n    <SEC_FLOATING_FEATURE_CAMERA_SUPPORT_AUTO_EXPOSURE_LIMIT>TRUE</SEC_FLOATING_FEATURE_CAMERA_SUPPORT_AUTO_EXPOSURE_LIMIT>\n    <SEC_FLOATING_FEATURE_CAMERA_SUPPORT_PICTURE_SOFTENING>TRUE</SEC_FLOATING_FEATURE_CAMERA_SUPPORT_PICTURE_SOFTENING>\n    <SEC_FLOATING_FEATURE_CAMERA_SUPPORT_VIDEO_SOFTENING>TRUE</SEC_FLOATING_FEATURE_CAMERA_SUPPORT_VIDEO_SOFTENING>\n&#" "$STG/ff.new"
  put "$STG/ff.new" "$STG/ff.tmp"
  chmod 644 "$STG/ff.tmp"
  bind_file "$STG/ff.tmp" "$FF" u:object_r:system_file:s0 && say FF_OK || say FF_FAIL
fi

# Ensure uhd60 prop is set before HAL reads it
RP=$(command -v resetprop || echo /data/adb/ksu/bin/resetprop)
if [ -x "$RP" ]; then
  "$RP" vendor.hal.camera.debug.uhd60.enable true 2>/dev/null && say PROP_OK
else
  setprop vendor.hal.camera.debug.uhd60.enable true 2>/dev/null && say PROP_OK
fi

if [ "$MODE" = "--live" ]; then
  pkill -f 'samsung.hardware.media.c2' 2>/dev/null
  pkill -f 'android.hardware.media.omx' 2>/dev/null
  pkill -f '[m]ediaserver' 2>/dev/null
  pkill -f '[v]endor.samsung.hardware.camera.provider' 2>/dev/null
  pkill -f '[c]ameraserver' 2>/dev/null
  am force-stop com.sec.android.app.camera 2>/dev/null
  am force-stop com.google.android.youtube 2>/dev/null
  sleep 2
  say RESTART_OK
fi

kernel_has_uhd60_dvfs() {
  for _d in /proc/device-tree/exynos_is*/is_dvfs/table0/rear_single_video_uhd60_m2m; do
    [ -f "$_d" ] && return 0
  done
  return 1
}

if [ -f "$P/cam_dvfs.sh" ]; then
  cp "$P/cam_dvfs.sh" "$STG/cam_dvfs.sh"
  chmod 755 "$STG/cam_dvfs.sh"
  if kernel_has_uhd60_dvfs; then
    [ -f /dev/m35cam_dvfs.pid ] && sh "$STG/cam_dvfs.sh" --restore 2>/dev/null
    say DVFS_KERNEL_NATIVE
  elif [ "$MODE" = "--live" ]; then
    sh "$STG/cam_dvfs.sh" </dev/null >/dev/null 2>&1 &
    say DVFS_DAEMON_OK
  fi
fi

say CAMERA_MOD_DONE
