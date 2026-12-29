# Akhra OCR — Student Handwriting → Text

Flutter app + FastAPI backend. Take a photo of a handwritten notebook page,
Gemini reads it, and you get clean digital text (Bengali / English / mixed).

## Folder layout
```
akhra-app-version-1/
├─ akhra_app/                     # Flutter app
│  ├─ lib/main.dart
│  ├─ lib/settings.dart           # server URL storage
│  ├─ lib/services/api_service.dart
│  └─ lib/screens/                # home, preview, result
├─ backend/                       # FastAPI backend (Gemini OCR)
│  ├─ main.py
│  ├─ requirements.txt
│  ├─ .env.example
│  └─ test_main.py
└─ api-gateway-simulator/
```

## 1. Start the backend
```bash
cd backend
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
cp .env.example .env   # then put your key in .env: GEMINI_API_KEY=xxxx
.venv/bin/uvicorn main:app --host 0.0.0.0 --port 8000
```
Check it: open http://127.0.0.1:8000/check
Tests: `.venv/bin/python -m pytest test_main.py -q`

## 2. Run the Flutter app
```bash
export PATH="$HOME/development/flutter/bin:$PATH"
cd akhra_app
flutter run
```

## 3. Point the app at the backend
In the app, tap the ⚙️ settings icon and set the URL:
- **Android emulator:** `http://10.0.2.2:8000`
- **Real phone (same Wi‑Fi):** `http://<PC-LAN-IP>:8000`
- **Web on this PC:** `http://127.0.0.1:8000`

## 4. Build an installable APK
```bash
flutter build apk --release
# output: build/app/outputs/flutter-apk/app-release.apk
```

## Notes
- Backend has CORS enabled so the app can call it.
- Android manifest allows cleartext HTTP (`usesCleartextTraffic`) for local testing.
  Remove that and use HTTPS when you deploy.
- Never put the Gemini API key inside the app — it stays on the backend.

## V1.1 features (Done)
- **Math-aware OCR:** backend returns LaTeX Markdown (`\frac`, `x^{2}`, `$$...$$`),
  the app renders it with `flutter_math_fork`.
- **Inline flow rendering:** a custom RichText renderer keeps text and math on the
  same line (no mid-sentence line breaks), uses full-size `\dfrac` fractions,
  and auto-wraps bare LaTeX that the OCR forgot to put inside `$...$`.
- **Clean titles:** auto-generated titles never show raw `\underline{}`/`\frac{}`.
- **Kalpurush font** is bundled (Regular/Bold/Italic/BoldItalic) and is the default.
- **Markdown editor** with toolbar: bold, italic, underline, color, inline/display
  math, quote, callout box, heading, bullet list.
- **Preview** renders Markdown + math + callout/quote boxes.
- **Note library** (local, searchable, bookmark filter, swipe-to-delete).
- **Bookmarks** for important notes/formulas.
- **Share** the note as text.
- **Export to PDF** (captures the rendered note so Bengali + math stay correct)
  and **open any PDF** from the device (system viewer).

### V1.1 limitations / next
- “100% math accuracy” is not guaranteed by any OCR; the prompt + LaTeX output
  make equations structurally correct. Always review critical formulas.
- PDF “edit” currently means editing the note and exporting again; arbitrary
  PDF annotation is out of scope for this version.

