from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from .routes import predict
from .routes import pages
import logging, os, warnings

warnings.filterwarnings("ignore", message=r".*tf\.lite\.Interpreter is deprecated.*")
os.environ.setdefault("TF_CPP_MIN_LOG_LEVEL", "2")
logging.getLogger("ultralytics").setLevel(logging.WARNING)

app = FastAPI(title="Yolov11m Inference API")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(predict.router)
app.include_router(pages.router)