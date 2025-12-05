# Bee Detection Model Summary

## Project & Model

- Task: YOLOv11m-seg segmentation model for 3 classes:
  - `0: Queen bee`
  - `1: bee`
  - `2: drone`
- Dataset: `bee-model-4/` with `train/`, `valid/`, `test/` splits.
- Trained weights:
  - Older run: `runs/segment/train_base/weights/best.pt`
  - Newer GPU run: `runs/segment/train/weights/best.pt`

## Training Configuration

Typical training configuration (adapt batch size to avoid CUDA OOM):

```python
from ultralytics import YOLO
model = YOLO("yolo11m-seg.pt")

results = model.train(
    data=r"bee-model-4\\data.yaml",
    
    # Training duration
    epochs=75,          # or 100
    patience=15,        # early stopping
    
    # Image size and batch
    imgsz=640,
    batch=8,            # 8–16 depending on GPU memory
    
    # Optimizer and LR
    optimizer="AdamW",
    lr0=0.001,
    
    # Device and performance
    device=0,           # GPU 0
    amp=True,           # mixed precision
    workers=2,
    cache=False,
    pretrained=True,    # start from pretrained weights
    
    # Data augmentation
    hsv_h=0.015,
    hsv_s=0.7,
    hsv_v=0.4,
    degrees=10,
    translate=0.1,
    scale=0.5,
    flipud=0.2,
    fliplr=0.5,
)
```

### GPU Memory Cleanup Before Training

Use this before starting a new training run to clear GPU memory:

```python
import torch, gc

for name in ["model", "results"]:
    if name in globals():
        del globals()[name]

if torch.cuda.is_available():
    torch.cuda.empty_cache()
    gc.collect()
    print(f"Allocated: {torch.cuda.memory_allocated(0)/1024**3:.2f} GB")
    print(f"Reserved: {torch.cuda.memory_reserved(0)/1024**3:.2f} GB")
```

## Prediction & Visualization Scripts

### `preview_predictions.py`

- Uses weights from `runs/segment/train_base/weights/best.pt`.
- Inputs:
  - Validation images: `bee-model-4/valid/images`
  - Test images: `bee-model-4/test/images`
- Outputs:
  - `predictions_preview/val_preview`
  - `predictions_preview/test_preview`

### `preview_predictions_2.py`

- Uses latest trained model (you pointed it to `runs/segment/train/weights/best.pt`).
- Inputs:
  - Validation images: `bee-model-4/valid/images`
  - Test images: `bee-model-4/test/images`
- Outputs:
  - `predictions_preview_2/val`
  - `predictions_preview_2/test`

Run from the project root:

```powershell
cd "c:\Users\User\Documents\GitHub\BeeHive\Bee Detecter"
python preview_predictions_2.py
```

You can edit `main(num_images=None, conf=0.5)` in `preview_predictions_2.py` to limit the number of images or change the confidence threshold.

## Counting Bees in a Single Image

The notebook defines `count_bees_in_image` using your trained weights:

- Weights path (old run):
  ```python
  WEIGHTS_PATH = r"runs/segment/train_base/weights/best.pt"
  ```
- Class names:
  ```python
  CLASS_NAMES = ["Queen bee", "bee", "drone"]
  ```
- Function behavior:
  - Runs `YOLO(WEIGHTS_PATH).predict(...)` on one image.
  - Counts detections per class and total using `results[0].boxes`.
  - Optionally saves counts to a text file:
    - `predictions_preview/counted_data/<image_stem>_counts.txt`
    - Or `predictions_preview_2/counted_data/<image_stem>_counts.txt` in the variant.

Example usage in the notebook:

```python
image_path = r"runs\\segment\\train\\WhatsApp Image 2025-12-02 at 08.29.54_1.jpeg"
counts = count_bees_in_image(image_path, conf=0.5, save_counts=True)

print("Counts per class:")
for name in CLASS_NAMES:
    print(name, counts[name])
print("Total:", counts["total"])
```

## Confidence Threshold Behavior

- Training does **not** use a fixed confidence threshold; it optimizes loss over all predictions.
- At inference, `conf` only filters predictions **after** the model outputs them.
  - `conf=0.3` keeps detections with confidence ≥ 0.3 (including 0.3–0.45).
  - Changing `conf` does **not** retrain the model or change its weights.
- Trade-off:
  - Lower `conf` → higher recall, more false positives.
  - Higher `conf` → higher precision, more missed detections.

You can experiment with `conf` in both the prediction scripts and the counting function to balance recall vs precision, especially for queens.

## Queen Bee Overfitting / Generalization

- Newer model: bees and drones are well detected and generalized.
- Problem: queen bee has very high recall on validation but does not generalize well to new real-world images.

Main causes and mitigations:

1. **Data imbalance or lack of diversity for queens**
   - Add more queen images from different hives, angles, lighting, distances.
   - Ensure `names` in `data.yaml` remain in the order:
     ```yaml
     names:
       0: Queen bee
       1: bee
       2: drone
     ```

2. **Augmentation to improve generalization**
   - Use the augmentation settings in the training config above.
   - This makes queens appear under varied conditions, reducing overfitting.

3. **Threshold tuning for queens**
   - You can lower `conf` slightly (e.g. to 0.3–0.4) when evaluating queens to capture weaker but correct detections.

4. **Class balancing (oversampling queens)**
   - Duplicate some queen-rich training images (with labels) in `train/` to give the model more queen examples per epoch.
   - Keep validation and test sets unchanged so metrics remain honest.

## Environment Notes

- Use `nvidia-smi` in the integrated terminal to check GPU status and CUDA version.
- If you see `ModuleNotFoundError: ultralytics`, install it in the same Python VS Code is using:

```powershell
python -m pip install -U ultralytics
```

- For CUDA out-of-memory errors during training:
  - Reduce `batch` and/or `imgsz`.
  - Run the GPU cleanup code shown above before each new long training.
