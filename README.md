# BeeHive

**AI-powered beehive monitoring.** BeeHive finds and counts the bees in a photo of a hive frame. A YOLOv11 segmentation model sorts each bee into one of three classes:

| ID | Class |
|----|-------|
| 0 | Queen bee |
| 1 | Bee (worker) |
| 2 | Drone |

The project has three parts:

1. **Bee_Detecter**: training notebooks, the dataset, experiments and trained weights.
2. **BeeLens-backend**: a FastAPI server that runs the trained model and returns counts and an annotated image.
3. **BeeLens-Flutter**: the **BeeLens** mobile app. You take or pick a photo, send it to the backend and see the results.

```
 Flutter app ──(photo)──▶ FastAPI /predict ──▶ YOLOv11m-seg
     ▲                                               │
     └──── counts per class + annotated image ◀──────┘
```

---

## Repository structure

```
BeeHive/
├── Bee_Detecter/                 # Model training & experiments
│   ├── BeeHive_YOLOv11_*.ipynb   # YOLOv11m-seg training notebooks (base, 50/100 epochs, resolution, ...)
│   ├── BHive_v11s*.ipynb         # YOLOv11s-seg and MS-LSAM experiments
│   ├── ms_lsam.py                # MS-LSAM: Multi-Scale Linear Spatial Attention module
│   ├── yolov11{s,m}-seg-mslsam.yaml  # Custom model configs with MS-LSAM in the backbone
│   ├── preview_predictions*.py   # Run a model on valid/test images and save previews
│   ├── bee-model-4/              # Dataset (train / valid / test, YOLO format)
│   ├── runs/segment/             # Training runs: weights, metrics, plots
│   └── previews/                 # Saved prediction previews
├── BeeLens-backend/              # FastAPI inference API
│   ├── app/
│   │   ├── main.py               # App + CORS setup
│   │   ├── config.py             # Model / upload / output paths
│   │   ├── utils.py              # Model loading, prediction, counting, cleanup
│   │   └── routes/predict.py     # POST /predict
│   ├── model/weights/resolution/best.pt   # Deployed model
│   ├── requirements.txt
│   └── environment.yml
├── BeeLens-Flutter/              # Flutter mobile app
│   └── lib/
│       ├── screens/              # splash, login, register, home, prediction, history, detail
│       ├── services/             # API client, local storage (Hive), token storage
│       └── models/               # Analysis history model
├── bee_model_summary.md          # Training notes, tips, queen-generalization analysis
├── README_DOCKER.md              # Docker setup for the training notebooks
├── Dockerfile / Dockerfile.cpu / docker-compose.yml
└── LICENSE                       # MIT
```

---

## Dataset

`Bee_Detecter/bee-model-4` is the Roboflow dataset [**bee-model v4**](https://universe.roboflow.com/sharf-l0zyx/bee-model/dataset/4), licensed **CC BY 4.0**. It is in YOLO segmentation format and split into `train/`, `valid/` and `test/`.

---

## Model experiments

Every run started from Ultralytics YOLOv11 pretrained weights. The table shows **mask (segmentation) metrics on the validation set at the final epoch** of each run, taken from `runs/segment/<run>/results.csv`.

| Run | Model | Epochs | Image size | Mask mAP50 | Mask mAP50-95 |
|-----|-------|-------:|-----------:|-----------:|--------------:|
| `train_base` | YOLOv11m-seg | 25 | 640 | 0.847 | 0.623 |
| `train_25_50resume` | YOLOv11m-seg | 50 | 640 | 0.876 | 0.655 |
| `train_50epch` | YOLOv11m-seg | 50 | 640 | 0.908 | 0.672 |
| `train_100epch` | YOLOv11m-seg | 100 | 640 | 0.908 | 0.678 |
| **`train_resolution`** | **YOLOv11m-seg** | **45** | **800** | **0.904** | **0.695** |
| `train_v11s` | YOLOv11s-seg | 45 | 960 | 0.894 | 0.679 |
| `train_mslsam` | YOLOv11s-seg + MS-LSAM | 50 | 640 | 0.793 | 0.558 |
| `train_mslsam_m` | YOLOv11m-seg + MS-LSAM | 50 | 640 | 0.832 | 0.593 |

**Deployed model:** `train_resolution`, copied to `BeeLens-backend/model/weights/resolution/best.pt`. It has the best mAP50-95, the stricter metric that best reflects how well the masks fit.

**MS-LSAM** (`ms_lsam.py`) is a custom multi-scale linear spatial attention block added to the backbone at P3, P4 and P5. It has O(H·W) complexity. In these runs it did worse than the standard architecture.

**Known limitation:** queen bees score well on validation but don't generalize as well to new real-world photos. The dataset has few queens. See [bee_model_summary.md](bee_model_summary.md) for the analysis and ways to address it.

---

## Getting started

### 1. Backend (FastAPI)

Requirements: Python 3.11 (or Conda).

```bash
cd BeeLens-backend

# Option A: conda
conda env create -f environment.yml
conda activate beelense

# Option B: pip
python -m venv .venv
.venv\Scripts\activate          # Windows  (source .venv/bin/activate on macOS/Linux)
pip install -r requirements.txt

# Run the server (from inside BeeLens-backend so the relative model path resolves)
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

Interactive API docs: http://localhost:8000/docs

#### `POST /predict`

Upload an image as multipart form field `file`.

| Query param | Values | Default | Returns |
|-------------|--------|---------|---------|
| `format` | `json` \| `image` | `json` | JSON with counts + base64 image, or the annotated JPEG directly |

```bash
curl -X POST "http://localhost:8000/predict?format=json" -F "file=@frame.jpg"
```

```json
{
  "job_id": "3f0c…",
  "status": "completed",
  "total_bee_count": 57,
  "counts_by_class": { "Queen bee": 1, "Bee": 52, "Drone": 4 },
  "annotated_image": { "filename": "3f0c…_frame.jpg", "mime": "image/jpeg", "base64": "…" }
}
```

With `format=image`, the counts come back in the `X-Total-Count` and `X-Counts-By-Class` response headers.

Inference settings (in `app/utils.py`): `imgsz=1024`, `conf=0.2`, `device="cpu"`. The server keeps only the 2 most recent uploads and prediction folders.

### 2. Mobile app (Flutter)

Requirements: Flutter SDK (Dart ≥ 3.0) and an Android or iOS device or emulator.

```bash
cd BeeLens-Flutter
flutter pub get
flutter run
```

Set the backend URL in `lib/services/api_service.dart`:

```dart
static const String baseUrl = 'http://10.0.2.2:8000';   // Android emulator → local backend
```

App features:
- Register, log in and log out (the token is stored securely)
- Take a photo with the camera or pick one from the gallery
- See the total and per-class counts, with the annotated image
- Save annotated images to the gallery
- Browse past analyses (stored on the device with Hive)

### 3. Training (notebooks)

```bash
pip install ultralytics jupyter
cd Bee_Detecter
jupyter notebook
```

Open one of the `BeeHive_YOLOv11_*.ipynb` notebooks. A GPU is strongly recommended. [bee_model_summary.md](bee_model_summary.md) has the training configuration and tips for CUDA out-of-memory errors. To run the notebooks in Docker, see [README_DOCKER.md](README_DOCKER.md).

To preview predictions on the valid and test images:

```bash
cd Bee_Detecter
python preview_predictions_2.py
```

---

## Tech stack

- **Model:** Ultralytics YOLOv11 (instance segmentation), PyTorch
- **Backend:** FastAPI, Uvicorn, Pillow
- **Mobile:** Flutter, `http`, `image_picker`, `hive`, `flutter_secure_storage`, `gal`
- **Dataset:** Roboflow, bee-model v4

## License

The code is under the [MIT License](LICENSE). The dataset is under CC BY 4.0 (Roboflow, bee-model v4).
