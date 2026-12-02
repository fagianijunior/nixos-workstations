#!/usr/bin/env python3
"""Hook on-modify: reflete no ClickUp (via n8n) alteracoes de tasks com clickup_id.
  update   mudou descricao, prazo ou prioridade (nao vale para cards `Ticket#`,
           onde o Zammad manda)
  comment  annotation nova vira comentario no card (vale tambem para `Ticket#`).
           Quando o clickup_id acaba de ser gravado (card recem-criado pelo hook
           on-exit.clickup-create), envia de uma vez as annotations que ja existiam.
Annotations de tasks vindas do sync ClickUp -> TaskWarrior (tag `clickup`) criadas
ate INITIAL_ANNOTATION_WINDOW_S segundos apos a task sao o resumo automatico do
proprio card e nao sao enviadas.
A criacao do card e do hook on-exit.clickup-create.
Contrato on-modify: stdin = task antes e depois (JSON, 1 por linha); stdout = JSON
da task depois (obrigatorio, primeiro). NUNCA bloqueia o `task`; exit 0.
Configuracao (opcional): CLICKUP_SYNC_WEBHOOK
  (default: https://n8n.fagiani.com.br/webhook/f96fe495-3ebd-443d-a772-a2c10ca862ca)
  CLICKUP_SYNC_TOKEN_FILE: arquivo com o token do Header Auth do webhook
  (default: ~/.config/n8n-webhook/token; cabecalho X-Webhook-Token)
"""
import json
import os
import sys
import urllib.request
from datetime import datetime, timezone

WEBHOOK_URL = os.environ.get(
    "CLICKUP_SYNC_WEBHOOK",
    "https://n8n.fagiani.com.br/webhook/f96fe495-3ebd-443d-a772-a2c10ca862ca",
)
TOKEN_FILE = os.path.expanduser(
    os.environ.get("CLICKUP_SYNC_TOKEN_FILE", "~/.config/n8n-webhook/token")
)
TIMEOUT_S = 5
ZAMMAD_PREFIX = "Ticket#"
FIELDS = ("description", "due", "priority")
INITIAL_ANNOTATION_WINDOW_S = 120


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
    print(f"[clickup-update] {msg}", file=sys.stderr)


def parse_ts(value):
    return datetime.strptime(value, "%Y%m%dT%H%M%SZ").replace(tzinfo=timezone.utc)


def new_annotations(old, new):
    """Annotations de `new` que nao existiam em `old` (sem as do resumo automatico)."""
    # Sem clickup_id no `old`, nada foi enviado ainda: todas as annotations valem.
    seen = set() if not old.get("clickup_id") else {
        (a.get("entry"), a.get("description"))
        for a in old.get("annotations") or []
    }
    from_sync = "clickup" in (new.get("tags") or [])
    created = parse_ts(new["entry"]) if new.get("entry") else None
    out = []
    for a in new.get("annotations") or []:
        text = (a.get("description") or "").strip()
        if not text or not a.get("entry") or (a.get("entry"), a.get("description")) in seen:
            continue
        at = parse_ts(a["entry"])
        if from_sync and created and (at - created).total_seconds() <= INITIAL_ANNOTATION_WINDOW_S:
            continue
        out.append({"entry": int(at.timestamp() * 1000), "description": text})
    return out


def post(payload):
    req = urllib.request.Request(
        WEBHOOK_URL,
        data=json.dumps(payload).encode("utf-8"),
        headers=headers(),
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=TIMEOUT_S) as resp:
        return resp.status


def main():
    old = json.loads(sys.stdin.readline())
    new = json.loads(sys.stdin.readline())
    print(json.dumps(new))
    sys.stdout.flush()

    clickup_id = new.get("clickup_id")
    if not clickup_id or new.get("status") == "deleted":
        return

    # Annotation nova -> comentario. Se o clickup_id acabou de ser gravado, `old`
    # nao tem o id e as annotations que ja existiam seguem juntas.
    anns = new_annotations(old, new)
    if anns:
        status = post({"event": "comment", "clickupId": clickup_id, "annotations": anns})
        warn(f"{len(anns)} comentario(s) enviado(s) ao n8n (HTTP {status})")

    if not old.get("clickup_id") or new.get("status") != "pending":
        return
    if (new.get("description") or "").startswith(ZAMMAD_PREFIX):
        return
    changed = [f for f in FIELDS if old.get(f) != new.get(f)]
    if not changed:
        return
    status = post({
        "event": "update",
        "clickupId": clickup_id,
        "changed": changed,
        "description": new.get("description", ""),
        "priority": new.get("priority"),
        "due": new.get("due"),
    })
    warn(f"atualizacao ({', '.join(changed)}) enviada ao n8n (HTTP {status})")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:  # noqa: BLE001
        warn(f"erro: {exc}")
    sys.exit(0)
