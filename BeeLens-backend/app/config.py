from pathlib import Path

MODEL_PATH = Path("model/weights/resolution/best.pt")
UPLOAD_DIR = Path("uploads")
PRED_ROOT = Path("runs/segment")

UPLOAD_DIR.mkdir(parents=True, exist_ok=True)
PRED_ROOT.mkdir(parents=True, exist_ok=True)
