from fastapi import APIRouter, UploadFile, File, HTTPException, Query, Response
from ..utils import save_uploaded_file, run_prediction
import base64, traceback, json as pyjson

router = APIRouter()

@router.post("/predict")
async def predict(
    file: UploadFile = File(...),
    format: str = Query("json", pattern="^(json|image)$")
):
    try:
        job_id, file_path = await save_uploaded_file(file)
        image_bytes, total_count, class_counts, mime = run_prediction(file_path, job_id)

        if format == "image":
            return Response(
                content=image_bytes,
                media_type=mime,
                headers={
                    "X-Job-Id": job_id,
                    "X-Total-Count": str(total_count),
                    "X-Counts-By-Class": pyjson.dumps(class_counts, separators=(",", ":")),
                },
            )

        image_base64 = base64.b64encode(image_bytes).decode("utf-8")
        return {
            "job_id": job_id,
            "status": "completed",
            "total_bee_count": total_count,
            "counts_by_class": {
                "Queen bee": class_counts.get("Queen bee", 0),
                "Bee": class_counts.get("bee", 0),
                "Drone": class_counts.get("drone", 0),
            },
            "annotated_image": {
                "filename": f"{job_id}_{file.filename}",
                "mime": mime,
                "base64": image_base64,
            },
        }

    except Exception as e:
        print(traceback.format_exc())
        raise HTTPException(status_code=500, detail=str(e))
