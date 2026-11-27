-- Conciliación: esquema
-- IBM i: RUNSQLSTM sobre un source file (ver COMANDOS.md).
-- Las tablas se crean en la biblioteca actual: antes de correrlo, CHGCURLIB tu-biblioteca.

-- Lado A: movimientos del emisor (nuestro sistema)
CREATE TABLE TARJ_A (
    ID          INTEGER       NOT NULL GENERATED ALWAYS AS IDENTITY,
    TARJETA     CHAR(16)      NOT NULL,
    FECHA       DATE          NOT NULL,
    MONTO       DECIMAL(11,2) NOT NULL,
    REFERENCIA  CHAR(12)      NOT NULL,
    ESTADO      CHAR(1)       NOT NULL DEFAULT 'P',   -- P pendiente, C conciliado, S sin par
    PRIMARY KEY (ID)
) RCDFMT TARJA;

-- Lado B: lo que reporta la red / el procesador
CREATE TABLE TARJ_B (
    ID          INTEGER       NOT NULL GENERATED ALWAYS AS IDENTITY,
    TARJETA     CHAR(16)      NOT NULL,
    FECHA       DATE          NOT NULL,
    MONTO       DECIMAL(11,2) NOT NULL,
    REFERENCIA  CHAR(12)      NOT NULL,
    ESTADO      CHAR(1)       NOT NULL DEFAULT 'P',
    PRIMARY KEY (ID)
) RCDFMT TARJB;

-- Resultado: una fila por pareja o por huérfano, para poder explicar cada diferencia
CREATE TABLE CONCILIA (
    ID          INTEGER       NOT NULL GENERATED ALWAYS AS IDENTITY,
    ID_A        INTEGER       NOT NULL DEFAULT 0,
    ID_B        INTEGER       NOT NULL DEFAULT 0,
    TIPO        CHAR(12)      NOT NULL,   -- EXACTO, TOLERANCIA, DIFUSA, SIN_PAR_A, SIN_PAR_B
    DELTA_DIAS  INTEGER       NOT NULL DEFAULT 0,
    DELTA_MONTO DECIMAL(11,2) NOT NULL DEFAULT 0,
    TS          TIMESTAMP     NOT NULL DEFAULT CURRENT TIMESTAMP,
    PRIMARY KEY (ID)
) RCDFMT CONCIL;

CREATE INDEX TARJ_A_FECHA  ON TARJ_A (TARJETA, FECHA);
CREATE INDEX TARJ_B_FECHA  ON TARJ_B (TARJETA, FECHA);
CREATE INDEX CONCILIA_TIPO ON CONCILIA (TIPO);
