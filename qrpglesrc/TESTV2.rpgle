**free
// ===========================================================================
// TESTV2 — usa la versión 2: el porcentaje de tolerancia entra por parámetro
//
// Acá está la prueba de la tesis: la capacidad nueva se agrega sin tocar a
// TESTV1, que se compiló antes y no se recompila.
// ===========================================================================
ctl-opt dftactgrp(*no) actgrp(*caller) option(*nodebugio);

/copy QCPYSRC,CONCPROTO

dcl-s nProcesados int(10);
dcl-s nDiferencias int(10);
dcl-s msg          char(80);

// 2,50 % de tolerancia en el monto: más estricto que el 5 % fijo de la v1
nProcesados = CONCILIAR_V2(1 : 2.50 : nDiferencias);

msg = 'TESTV2 (v2): procesados ' + %char(nProcesados)
    + ' / diferencias ' + %char(nDiferencias);
dsply msg;

*inlr = *on;
return;
