# M35x Camera Pro (4K60 + VDIS)

Systemless Magisk / KernelSU module for Samsung Galaxy M35 5G (`m35x` / `s5e8835`, Android 15 / One UI 7) enabling **4K 60fps video recording**, **VDIS stabilization**, **Auto-Reframing**, **Camera Pro features**, and **4K60 hardware media playback** (`H.264`, `HEVC`, `VP9`) without crashes.

**Author:** Abhishek Babu ([@TheBizarreAbhishek](https://github.com/TheBizarreAbhishek))

## Features

- **4K 60fps Video Recording & VDIS:** Unlocks UHD60 (`vendor.hal.camera.debug.uhd60.enable=true`) alongside updated `camera.s5e8835.so`, `libsamsungcamerahwl_impl.so`, `libexynosv4l2.so`, `camera-feature.xml`, `floating_feature.xml`, and `3DLUT.cube`.
- **Auto-Reframing Support:** Includes `system/lib64/libauto-reframing-arm64-v8a.so` overlay when the stock ROM lacks it.
- **Universal 4K60 Media Codecs (`C2 Exynos`):**
  - Patched `libExynosC2H264Dec.so`, `libExynosC2HevcDec.so`, and `libExynosC2Vp9Dec.so` (`MFC_Get_RealTimePriority`) + updated `libExynosC2ComponentStore.so`, `libExynosC2H264Enc.so`, and `libExynosC2HevcEnc.so`.
  - Updated `media_codecs_c2.xml` and `media_codecs_performance_c2.xml` (`blocks-per-second` and `measured-frame-rate-3840x2160` ranges for smooth 4K60 HDR / YouTube playback).
- **Hybrid Kernel / Standalone DVFS Mode:**
  - Automatically detects whether the running kernel natively provides `rear_single_video_uhd60_m2m` in `/proc/device-tree/exynos_is*/is_dvfs/table0` (such as [BizarreKernel for s5e8835](https://github.com/TheBizarreAbhishek/android_kernel_samsung_s5e8835)).
  - **Kernel Native Mode:** Skips background userspace helper (`0%` overhead) and relies on native kernel `is_dvfs` / QoS / `0-7` CPU masks.
  - **Standalone Mode:** Starts `cam_dvfs.sh` to dynamically apply camera/MFC boost on stock kernels while camera is active (`service.camera.running`), restoring clocks on exit.

## Module Structure

- `apply.sh` — Sets up `/dev/bizarrecam` `tmpfs`, bind-mounts patched libs/XMLs cleanly, applies props, detects kernel vs standalone DVFS mode, and refreshes media/camera services.
- `customize.sh` — Installer script with step-by-step live status logs and permission setup.
- `post-fs-data.sh` — Early boot mount initialization (`apply.sh --early`).
- `service.sh` — Post-boot verification and standalone DVFS fallback daemon launch if needed.
- `action.sh` — Manual re-apply trigger from KernelSU / Magisk manager (`apply.sh --live`).
- `cam_dvfs.sh` — Zero-idle-overhead standalone DVFS helper for stock kernels.
- `uninstall.sh` — Restores DVFS state, unmounts overlays, and restarts media services cleanly.

## Installation

1. Download or build the module ZIP (`M35x-Camera-Pro-v1.0.zip`).
2. Flash in **KernelSU** / **KernelSU Next** / **Magisk** / **APatch**.
   - **No metamodule required** for 4K60 Video, VDIS, Pro Camera, or 4K60 HDR YouTube playback (a KernelSU metamodule like `meta-overlayfs` is only optional if you want the extra `system/lib64/libauto-reframing-arm64-v8a.so` overlay).
   - **Keep "Unmount modules by default" ON** — `service.sh` and `apply.sh` automatically promote pre-decrypt SUSFS mounts (`mnt_id >= 2000000000`) to normal mount IDs after unlock so Camera and YouTube see all module files without turning off KSU unmount.
3. Reboot once so boot hooks settle cleanly.
