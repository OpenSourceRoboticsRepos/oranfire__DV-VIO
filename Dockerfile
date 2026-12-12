# DV-VIO (RA-L 2024, "Robust Neural Visual Inertial Odometry With Deep Velocity Constraint")
# VINS-Mono based estimator + the bundled TorchScript velocity network (src/trace.pt) run on the GPU
# through libtorch 1.13.1+cu117. ROS 1 Noetic, Ubuntu 20.04, CUDA 11.8 devel base.
#
# Build:
#   docker build -t osrr/oranfire__dv-vio:demo .
# Demo (needs an NVIDIA GPU: the upstream DIOManager exits when CUDA is not available):
#   download a TUM-VI calibrated 512x512 bag, e.g.
#   https://cdn2.vision.in.tum.de/tumvi/calibrated/512_16/dataset-room1_512_16.bag  (3 GB)
#   docker run --rm --gpus all -v <data>:/data:ro -e BAG=/data/dataset-room1_512_16.bag \
#       -e ROS_DOMAIN_ID=1 osrr/oranfire__dv-vio:demo
# It runs the estimator on the bag four times ({normal, simulated low-light images} x {with, without the deep
# velocity constraint}), evaluates ATE/RPE with evo against the mocap ground truth in the bag, and prints
# "[demo] RESULT: PASS" when all runs produced a trajectory.
# Options: MODES="normal:dio normal:nodio lowlight:dio lowlight:nodio" (image mode normal|lowlight|dark), RATE (rosbag play rate, default 1),
#          OUT_DIR (results directory, default a fresh temporary directory).
FROM nvidia/cuda:11.8.0-devel-ubuntu20.04

ENV DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8
RUN apt-get update && apt-get install -y --no-install-recommends curl gnupg2 lsb-release ca-certificates unzip \
 && curl -sSL https://raw.githubusercontent.com/ros/rosdistro/master/ros.key -o /usr/share/keyrings/ros-archive-keyring.gpg \
 && echo "deb [signed-by=/usr/share/keyrings/ros-archive-keyring.gpg] http://packages.ros.org/ros/ubuntu focal main" > /etc/apt/sources.list.d/ros1.list \
 && apt-get update && apt-get install -y --no-install-recommends \
      ros-noetic-ros-base ros-noetic-cv-bridge ros-noetic-image-transport ros-noetic-tf ros-noetic-rosbag \
      ros-noetic-nav-msgs ros-noetic-message-filters python3-catkin-tools build-essential cmake \
      libceres-dev libeigen3-dev libopencv-dev libboost-all-dev python3-pip \
 && rm -rf /var/lib/apt/lists/*

# cuDNN headers/libs: libtorch's CMake config refuses to configure without a system cuDNN (it bundles only the
# runtime libraries); the static archives are removed to save space.
RUN apt-get update && apt-get install -y --no-install-recommends libcudnn8-dev="8.9.*+cuda11.8" libcudnn8="8.9.*+cuda11.8" \
 && rm -f /usr/lib/x86_64-linux-gnu/libcudnn*_static*.a && rm -rf /var/lib/apt/lists/*

# libtorch 1.13.1 (C++14 headers, matching the upstream -std=c++14; reads TorchScript format v10 of trace.pt)
RUN curl -sSL -o /tmp/libtorch.zip "https://download.pytorch.org/libtorch/cu117/libtorch-cxx11-abi-shared-with-deps-1.13.1%2Bcu117.zip" \
 && unzip -q /tmp/libtorch.zip -d /opt && rm /tmp/libtorch.zip

RUN pip3 install --no-cache-dir "evo==1.28.0" "numpy<1.25"

WORKDIR /catkin_ws
COPY src /catkin_ws/src
COPY docker/patch_sources.sh /catkin_ws/patch_sources.sh
RUN bash /catkin_ws/patch_sources.sh /catkin_ws/src \
 && . /opt/ros/noetic/setup.sh \
 && catkin_make -DCMAKE_BUILD_TYPE=Release -DCATKIN_BLACKLIST_PACKAGES="ar_demo;benchmark_publisher;pose_graph" -j"$(nproc)"

COPY docker/run_demo.sh docker/bag_to_tum.py /catkin_ws/docker/
RUN useradd -m -u 1000 vio && chown -R vio /catkin_ws
USER vio
CMD ["bash", "/catkin_ws/docker/run_demo.sh"]
