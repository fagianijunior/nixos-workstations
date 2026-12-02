#!/usr/bin/env python3
"""Hook on-exit: cria no ClickUp (via n8n) as tasks novas com +work.
Criterio (todos): tag `work`, UDA `client` preenchido, sem `clickup_id`, status
pending e descricao que NAO comeca com `Ticket#` (cards do Zammad ja existem no
ClickUp). O n8n acha a List pelo nome do cliente, cria o card e grava o
clickup_id de volta na task (task modify clickup_id:...).
Usa on-exit (e nao on-add) porque ele roda DEPOIS de a task ser gravada, entao o
n8n consegue dar `task <uuid> modify`. Cobre tambem o caso de o `client` ser
preenchido depois (task modify), pois recebe toda task alterada no comando.
Contrato on-exit: stdin = uma task JSON por linha (estado final); stdout = texto
mostrado ao usuario; exit 0. NUNCA falha o `task`: erros viram aviso no stderr.
Configuracao (opcional): CLICKUP_SYNC_WEBHOOK
  (default: https://n8n.fagiani.com.br/webhook/f96fe495-3ebd-443d-a772-a2c10ca862ca)
  CLICKUP_SYNC_TOKEN_FILE: arquivo com o token do Header Auth do webhook
  (default: ~/.config/n8n-webhook/token; cabecalho X-Webhook-Token)
"""
import json
import os
import sys
import urllib.request

WEBHOOK_URL = os.environ.get(
    "CLICKUP_SYNC_WEBHOOK",
    "https://n8n.fagiani.com.br/webhook/f96fe495-3ebd-443d-a772-a2c10ca862ca",
)
TOKEN_FILE = os.path.expanduser(
    os.environ.get("CLICKUP_SYNC_TOKEN_FILE", "~/.config/n8n-webhook/token")
)
TIMEOUT_S = 5
ZAMMAD_PREFIX = "Ticket#"


def headers():
    # User-Agent proprio: a Cloudflare costuma bloquear o padrao "Python-urllib".
    h = {"Content-Type": "application/json", "User-Agent": "taskwarrior-hook/1.0"}
    try:
        with open(TOKEN_FILE) as fh:
            h["X-Webhook-Token"] = fh.read().strip()
    except OSError:
        pass  # sem token: o n8n vai responder 403 e o aviso aparece no stderr
    return h
def warn(msg):
    print(f"[clickup-create] {msg}", file=sys.stderr)


def eligible(t):
    return (
        t.get("status") == "pending"
        and "work" in (t.get("tags") or [])
        and (t.get("client") or "").strip() != ""
        and not t.get("clickup_id")
        and not (t.get("description") or "").startswith(ZAMMAD_PREFIX)
    )


def send(task):
    payload = {
        "event": "create",
        "uuid": task.get("uuid"),
        "description": task.get("description", ""),
        "client": task["client"].strip(),
        "priority": task.get("priority"),
        "due": task.get("due"),  # 20260506T120000Z (UTC)
    }
    req = urllib.request.Request(
        WEBHOOK_URL,
        data=json.dumps(payload).encode("utf-8"),
        headers=headers(),
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=TIMEOUT_S) as resp:
        warn(f"card solicitado ao n8n para '{payload['description']}' (HTTP {resp.status})")


def main():
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            task = json.loads(line)
            if eligible(task):
                send(task)
        except Exception as exc:  # noqa: BLE001
            warn(f"erro: {exc}")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:  # noqa: BLE001
        warn(f"erro: {exc}")
    sys.exit(0)
