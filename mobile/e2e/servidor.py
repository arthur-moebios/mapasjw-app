#!/usr/bin/env python3
"""Servidor dos testes de ponta a ponta do app (iPhone simulado e Android emulado).

Faz duas coisas na mesma porta:
1. responde a API móvel com dados FICTÍCIOS (/api/mobile/...), guardando o que o app envia;
2. comanda o aparelho a pedido do teste (/__host/...): foto da tela, posição do GPS,
   caminhada, segundo plano, corte da internet.

Uso: servidor.py ios|android <udid ou serial> <pasta de saída>
"""
import datetime
import json
import math
import os
import re
import struct
import subprocess
import sys
import threading
import time
import zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

PLATAFORMA, APARELHO, SAIDA = sys.argv[1], sys.argv[2], sys.argv[3]
APP = "br.com.mapasjw.cartas"
PORTA = 8099
os.makedirs(SAIDA, exist_ok=True)

# Quadras fictícias em volta de um ponto qualquer (não é território de ninguém).
LAT0, LNG0 = -15.79000, -47.89000
M_LAT, M_LNG = 1 / 110540.0, 1 / (111320.0 * math.cos(math.radians(LAT0)))


def ponto(leste, norte):
    return [round(LAT0 + norte * M_LAT, 7), round(LNG0 + leste * M_LNG, 7)]


def linha(x1, y1, x2, y2, passo=25):
    n = max(1, int(math.hypot(x2 - x1, y2 - y1) / passo))
    return [ponto(x1 + (x2 - x1) * i / n, y1 + (y2 - y1) * i / n) for i in range(n + 1)]


RUAS = {
    11: [("Rua das Flores", linha(0, 0, 420, 0)), ("Rua do Sol", linha(0, 120, 420, 120)), ("Travessa Azul", linha(200, 0, 200, 120))],
    12: [("Rua dos Pinheiros", linha(0, 260, 420, 260)), ("Rua da Paz", linha(0, 380, 420, 380))],
    13: [("Avenida Central", linha(-160, -60, -160, 420)), ("Rua Nova", linha(-160, 200, 0, 200))],
}
CARTOES = {
    11: {"code": "1.001", "name": "Vila Nova, Rua das Flores, Rua do Sol e Travessa Azul", "group": "Grupo 1"},
    12: {"code": "1.002", "name": "Vila Nova, Rua dos Pinheiros e Rua da Paz", "group": "Grupo 1"},
    13: {"code": "1.003", "name": "Vila Nova, Avenida Central e Rua Nova", "group": "Grupo 2"},
}

TRAVA = threading.Lock()
ESTADO = {"offline": False, "erro": None, "pontos": [], "pedidos": [], "gravacoes": [], "resultado": None, "passos": [], "fase": "roteiro"}
AGORA = {}  # última posição mandada para o aparelho
MARCADOS = []  # pontos criados pelo app com "Marcar aqui"
AQUI = {}  # ruas marcadas no Meu grupo: {cartao: {"ruas": [...], "trechos": [...]}}
QR_DO_CARTAO = "https://exemplo.com/tr/cartao-ficticio"  # o que está escrito em qr-cartao.png
CAMINHADA = {"parar": threading.Event(), "thread": None}


def rodar(*args, **kw):
    return subprocess.run(args, capture_output=True, timeout=60, **kw)


def adb(*args):
    return rodar("adb", "-s", APARELHO, *args)


def registrar(texto):
    linha_log = f"{datetime.datetime.now():%H:%M:%S} {texto}"
    print(linha_log, flush=True)
    with open(os.path.join(SAIDA, "servidor.log"), "a", encoding="utf-8") as f:
        f.write(linha_log + "\n")


# ------------------------------------------------------------------ aparelho


def foto(nome):
    destino = os.path.join(SAIDA, re.sub(r"[^a-z0-9_-]", "-", nome.lower()) + ".png")
    if PLATAFORMA == "ios":
        rodar("xcrun", "simctl", "io", APARELHO, "screenshot", destino)
    else:
        r = adb("exec-out", "screencap", "-p")
        with open(destino, "wb") as f:
            f.write(r.stdout)
    return destino


def posicionar(lat, lng):
    AGORA.update(lat=lat, lng=lng)
    if PLATAFORMA == "ios":
        rodar("xcrun", "simctl", "location", APARELHO, "set", f"{lat},{lng}")
    else:
        adb("emu", "geo", "fix", str(lng), str(lat))


def andar(pontos, velocidade):
    """Anda pelos pontos, um passo por segundo (mesma lógica nas duas plataformas)."""
    CAMINHADA["parar"].set()
    if CAMINHADA["thread"]:
        CAMINHADA["thread"].join(timeout=5)
    parar = threading.Event()
    CAMINHADA["parar"] = parar

    def passo_a_passo():
        for a, b in zip(pontos, pontos[1:]):
            dx, dy = (b[1] - a[1]) / M_LNG, (b[0] - a[0]) / M_LAT
            n = max(1, int(math.hypot(dx, dy) / velocidade))
            for i in range(n):
                if parar.is_set():
                    return
                posicionar(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n)
                time.sleep(1)
        posicionar(*pontos[-1])

    CAMINHADA["thread"] = threading.Thread(target=passo_a_passo, daemon=True)
    CAMINHADA["thread"].start()


def segundo_plano():
    if PLATAFORMA == "ios":
        rodar("xcrun", "simctl", "launch", APARELHO, "com.apple.Preferences")
    else:
        adb("shell", "input", "keyevent", "KEYCODE_HOME")


def primeiro_plano():
    if PLATAFORMA == "ios":
        rodar("xcrun", "simctl", "launch", APARELHO, APP)
    else:
        adb("shell", "am", "start", "-n", f"{APP}/.MainActivity")


def fechar(forcar=False):
    """Como a pessoa fecha: Android tira da lista de recentes; iPhone encerra o processo. [forcar] encerra tudo no Android."""
    if PLATAFORMA == "ios":
        rodar("xcrun", "simctl", "terminate", APARELHO, APP)
        return
    if forcar:
        adb("shell", "am", "force-stop", APP)
        return
    adb("shell", "input", "keyevent", "KEYCODE_HOME")
    time.sleep(2)
    adb("shell", "input", "keyevent", "KEYCODE_APP_SWITCH")
    time.sleep(3)
    foto("recentes")
    adb("shell", "input", "swipe", "540", "1300", "540", "150", "180")
    time.sleep(3)
    adb("shell", "input", "keyevent", "KEYCODE_HOME")


def vigiar_leitor():
    """Android: espera o leitor de QR do Google abrir por cima do app, fotografa e dá tempo de ele ler o QR da cena.

    Com o leitor aberto o app não desenha, então quem acompanha é o servidor. Se nada for lido, fecha o leitor.
    """
    ESTADO["leitor"] = leitor = {"abriu": False, "leu": False, "fim": False, "tela": ""}

    def na_frente():
        r = adb("shell", "dumpsys", "activity", "activities").stdout.decode("utf-8", "ignore")
        return next((linha.strip() for linha in r.split("\n") if "ResumedActivity" in linha), "")

    def acompanhar():
        fim = time.time() + 100
        while time.time() < fim and not leitor["abriu"]:
            leitor["tela"] = na_frente()
            leitor["abriu"] = "com.google.android.gms" in leitor["tela"]
            time.sleep(1)
        if leitor["abriu"]:
            fim = time.time() + 40
            time.sleep(2)
            foto("qr-leitor")
            while time.time() < fim and "com.google.android.gms" in na_frente():
                time.sleep(1)
            if "com.google.android.gms" in na_frente():
                foto("qr-leitor-sem-ler")
                adb("shell", "input", "keyevent", "KEYCODE_BACK")
            time.sleep(4)
        leitor["leu"] = ESTADO.get("qr") == QR_DO_CARTAO
        registrar(f"leitor de QR: {leitor}")
        leitor["fim"] = True

    threading.Thread(target=acompanhar, daemon=True).start()


def servico_ativo():
    """Android: há serviço de localização em primeiro plano? iOS: não se aplica."""
    if PLATAFORMA == "ios":
        return None
    r = adb("shell", "dumpsys", "activity", "services", APP).stdout.decode("utf-8", "ignore")
    return "isForeground=true" in r


# ------------------------------------------------------------------ dados


def hoje(dias=0):
    return (datetime.date.today() + datetime.timedelta(days=dias)).isoformat()


def dia_curto(dias=0):
    d = datetime.date.today() + datetime.timedelta(days=dias)
    return f"{d:%d/%m}"


def resumo_cartao(cid):
    c = CARTOES[cid]
    return {
        "id": cid, "code": c["code"], "name": c["name"], "description": "", "neighborhood": "Vila Nova", "group": c["group"],
        "streets_count": len(RUAS[cid]), "entrances_count": 1, "street_names": [n for n, _ in RUAS[cid]],
        "street_lines": [{"name": n, "coordinates": [[lng, lat] for lat, lng in ln]} for n, ln in RUAS[cid]],
        "origin_territory_id": 1, "origin_territory_code": "T1", "origin_territory_name": "Vila Nova",
        "status": {"key": "em_andamento", "label": "Em andamento"} if cid == 11 else {"key": "concluido", "label": "Concluído"} if cid == 12 else {"key": "pendente", "label": "Não trabalhado"},
        "meters": 420 * len(RUAS[cid]), "last_worked_at": hoje(-6) if cid != 13 else None, "started_at": hoje(-13) if cid == 11 else None, "completed_at": hoje(-6) if cid == 12 else None,
    }


def permissoes():
    chaves = """can_view_territories can_view_street_cards can_manage_territory_cards can_view_field_outings can_record_routes
    can_manage_field_outings can_manage_field_locations can_manage_territory_designations can_view_field_view can_view_people
    can_view_attendance can_view_letters can_update_letter_status can_view_programacoes can_view_cart can_manage_cart""".split()
    return {k: True for k in chaves}


def bootstrap():
    return {
        "user": {"id": 1, "name": "Ana Lima", "email": "ana@exemplo.com", "photo_url": None},
        "is_superadmin": False, **permissoes(), "has_my_cart_day": True,
        "my_cart_day": {"first_name": "Ana", "has_shift_today": False, "next_shift": {"date": hoje(1), "start": "08:30", "end": "10:30", "spot": "Praça Central"}},
        "my_groups": [{"id": 1, "name": "Grupo 1"}],
        "selected_congregation_id": 1,
        "congregations": [{"id": 1, "name": "Vila Nova", "slug": "vila-nova", "circuit": "XX-01", "city": "Cidade Exemplo"}],
    }


LOCAIS = [
    {"id": 1, "name": "Praça Central", "address": "Rua das Flores, 10", "reference": "Em frente à banca", "lat": ponto(0, 0)[0], "lng": ponto(0, 0)[1], "maps_url": None, "active": True, "is_online": False},
    {"id": 2, "name": "Salão do Reino", "address": "Rua Nova, 50", "reference": "", "lat": ponto(-80, 200)[0], "lng": ponto(-80, 200)[1], "maps_url": None, "active": True, "is_online": False},
]


def saida(sid, dias, hora, local, dirigente):
    return {
        "id": sid, "date": hoje(dias), "time": hora, "leader": dirigente,
        "situation": {"slug": "pendente", "label": "Pendente"}, "location": LOCAIS[local], "location_id": LOCAIS[local]["id"], "groups": [{"id": 1, "name": "Grupo 1"}], "all_groups": False,
        "territory_cards": [], "street_points": [], "informational": False, "notes": "",
    }


def folha():
    """PNG simples no lugar da folha da programação: faixa verde e linhas."""
    largura, altura = 600, 420
    linha = lambda cor: b"\0" + bytes(cor) * largura
    corpo = b"".join(linha((15, 92, 74) if y < 70 else (223, 231, 228) if y % 70 < 2 else (255, 255, 255)) for y in range(altura))
    parte = lambda tipo, dados: struct.pack(">I", len(dados)) + tipo + dados + struct.pack(">I", zlib.crc32(tipo + dados))
    return b"\x89PNG\r\n\x1a\n" + parte(b"IHDR", struct.pack(">IIBBBBB", largura, altura, 8, 2, 0, 0, 0)) + parte(b"IDAT", zlib.compress(corpo)) + parte(b"IEND", b"")


def segmentos(cid, nome):
    return [t for t in AQUI.get(cid, {}).get("trechos", []) if t["street"] == nome]


def meu_grupo(ver=None):
    ver = ver or "s:101"
    cartoes, total, aqui = [], 0, 0
    for cid in (11, 12):
        ruas = []
        for nome, ln in RUAS[cid]:
            marcada = nome in AQUI.get(cid, {}).get("ruas", [])
            antes = nome == "Rua do Sol" and not marcada
            seg = segmentos(cid, nome)
            total += 1
            aqui += 1 if marcada else 0
            ruas.append({"name": nome, "key": nome.lower(), "lines": [ln], "state": "here" if marcada else "before" if antes else "none", "date": dia_curto(-7) if antes else None,
                         "locked": False, "partial": bool(seg) and not marcada, "segments": seg})
        cartoes.append({"id": cid, "code": CARTOES[cid]["code"], "name": CARTOES[cid]["name"], "completed": False, "locked": False,
                        "missing": sum(1 for r in ruas if r["state"] == "none"), "note": AQUI.get(cid, {}).get("note"), "streets": ruas})
    feitas = sum(1 for c in cartoes for r in c["streets"] if r["state"] != "none")
    return {
        "groups": [{"id": 1, "name": "Grupo 1"}], "group": {"id": 1, "name": "Grupo 1"},
        "options": [{"value": "s:101", "date": hoje(-6), "label": f"Domingo, {dia_curto(-6)}", "detail": "09:00 · Praça Central", "by_outing": True},
                    {"value": f"d:{hoje(-13)}", "date": hoje(-13), "label": f"Domingo, {dia_curto(-13)}", "detail": "Sem saída cadastrada", "by_outing": False}],
        "selected": ver, "summary": {"streets": total, "here": aqui, "done": feitas, "cards": 2, "completed": 0, "percent": round(feitas * 100 / total)}, "cards": cartoes,
    }


ICONES = {
    "territorios": '<path d="M4 6h16v12H4z"></path><path d="m4 7 8 5 8-5"></path>',
    "casa": '<path d="m3 10 9-7 9 7v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z"></path><path d="M9 21v-7h6v7"></path>',
    "carrinho": '<circle cx="9" cy="20" r="1"></circle><circle cx="18" cy="20" r="1"></circle><path d="M2 3h2l2.2 11.2a2 2 0 0 0 2 1.6h8.6a2 2 0 0 0 2-1.6L22 7H5"></path>',
    "reunioes": '<rect x="3" y="4" width="18" height="18" rx="2"></rect><path d="M16 2v4M8 2v4M3 10h18"></path>',
    "campo": '<path d="M12 22s7-6.2 7-12a7 7 0 1 0-14 0c0 5.8 7 12 7 12Z"></path><circle cx="12" cy="10" r="2.6"></circle>',
    "pessoas": '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"></path><circle cx="9" cy="7" r="4"></circle>',
}


def secao(rotulo, rota, **params):
    q = "&".join(f"{k}={v}" for k, v in params.items())
    return {"label": rotulo, "route": rota, "params": params, "url": f"https://exemplo.com/{rota.replace('.', '/')}" + (f"?{q}" if q else "")}


def modulo(chave, rotulo, descricao, rota, grupos):
    return {"key": chave, "label": rotulo, "description": descricao, "icon": ICONES.get(chave, ICONES["casa"]), **{k: v for k, v in secao(rotulo, rota).items() if k != "label"},
            "groups": [{"title": t, "sections": s} for t, s in grupos]}


def casca():
    return {
        "version": 1, "profile": "Administrador", "has_pending": True, "links": {"panel": None, "whatsapp": "https://exemplo.com/whatsapp"},
        "blocks": [
            {"key": "modulos", "label": "Módulos", "modules": [
                modulo("territorios", "Cartas", "Territórios, mapa e designações", "cartas.index", [
                    ("Operação", [secao("Condomínios", "cartas.index"), secao("Mapa", "cartas.map"), secao("Designados", "cartas.designacoes.designados")]),
                    ("Planejamento", [secao("Designar", "cartas.designacoes.index")]), ("Relatórios", [secao("Estatísticas", "cartas.stats")])]),
                modulo("casa", "Casa em casa", "Cartões de rua e saídas", "cartas.cec.cartoes.index", [
                    ("Visão geral", [secao("Em aberto", "cartas.cec.aberto"), secao("Conciliação", "cartas.cec.conciliacao")]),
                    ("Operação", [secao("Cartões", "cartas.cec.ruas.index"), secao("Mapa", "cartas.cec.mapa")]),
                    ("Planejamento", [secao("Calendário", "cartas.cec.calendario"), secao("Saídas", "cartas.cec.saidas.index"), secao("Grupos", "cartas.cec.grupos.index")]),
                    ("Relatórios", [secao("S-13-T", "cartas.cec.s13"), secao("Exportar programação", "cartas.cec.exportar"), secao("Cobertura", "cartas.cobertura.cec")]),
                    ("Ajustes", [secao("Locais", "cartas.cec.locais.index"), secao("Pontos", "cartas.cec.pontos.index")])]),
                modulo("carrinho", "Carrinho", "Turnos, petições e escala", "cartas.tpl.index", [
                    ("Visão geral", [secao("Calendário", "cartas.tpl.index")]), ("Planejamento", [secao("Escala automática", "cartas.tpl.escala.index")])]),
                modulo("reunioes", "Reuniões", "Programações e assistência", "cartas.prog.index", [
                    (None, [secao("Reuniões", "cartas.prog.index"), secao("Assistência", "cartas.assistencia.index")])]),
                modulo("campo", "Campo", "Saídas da semana", "cartas.campo", [])]},
            {"key": "congregacao", "label": "Congregação", "modules": [
                modulo("pessoas", "Pessoas", "Cadastros, convites e perfis", "cartas.users.index", [(None, [secao("Pessoas", "cartas.pessoas.index"), secao("Convites", "cartas.invitations.index")])])]}],
        "actions": [{"module": "casa", "label": "Casa em casa", "items": [secao("Nova saída de campo", "cartas.cec.saidas.index"), secao("Novo local", "cartas.cec.locais.index")]},
                    {"module": "carrinho", "label": "Carrinho", "items": [secao("Designar por dia", "cartas.tpl.designar.dia")]}],
        "bar": {"center": "novo", "slot": "pendencias"},
    }


def pendencias():
    itens = [
        {"source": "sem_dupla", "module": "Carrinho", "module_key": "carrinho", "tone": "amber", "title": "Turno sem dupla · Praça Central", "detail": f"Amanhã, {dia_curto(1)} · 08:30–10:30 · Bruno Reis",
         "date": hoje(1), "icon": ICONES["pessoas"], **{k: v for k, v in secao("", "cartas.tpl.designar.dia", dia=hoje(1)).items() if k != "label"}},
        {"source": "pedido_acesso", "module": "Pessoas", "module_key": "pessoas", "tone": "blue", "title": "Pedido de acesso · Clara Souza", "detail": "Aguardando decisão desde ontem",
         "date": None, "icon": ICONES["pessoas"], **{k: v for k, v in secao("", "cartas.pessoas.index", filtro="pedidos").items() if k != "label"}}]
    return {"total": 2, "modules": [{"key": "carrinho", "label": "Carrinho", "count": 1}, {"key": "pessoas", "label": "Pessoas", "count": 1}], "items": itens}


def inicio():
    p = pendencias()
    return {
        "greeting": "Bom dia", "first_name": "Ana", "date_label": f"Hoje, {dia_curto()}", "manager": True, "pending": {"total": p["total"], "items": p["items"]},
        "today": [{"time": "09:00", "title": "Sua saída · Praça Central", "detail": "Dirigente: Ana Lima", "type": "Campo", "past": False, "empty": False, "mine": True, **{k: v for k, v in secao("", "cartas.cec.saidas.index").items() if k != "label"}},
                  {"time": "19:30", "title": "Reunião do meio de semana", "detail": "12 partes · 18 designações", "type": "Reuniões", "past": False, "empty": False, **{k: v for k, v in secao("", "cartas.prog.index").items() if k != "label"}}],
        "cards": [{"key": "casa", "module": "Casa em casa", "number": "3", "caption": "cartões em aberto", **{k: v for k, v in secao("", "cartas.cec.aberto").items() if k != "label"}},
                  {"key": "carrinho", "module": "Carrinho", "number": "8/12", "caption": "turnos com alguém, nos próximos 7 dias", **{k: v for k, v in secao("", "cartas.tpl.index").items() if k != "label"}}],
        "my_outing": {"id": 1, "time": "09:00", "place": "Praça Central", **{k: v for k, v in secao("", "cartas.cec.saidas.index").items() if k != "label"}},
        "my_groups": [{"id": 1, "name": "Grupo 1"}], "my_day": {"linked": True, "has_shift_today": False, "next_shift": {"date": hoje(1), "start": "08:30", "end": "10:30", "spot": "Praça Central"}},
    }


PERFIL = {"name": "Ana Lima", "email": "ana@exemplo.com", "phone": "", "photo_url": None, "has_password": True, "google_linked": True, "profile": "Administrador", "congregation": "Vila Nova"}


def candidatos():
    return [{"card_id": cid, "code": CARTOES[cid]["code"], "name": CARTOES[cid]["name"], "group": CARTOES[cid]["group"], "neighborhood": "Vila Nova", "distance_km": 0.1 * i, "at_card": i == 0,
             "already_registered": False, "entry_point": i == 0, "likely": i == 0, "coverage_state": "em_andamento", "last_worked_at": hoje(-20), "days_worked": 1, "where_worked": [],
             "streets": [{"name": n, "meters": 420, "lines": [ln], "segments": [], "partial": False} for n, ln in RUAS[cid]], "record": None} for i, cid in enumerate((11, 12, 13))]


def condominios():
    nomes = [("Residencial Ipê", "Rua das Flores, 100", 120, 30), ("Edifício Aurora", "Rua do Sol, 45", 300, 130), ("Condomínio Lago Azul", "Avenida Central, 900", -160, 320)]
    return [{"id": 21 + i, "code": f"C{i + 1}", "name": n, "address": e, "latitude": ponto(x, y)[0], "longitude": ponto(x, y)[1], "blocked": False, "apartments_count": 24, "visible_apartments_count": 24,
             "worked_count": 12 * i, "delivered_count": 12 * i, "progress_percent": 50 * i, "status": [{"key": "nao_iniciado", "label": "Não iniciado"}, {"key": "em_andamento", "label": "Em andamento"}, {"key": "concluido", "label": "Concluído"}][i], "location_approximate": i == 0, "campaign_name": "Normal", "assignment_limited": False, "blocks_count": 1, "floors_count": 6} for i, (n, e, x, y) in enumerate(nomes)]


def receber_pontos(corpo, cartao=None):
    pontos = corpo.get("points", [])
    ruins = [p for p in pontos if p.get("accuracy") is not None and p["accuracy"] < 0]
    if ruins:
        return 422, {"message": "Ponto inválido no lote."}
    with TRAVA:
        for p in pontos:
            ESTADO["pontos"].append({**p, "cartao": cartao, "recebido": time.time()})
    ids = [p["client_id"] for p in pontos]
    return 201, {"recorded": len(ids), "accepted_client_ids": ids, "discarded_client_ids": [], "automatic_matching": cartao is None, "matched_street_cards": [], "unassigned_points": 0,
                 "route_recording": {"permitido": True, "motivo": "Trajeto liberado.", "de": None, "ate": None}}


def api(metodo, caminho, q, corpo):
    """Devolve (status, json). Rota desconhecida: 200 com objeto vazio (o app deve tolerar)."""
    c = caminho.removeprefix("/api/mobile")
    m = re.fullmatch(r"/street-cards/(\d+)(/.*)?", c)
    if c == "/bootstrap":
        return 200, bootstrap()
    if c == "/shell":
        return 200, casca()
    if c == "/home":
        return 200, inicio()
    if c == "/pending":
        return 200, pendencias()
    if c == "/search":
        return 200, {"results": [{"type": "street_card", "id": 11, "title": "1.001 · Rua das Flores", "detail": "Cartão de rua · Vila Nova", **{k: v for k, v in secao("", "cartas.cec.ruas.index").items() if k != "label"}}]}
    if c == "/profile":
        if metodo == "POST":
            PERFIL.update({k: v for k, v in corpo.items() if k in ("name", "phone")})
        return 200, PERFIL
    if c == "/maps/config":
        return 200, {"google_maps_api_key": os.environ.get("E2E_MAPS_KEY") or "CHAVE-FICTICIA-DO-TESTE", "configured": True}
    if c == "/my-group":
        return 200, meu_grupo((q.get("view") or [None])[0])
    if c in ("/my-group/work", "/my-group/complete"):
        for item in corpo.get("items", []):
            AQUI[item["card_id"]] = {"ruas": item.get("streets", []), "note": item.get("note"), "trechos": [
                {"street": t["street"], "lines": [[t["a"], t["b"]]], "meters": 120, "a": t["a"], "b": t["b"], "date": dia_curto(-6), "here": True} for t in item.get("segments", [])]}
        ESTADO["gravacoes"].append({"rota": c, **corpo})
        return 200, {"result": {"created": 1}, **meu_grupo(corpo.get("view"))}
    if c == "/field-outings" and metodo == "GET":
        return 200, {"month": (q.get("month") or [hoje()[:7]])[0], "outings": [saida(101, -6, "09:00", 0, "Bruno Reis"), saida(102, 0, "09:00", 0, "Bruno Reis"), saida(103, 1, "09:00", 1, "Caio Alves")],
                     "patterns": [], "locations": LOCAIS, "groups": [{"id": 1, "name": "Grupo 1"}, {"id": 2, "name": "Grupo 2"}], "leaders": ["Bruno Reis", "Caio Alves"], "permissions": {"can_manage": True, "can_manage_locations": True}}
    if c == "/field-outings/export-options":
        de = datetime.date.fromisoformat(q["from"][0])
        dias = [(de + datetime.timedelta(days=n)).isoformat() for n in (0, 3, 6)]
        return 200, {"from": q["from"][0], "through": q["through"][0], "days": [{"date": d, "outings_count": 1, "times": ["09:00"]} for d in dias if d <= q["through"][0]]}
    if c == "/field-outings/export":
        return 200, folha() if corpo.get("format") == "image" else b"%PDF-1.4\n%%EOF\n"
    if c == "/field-outings/public-view":
        return 200, {"featured": None, "upcoming": []}
    if re.fullmatch(r"/field-outings/\d+/work-candidates", c):
        return 200, {"outing": {"id": 101, "date": hoje(-6), "leader": "Bruno Reis", "location": {k: LOCAIS[0][k] for k in ("id", "name", "lat", "lng")}}, "no_record_needed": False, "notice": None, "awaiting_migration": False, "candidates": candidatos()}
    if c.endswith("/work-streets"):
        ESTADO["gravacoes"].append({"rota": c, **corpo})
        return 200, {"created": 1, "updated": 0, "removed": 0, "completed_card_ids": [], "reopened_card_ids": []}
    if c == "/field-locations":
        return 200, {"locations": LOCAIS, "can_manage": True}
    if c == "/territories":
        return 200, {"territories": []}
    if c == "/map-points" and metodo == "POST":
        tipo = {1: ("Não bater", "#b3261e"), 2: ("Casa vazia", "#6b7773")}[corpo.get("type_id") or 1]
        novo = {"id": 100 + len(MARCADOS), "type_id": corpo.get("type_id"), "type": tipo[0], "color": tipo[1], "icon": None, "title": corpo.get("title") or "", "address": corpo.get("address") or "",
                "notes": corpo.get("notes") or "", "latitude": float(corpo["latitude"]), "longitude": float(corpo["longitude"])}
        MARCADOS.append(novo)
        return 201, {"point": novo}
    if c == "/map-points":
        return 200, {"points": MARCADOS + [{"id": 1, "type_id": 1, "type": "Não bater", "title": "Casa 12", "address": "Rua das Flores, 12", "notes": "", "color": "#b3261e", "icon": None, "latitude": ponto(100, 8)[0], "longitude": ponto(100, 8)[1]}],
                     "types": [{"id": 1, "name": "Não bater", "color": "#b3261e", "icon": None}, {"id": 2, "name": "Casa vazia", "color": "#6b7773", "icon": None}], "can_manage": True}
    if c == "/street-cards":
        return 200, {"street_cards": [resumo_cartao(i) for i in CARTOES]}
    if c == "/routes/route-points":
        return receber_pontos(corpo)
    if m:
        cid, resto = int(m.group(1)), m.group(2) or ""
        if resto == "/route-points":
            return receber_pontos(corpo, cid)
        if resto == "/work-detail":
            return 200, {"id": cid, "code": CARTOES[cid]["code"], "name": CARTOES[cid]["name"], "url": "https://exemplo.com", "group": CARTOES[cid]["group"], "status": {"key": "em_andamento", "label": "Em andamento", "reason": None},
                         "last": {"date": "20/12/2026", "days": 6, "by": "Ana Lima", "leader": "Bruno Reis", "outing_date": "20/12/2026", "note": "Faltou o fim da rua"}, "started_at": "13/12/2026", "completed_at": None, "completed_by": None,
                         "progress": {"done": 1, "total": 3, "detailed": True, "days_in_cycle": 2}, "partials": [], "times": 4, "last_dates": ["20/12/2026", "13/12/2026"]}
        if resto == "/routes":
            return 200, {"recorded_routes": []}
        if resto == "/work-candidates":
            return 200, {"candidates": candidatos()[:1], "no_record_needed": False}
        r = resumo_cartao(cid)
        return 200, {"street_card": {**r, "can_test_route": True, "test_route_points_count": 0, "route_recording": {"permitido": True, "motivo": "Trajeto liberado.", "de": None, "ate": None}, "streets": r["street_lines"],
                                     "entrances": [], "recorded_routes": [], "recorded_route_users": [], "territory_details": None}}
    if c == "/qr":
        ESTADO["qr"] = corpo.get("text")
        return (200, {"type": "street_card", "id": 11}) if corpo.get("text") == QR_DO_CARTAO else (422, {"message": "Esse QR não é do Mapas JW."})
    if c == "/letters/condominiums":
        return 200, {"congregation_id": 1, "campaign": {"id": 1, "name": "Normal", "slug": "normal", "is_open": True}, "condominiums": condominios()}
    return 200, {}


class Pedido(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def responder(self, status, dados):
        binario = isinstance(dados, bytes)
        corpo = dados if binario else json.dumps(dados, ensure_ascii=False).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/octet-stream" if binario else "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(corpo)))
        self.end_headers()
        self.wfile.write(corpo)

    def host(self, acao, d):
        if acao == "foto":
            return {"arquivo": foto(d["nome"])}
        if acao == "local":
            posicionar(*ponto(d.get("leste", 0), d.get("norte", 0)))
        elif acao == "andar":
            andar([ponto(*p) for p in d["pontos"]], d.get("velocidade", 4))
        elif acao == "parar":
            CAMINHADA["parar"].set()
        elif acao == "onde":
            return AGORA
        elif acao == "segundo-plano":
            segundo_plano()
            # Quem traz de volta é o servidor: um app congelado pelo sistema não consegue pedir.
            if d.get("por"):
                threading.Timer(d["por"], primeiro_plano).start()
        elif acao == "primeiro-plano":
            primeiro_plano()
        elif acao == "vigiar-leitor":
            vigiar_leitor()
        elif acao == "leitor":
            return ESTADO.get("leitor") or {}
        elif acao == "fechar":
            fechar(d.get("forcar", False))
        elif acao == "fase":
            if "valor" in d:
                ESTADO["fase"] = d["valor"]
            return {"fase": ESTADO["fase"]}
        elif acao == "pedidos":
            return {"lista": ESTADO["pedidos"][d.get("desde", 0):], "total": len(ESTADO["pedidos"])}
        elif acao == "internet":
            ESTADO["offline"] = not d["ligada"]
        elif acao == "erro":
            ESTADO["erro"] = d.get("status")
        elif acao == "recebidos":
            with TRAVA:
                return {"total": len(ESTADO["pontos"]), "envios": sum(1 for p in ESTADO["pedidos"] if p.endswith("route-points")), "gravacoes": ESTADO["gravacoes"], "marcados": MARCADOS, "servico": servico_ativo(),
                        "ultimo": ESTADO["pontos"][-1] if ESTADO["pontos"] else None}
        elif acao == "passo":
            ESTADO["passos"].append(d)
            registrar(f"PASSO {'ok ' if d.get('ok', True) else 'FALHOU'} {d.get('nome')} {d.get('detalhe', '')}")
        elif acao == "resultado":
            ESTADO["resultado"] = d
            registrar(f"RESULTADO {json.dumps(d, ensure_ascii=False)}")
            with open(os.path.join(SAIDA, "resultado.json"), "w", encoding="utf-8") as f:
                json.dump({**d, "passos": ESTADO["passos"], "pontos": len(ESTADO["pontos"]), "gravacoes": ESTADO["gravacoes"]}, f, ensure_ascii=False, indent=1)
        elif acao == "situacao":
            return ESTADO["resultado"] or {}
        return {"ok": True}

    def atender(self):
        u = urlparse(self.path)
        tamanho = int(self.headers.get("Content-Length") or 0)
        bruto = self.rfile.read(tamanho) if tamanho else b""
        try:
            corpo = json.loads(bruto) if bruto else {}
        except ValueError:
            corpo = {}
        if u.path.startswith("/__host/"):
            return self.responder(200, self.host(u.path.removeprefix("/__host/"), corpo))
        if ESTADO["offline"]:
            # Internet caída: fecha a conexão sem resposta.
            self.close_connection = True
            self.connection.close()
            return None
        ESTADO["pedidos"].append(f"{self.command} {u.path}")
        if ESTADO["erro"]:
            return self.responder(ESTADO["erro"], {"message": "Erro de teste."})
        status, dados = api(self.command, u.path, parse_qs(u.query), corpo)
        if not dados and self.command == "GET":
            registrar(f"rota sem dado: {self.command} {self.path}")
        return self.responder(status, dados)

    do_GET = do_POST = do_PATCH = do_DELETE = do_PUT = atender


if __name__ == "__main__":
    registrar(f"servidor de teste para {PLATAFORMA} {APARELHO} em 127.0.0.1:{PORTA}")
    ThreadingHTTPServer(("127.0.0.1", PORTA), Pedido).serve_forever()
