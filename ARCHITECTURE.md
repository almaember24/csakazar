# ATLAS AR — Architecture

Version 0.1.0-foundation contains a Godot 4 GDScript offline 3D practice mode, shared platform capability interfaces, a WebSocket client, a Node.js HTTP/WebSocket backend prototype, and documentation. It is not a production AR or competitive multiplayer release.

Android requires a Godot Android plugin backed by ARCore; iOS requires a Godot iOS plugin backed by ARKit and AVFoundation. Neither compiled adapter is included. The client reports AR unavailable instead of faking camera passthrough or world tracking.

A production detector needs redistributable quantized person detection and pose models plus Core ML / ONNX Runtime adapters. No model weights are bundled. Human detection is not sufficient to authorize a target: the match service must associate detections with explicitly opted-in registered participants.

The backend is a dependency-free Node.js HTTP + WebSocket prototype. JSON persistence is development-only. Competitive hit validation is not enabled.