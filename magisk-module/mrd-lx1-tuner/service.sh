#!/system/bin/sh
# Persistent boot-time tuning for Huawei Y6 2019 (MRD-LX1 / MT6761 / 2 GB RAM / eMMC)
# Keeps stock 1 GB LZ4 zRAM (page-cluster=0) and stock schedplus CPU governor untouched.

# Wait for boot completion
while [ "$(getprop sys.boot_completed)" != "1" ]; do
  sleep 2
done
sleep 5

# 1. Switch eMMC I/O scheduler from cfq -> noop, disable iostats, set 128 KB read-ahead
if [ -d /sys/block/mmcblk0/queue ]; then
  if grep -q "noop" /sys/block/mmcblk0/queue/scheduler 2>/dev/null; then
    echo noop > /sys/block/mmcblk0/queue/scheduler
  fi
  echo 0 > /sys/block/mmcblk0/queue/iostats 2>/dev/null
  echo 128 > /sys/block/mmcblk0/queue/read_ahead_kb 2>/dev/null
fi

# 2. Gentle VM tuning for 2 GB RAM + 1 GB LZ4 zRAM (stock swappiness=150, dirty_ratio=20)
echo 100 > /proc/sys/vm/swappiness 2>/dev/null
echo 100 > /proc/sys/vm/vfs_cache_pressure 2>/dev/null
echo 15 > /proc/sys/vm/dirty_ratio 2>/dev/null
echo 5 > /proc/sys/vm/dirty_background_ratio 2>/dev/null

# 3. Trim eMMC flash blocks on /data and /cache
fstrim /data 2>/dev/null
fstrim /cache 2>/dev/null
