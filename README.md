# Quadrotor Simulation & Control — Docker Setup

***Simulated Video link***
https://youtu.be/oGcjEm8PhR4

A simulated quadrotor in Gazebo, controlled via a PyQt5 GUI, voice commands,
and an autonomous mode manager — packaged to run inside Docker so you don't
need to install ROS 2 / Gazebo on your host machine directly.

This guide assumes **Windows + WSL2 + Docker**, matching the environment
this project was built and tested in. If you're on native Linux, skip the
WSL-specific steps (Sections 1, 3, and the mic passthrough in Section 5).

## 1. Clone the repo

```bash
mkdir -p ~/quad_ws
cd ~/quad_ws
git clone <this-repo-url> .
```

Confirm the three Docker files are present and correctly named (watch out
for trailing spaces if downloaded manually — must be exactly
`docker-compose.yml`, no space before `.yml`):

```bash
ls -la ~/quad_ws
```

---

## 2. Enable microphone access (WSL2 only — for voice control) (In my device I had to use it to link mic with wsl)

WSL2 does not expose USB microphones by default. This project uses
`usbipd-win` to attach the mic directly into the WSL kernel as a real ALSA
device.

**One-time, in Windows PowerShell (Admin):**
```powershell
winget install --interactive --exact dorssel.usbipd-win
```

**Every time you restart Windows/WSL, in PowerShell (Admin):**
```powershell
usbipd list
# find your microphone's BUSID (e.g. 2-11), then:
usbipd bind --busid 2-11
usbipd attach --wsl --busid 2-11
```

**Verify it's visible inside WSL:**
```bash
arecord -l
```
You should see your mic listed as a real hardware card. If it's not
listed here, it won't be visible inside Docker either — fix it at this
level first.

To release the device back to Windows later:
```powershell
usbipd detach --busid 2-11
```

---

## 3. Build the image

```bash
cd ~/quad_ws
docker compose build
```

This installs ROS 2 Humble, Gazebo Harmonic (`gz-sim8-cli` + supporting
libraries), the Humble↔Harmonic ROS bridge, PyQt5, and the voice
recognition stack, then builds the workspace with `colcon`.

**First build takes a while** (dependent on internet speed — expect
10–20+ minutes for the initial `apt-get install` layer). Subsequent
builds reuse cached layers and are much faster unless the Dockerfile
changes.

**To limit CPU usage during the build** (optional, useful on shared/low-power
machines):
```bash
docker buildx build --cpu-quota=200000 --cpu-period=100000 -t quad_ws:latest --load .
```
(`200000/100000` = 2 cores; adjust the quota to taste.)

---

## 4. Allow the container to open windows on your desktop

One-time per WSL session:
```bash
xhost +local:docker
```

---

## 5. Run it

```bash
cd ~/quad_ws
docker compose up -d
```

Open a shell into the running container:
```bash
docker exec -it quad_ws bash
```

ROS and the workspace are auto-sourced in every new shell. Verify:
```bash
ros2 pkg list | grep quad
gz sim --versions
```
Both should return real output (package names / Harmonic version info),
not errors.

### Launch the simulation — open 4 more terminals

Each terminal: run `docker exec -it quad_ws bash` first, then the command
below.

**Terminal 1 — Gazebo world:**
```bash
ros2 launch ros_gz_sim gz_sim.launch.py gz_args:="$(ros2 pkg prefix quad_description)/share/quad_description/worlds/quad_world.sdf"
```

**Terminal 2 — ROS ↔ Gazebo bridge:**
```bash
ros2 run ros_gz_bridge parameter_bridge \
  /model/quadrotor/cmd_vel@geometry_msgs/msg/Twist]gz.msgs.Twist \
  /model/quadrotor/odometry@nav_msgs/msg/Odometry[gz.msgs.Odometry
```

**Terminal 3 — mode manager:**
```bash
ros2 run quad_control mode_manager
```

**Terminal 4 — manual control GUI + telemetry:**
```bash
ros2 run quad_control telemetry_gui
```

**Terminal 5 — voice control:**
```bash
ros2 run quad_control voice_control
```

The Gazebo window and the PyQt5 GUI should appear directly on your Windows
desktop. **Control is via the GUI's on-screen buttons (or voice), not
keyboard teleop** — there is no `teleop_twist_keyboard` node in this setup.

### Sanity checks

Confirm the world + bridge work independently of any Python node:
```bash
ros2 topic pub /model/quadrotor/cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0, y: 0.0, z: 0.3}}" -1
```
The drone should rise.

Confirm the GUI is actually publishing when you click a button:
```bash
ros2 topic echo /cmd_vel_manual
```

Confirm odometry is updating:
```bash
ros2 topic echo /model/quadrotor/odometry
```

Confirm the mic is visible inside the container:
```bash
arecord -l
```

---

## 6. Stop everything

```bash
docker compose down
```

---

## 7. Known Issues / Current Status

| Issue | Status |
|---|---|
| Drone rendered as a plain box | **Fixed** — replaced with a primitive-built X-configuration model (hub + 4 arms + 4 rotor discs) |
| GUI buttons unresponsive, X/Y/Z never changed | **Fixed** — `Twist` fields need explicit `float()` casting; was passing raw Python `int`s |
| Voice control mic unreachable | **Fixed** — via `usbipd-win` USB passthrough (Section 3), no PulseAudio bridge needed |
| Voice control listens but doesn't react to spoken commands (e.g. "forward") | **Unresolved** — node starts and enters its listen loop cleanly, but recognized speech isn't triggering motion. Use a manual mic RMS test to isolate audio-capture vs. `speech_recognition` calibration before debugging further |

---

## 8. Troubleshooting Notes

- **`ros2: command not found` inside a new shell** — `docker exec`/`docker
  compose exec` don't run through the container's ENTRYPOINT script, so if
  you built from an older image version, ROS may not auto-source. The
  current Dockerfile bakes sourcing into `/root/.bashrc` to fix this
  permanently; if you still hit this, rebuild the image.
- **`gz sim` only lists `fuel/gui/log/msg/param/sdf`, no `sim` command** —
  means the `gz-sim8-cli` package (which registers the `sim` verb) is
  missing. `gz-harmonic` alone doesn't reliably pull this in on this repo;
  it's installed explicitly in the Dockerfile.
- **`Package not found` / `find_package` CMake errors mentioning
  `gazebo_ros`** — means something is trying to use Gazebo Classic
  packages. This project uses Gazebo **Harmonic** exclusively; Classic and
  Harmonic apt packages conflict (`gz-tools2` conflicts with `gazebo`) and
  cannot coexist.
- **Docker build/pull pegging host CPU** — cap it with
  `docker buildx build --cpu-quota=... --cpu-period=100000 ...` (Section 4),
  or limit the whole WSL2 VM via `.wslconfig` (`processors=N` under
  `[wsl2]`, then `wsl --shutdown` from PowerShell).
- **SDF changes require a full relaunch** — no hot reload. Stop Gazebo
  (Ctrl+C in Terminal 1) before re-launching after editing `quad_world.sdf`.
- **Filenames with trailing spaces** — if you download individual files
  rather than cloning, double-check `docker-compose.yml` doesn't have a
  stray space before `.yml` (`ls -la ~/quad_ws` will reveal it as quoted
  in `ls` output).
