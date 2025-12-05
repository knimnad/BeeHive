from pathlib import Path

from ultralytics import YOLO

# Paths
PROJECT_ROOT = Path(__file__).parent
RUN_DIR = PROJECT_ROOT / "runs" / "segment" / "train_base"
WEIGHTS_PATH = RUN_DIR / "weights" / "best.pt"  # use latest trained model
VAL_IMAGES_DIR = PROJECT_ROOT / "bee-model-4" / "valid" / "images"
TEST_IMAGES_DIR = PROJECT_ROOT / "bee-model-4" / "test" / "images"
OUTPUT_DIR = PROJECT_ROOT / "predictions_preview_2"


def run_preview(split_dir: Path, name: str, num_images: int | None = None, conf: float = 0.5) -> None:
    """Run predictions for a given split (val/test) and save images.

    Args:
        split_dir: Folder with input images.
        name: Subfolder name under OUTPUT_DIR (e.g. "val", "test").
        num_images: If set, limit to first N images; if None, use all.
        conf: Confidence threshold for predictions.
    """
    if not WEIGHTS_PATH.is_file():
        raise FileNotFoundError(f"Trained weights not found at {WEIGHTS_PATH}")

    if not split_dir.is_dir():
        raise FileNotFoundError(f"Images folder not found at {split_dir}")

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    model = YOLO(str(WEIGHTS_PATH))

    # Collect images
    image_paths = sorted(split_dir.glob("*.*"))
    if num_images is not None:
        image_paths = image_paths[:num_images]

    if not image_paths:
        raise FileNotFoundError(f"No images found in {split_dir}")

    print(f"Running predictions on {len(image_paths)} images from '{name}' split with conf={conf}...")

    model.predict(
        source=[str(p) for p in image_paths],
        save=True,
        save_txt=False,
        save_conf=True,
        project=str(OUTPUT_DIR),
        name=name,
        exist_ok=True,
        conf=conf,
    )

    print("Saved predicted images to:")
    print(OUTPUT_DIR / name)


def main(num_images: int | None = None, conf: float = 0.5):
    """Run previews for validation and test splits using latest trained model.

    - Outputs go to `predictions_preview_2/val` and `predictions_preview_2/test`.
    - If `num_images` is None, all images in each split are used.
    """
    # Validation split (required)
    run_preview(VAL_IMAGES_DIR, name="val", num_images=num_images, conf=conf)

    # Test split is optional
    if TEST_IMAGES_DIR.is_dir():
        run_preview(TEST_IMAGES_DIR, name="test", num_images=num_images, conf=conf)
    else:
        print(f"Test images folder not found at {TEST_IMAGES_DIR}, skipping test preview.")


if __name__ == "__main__":
    # Example: use all images with a slightly higher confidence for cleaner previews
    main(num_images=None, conf=0.5)
