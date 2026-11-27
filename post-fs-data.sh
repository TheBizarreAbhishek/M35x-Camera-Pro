#!/system/bin/sh
# Runs early during post-fs-data BEFORE camera.provider, media.c2, cameraserver, and zygote start.
# Fixes permanent root where delayed service.sh mounts missed early HAL initialization.
MODDIR=${0%/*}
sh "$MODDIR/apply.sh" --early
