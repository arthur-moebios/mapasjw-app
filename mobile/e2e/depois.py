#!/usr/bin/env python3
"""Depois do roteiro dentro do app: o que só dá para provar de fora dele.

1. Fechar o app gravando: no Android o registro continua sem a tela; no iPhone ele
   para e o app oferece continuar quando abre de novo.
2. Abrir o app sem internet: o login continua e volta a conversar quando há sinal.

Uso: depois.py ios|android <pasta de saída>
"""
import json
import os
import sys
import time
import urllib.request

PLATAFORMA, SAIDA = sys.argv[1], sys.argv[2]


def host(acao, **d):
    p = urllib.request.Request(f"http://127.0.0.1:8099/__host/{acao}", json.dumps(d).encode(), {"Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(p, timeout=90).read())


falhas = []


def conferir(nome, ok, detalhe=""):
    if not ok:
        falhas.append(nome)
    host("passo", nome=nome, ok=bool(ok), detalhe=str(detalhe))


IDA_E_VOLTA = [[0, 0], [420, 0], [420, 120], [0, 120], [0, 0], [420, 0], [420, 120], [0, 120], [0, 0]]

host("fase", valor="normal")
host("internet", ligada=True)
host("andar", velocidade=5, pontos=IDA_E_VOLTA)
time.sleep(5)
antes = host("recebidos")["total"]
host("fechar")
time.sleep(75)
depois = host("recebidos")
if PLATAFORMA == "android":
    conferir("com o app fechado o Android continua gravando", depois["total"] > antes, f"{depois['total'] - antes} pontos; serviço: {depois['servico']}")
host("primeiro-plano")
time.sleep(25)
host("foto", nome="20-aberto-depois-de-fechar")
voltou = host("pedidos")
conferir("reabrir não pede login", any("bootstrap" in p for p in voltou["lista"][-60:]), "")

# Sem internet ao abrir. Aqui o Android também encerra o serviço, como faz ao ficar sem memória.
host("parar")
host("fechar", forcar=True)
time.sleep(4)
host("internet", ligada=False)
host("primeiro-plano")
time.sleep(20)
host("foto", nome="21-aberto-sem-internet")
marco = host("pedidos")["total"]
host("internet", ligada=True)
time.sleep(50)
novos = host("pedidos", desde=marco)["lista"]
conferir("a internet volta e o app continua com o login", any("bootstrap" in p for p in novos), f"{len(novos)} pedidos")
host("foto", nome="22-internet-de-volta")

p = os.path.join(SAIDA, "resultado.json")
d = json.load(open(p, encoding="utf-8"))
d["passos"] += [{"nome": f, "ok": False} for f in falhas]
d["falhas"] = d.get("falhas", []) + falhas
d["ok"] = d["ok"] and not falhas
json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("depois:", "ok" if not falhas else falhas)
