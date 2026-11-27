**free
// ===========================================================================
// TESTV2 - usa la version 2: el porcentaje de tolerancia entra por parametro
//
// Aca esta la prueba: la capacidad nueva se agrega sin tocar a TESTV1, que se
// compilo antes y no se recompila.
// ===========================================================================
ctl-opt option(*nodebugio);

/copy QCPYSRC,CONCPROTO

dcl-s nProcesados  int(10);
dcl-s nDiferencias int(10);

nProcesados = CONCILIAR_V2(1 : 2.50 : nDiferencias);

exec sql insert into CONCRUN (VERSION, PROCESADOS, DIFERENCIAS)
       values('v2', :nProcesados, :nDiferencias) ;

*inlr = *on;
return;
