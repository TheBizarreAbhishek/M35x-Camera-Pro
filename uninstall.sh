#!/system/bin/sh
NS="/system/bin/nsenter -t 1 -m --"; [ -x /system/bin/nsenter ] || NS=""
Z=$(ps -A | grep -E ' zygote64$' | head -1 | awk '{print $2}')
sh /dev/bizarrecam/cam_dvfs.sh --restore 2>/dev/null
pkill -f 'samsung.hardware.media.c2' 2>/dev/null
pkill -f 'android.hardware.media.omx' 2>/dev/null
pkill -f '[m]ediaserver' 2>/dev/null
pkill -f '[v]endor.samsung.hardware.camera.provider' 2>/dev/null
pkill -f '[c]ameraserver' 2>/dev/null
am force-stop com.sec.android.app.camera 2>/dev/null
am force-stop com.google.android.youtube 2>/dev/null
for t in /vendor/lib64/libExynosC2H264Enc.so /vendor/lib64/libExynosC2HevcEnc.so /vendor/lib64/libExynosC2H264Dec.so /vendor/lib64/libExynosC2HevcDec.so /vendor/lib64/libExynosC2Vp9Dec.so /vendor/lib64/libexynosv4l2.so /vendor/lib64/libExynosC2ComponentStore.so /vendor/lib64/hw/camera.s5e8835.so /vendor/lib64/libsamsungcamerahwl_impl.so /vendor/etc/media_codecs_c2.xml /vendor/etc/media_codecs_performance_c2.xml /system/cameradata/camera-feature.xml /system/cameradata/logCubefiles /system/etc/floating_feature.xml /system/lib64/libauto-reframing-arm64-v8a.so; do
  $NS umount "$t" 2>/dev/null || $NS umount -l "$t" 2>/dev/null
  [ -n "$Z" ] && { /system/bin/nsenter -t "$Z" -m -- umount "$t" 2>/dev/null || /system/bin/nsenter -t "$Z" -m -- umount -l "$t" 2>/dev/null; }
done
$NS umount /dev/bizarrecam 2>/dev/null || $NS umount -l /dev/bizarrecam 2>/dev/null
rm -rf /dev/bizarrecam
