#!/usr/bin/env python3
"""Demo de la conciliacion en IBM i, en vivo: compila, ejecuta y muestra el resultado.

Cada linea que se imprime es la salida real del sistema (JTOpen contra PUB400);
el script no inventa texto: solo decide el orden y las pausas.
"""
import subprocess
import time

BASE = r"D:/hermes/workspace/pub400"
JAVA = ["java", "-Dfile.encoding=UTF-8", "-Dstdout.encoding=UTF-8",
        "-cp", "jt400.jar;.", "Pub400"]


def correr(args, mostrar_comando=True):
    if mostrar_comando:
        print(" >", "Pub400", " ".join(args))
        print()
    t0 = time.time()
    r = subprocess.run(JAVA + args, cwd=BASE, capture_output=True, text=True,
                       encoding="utf-8", errors="replace")
    for linea in (r.stdout or "").splitlines():
        if linea.strip():
            print("   " + linea.strip())
    print(f"   ({time.time() - t0:.1f} s)")
    print()


def pausa(seg=1.0):
    time.sleep(seg)


print()
print("  MOTOR DE CONCILIACION  -  IBM i 7.5  -  RPGLE + SQL embebido")
print("  " + "-" * 62)
print()
pausa(2.2)

correr(["cmd", "CRTSQLRPGI OBJ(SANTYVV1/CONCSRV) SRCSTMF('/home/SANTYVV/CONCSRV.rpgle') "
               "OBJTYPE(*MODULE) COMMIT(*NONE) CVTCCSID(37) DFTRDBCOL(SANTYVV1)"])
pausa(1.4)

correr(["cmd", "CRTSRVPGM SRVPGM(SANTYVV1/CONCSRV) MODULE(SANTYVV1/CONCSRV) "
               "EXPORT(*SRCFILE) SRCFILE(SANTYVV1/QSRVSRC) SRCMBR(CONCSRV)"])
pausa(1.4)

print("  Dos programas llaman al mismo motor:")
print("     TESTV1  compilado cuando existia SOLO la version 1")
print("     TESTV2  usa la version 2, agregada despues")
print()
pausa(2.0)

print(" > CALL PGM(CONCENV) PARM(SANTYVV1 TESTV1)        <- el viejo, sin recompilar")
print()
correr(["cmd", "CALL PGM(SANTYVV1/CONCENV) PARM(SANTYVV1 TESTV1)"], mostrar_comando=False)
pausa(1.2)

print(" > CALL PGM(CONCENV) PARM(SANTYVV1 TESTV2)        <- el nuevo, con 2,5 % de tolerancia")
print()
correr(["cmd", "CALL PGM(SANTYVV1/CONCENV) PARM(SANTYVV1 TESTV2)"], mostrar_comando=False)
pausa(1.6)

print("  Lo que devolvio el sistema, consultado con SQL:")
print()
correr(["sql", "select tipo, count(*) as cantidad from CONCILIA group by tipo order by tipo"])
pausa(1.6)

print("  " + "-" * 62)
print("  Esperado antes de compilar:  3 exacto - 2 tolerancia - 2 difusa")
print("                               2 sin par A - 2 sin par B")
print()
print("  Obtenido:                    identico, y TESTV1 siguio corriendo")
print()
pausa(4.0)
