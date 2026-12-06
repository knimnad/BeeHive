from pathlib import Path
from ultralytics import YOLO
import shutil
import uuid
import os
import traceback
from collections import defaultdict
from io import BytesIO
from PIL import Image
from .config import MODEL_PATH, UPLOAD_DIR, PRED_ROOT

job_results = {}

# Lazily load the model to avoid import-time failures when the path is invalid
model = None

def get_model():
    """Return a loaded YOLO model, loading it on first use."""
    global model
    if model is None:
        try:
            from ultralytics import YOLO as _YOLO
            model = _YOLO(MODEL_PATH, task="segment")
        except Exception as e:
            print(f"Failed to load model '{MODEL_PATH}': {e}")
            raise
    return model


def dir_cleanup(max_items: int = 2):
    try:
        upload_files = sorted(UPLOAD_DIR.glob("*"), key=os.path.getmtime)
        while len(upload_files) > max_items:
            old = upload_files.pop(0)
            try:
                old.unlink(missing_ok=True)
                print(f"Deleted old upload: {old}")
            except Exception as e:
                print(f"Failed to delete upload {old}: {e}")

        pred_folders = [p for p in PRED_ROOT.glob("*") if p.is_dir()]
        pred_folders = sorted(pred_folders, key=os.path.getmtime)
        while len(pred_folders) > max_items:
            old = pred_folders.pop(0)
            try:
                shutil.rmtree(old)
                print(f"Deleted old prediction folder: {old}")
            except Exception as e:
                print(f"Failed to delete prediction folder {old}: {e}")

    except Exception as e:
        print(f"Cleanup failed: {e}")


async def save_uploaded_file(file):
    job_id = str(uuid.uuid4())
    file_path = UPLOAD_DIR / f"{job_id}_{file.filename}"

    with open(file_path, "wb") as buffer:
        shutil.copyfileobj(file.file, buffer)

    return job_id, file_path


def run_prediction(file_path: Path, job_id: str):
    try:
        mdl = get_model()
        results = mdl.predict(
            source=str(file_path),
            imgsz=1024,
            conf=0.2,
            device="cpu",
            save=False,
            project=str(PRED_ROOT),
            name=job_id,
            exist_ok=True,
            task="segment",
            verbose=False
        )

        if not results:
            raise RuntimeError("Model returned no results.")

        r = results[0]

        total_count = 0
        class_counts = defaultdict(int)
        if getattr(r, "boxes", None) is not None and getattr(r.boxes, "cls", None) is not None:
            total_count = len(r.boxes)
            for cid in r.boxes.cls.tolist():
                cls_name = r.names[int(cid)] if hasattr(r, "names") else str(int(cid))
                class_counts[cls_name] += 1

        annotated_bgr = r.plot()
        if annotated_bgr is None:
            raise RuntimeError("Failed to render annotated image from results.")

        annotated_rgb = annotated_bgr[..., ::-1]
        img = Image.fromarray(annotated_rgb)

        buf = BytesIO()
        img.save(buf, format="JPEG", quality=90)
        image_bytes = buf.getvalue()
        mime = "image/jpeg"

        try:
            dir_cleanup(max_items=2)
        except Exception:
            pass

        job_results[job_id] = {
            "total_count": total_count,
            "class_counts": dict(class_counts),
            "annotated_bytes_len": len(image_bytes),
        }

        return image_bytes, total_count, dict(class_counts), mime

    except Exception:
        print(traceback.format_exc())
        raise
