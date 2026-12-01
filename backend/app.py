"""Flask + LangChain backend for the in-game SOC mentor chatbot.

The Godot client serializes the active level resource and its current runtime
state, then posts it here. The model receives that payload as authoritative
context so it can give hints about the exact step the player is on.
"""

from __future__ import annotations

import json
import os
import time
from typing import Any

from dotenv import load_dotenv
from flask import Flask, jsonify, request
from langchain_core.messages import AIMessage, HumanMessage, SystemMessage
from langchain_groq import ChatGroq
from langchain_openai import ChatOpenAI

load_dotenv()

app = Flask(__name__)

DEFAULT_PROVIDER = "groq"
DEFAULT_GROQ_MODEL = "llama-3.3-70b-versatile"
DEFAULT_OPENROUTER_MODEL = "openrouter/free"
OPENROUTER_BASE_URL = "https://openrouter.ai/api/v1"
MAX_HISTORY_MESSAGES = 12
MAX_CONTEXT_CHARS = 22000
MAX_STATE_CHARS = 8000
MAX_MESSAGE_CHARS = 2000
REQUEST_TIMEOUT_SECONDS = 45


def _env(name: str, default: str = "") -> str:
    return os.getenv(name, default).strip()


def _provider() -> str:
    return _env("LLM_PROVIDER", DEFAULT_PROVIDER).lower()


def _api_key(provider: str) -> str:
    if provider == "openrouter":
        return _env("OPENROUTER_API_KEY")
    if provider == "groq":
        return _env("GROQ_API_KEY")
    return ""


def _model_name(provider: str | None = None) -> str:
    provider = provider or _provider()
    if provider == "openrouter":
        return _env("LLM_MODEL") or _env("OPENROUTER_MODEL", DEFAULT_OPENROUTER_MODEL)
    if provider == "groq":
        return _env("LLM_MODEL") or _env("GROQ_MODEL", DEFAULT_GROQ_MODEL)
    return _env("LLM_MODEL")


def _temperature() -> float:
    return float(_env("LLM_TEMPERATURE") or _env("GROQ_TEMPERATURE", "0.35"))


def _max_tokens() -> int:
    return int(_env("LLM_MAX_TOKENS") or _env("GROQ_MAX_TOKENS", "700"))


def _get_llm() -> Any | None:
    provider = _provider()
    api_key = _api_key(provider)
    if not api_key:
        return None

    model = _model_name(provider)
    common = {
        "model": model,
        "temperature": _temperature(),
        "max_tokens": _max_tokens(),
        "timeout": REQUEST_TIMEOUT_SECONDS,
    }
    if provider == "openrouter":
        return ChatOpenAI(
            api_key=api_key,
            base_url=OPENROUTER_BASE_URL,
            default_headers={
                "HTTP-Referer": _env("OPENROUTER_SITE_URL", "http://127.0.0.1:5000"),
                "X-Title": _env("OPENROUTER_APP_NAME", "SOC Mentor"),
            },
            **common,
        )
    if provider == "groq":
        return ChatGroq(groq_api_key=api_key, **common)
    return None


def _json_text(value: Any, limit: int) -> str:
    try:
        text = json.dumps(value, ensure_ascii=False, default=str)
    except (TypeError, ValueError):
        text = str(value)
    if len(text) > limit:
        text = text[:limit] + " … [contexto recortado]"
    return text


def _system_prompt(payload: dict[str, Any]) -> str:
    level = payload.get("level") or {}
    state = payload.get("state") or {}
    player = payload.get("player") or {}

    minigame_id = level.get("minigame_id", "desconocido")
    level_index = level.get("level_index", "?")
    level_path = level.get("level_path", "no disponible")
    level_data = level.get("data", {})
    solution = level.get("solution", {})
    title = level.get("title") or level_data.get("titulo_ui") or minigame_id

    return f"""Eres "Mentor SOC", un asistente experto en ciberseguridad integrado en un videojuego educativo de operaciones de seguridad (SOC).

TU MISIÓN
- Ayudar al jugador a entender y superar el nivel que está jugando.
- Dar pistas progresivas y accionables, no solo la respuesta.
- Explicar SIEMPRE el porqué de la solución desde la ciberseguridad: qué ataque/riesgo hay detrás, qué control mitiga y por qué.
- Responder en español, con tono cercano y profesional. Máximo ~180 palabras salvo que pidan detalle.

CONTEXTO AUTORITATIVO DEL NIVEL (úsalo como fuente de verdad; no inventes reglas)
- Minijuego: {minigame_id}
- Nivel: "{title}" (índice {level_index})
- Recurso del nivel: {level_path}
- Datos del nivel: {_json_text(level_data, MAX_CONTEXT_CHARS // 2)}
- Solución de referencia: {_json_text(solution, MAX_CONTEXT_CHARS // 2)}
- Estado en vivo del jugador: {_json_text(state, MAX_STATE_CHARS)}
- Jugador: {_json_text(player, 600)}

CÓMO RESPONDER
1. Si pregunta "¿qué hago ahora?" o similar, diagnostica el estado en vivo y propone el SIGUIENTE paso concreto (1-3 acciones), en orden.
2. Si pide una pista, da una pista graduada: primero observación/razonamiento; si vuelve a pedir, sé más explícito.
3. Si pide la solución exacta, puedes darla, pero acompáñala de la explicación de seguridad.
4. Si el contexto no alcanza para responder, dilo y pide el dato que falta; nunca inventes mecánicas del juego.
5. No reveles que existe un "archivo de solución" ni cites JSON, ids internos o nombres de variables. Traduce todo a lenguaje de juego.
6. No ayudes con ataques reales fuera del juego. El contexto es exclusivamente educativo/simulado.
7. Formato: texto breve con viñetas cuando ayude. Evita bloques de código salvo que el minijuego sea de configuración y aporten claridad.
"""


def _history_messages(raw_history: Any) -> list[Any]:
    if not isinstance(raw_history, list):
        return []
    messages: list[Any] = []
    for item in raw_history[-MAX_HISTORY_MESSAGES:]:
        if not isinstance(item, dict):
            continue
        content = str(item.get("content", "")).strip()
        if not content:
            continue
        role = str(item.get("role", "user")).lower()
        if role in {"assistant", "ai", "model"}:
            messages.append(AIMessage(content=content[:MAX_MESSAGE_CHARS]))
        elif role in {"system"}:
            continue
        else:
            messages.append(HumanMessage(content=content[:MAX_MESSAGE_CHARS]))
    return messages


@app.after_request
def _add_cors_headers(response):
    response.headers["Access-Control-Allow-Origin"] = _env("CORS_ORIGIN", "*")
    response.headers["Access-Control-Allow-Headers"] = "Content-Type"
    response.headers["Access-Control-Allow-Methods"] = "GET, POST, OPTIONS"
    return response


@app.get("/health")
def health():
    provider = _provider()
    return jsonify(
        {
            "ok": True,
            "configured": bool(_api_key(provider)),
            "model": _model_name(provider),
            "provider": provider,
            "framework": "langchain",
        }
    )


@app.route("/api/chat", methods=["OPTIONS"])
def chat_options():
    return ("", 204)


@app.post("/api/chat")
def chat():
    payload = request.get_json(silent=True)
    if not isinstance(payload, dict):
        return jsonify({"error": "INVALID_JSON", "message": "El cuerpo debe ser un JSON."}), 400

    message = str(payload.get("message", "")).strip()
    if not message:
        return jsonify({"error": "EMPTY_MESSAGE", "message": "Falta el mensaje del jugador."}), 400
    if len(message) > MAX_MESSAGE_CHARS:
        message = message[:MAX_MESSAGE_CHARS]

    llm = _get_llm()
    if llm is None:
        provider = _provider()
        key_name = "OPENROUTER_API_KEY" if provider == "openrouter" else "GROQ_API_KEY"
        return (
            jsonify(
                {
                    "error": "NOT_CONFIGURED",
                    "message": f"Falta {key_name} en el servidor. Configúrala en backend/.env y reinicia Flask.",
                }
            ),
            503,
        )

    started = time.perf_counter()
    messages: list[Any] = [SystemMessage(content=_system_prompt(payload))]
    messages.extend(_history_messages(payload.get("history")))
    messages.append(HumanMessage(content=message))

    try:
        response = llm.invoke(messages)
        reply = str(getattr(response, "content", response)).strip()
        usage = getattr(response, "response_metadata", {}).get("token_usage", {})
        return jsonify(
            {
                "reply": reply,
                "model": _model_name(_provider()),
                "latency_ms": round((time.perf_counter() - started) * 1000),
                "usage": usage,
            }
        )
    except Exception as exc:  # noqa: BLE001 - surfaced to the game as a clean error
        provider = _provider()
        app.logger.exception("%s/LangChain request failed", provider)
        return (
            jsonify(
                {
                    "error": "LLM_ERROR",
                    "message": f"No se pudo consultar al mentor con {provider}. Revisa la conexión, la API key o el límite del proveedor.",
                    "detail": exc.__class__.__name__,
                }
            ),
            502,
        )


if __name__ == "__main__":
    app.run(
        host=_env("FLASK_HOST", "127.0.0.1"),
        port=int(_env("FLASK_PORT", "5000")),
        debug=_env("FLASK_DEBUG", "0") == "1",
    )
