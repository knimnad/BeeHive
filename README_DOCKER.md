# BeeHive - Docker Setup Guide

This guide helps you run the BeeHive YOLOv11 bee detection project in a Docker container.

## Prerequisites

1. **Docker Desktop** - [Download here](https://www.docker.com/products/docker-desktop/)
2. **NVIDIA Docker Runtime** (for GPU support) - [Installation guide](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/install-guide.html)
3. **NVIDIA GPU** with CUDA support (recommended for training)

## Quick Start

### Option 1: Using Docker Compose (Recommended)

```bash
# Build and start the container
docker-compose up --build

# Access Jupyter Notebook at:
# http://localhost:8888
```

### Option 2: Using Docker Commands

```bash
# Build the image
docker build -t beehive-yolo .

# Run with GPU support
docker run --gpus all -p 8888:8888 -v "%cd%/Bee Detecter:/app/Bee Detecter" beehive-yolo

# Access Jupyter Notebook at:
# http://localhost:8888
```

### Option 3: CPU-Only (No GPU)

If you don't have an NVIDIA GPU, use the CPU-only version:

```bash
# Build CPU-only image
docker build -f Dockerfile.cpu -t beehive-yolo-cpu .

# Run container
docker run -p 8888:8888 -v "%cd%/Bee Detecter:/app/Bee Detecter" beehive-yolo-cpu
```

## Using the Container

1. Once the container is running, open your browser to `http://localhost:8888`
2. Navigate to `Bee Detecter/BeeHive_YOLOv11.ipynb`
3. Run the notebook cells to train or test the model
4. Trained models and results are saved to the `runs/` directory (mounted to your host)

## Project Structure

```
BeeHive/
├── Dockerfile              # GPU-enabled Docker image
├── Dockerfile.cpu          # CPU-only Docker image
├── docker-compose.yml      # Docker Compose configuration
├── .dockerignore          # Files to exclude from Docker build
├── Bee Detecter/          # Main project directory
│   ├── BeeHive_YOLOv11.ipynb
│   ├── bee-model-4/       # Dataset
│   └── yolo11m-seg.pt     # Pre-trained model
└── runs/                  # Training outputs (created during training)
```

## Troubleshooting

### GPU Not Detected

Check if NVIDIA Docker runtime is properly installed:
```bash
docker run --rm --gpus all nvidia/cuda:12.1.0-base-ubuntu22.04 nvidia-smi
```

### Permission Issues

On Linux, you may need to run Docker commands with `sudo` or add your user to the docker group:
```bash
sudo usermod -aG docker $USER
```

### Out of Memory

Reduce the batch size in the training cell:
```python
batch=4  # or batch=2 for lower memory usage
```

## Stopping the Container

```bash
# If using docker-compose
docker-compose down

# If using docker run
docker stop beehive-yolo
```

## Notes

- The container has no authentication on Jupyter (token='' for easy access)
- Training outputs are persisted via volume mounts
- The pre-trained model `yolo11m-seg.pt` should be in the `Bee Detecter` directory
