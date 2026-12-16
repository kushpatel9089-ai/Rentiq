# Run the Rentiq Render API locally on Windows PowerShell
Set-Location $PSScriptRoot
if (-not (Test-Path ".venv")) {
  uv venv .venv --python 3.12
  uv pip install --python .venv\Scripts\python.exe -r requirements.txt
}
if (-not (Test-Path ".env")) {
  Copy-Item ".env.example" ".env"
  Write-Host "Created backend/.env from .env.example — fill in Firebase/SMTP/Razorpay keys or set DEMO_MODE=true."
}
.\.venv\Scripts\python.exe -m uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
