# syntax=docker/dockerfile:1
FROM osrf/ros:humble-desktop

# ---- Basic setup ----------------------------------------------------------
ENV DEBIAN_FRONTEND=noninteractive
ENV GZ_VERSION=harmonic
SHELL ["/bin/bash", "-c"]

# ---- Gazebo Harmonic + Humble<->Harmonic bridge ---------------------------
# osrf/ros:humble-desktop does not ship Gazebo Harmonic by default, so we add
# the OSRF apt repo and pull the specific combo bridge this project needs
# (NOT the standard ros-humble-ros-gz, which assumes Gazebo Classic).
RUN apt-get update && apt-get install -y --no-install-recommends \
        curl gnupg lsb-release \
    && curl -sSL https://packages.osrfoundation.org/gazebo.gpg -o /usr/share/keyrings/pkgs-osrf-archive-keyring.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/pkgs-osrf-archive-keyring.gpg] http://packages.osrfoundation.org/gazebo/ubuntu-stable $(lsb_release -cs) main" \
        > /etc/apt/sources.list.d/gazebo-stable.list \
    && apt-get update && apt-get install -y --no-install-recommends \
        ros-humble-ros-gzharmonic \
        ros-humble-ros-gzharmonic-bridge \
        ros-humble-ros-gzharmonic-sim \
    && rm -rf /var/lib/apt/lists/*

# ---- Python / GUI / voice dependencies ------------------------------------
# NOTE: no PulseAudio here. The mic is attached via usbipd-win directly into
# the WSL kernel, so it shows up as a real ALSA hardware device (/dev/snd) —
# we just need ALSA userspace tools, not a Pulse bridge.
RUN apt-get update && apt-get install -y --no-install-recommends \
        python3-pip \
        python3-pyqt5 \
        portaudio19-dev \
        alsa-utils \
    && rm -rf /var/lib/apt/lists/* \
    && pip3 install --no-cache-dir \
        SpeechRecognition \
        pyaudio

# ---- Workspace --------------------------------------------------------
ENV WS=/root/quad_ws
WORKDIR ${WS}
COPY src ${WS}/src

RUN source /opt/ros/humble/setup.bash \
    && colcon build --symlink-install

# ---- Entrypoint -------------------------------------------------------
COPY docker-entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh
ENTRYPOINT ["/entrypoint.sh"]
CMD ["bash"]
