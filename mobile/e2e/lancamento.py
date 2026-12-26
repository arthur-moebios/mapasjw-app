"""Versão de lançamento (AOT, sem depuração) no Android: abre, entra, grava à vista, com a tela em outro app e com o app fechado."""
import json, os, re, subprocess, sys, time, urllib.request

APARELHO, NOVA, SAIDA = sys.argv[1:4]
APP = "br.com.mapasjw.cartas"


def host(acao, **d):
    p = urllib.request.Request(f"http://127.0.0.1:8099/__host/{acao}", json.dumps(d).encode(), {"Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(p, timeout=90).read())


def adb(*a):
    return subprocess.run(["adb", "-s", APARELHO, *a], capture_output=True, text=True, timeout=90)


falhas = []


def conferir(nome, ok, detalhe=""):
    if not ok:
        falhas.append(nome)
    host("passo", nome=nome, ok=bool(ok), detalhe=str(detalhe)[:300])


# Posições no Pixel 6 (1080x2400), tiradas das fotos do roteiro: sem depuração o app não expõe os nomes dos botões.
ALVOS = {
    "Novo": (540, 2214),
    "Registrar trajeto": (300, 1531),
    "Iniciar trajeto": (540, 2050),
    "Iniciar na explicação": (540, 2083),
    "Módulos": (329, 2230),
    "Casa em casa": (797, 700),
    "Conta": (960, 2230),
    "Ler QR do cartão": (400, 873),
}


def tocar(nome):
    adb("shell", "input", "tap", *map(str, ALVOS[nome]))
    time.sleep(3)


r = adb("install", "-r", NOVA)
conferir("versão de lançamento instalada", r.returncode == 0, (r.stdout + r.stderr).strip()[-200:])
adb("logcat", "-c")
host("local", leste=0, norte=0)
host("primeiro-plano")
for _ in range(30):
    if any("/home" in p for p in host("pedidos")["lista"]):
        break
    time.sleep(2)
time.sleep(5)
pedidos = host("pedidos")["lista"]
conferir("abre com a conta e carrega o Início", any("/shell" in p for p in pedidos) and any("/home" in p for p in pedidos), len(pedidos))
host("foto", nome="L1-inicio")
adb("shell", "am", "broadcast", "-a", "android.intent.action.CLOSE_SYSTEM_DIALOGS")
tocar("Novo")
host("foto", nome="L1b-novo")
tocar("Registrar trajeto")
host("foto", nome="L1c-trajeto")
tocar("Iniciar trajeto")
time.sleep(1)
host("foto", nome="L2-explicacao")
tocar("Iniciar na explicação")
IDA = [[0, 0], [420, 0], [420, 120], [0, 120], [0, 0]] * 3
host("andar", velocidade=5, pontos=IDA)
time.sleep(45)
host("foto", nome="L3-gravando")
vista = host("recebidos")["total"]
conferir("grava com o app à vista", vista > 0, f"{vista} pontos")
host("segundo-plano")
time.sleep(60)
fundo = host("recebidos")
conferir("grava em segundo plano", fundo["total"] > vista, f"{fundo['total'] - vista} pontos; serviço: {fundo['servico']}")
# Aqui o Android recria o app ao reabrir; no emulador o gesto nem sempre tira da lista, então a foto L4 é quem diz.
host("primeiro-plano")
time.sleep(4)
host("fechar")
time.sleep(70)
fechado = host("recebidos")
conferir("continua gravando depois de tirar da lista de recentes", fechado["total"] > fundo["total"], f"{fechado['total'] - fundo['total']} pontos; serviço: {fechado['servico']}")
host("primeiro-plano")
time.sleep(12)
host("foto", nome="L4-reaberto")
tocar("Módulos")
tocar("Casa em casa")
time.sleep(4)
host("foto", nome="L5-casa-em-casa")
# A compactação da versão de lançamento pode quebrar uma biblioteca: o leitor de QR precisa ler de verdade.
tocar("Conta")
host("vigiar-leitor")
tocar("Ler QR do cartão")
while not host("leitor").get("fim"):
    time.sleep(3)
leitor = host("leitor")
host("foto", nome="L6-depois-do-qr")
conferir("lê o QR do cartão dentro do app", leitor["abriu"] and leitor["leu"], leitor["tela"])
conferir("abre o cartão lido", any("/street-cards/11" in p for p in host("pedidos")["lista"]))
log = adb("logcat", "-d").stdout
quedas = [l for l in log.split("\n") if ("FATAL EXCEPTION" in l or "Unhandled Exception" in l or "has died" in l) and (APP in l or "flutter" in l.lower() or "AndroidRuntime" in l)]
conferir("nenhuma queda no registro do aparelho", not quedas, quedas[:3])
host("resultado", ok=not falhas, falhas=falhas)
print("lançamento:", falhas or "ok")
sys.exit(1 if falhas else 0)
