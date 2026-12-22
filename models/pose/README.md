# Pose model notes

The pose model predicts 17 COCO keypoints:

```
0 nose            1 left_eye    2 right_eye     3 left_ear      4 right_ear
5 left_shoulder   6 right_shoulder
7 left_elbow      8 right_elbow
9 left_wrist     10 right_wrist
11 left_hip      12 right_hip
13 left_knee     14 right_knee
15 left_ankle    16 right_ankle
```

`BodyPartModel.gd` uses the visible keypoints (visibility > 0.5) to derive:

| Label | Keypoints required visible |
|---|---|
| `FULL_BODY` | head + shoulders + hips + at least one knee/ankle per visible leg pair, or ≥ 13 keypoints |
| `UPPER_BODY` | head + both shoulders/hands |
| `PARTIAL_BODY` | 4–12 keypoints outside the specific patterns below |
| `HEAD` | nose/eyes/ears only |
| `ARMS` | shoulder–elbow–wrist on at least one side |
| `HANDS` | wrist visible (hand target zone) |
| `LEGS` | hip–knee–ankle on at least one side |
| `FEET` | ankle visible (foot target zone) |

Hit zones in game use the keypoints of the *tracked* person after smoothing.
Keypoint confidence below 0.5 is treated as occluded and ignored.
