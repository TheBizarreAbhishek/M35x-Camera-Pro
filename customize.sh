#!/system/bin/sh
SKIPUNZIP=1
# Standalone Camera Pro & Universal 4K60 Media installer
[ -f /vendor/lib64/hw/camera.s5e8835.so ] || abort "! Only for Samsung Exynos 1380 (s5e8835)"

MODEL=$(getprop ro.product.model)
DEV=$(getprop ro.product.device)
ONEUI=$(getprop ro.build.version.oneui)
KVER=$(uname -r)

DVFS_MODE_HEAD="STANDALONE MODE (USERSPACE DVFS)"
DVFS_MODE_DESC="Stock kernel detected -> auto Camera DVFS helper"
for _d in /proc/device-tree/exynos_is*/is_dvfs/table0/rear_single_video_uhd60_m2m; do
  [ -f "$_d" ] && {
    DVFS_MODE_HEAD="KERNEL MODE (NATIVE 4K60 is_dvfs)"
    DVFS_MODE_DESC="Custom kernel is_dvfs detected -> 0 daemon overhead"
    break
  }
done

ui_print " "
ui_print "******************************************"
ui_print "  M35x Camera Pro + Universal 4K60 Media  "
ui_print "  MODE : $DVFS_MODE_HEAD"
ui_print "  INFO : $DVFS_MODE_DESC"
ui_print "******************************************"
ui_print "  Device : ${MODEL:-Unknown} (${DEV:-s5e8835})"
ui_print "  One UI : ${ONEUI:-unknown}"
ui_print "  Kernel : $KVER"
case "$ONEUI" in
  9*) ;;
  *) ui_print "  [WARN] Built for One UI 9 (detected: ${ONEUI:-unknown})" ;;
esac

ui_print " "
ui_print "- Extracting module files..."
unzip -oq "$ZIPFILE" -x 'META-INF/*' -d "$MODPATH" || abort "! Failed to extract module files"

ui_print "- Setting file permissions..."
set_perm_recursive "$MODPATH" 0 0 0755 0644 2>/dev/null || chmod -R 644 "$MODPATH"
chmod 755 "$MODPATH/apply.sh" "$MODPATH/cam_dvfs.sh" "$MODPATH/post-fs-data.sh" "$MODPATH/service.sh" "$MODPATH/action.sh" "$MODPATH/uninstall.sh"
chmod 644 "$MODPATH/cam/"*

if [ -f /system/lib64/libauto-reframing-arm64-v8a.so ]; then
  ui_print "- ROM check: stock libauto-reframing present (will bind-update)"
else
  ui_print "- ROM check: stock ROM lacks libauto-reframing (using bundled overlay)"
fi

ui_print " "
ui_print "- Mounting 80M tmpfs (/dev/bizarrecam) & applying patches..."
OUT=$(sh "$MODPATH/apply.sh" --live 2>&1)
echo "$OUT" | while IFS= read -r l; do
  case "$l" in
    LIBS_OK)            ui_print "  [OK] C2 codecs & V4L2 libs (H.264/HEVC/VP9 4K60 decode + enc)" ;;
    LIBS_FAIL)          ui_print "  [FAIL] C2 codec / V4L2 library bind-mount failed" ;;
    CODECS_OK)          ui_print "  [OK] MediaCodec XML limits (H.264/HEVC/VP9 4K60 unlocked)" ;;
    CODECS_FAIL)        ui_print "  [FAIL] MediaCodec XML bind-mount failed" ;;
    HAL_OK)             ui_print "  [OK] Camera HAL patched (4K60 VideoConfig + SW-VDIS)" ;;
    HAL_FAIL)           ui_print "  [FAIL] Camera HAL bind-mount failed" ;;
    HWL_OK)             ui_print "  [OK] Camera HWL library mounted" ;;
    HWL_FAIL)           ui_print "  [FAIL] Camera HWL bind-mount failed" ;;
    XML_OK)             ui_print "  [OK] camera-feature.xml (1080p120 Pro Video + 4K60 VDIS)" ;;
    XML_FAIL)           ui_print "  [FAIL] camera-feature.xml bind-mount failed" ;;
    REFRAME_OK)         ui_print "  [OK] libauto-reframing bound live" ;;
    REFRAME_OVERLAY)    ui_print "  [..] libauto-reframing queued via overlay (optional; needs KSU metamodule)" ;;
    REFRAME_FAIL)       ui_print "  [WARN] libauto-reframing bind failed" ;;
    CUBE_OK)            ui_print "  [OK] LOG Video 3D LUT cube (logCubefiles) mounted" ;;
    CUBE_FAIL)          ui_print "  [WARN] LOG Video 3D LUT mount failed" ;;
    FF_OK)              ui_print "  [OK] floating_feature camera flags patched cleanly" ;;
    FF_FAIL)            ui_print "  [FAIL] floating_feature bind-mount failed" ;;
    PROP_OK)            ui_print "  [OK] Property: vendor.hal.camera.debug.uhd60.enable=true" ;;
    SUSFS_REMOUNT_OK)   ui_print "  [OK] Refreshed SUSFS-tagged boot mounts to normal mnt_id" ;;
    RESTART_OK)         ui_print "  [OK] Restarted media.c2, mediaserver, camera.provider, Camera, YouTube" ;;
    DVFS_KERNEL_NATIVE) ui_print "  [OK] Mode: Kernel Mode (native kernel is_dvfs active, 0 daemon)" ;;
    DVFS_DAEMON_OK)     ui_print "  [OK] Mode: Standalone Mode (dynamic Camera DVFS daemon started)" ;;
    CAMERA_MOD_DONE)    ui_print "  [OK] All live steps finished cleanly" ;;
    *"(already bound)"*) ui_print "  [..] Already bound: ${l#*') '}" ;;
    *)                  [ -n "$l" ] && ui_print "  $l" ;;
  esac
done

ui_print " "
ui_print "=========================================="
ui_print "  Installed M35x Camera Pro v1.0!"
ui_print "  Reboot to activate full boot hooks & overlay."
ui_print "=========================================="
