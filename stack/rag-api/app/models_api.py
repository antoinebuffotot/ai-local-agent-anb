"""GET /api/models, POST /api/models/pull : list the local models and download a new one (shared by the chat and the agent API)."""
import json
import os
import re
from pathlib import Path

from fastapi import APIRouter, HTTPException
from fastapi.responses import StreamingResponse
from pydantic import BaseModel, Field

from app import rag

router = APIRouter()
NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._:/-]{0,99}$")   # name[:tag], hf.co/org/repo[:quant]


# Model chosen in the web UI, shared with Claude Code (the `claude` wrapper of the VS Code container reads this file).
ACTIVE_FILE = Path(os.getenv("ACTIVE_MODEL_FILE", "/state/active-model"))


def active_model() -> str:
    try:
        name = ACTIVE_FILE.read_text().strip()
    except OSError:
        name = ""
    return name if NAME.match(name) else rag.LLM_MODEL


class ActiveRequest(BaseModel):
    name: str = Field(min_length=1, max_length=100)


class PullRequest(BaseModel):
    name: str = Field(min_length=1, max_length=100)


def sse(event: str, data) -> str:
    return f"event: {event}\ndata: {json.dumps(data, ensure_ascii=False)}\n\n"


@router.get("/api/models")
async def models():
    try:
        return {"default": rag.LLM_MODEL, "active": active_model(), "models": await rag.list_models()}
    except Exception as exc:
        raise HTTPException(503, f"Ollama indisponible : {exc}")


@router.post("/api/models/active")
async def set_active(req: ActiveRequest):
    """Make a model the one used by Claude Code (and the default of the web pages)."""
    name = req.name.strip()
    if not NAME.match(name):
        raise HTTPException(400, "invalid model name")
    try:
        name = await rag.resolve_model(name)
    except ValueError as exc:
        raise HTTPException(404, str(exc))
    try:
        ACTIVE_FILE.parent.mkdir(parents=True, exist_ok=True)
        ACTIVE_FILE.write_text(name + "\n")
    except OSError as exc:
        raise HTTPException(500, f"cannot save the active model: {exc}")
    return {"active": name}


@router.post("/api/models/pull")
async def pull(req: PullRequest):
    """Download a model, progress as SSE events (progress {status, total, completed} then done, or error)."""
    name = req.name.strip()
    if not NAME.match(name):
        raise HTTPException(400, "invalid model name")

    async def stream():
        try:
            async for part in await rag._client.pull(name, stream=True):
                yield sse("progress", {"status": rag.field(part, "status", ""), "total": rag.field(part, "total", 0) or 0,
                                       "completed": rag.field(part, "completed", 0) or 0})
            yield sse("done", {"name": name})
        except Exception as exc:
            yield sse("error", {"text": str(exc)})

    return StreamingResponse(stream(), media_type="text/event-stream", headers={"Cache-Control": "no-cache"})
