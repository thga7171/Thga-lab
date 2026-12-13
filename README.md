# THGA LAB

An original VR physics sandbox starter for **Meta Quest 3S**, inspired by the broad sandbox genre of BONELAB. It does not include BONELAB code, models, levels, sounds, or other copyrighted assets.

## Included prototype

- Unity 2022.3 LTS Android project.
- XR controller tracking through Unity's XR device API.
- Physics props that can be grabbed, thrown, and spawned.
- A simple enclosed test room and starter crates.
- Android ARM64 APK build workflow for GitHub Actions.

## One-time Unity setup (required for actual VR)

The OpenXR package is included, but Unity's Android XR loader must be enabled in the project before the APK can run as a headset VR app.

1. Open this repository in **Unity 2022.3.62f1**.
2. Install Android Build Support, Android SDK & NDK Tools, and OpenJDK through Unity Hub.
3. Open **Edit → Project Settings → XR Plug-in Management**. If prompted, install XR Plug-in Management.
4. Under the **Android** tab, enable **OpenXR**.
5. Open **OpenXR → Features** and enable the Meta Quest support feature group and the controller interaction profile.
6. In **Player → Other Settings**, make sure the package identifier is `com.thga7171.thgalab` and the scripting backend is IL2CPP.
7. Let Unity finish importing, then commit the generated XR settings if Unity creates changes.

The project bootstrap creates the test room and configures Android ARM64 when the Unity Editor opens. You can regenerate the room from **THGA LAB → Generate Sandbox Scene**.

## GitHub Actions APK build

The workflow is at `.github/workflows/build-quest-apk.yml`.

1. In your Unity account, create/get a Unity license suitable for batch-mode CI.
2. In this repository, open **Settings → Secrets and variables → Actions → New repository secret**.
3. Name the secret `UNITY_LICENSE` and paste the license file contents.
4. Open **Actions → Build Meta Quest APK → Run workflow**.

The workflow uploads `THGA-LAB-Quest3S-ARM64.apk` as an artifact. A green tick means the build job completed; it does not prove the APK was installed or tested on a Quest headset.

## Prototype controls

- Grip on either controller: grab the closest physics prop; release to throw it.
- Left controller primary button: spawn a crate.
- Right controller primary button: spawn a ball.
- Right controller secondary button: spawn a capsule.

Button mapping can vary by controller/runtime. This is an early prototype, not a finished commercial-scale game. Test the APK on a real Quest 3S before sharing it.
