using System.Collections.Generic;
using UnityEngine;
using UnityEngine.XR;

public class QuestSandboxController : MonoBehaviour
{
    [Header("Hand tracking")]
    public Transform leftHand;
    public Transform rightHand;
    public float handRadius = 0.075f;
    public float grabRange = 0.22f;
    public float throwMultiplier = 1.25f;

    private InputDevice leftDevice;
    private InputDevice rightDevice;
    private readonly List<Rigidbody> heldBodies = new List<Rigidbody>();
    private bool leftGripWasDown;
    private bool rightGripWasDown;
    private bool leftSpawnWasDown;
    private bool rightSpawnWasDown;
    private bool rightSecondaryWasDown;

    void Start()
    {
        EnsureHand(ref leftHand, "Left Hand");
        EnsureHand(ref rightHand, "Right Hand");
        RefreshDevices();
    }

    void Update()
    {
        if (!leftDevice.isValid || !rightDevice.isValid) RefreshDevices();
        UpdateHand(leftDevice, leftHand);
        UpdateHand(rightDevice, rightHand);

        ReadController(leftDevice, leftHand, true);
        ReadController(rightDevice, rightHand, false);
    }

    void RefreshDevices()
    {
        var devices = new List<InputDevice>();
        InputDevices.GetDevicesAtXRNode(XRNode.LeftHand, devices);
        if (devices.Count > 0) leftDevice = devices[0];
        devices.Clear();
        InputDevices.GetDevicesAtXRNode(XRNode.RightHand, devices);
        if (devices.Count > 0) rightDevice = devices[0];
    }

    void EnsureHand(ref Transform hand, string handName)
    {
        if (hand != null) return;
        var go = GameObject.CreatePrimitive(PrimitiveType.Sphere);
        go.name = handName;
        go.transform.localScale = Vector3.one * handRadius * 2f;
        var collider = go.GetComponent<Collider>();
        Destroy(collider);
        hand = go.transform;
    }

    void UpdateHand(InputDevice device, Transform hand)
    {
        if (hand == null || !device.isValid) return;
        if (device.TryGetFeatureValue(CommonUsages.devicePosition, out Vector3 position))
            hand.position = position;
        if (device.TryGetFeatureValue(CommonUsages.deviceRotation, out Quaternion rotation))
            hand.rotation = rotation;
    }

    void ReadController(InputDevice device, Transform hand, bool isLeft)
    {
        if (!device.isValid || hand == null) return;

        device.TryGetFeatureValue(CommonUsages.gripButton, out bool gripDown);
        bool previousGrip = isLeft ? leftGripWasDown : rightGripWasDown;
        if (gripDown && !previousGrip) TryGrab(hand);
        if (!gripDown && previousGrip) ReleaseHeld(hand);
        if (isLeft) leftGripWasDown = gripDown; else rightGripWasDown = gripDown;

        device.TryGetFeatureValue(CommonUsages.primaryButton, out bool primaryDown);
        bool previousPrimary = isLeft ? leftSpawnWasDown : rightSpawnWasDown;
        if (primaryDown && !previousPrimary)
            SpawnProp(isLeft ? PrimitiveType.Cube : PrimitiveType.Sphere, hand.position + hand.forward * 0.45f);
        if (isLeft) leftSpawnWasDown = primaryDown; else rightSpawnWasDown = primaryDown;

        if (!isLeft)
        {
            device.TryGetFeatureValue(CommonUsages.secondaryButton, out bool secondaryDown);
            if (secondaryDown && !rightSecondaryWasDown)
                SpawnProp(PrimitiveType.Capsule, hand.position + hand.forward * 0.45f);
            rightSecondaryWasDown = secondaryDown;
        }
    }

    void TryGrab(Transform hand)
    {
        Collider[] hits = Physics.OverlapSphere(hand.position, grabRange);
        Rigidbody nearest = null;
        float best = float.MaxValue;
        foreach (var hit in hits)
        {
            var body = hit.attachedRigidbody;
            if (body == null || body.isKinematic) continue;
            float distance = Vector3.Distance(hand.position, body.worldCenterOfMass);
            if (distance < best) { best = distance; nearest = body; }
        }
        if (nearest == null || heldBodies.Contains(nearest)) return;
        nearest.velocity = Vector3.zero;
        nearest.angularVelocity = Vector3.zero;
        nearest.transform.SetParent(hand, true);
        nearest.isKinematic = true;
        heldBodies.Add(nearest);
    }

    void ReleaseHeld(Transform hand)
    {
        for (int i = heldBodies.Count - 1; i >= 0; i--)
        {
            Rigidbody body = heldBodies[i];
            if (body == null) { heldBodies.RemoveAt(i); continue; }
            if (body.transform.parent != hand) continue;
            body.transform.SetParent(null, true);
            body.isKinematic = false;
            body.velocity = hand.forward * 2.5f * throwMultiplier;
            heldBodies.RemoveAt(i);
        }
    }

    void SpawnProp(PrimitiveType type, Vector3 position)
    {
        GameObject prop = GameObject.CreatePrimitive(type);
        prop.name = "Sandbox " + type;
        prop.transform.position = position;
        prop.transform.localScale = type == PrimitiveType.Sphere ? Vector3.one * 0.18f : Vector3.one * 0.22f;
        var body = prop.AddComponent<Rigidbody>();
        body.mass = 1f;
        body.collisionDetectionMode = CollisionDetectionMode.Continuous;
        var material = new PhysicMaterial("SandboxGrip") { dynamicFriction = 0.7f, staticFriction = 0.7f };
        var collider = prop.GetComponent<Collider>();
        if (collider != null) collider.material = material;
        Destroy(prop, 180f);
    }
}
