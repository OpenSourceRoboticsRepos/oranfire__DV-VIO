---
venue: RAL
year: 2024
repo: oranfire__DV-VIO
url: https://github.com/oranfire/DV-VIO
commit: b88a34c
paper: "Robust Neural Visual Inertial Odometry With Deep Velocity Constraint"
languages: C++ (VINS-Mono based estimator, libtorch)
ros: ROS 1 Noetic
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, docker/patch_sources.sh, docker/run_demo.sh, docker/bag_to_tum.py
base_image: nvidia/cuda:11.8.0-devel-ubuntu20.04
gpu_required: "yes (upstream DIOManager exits when CUDA is unavailable; libtorch 1.13.1+cu117 on an RTX 3080 Laptop)"
data: "downloaded TUM-VI calibrated 512x512 bags room1 and room2 (3.0 GB each); bundled TorchScript model src/trace.pt"
demo: "runs the estimator on a TUM-VI bag with and without the deep velocity network, on original, simulated low-light and blacked-out images, and evaluates ATE/RPE with evo against the mocap ground truth"
run_command: "docker build -t osrr/oranfire__dv-vio:demo . && docker run --rm --gpus all -v <data>:/data:ro -e BAG=/data/dataset-room1_512_16.bag -e MODES=\"normal:dio normal:nodio lowlight:dio lowlight:nodio dark:dio dark:nodio\" osrr/oranfire__dv-vio:demo"
result: partial
result_detail: "no paper numbers to compare (paywalled, no tables in repo) and low-light gain not seen on room1/2: TUM-VI ATE RMSE with/without the deep velocity constraint: room1 normal 0.056/0.066 m, room2 0.165/0.187 m; total vision loss (black images) room1 0.61/41.2 m, room2 0.44/393 m; simulated low light room1 0.20/0.16 m, room2 0.21/0.18 m (network slightly worse); paper's tables not accessible, so no numeric comparison"
fixes: "Torch_DIR pointed at /opt/libtorch; libtorch 1.13.1 chosen for the upstream -std=c++14; system cuDNN 8.9 installed because libtorch's CMake config requires it; OpenCV 4 legacy C headers prepended to 4 files; pose_graph/ar_demo/benchmark_publisher not built"
image_size: 16.8 GB
build_minutes: 10
work_minutes: 80
date: "2026-12-12"
---

## Summary

DV-VIO adds a learned inertial velocity constraint to VINS-Mono: a network (bundled as TorchScript `src/trace.pt`)
regresses body velocity and covariance from 560 gravity-aligned IMU samples (8 yaw-rotated test-time augmentations),
and these predictions enter the sliding-window optimisation as velocity factors. It builds in Docker (ROS Noetic,
libtorch 1.13.1+cu117 on the GPU) and runs headless on public TUM-VI bags. With the network the trajectory stays
bounded when all images go black after initialisation (ATE 0.4-0.6 m against 41-393 m without it), and normal-image
accuracy improves by 12-15 %. On the simulated low-light images, the network did slightly worse than plain VINS-Mono
on the two room sequences. The paper (RA-L, paywalled, no arXiv version found) was not available, so its table values
could not be compared.

The earlier run (2026-12-07) logged this repo as `skipped_nn` because it needed neural-network inference. This run
used the training-capable GPU machine (RTX 3080 Laptop, 16 GB).

## Repository

HEAD b88a34c (2024-11-04). Catkin workspace `src/` with vins_estimator (`dio_manager.{h,cpp}`: libtorch loading and
inference thread; `USE_DIO_FACTOR` compiled in), feature_tracker (config `type`: 1 = black images, 2 = simulated low
light per the supplementary material, both applied after initialisation), camera_model, pose_graph, ar_demo,
benchmark_publisher, configs per dataset. The config with the network is `config/tum/tum_config_odometry.yaml`
(the model path says it was trained on VCU-RVI + TUM-VI, so the TUM-VI room sequences may be in its training set).
There is no README and no training code.

## Steps

1. Read the CMake files, `dio_manager.cpp`, the configs and the supplementary PDF. The network is disabled by setting
   `dio_model_path: ""` (prints "DIO model does not exist, shut down DIO function"), which gives the plain VINS-Mono
   baseline in the same binary. `DIOManager` calls `exit(1)` if CUDA is unavailable, so there is no CPU path without
   patching.
2. Dockerfile on `nvidia/cuda:11.8.0-devel-ubuntu20.04` + ROS Noetic + Ceres 1.14 + OpenCV 4.2. I chose libtorch
   1.13.1+cu117 (cxx11 ABI) because the upstream CMake forces `-std=c++14`, which libtorch 2.x headers reject.
   `trace.pt` uses format version 10, which 1.13 loads.
   `docker/patch_sources.sh` patches the in-image copy only: `Torch_DIR` (was `/home/oran/...`), and OpenCV 4 compat
   headers (`types_c.h`, `imgproc_c.h`, `calib3d_c.h`, legacy constants) prepended to feature_tracker_node.cpp and
   three camera_model files. pose_graph, ar_demo and benchmark_publisher are blacklisted because the odometry launch
   file does not use them.
3. First build failed in `find_package(Torch)`: "Your installed Caffe2 version uses cuDNN but I cannot find the cuDNN
   libraries". Fixed by installing `libcudnn8-dev 8.9.*+cuda11.8` from the CUDA apt repo (static archives deleted).
4. First run: `set -u` in the demo script broke `/opt/ros/noetic/setup.bash` (ROS_DISTRO unbound). Removed `-u`.
5. `docker/run_demo.sh` writes one config per mode (output_path, dio_model_path, type), launches
   `tum_odometry_no_rviz.launch`, plays the bag at 1x, extracts the mocap ground truth (`/vrpn_client/raw_transform`)
   with `docker/bag_to_tum.py`, and runs `evo_ape -a` (SE(3) alignment) and `evo_rpe -a --delta 1 --delta_unit m`.
   It also counts the optimisation windows that contained DIO factors (log line "dio measurement count").
6. Ran room1 with 4 modes, room1 again with dark and low-light, then room2 with all 6 modes. Each mode takes about
   3 min (bag length 141-146 s). The low-light noise uses a fixed seed: the repeated room1 low-light runs gave 0.2034/0.2005 m
   with the network and 0.162312/0.162312 m without it.

## Result

TUM-VI, ATE RMSE (m) after SE(3) alignment, RPE over 1 m segments in parentheses:

| sequence | images | with deep velocity (DV-VIO) | without (VINS-Mono) |
|---|---|---|---|
| room1 | original | 0.056 (0.019) | 0.066 (0.018) |
| room1 | low light (type 2) | 0.203 / 0.200 (0.034) | 0.162 (0.025) |
| room1 | black after init (type 1) | **0.613** (0.088) | 41.25 (0.71) |
| room2 | original | 0.165 (0.021) | 0.187 (0.020) |
| room2 | low light (type 2) | 0.207 (0.039) | 0.177 (0.031) |
| room2 | black after init (type 1) | **0.438** (0.067) | 393.1 (0.91) |

```
[demo]   dark/dio: poses=1428 windows_with_dio_factors=2700 ATE_rmse=0.437585m RPE1m_rmse=0.067016m
[demo]   dark/nodio: poses=1428 windows_with_dio_factors=0 ATE_rmse=393.120362m RPE1m_rmse=0.905316m
[demo] RESULT: PASS
```

The paper's claim is that the deep velocity constraint keeps VIO from diverging when vision degrades. With total
vision loss, plain VINS-Mono diverges by hundreds of metres while DV-VIO stays below 0.65 m, and accuracy on the
original images improves slightly. On the simulated low-light images of the room sequences, plain VINS-Mono still
tracked well, and the network made ATE 15-25 % worse. The paper ran its low-light experiment on outdoors3
(17.8 GB, not downloaded). I found no accessible copy of the paper's tables, so I could not compare numbers.

## How to reproduce

```
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/oranfire__DV-VIO.git
cd oranfire__DV-VIO
docker build -t osrr/oranfire__dv-vio:demo .
mkdir -p <data> && curl -L -o <data>/dataset-room1_512_16.bag \
  https://cdn2.vision.in.tum.de/tumvi/calibrated/512_16/dataset-room1_512_16.bag
docker run --rm --gpus all -v <data>:/data:ro -e BAG=/data/dataset-room1_512_16.bag \
  -e MODES="normal:dio normal:nodio lowlight:dio lowlight:nodio dark:dio dark:nodio" \
  osrr/oranfire__dv-vio:demo
```

Add `-v <out>:/out -e OUT_DIR=/out` (a writable directory, uid 1000) to keep the trajectories and logs.

## Limitations / notes

- No numeric comparison with the paper: the RA-L paper is paywalled and has no arXiv version. The supplementary
  material in the repository only has the low-light statistics and the network's own ATE/RTE on RNIN/IDOL.
- Only TUM-VI room1/room2 were run. The model was apparently trained on VCU-RVI + TUM-VI data, so these sequences
  may not be held out. EuRoC has no DIO config upstream.
- Requires an NVIDIA GPU. The image is large (16.8 GB: CUDA devel + cuDNN + libtorch).
- The estimator prints "terminate called without an active exception" when it is stopped (the DIO thread is not
  joined). This happens after all output has been written, so it does not affect the results.
- Loop closure (pose_graph) was not run. The results are the VIO-only `vins_result_no_loop.csv`.

Result set to `partial` at review: the vision-loss robustness claim is shown (0.61/0.44 m vs 41/393 m for plain VINS-Mono), but no numeric comparison with the paper was possible, the simulated low-light runs were slightly worse with the network, and the TUM-VI sequences may have been in the model's training data.
