# THGA LAB

THGA LAB is an original, small 3D physics sandbox prototype for **Meta Quest 3S**, built with the free Godot Engine and OpenXR. It is inspired by the broad VR sandbox genre, but does not contain BONELAB code or assets.

## Free build from an iPhone

The project is built in GitHub Actions cloud runners. You do not need Unity, a Unity account, a paid licence, or a computer to start a build.

1. Open the **Actions** tab in this repository.
2. Select **Build THGA LAB for Meta Quest 3S**.
3. Tap **Run workflow**.
4. When the run finishes successfully, open it and download the artifact named **THGA-LAB-Quest3S-APK**.

The workflow uses Godot 4.6.1, OpenJDK 17, and Android SDK packages. No GitHub secrets are required.

## Meta Quest 3S

The Android export preset is configured for ARM64, immersive mode, and OpenXR. The app must be launched in the headset's VR environment with OpenXR available. A successful APK export is not the same as a headset test; the first build still needs to be installed and tested on a Quest 3S.

## Prototype controls

- Left or right controller grip: grab a nearby physics prop; release to throw it.
- Left trigger: spawn a cube.
- Right trigger: spawn a ball.
- Right A button: spawn a capsule.

This is an early prototype. Controller mappings and Android OpenXR compatibility need testing on the actual headset.
