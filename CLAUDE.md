# CLAUDE.md

## What this is

DV-VIO: code of "Robust Neural Visual Inertial Odometry With Deep Velocity Constraint" (Gu, Zhou, Meng, RA-L 2024).
A VINS-Mono based monocular VIO (ROS 1, catkin) in which a learned inertial network predicts the body velocity
and its covariance from a 560-sample window of gravity-aligned IMU data; these predictions are added as velocity
factors (`DIOVelFactor`) to the sliding-window optimisation, so the estimator keeps working when vision degrades.
The network is bundled as a TorchScript model, `src/trace.pt`, and run through libtorch (CUDA required).
There is no README; `supplementary_material.pdf` describes the low-light image simulation.

## Layout

- `src/vins_estimator`: estimator; `src/dio_manager.{h,cpp}` loads `trace.pt`, buffers 100 Hz IMU data,
  runs inference in a thread (8 yaw-rotated test-time augmentations, `USE_TTA`), and builds the factor inputs.
  `parameters.h` compiles `USE_DIO_FACTOR` in; the network is disabled at run time with `dio_model_path: ""`.
- `src/feature_tracker`: KLT tracker; config key `type` corrupts images after initialisation
  (1: black images, 2: simulated low light, gamma 5 + Gaussian-Poisson noise, the paper's Sec. V-C).
- `src/camera_model`, `src/pose_graph`, `src/ar_demo`, `src/benchmark_publisher`: as in VINS-Mono.
- `src/config/<dataset>/*.yaml`: per-dataset configs; `tum/tum_config_odometry.yaml` is the DIO config
  (TUM-VI 512x512, topics `/cam0/image_raw`, `/imu0`). Output: `<output_path>/vins_result_no_loop.csv`
  (TUM format: t x y z qx qy qz qw).

## Build and run (Docker)

- `Dockerfile` (root): CUDA 11.8 devel Ubuntu 20.04 + ROS Noetic + libtorch 1.13.1+cu117 (C++14 headers,
  as the upstream CMake uses `-std=c++14`). `docker/patch_sources.sh` patches the in-image copy of `src/`
  (Torch_DIR, OpenCV 4 compat headers). pose_graph, ar_demo and benchmark_publisher are not built.
- `docker/run_demo.sh` (default CMD): with `BAG=<TUM-VI bag>` runs normal/low-light x with/without the network,
  extracts ground truth with `docker/bag_to_tum.py` and evaluates ATE/RPE with evo; prints `[demo] RESULT: PASS|FAIL`.

```
docker build -t osrr/oranfire__dv-vio:demo .
docker run --rm --gpus all -v <data>:/data:ro -e BAG=/data/dataset-room1_512_16.bag osrr/oranfire__dv-vio:demo
```

The GPU is mandatory with the network enabled (`DIOManager` exits if `torch::cuda::is_available()` is false).
