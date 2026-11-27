**free
// ---------------------------------------------------------------------------
// CONCPROTO — prototipos del service program CONCSRV
// Se incluye en los programas que llaman:   /copy QCPYSRC,CONCPROTO
// ---------------------------------------------------------------------------

// Versión 1: tolerancia de días fija para el monto difuso (5 %)
dcl-pr CONCILIAR int(10) extproc('CONCILIAR');
  pDias int(10) const;
end-pr;

// Versión 2: agrega el porcentaje como parámetro y devuelve cuántas diferencias
dcl-pr CONCILIAR_V2 int(10) extproc('CONCILIAR_V2');
  pDias   int(10)     const;
  pTolPct packed(5:2) const;
  pDif    int(10);
end-pr;
