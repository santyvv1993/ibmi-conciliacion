#!/usr/bin/env python3
"""Driver de PUB400 por FTP.

PUB400 tiene el FTP abierto (puerto 21) y acepta QUOTE RCMD, así que desde acá se
puede subir código y ejecutar comandos CL sin emulador de 5250.

Credenciales: D:/hermes/agente/pub400.txt  (fuera de cualquier repo)
    usuario=SANTYVV
    clave=...
    biblioteca=SANTYVV1

Uso:
    python tools/pub400.py ping
    python tools/pub400.py rcmd "CHGCURLIB SANTYVV1"
    python tools/pub400.py subir                 # sube los fuentes a /home/<usuario>/
    python tools/pub400.py sql sql/01-esquema.sql
    python tools/pub400.py bajar /home/SANTYVV/x.txt
"""
import ftplib
import io
import sys
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
CRED = Path("D:/hermes/agente/pub400.txt")
HOST = "pub400.com"


def leer_credenciales():
    if not CRED.exists():
        sys.exit(f"Falta {CRED} (usuario=, clave=, biblioteca=)")
    datos = {}
    for linea in CRED.read_text(encoding="utf-8").splitlines():
        if "=" in linea and not linea.strip().startswith("#"):
            k, v = linea.split("=", 1)
            datos[k.strip().lower()] = v.strip()
    for obligatorio in ("usuario", "clave"):
        if not datos.get(obligatorio):
            sys.exit(f"{CRED}: falta '{obligatorio}='")
    datos.setdefault("biblioteca", datos["usuario"] + "1")
    return datos


def conectar():
    c = leer_credenciales()
    f = ftplib.FTP(HOST, timeout=30)
    f.encoding = "latin-1"
    f.login(c["usuario"], c["clave"])
    return f, c


def rcmd(f, comando):
    """Ejecuta un comando CL en el servidor y devuelve la respuesta cruda."""
    return f.sendcmd("quote rcmd " + comando)


def subir_archivos(f, c):
    home = f"/home/{c['usuario']}"
    try:
        f.cwd(home)
    except ftplib.error_perm as e:
        sys.exit(f"No se pudo entrar a {home}: {e}")

    # los fuentes del repo, por carpeta -> source file de IBM i
    mapa = {
        "qrpglesrc": [("QRPGLESRC", "*.rpgle"), ("QSRVSRC", "*.bnd")],
        "qcllesrc": [("QCLSRC", "*.clle")],
        "sql": [("QSQLSRC", "*.sql")],
    }
    subidos = []
    for carpeta, destinos in mapa.items():
        for srcfile, patron in destinos:
            for archivo in sorted((RAIZ / carpeta).glob(patron)):
                with archivo.open("rb") as fh:
                    f.storbinary(f"STOR {archivo.name}", fh)
                mbr = archivo.stem.upper()
                stmf = f"{home}/{archivo.name}"
                cmb = (f"CPYFRMSTMF FROMSTMF('{stmf}') "
                       f"TOMBR('/QSYS.LIB/{c['biblioteca']}.LIB/{srcfile}.FILE/{mbr}.MBR') "
                       f"MBROPT(*REPLACE) CVTDTA(*AUTO)")
                rcmd(f, cmb)
                subidos.append(f"{archivo.name} -> {srcfile}/{mbr}")
    return subidos


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    cmd = sys.argv[1]
    f, c = conectar()
    print(f"conectado como {c['usuario']} (biblioteca {c['biblioteca']})")
    try:
        if cmd == "ping":
            print(rcmd(f, "DSPLIB " + c["biblioteca"]))
        elif cmd == "rcmd":
            print(rcmd(f, sys.argv[2]))
        elif cmd == "subir":
            for linea in subir_archivos(f, c):
                print("  " + linea)
        elif cmd == "sql":
            local = Path(sys.argv[2])
            destino = f"/home/{c['usuario']}/{local.name}"
            with local.open("rb") as fh:
                f.storbinary(f"STOR {local.name}", fh)
            mbr = local.stem.upper()
            rcmd(f, (f"CPYFRMSTMF FROMSTMF('{destino}') "
                     f"TOMBR('/QSYS.LIB/{c['biblioteca']}.LIB/QSQLSRC.FILE/{mbr}.MBR') "
                     f"MBROPT(*REPLACE) CVTDTA(*AUTO)"))
            print(rcmd(f, f"CHGCURLIB {c['biblioteca']}"))
            print(rcmd(f, f"RUNSQLSTM SRCFILE({c['biblioteca']}/QSQLSRC) SRCMBR({mbr}) COMMIT(*NONE)"))
        elif cmd == "bajar":
            buf = io.BytesIO()
            f.retrbinary("RETR " + sys.argv[2], buf.write)
            print(buf.getvalue().decode("utf-8", "replace"))
        else:
            sys.exit(__doc__)
    finally:
        f.quit()


if __name__ == "__main__":
    main()
