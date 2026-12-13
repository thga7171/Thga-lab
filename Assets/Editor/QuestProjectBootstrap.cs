using UnityEditor;
using UnityEditor.Build;
using UnityEditor.Build.Reporting;
using UnityEngine;
using UnityEngine.SceneManagement;
using UnityEditor.SceneManagement;

[InitializeOnLoad]
public static class QuestProjectBootstrap
{
    const string ScenePath = "Assets/Scenes/THGA_LAB.unity";

    static QuestProjectBootstrap()
    {
        EditorApplication.delayCall += EnsureScene;
    }

    static void EnsureScene()
    {
        if (!System.IO.Directory.Exists("Assets/Scenes"))
            System.IO.Directory.CreateDirectory("Assets/Scenes");
        if (!System.IO.File.Exists(ScenePath))
            CreateScene();
        AddSceneToBuildSettings();
        ConfigureAndroid();
    }

    [MenuItem("THGA LAB/Generate Sandbox Scene")]
    public static void CreateScene()
    {
        var scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
        RenderSettings.ambientLight = new Color(0.48f, 0.5f, 0.55f);
        var floor = GameObject.CreatePrimitive(PrimitiveType.Cube);
        floor.name = "Sandbox Floor";
        floor.transform.position = new Vector3(0, -0.15f, 0);
        floor.transform.localScale = new Vector3(18, 0.3f, 18);

        CreateWall(new Vector3(0, 2, 9), new Vector3(18, 4, 0.3f));
        CreateWall(new Vector3(0, 2, -9), new Vector3(18, 4, 0.3f));
        CreateWall(new Vector3(9, 2, 0), new Vector3(0.3f, 4, 18));
        CreateWall(new Vector3(-9, 2, 0), new Vector3(0.3f, 4, 18));

        var cameraObject = new GameObject("Main Camera");
        cameraObject.tag = "MainCamera";
        cameraObject.transform.position = new Vector3(0, 1.65f, -3);
        cameraObject.AddComponent<Camera>();
        cameraObject.AddComponent<AudioListener>();

        var rig = new GameObject("THGA LAB VR Rig");
        var controller = rig.AddComponent<QuestSandboxController>();
        var left = new GameObject("Left Hand Anchor").transform;
        var right = new GameObject("Right Hand Anchor").transform;
        left.SetParent(rig.transform);
        right.SetParent(rig.transform);
        controller.leftHand = left;
        controller.rightHand = right;

        for (int i = 0; i < 5; i++)
        {
            var cube = GameObject.CreatePrimitive(PrimitiveType.Cube);
            cube.name = "Starter Crate " + (i + 1);
            cube.transform.position = new Vector3(-2 + i, 0.45f, 1.5f);
            cube.transform.localScale = Vector3.one * 0.45f;
            cube.AddComponent<Rigidbody>();
        }

        EditorSceneManager.SaveScene(scene, ScenePath);
        AddSceneToBuildSettings();
        Debug.Log("THGA LAB sandbox scene generated.");
    }

    static void CreateWall(Vector3 position, Vector3 scale)
    {
        var wall = GameObject.CreatePrimitive(PrimitiveType.Cube);
        wall.name = "Room Wall";
        wall.transform.position = position;
        wall.transform.localScale = scale;
    }

    static void AddSceneToBuildSettings()
    {
        var scenes = new EditorBuildSettingsScene[] { new EditorBuildSettingsScene(ScenePath, true) };
        EditorBuildSettings.scenes = scenes;
    }

    static void ConfigureAndroid()
    {
        PlayerSettings.SetApplicationIdentifier(BuildTargetGroup.Android, "com.thga7171.thgalab");
        PlayerSettings.productName = "THGA LAB";
        PlayerSettings.companyName = "THGA";
        PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
        PlayerSettings.SetScriptingBackend(BuildTargetGroup.Android, ScriptingImplementation.IL2CPP);
        PlayerSettings.defaultInterfaceOrientation = UIOrientation.LandscapeLeft;
        PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel29;
    }
}

public class QuestApkBuild
{
    public static void Build()
    {
        QuestProjectBootstrap.CreateScene();
        var options = new BuildPlayerOptions
        {
            scenes = new[] { "Assets/Scenes/THGA_LAB.unity" },
            locationPathName = "Build/THGA-LAB-Quest3S-ARM64.apk",
            target = BuildTarget.Android,
            options = BuildOptions.None
        };
        var report = BuildPipeline.BuildPlayer(options);
        if (report.summary.result != BuildResult.Succeeded)
            throw new System.Exception("Quest APK build failed: " + report.summary.result);
        Debug.Log("THGA LAB APK built: " + report.summary.outputPath);
    }
}
