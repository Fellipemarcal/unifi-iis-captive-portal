"""
Portal de Visitantes (captive portal) — Maystar
Substitui o antigo IIS (index.html + authorize.ashx + web.config).

Fluxo: o UniFi redireciona o visitante para /guest/s/<site>/?id=<MAC>&ap=...&url=...
A página pede nome e setor e chama POST /authorize, que entra na controladora UniFi
e libera o MAC do visitante pelo tempo configurado.

Configuração por variáveis de ambiente (nada de senha no código):
  UNIFI_URL         padrão https://192.168.1.254
  UNIFI_USER        usuário da controladora (obrigatório)
  UNIFI_PASSWORD    senha da controladora (obrigatório)
  UNIFI_SITE        padrão default
  TEMPO_MINUTOS     padrão 60
  UNIFI_VERIFY_TLS  1 para validar o certificado (padrão 0: a controladora usa certificado próprio)
"""
import logging
import os
import re

import requests
import urllib3
from fastapi import FastAPI, Request
from fastapi.responses import FileResponse, JSONResponse

UNIFI_URL = os.environ.get("UNIFI_URL", "https://192.168.1.254").rstrip("/")
UNIFI_USER = os.environ.get("UNIFI_USER", "")
UNIFI_PASSWORD = os.environ.get("UNIFI_PASSWORD", "")
UNIFI_SITE = os.environ.get("UNIFI_SITE", "default")
TEMPO_MINUTOS = int(os.environ.get("TEMPO_MINUTOS", "60"))
VERIFY_TLS = os.environ.get("UNIFI_VERIFY_TLS", "0") == "1"
if not VERIFY_TLS:
    urllib3.disable_warnings(urllib3.exceptions.InsecureRequestWarning)

PASTA = os.path.dirname(os.path.abspath(__file__))
log = logging.getLogger("visitantes")
logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")

app = FastAPI(title="Portal de Visitantes - Maystar", docs_url=None, redoc_url=None, openapi_url=None)


def _pagina():
    return FileResponse(os.path.join(PASTA, "index.html"), media_type="text/html")


@app.get("/")
def raiz():
    return _pagina()


@app.get("/guest/{caminho:path}")
def pagina_guest(caminho: str):
    """O UniFi chama /guest/s/<site>/?id=... — serve sempre a mesma página (equivale ao rewrite do web.config)."""
    return _pagina()


def _resp(sucesso: bool, mensagem: str):
    return JSONResponse({"success": sucesso, "message": mensagem})


@app.post("/authorize")
async def autorizar(request: Request):
    try:
        payload = await request.json()
    except Exception:
        return _resp(False, "JSON invalido recebido no servidor.")
    if not isinstance(payload, dict) or "mac" not in payload:
        return _resp(False, "MAC address nao encontrado no payload.")

    mac_limpo = re.sub(r"[^a-f0-9]", "", str(payload.get("mac") or "").lower())
    if len(mac_limpo) != 12:
        return _resp(False, "MAC address invalido.")
    mac = ":".join(mac_limpo[i:i + 2] for i in range(0, 12, 2))

    if not UNIFI_USER or not UNIFI_PASSWORD:
        log.error("UNIFI_USER/UNIFI_PASSWORD nao configurados")
        return _resp(False, "Servico nao configurado. Procure a TI.")

    try:
        sessao = requests.Session()
        login = sessao.post(f"{UNIFI_URL}/api/auth/login",
                            json={"username": UNIFI_USER, "password": UNIFI_PASSWORD},
                            verify=VERIFY_TLS, timeout=10)
        csrf = login.headers.get("X-CSRF-Token")
        if login.status_code != 200 or not csrf:
            log.error("Login no UniFi falhou: HTTP %s", login.status_code)
            return _resp(False, "CSRF token nao obtido da controladora.")

        r = sessao.post(
            f"{UNIFI_URL}/proxy/network/api/s/{UNIFI_SITE}/cmd/stamgr",
            json={"cmd": "authorize-guest", "mac": mac, "minutes": TEMPO_MINUTOS},
            headers={"X-Csrf-Token": csrf, "X-Requested-With": "XMLHttpRequest"},
            verify=VERIFY_TLS, timeout=10)
        ok = False
        try:
            ok = r.json().get("meta", {}).get("rc") == "ok"
        except Exception:
            ok = '"rc":"ok"' in r.text
        if ok:
            log.info("Acesso liberado: %s (%s min) nome=%r setor=%r", mac, TEMPO_MINUTOS,
                     str(payload.get("nome") or "")[:80], str(payload.get("setor") or "")[:40])
            return _resp(True, "Acesso liberado com sucesso.")
        log.error("UniFi recusou a liberacao de %s: %s", mac, r.text[:300])
        return _resp(False, "Nao foi possivel liberar o acesso. Procure a TI.")
    except requests.RequestException as e:
        log.error("Erro falando com o UniFi: %s", e)
        return _resp(False, "Erro de comunicacao com a controladora.")
