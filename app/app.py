import os
from flask import Flask, jsonify

app = Flask(__name__)

APP_NAME    = os.getenv("APP_NAME", "contpoc-app")
APP_VERSION = os.getenv("APP_VERSION", "1.0.0")
ENVIRONMENT = os.getenv("ENVIRONMENT", "local")

BADGE_COLOURS = {
    "dev":   "#f59e0b",
    "prod":  "#10b981",
    "local": "#6366f1",
}
badge_colour = BADGE_COLOURS.get(ENVIRONMENT, "#64748b")


@app.route("/")
def index():
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>{APP_NAME}</title>
  <style>
    *, *::before, *::after {{ box-sizing: border-box; }}
    body {{
      margin: 0;
      min-height: 100vh;
      display: flex;
      align-items: center;
      justify-content: center;
      background: #f1f5f9;
      font-family: system-ui, sans-serif;
      color: #1e293b;
    }}
    .card {{
      background: #fff;
      border-radius: 12px;
      box-shadow: 0 4px 24px rgba(0,0,0,.08);
      padding: 2.5rem 3rem;
      min-width: 340px;
      text-align: center;
    }}
    h1 {{ margin: 0 0 1.5rem; font-size: 1.8rem; color: #0f172a; }}
    .row {{ display: flex; justify-content: space-between; margin: .6rem 0; font-size: 1rem; }}
    .label {{ color: #64748b; font-weight: 500; }}
    .badge {{
      display: inline-block;
      padding: .25em .75em;
      border-radius: 9999px;
      font-weight: 700;
      color: #fff;
      background: {badge_colour};
      letter-spacing: .05em;
      text-transform: uppercase;
      font-size: .85rem;
    }}
  </style>
</head>
<body>
  <div class="card">
    <h1>{APP_NAME}</h1>
    <div class="row"><span class="label">Version</span><span>{APP_VERSION}</span></div>
    <div class="row"><span class="label">Environment</span><span class="badge">{ENVIRONMENT}</span></div>
  </div>
</body>
</html>""", 200, {"Content-Type": "text/html"}


@app.route("/health")
def health():
    return jsonify(status="healthy", app=APP_NAME, version=APP_VERSION), 200


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000, debug=(ENVIRONMENT == "local"))
