#!/usr/bin/env python3
"""Export ATLAS AR on-device pose models (TFLite INT8 for Android, Core ML for iOS).

Usage:
    pip install "ultralytics>=8.3" tensorflow coremltools onnx
    python tools/export_models.py --license-accept --all [--skip-coreml]

The base model is Ultralytics YOLO11n-pose (AGPL-3.0). By passing --license-accept
you confirm that you have read and will comply with that license (or hold an
Ultralytics enterprise license) when you distribute builds that contain the weights.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "models" / "detection"
MANIFEST = ROOT / "models" / "manifest.json"
BASE_MODEL = "yolo11n-pose.pt"
IMGSZ = 640


def sha256_of(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def export_tflite(workdir: Path) -> Path:
    from ultralytics import YOLO

    model = YOLO(BASE_MODEL)
    result = model.export(format="tflite", int8=True, imgsz=IMGSZ, data="coco8-pose.yaml")
    exported = Path(result)
    # Ultralytics may return *_saved_model or *_full_integer_quant.tflite depending on version.
    if exported.is_dir():
        candidates = sorted(exported.glob("*full_integer_quant.tflite")) or sorted(exported.glob("*.tflite"))
        if not candidates:
            raise RuntimeError(f"No .tflite produced in {exported}")
        exported = candidates[-1]
    target = OUT_DIR / "atlas_yolo11n_pose_int8.tflite"
    shutil.copy2(exported, target)
    return target


def export_coreml(workdir: Path) -> Path:
    from ultralytics import YOLO

    model = YOLO(BASE_MODEL)
    result = model.export(format="coreml", nms=True, imgsz=IMGSZ)
    exported = Path(result)
    target = OUT_DIR / "atlas_yolo11n_pose_int8.mlpackage"
    if target.exists():
        shutil.rmtree(target)
    if exported.is_dir():
        shutil.copytree(exported, target)
    else:
        shutil.copy2(exported, target)
    return target


def update_manifest(paths: dict[str, Path]) -> None:
    data = json.loads(MANIFEST.read_text())
    for entry in data["models"]:
        tgt = OUT_DIR / Path(entry["path"]).name
        if tgt.exists():
            entry["sha256"] = sha256_of(tgt)
            entry["size_bytes"] = tgt.stat().st_size if tgt.is_file() else sum(f.stat().st_size for f in tgt.rglob("*") if f.is_file())
            entry["bundled"] = True
    MANIFEST.write_text(json.dumps(data, indent=2) + "\n")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--license-accept", action="store_true", help="confirm you comply with the AGPL-3.0 license of the base weights")
    ap.add_argument("--all", action="store_true", help="export both TFLite and Core ML models")
    ap.add_argument("--skip-coreml", action="store_true", help="skip Core ML export")
    ap.add_argument("--skip-tflite", action="store_true", help="skip TFLite export")
    args = ap.parse_args()
    if not args.license_accept:
        print("Refusing to export without --license-accept (see models/README.md).", file=sys.stderr)
        return 2
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    os.chdir(ROOT)
    done: dict[str, Path] = {}
    if args.all or not args.skip_tflite:
        with tempfile.TemporaryDirectory() as td:
            print("== Exporting TFLite INT8 ==")
            p = export_tflite(Path(td))
            done["tflite"] = p
            print(" ->", p, f"{p.stat().st_size} bytes")
    if (args.all or not args.skip_coreml) and not args.skip_coreml:
        try:
            with tempfile.TemporaryDirectory() as td:
                print("== Exporting Core ML ==")
                p = export_coreml(Path(td))
                done["coreml"] = p
                print(" ->", p)
        except Exception as exc:  # coremltools is not available on every platform
            print("Core ML export failed (run on macOS or install coremltools):", exc, file=sys.stderr)
    update_manifest(done)
    print("Manifest updated:", MANIFEST)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
