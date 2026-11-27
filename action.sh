#!/system/bin/sh
MODDIR=${0%/*}
sh "$MODDIR/apply.sh" --live
echo "Re-applied M35x Camera Pro mounts and restarted camera services."
