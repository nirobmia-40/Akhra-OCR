"""
Akhra Stationary - simple backend.

Flow: user uploads an image -> Gemini reads the handwriting -> text is returned.
The backend detects the Gemini setup by itself: it finds a model that works,
switches to another one if a model is missing or out of free quota, and
explains clearly what is wrong (bad key, region, limit...).

Run:   uvicorn main:app --reload
Docs:  http://127.0.0.1:8000/docs
Check: http://127.0.0.1:8000/check   (tests your key and lists usable models)
"""
import os
import time

from dotenv import load_dotenv
from fastapi import FastAPI, File, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from google import genai
from google.genai import errors, types

load_dotenv()

API_KEY = os.getenv("GEMINI_API_KEY")

# Models to try first, in order. Set GEMINI_MODEL in .env to put your own first.
FALLBACK_MODELS = [
    "gemini-flash-latest",
    "gemini-flash-lite-latest",
    "gemini-2.5-flash",
    "gemini-2.5-flash-lite",
]

MAX_IMAGE_MB = 8
ALLOWED_TYPES = {"image/jpeg", "image/png", "image/webp"}

PROMPT = (
    "This image is a photo of a handwritten notebook page. "
    "Transcribe all the text exactly as written, in the same language "
    "(Bengali, English, or mixed). Keep the original line breaks, headings "
    "and lists. Do not translate, summarize, or add anything. "
    "If a word is unclear, write your best guess followed by [?]. "
    "Format the result as Markdown. Write every math expression as LaTeX: "
    "inline math inside $...$ (e.g. $x^2$), display equations inside $$...$$, "
    "and use \\frac{a}{b}, \\sqrt{x}, ^{} and _{} so the app can render them. "
    "Output only the transcribed text."
)

app = FastAPI(title="Akhra Stationary")

# The Flutter app runs on web (different origin) and on a phone, so allow any
# origin for local development.
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

_working_model = None  # remembered after the first success


# ---------- detection helpers ----------

def get_client() -> genai.Client:
    if not API_KEY:
        raise HTTPException(
            status_code=500,
            detail="GEMINI_API_KEY is not set. Add it to the .env file and restart.",
        )
    return genai.Client(api_key=API_KEY)


def classify(e: errors.APIError) -> str:
    """Turn a Gemini error into a simple category."""
    msg = (getattr(e, "message", "") or str(e)).lower()
    code = getattr(e, "code", None)
    if "api key" in msg and code in (400, 401, 403):
        return "bad_key"
    if "location" in msg and "not supported" in msg:
        return "location"
    if code == 404 or "not found" in msg or "not supported for" in msg:
        return "model"
    if code == 429:
        return "quota"
    if code in (500, 503, 504):
        return "busy"
    return "other"


def preset_models() -> list:
    names = []
    if _working_model:
        names.append(_working_model)
    if os.getenv("GEMINI_MODEL"):
        names.append(os.getenv("GEMINI_MODEL"))
    names += FALLBACK_MODELS
    return list(dict.fromkeys(names))


def discover_models(client) -> list:
    """Ask Google which text+image models this key can really use."""
    found = []
    for m in client.models.list():
        name = (getattr(m, "name", "") or "").removeprefix("models/")
        actions = getattr(m, "supported_actions", None) or []
        skip = ("image", "tts", "live", "audio", "embedding", "robotics", "computer")
        if "flash" in name and "generateContent" in actions and not any(s in name for s in skip):
            found.append(name)
    return found


def ask(client, model: str, image_bytes: bytes, mime_type: str) -> str:
    """One model, with a short retry if Google is busy."""
    for attempt in range(2):
        try:
            response = client.models.generate_content(
                model=model,
                contents=[
                    types.Part.from_bytes(data=image_bytes, mime_type=mime_type),
                    PROMPT,
                ],
            )
            return (response.text or "").strip()
        except errors.APIError as e:
            if classify(e) == "busy" and attempt == 0:
                time.sleep(2)
                continue
            raise


# ---------- main logic ----------

def read_image(image_bytes: bytes, mime_type: str, client=None) -> str:
    global _working_model
    client = client or get_client()
    problems = []  # (model, category)
    tried = set()

    def try_models(names):
        global _working_model
        for name in names:
            if name in tried:
                continue
            tried.add(name)
            try:
                text = ask(client, name, image_bytes, mime_type)
            except errors.APIError as e:
                kind = classify(e)
                if kind == "bad_key":
                    raise HTTPException(
                        status_code=500,
                        detail="The Gemini API key is not valid. Copy a fresh key from Google AI Studio into .env and restart.",
                    )
                if kind == "location":
                    raise HTTPException(
                        status_code=500,
                        detail="Gemini API is not available in your location with this key.",
                    )
                problems.append((name, kind))
                continue
            if not text:
                raise HTTPException(
                    status_code=422,
                    detail="No text could be read from this image.",
                )
            _working_model = name
            return text
        return None

    text = try_models(preset_models())
    if text is None:  # nothing worked: look up the real model list and try those
        try:
            text = try_models(discover_models(client))
        except errors.APIError:
            pass
    if text is not None:
        return text

    kinds = {k for _, k in problems}
    if "quota" in kinds:
        raise HTTPException(
            status_code=429,
            detail="Free limit reached on all available models. Please try again in a minute.",
        )
    tried_list = ", ".join(f"{n} ({k})" for n, k in problems) or "none"
    raise HTTPException(
        status_code=502,
        detail=f"No Gemini model worked. Tried: {tried_list}. Open /check to see which models your key can use.",
    )


# ---------- endpoints ----------

@app.get("/")
def health():
    return {"status": "ok", "model_in_use": _working_model or "not chosen yet"}


@app.get("/check")
def check():
    """Diagnose the Gemini setup: key, region, and usable models."""
    client = get_client()
    try:
        models = discover_models(client)
    except errors.APIError as e:
        kind = classify(e)
        problem = {
            "bad_key": "API key is not valid.",
            "location": "Gemini is not available in your location.",
            "quota": "Free limit reached. Try again later.",
        }.get(kind, f"Google returned an error: {getattr(e, 'message', e)}")
        return {"ok": False, "problem": problem}
    if not models:
        return {"ok": False, "problem": "Key works but no usable Flash model was found."}
    return {"ok": True, "usable_models": models, "will_try_first": preset_models()[:3]}


@app.post("/extract")
async def extract(file: UploadFile = File(...)):
    if file.content_type not in ALLOWED_TYPES:
        raise HTTPException(
            status_code=415,
            detail="Only JPG, PNG or WEBP images are allowed.",
        )

    data = await file.read()
    if not data:
        raise HTTPException(status_code=400, detail="The uploaded file is empty.")
    if len(data) > MAX_IMAGE_MB * 1024 * 1024:
        raise HTTPException(
            status_code=413,
            detail=f"Image is too large. Maximum is {MAX_IMAGE_MB} MB.",
        )

    return {"text": read_image(data, file.content_type)}
