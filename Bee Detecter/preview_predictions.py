from pathlib import Path

from ultralytics import YOLO

# Paths
PROJECT_ROOT = Path(__file__).parent
RUN_DIR = PROJECT_ROOT / "runs" / "segment" / "train_base"
WEIGHTS_PATH = RUN_DIR / "weights" / "best.pt"
VAL_IMAGES_DIR = PROJECT_ROOT / "bee-model-4" / "valid" / "images"
TEST_IMAGES_DIR = PROJECT_ROOT / "bee-model-4" / "test" / "images"
OUTPUT_DIR = PROJECT_ROOT / "predictions_preview"


def run_preview(split_dir: Path, name: str, num_images: int = 8) -> None:
    if not WEIGHTS_PATH.is_file():
        raise FileNotFoundError(f"Trained weights not found at {WEIGHTS_PATH}")

    if not split_dir.is_dir():
        raise FileNotFoundError(f"Images folder not found at {split_dir}")

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    model = YOLO(str(WEIGHTS_PATH))

    # Select a few images from the split
    image_paths = sorted(split_dir.glob("*.*"))[:num_images]
    if not image_paths:
        raise FileNotFoundError(f"No images found in {split_dir}")

    print(f"Running predictions on {len(image_paths)} images from '{name}' split...")

    model.predict(
        source=[str(p) for p in image_paths],
        save=True,
        save_txt=False,
        save_conf=True,
        project=str(OUTPUT_DIR),
        name=name,
        exist_ok=True,
        conf=0.5,
    )

    print("Saved predicted images to:")
    print(OUTPUT_DIR / name)


def main(num_images: int = 8):
    # Run previews for both validation and test splits
    run_preview(VAL_IMAGES_DIR, name="val_preview", num_images=num_images)

    # Test split is optional; only run if folder exists
    if TEST_IMAGES_DIR.is_dir():
        run_preview(TEST_IMAGES_DIR, name="test_preview", num_images=num_images)
    else:
        print(f"Test images folder not found at {TEST_IMAGES_DIR}, skipping test preview.")

if __name__ == "__main__":
    main()
