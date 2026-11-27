**free
// ===========================================================================
// TESTV1 — programa compilado contra la versión 1 del service program
//
// No sabe que existe CONCILIAR_V2. Si mañana CONCSRV suma procedimientos,
// este programa sigue corriendo igual: la firma CONC0001 no cambió.
// ===========================================================================
ctl-opt dftactgrp(*no) actgrp(*caller) option(*nodebugio);

/copy QCPYSRC,CONCPROTO

dcl-s nProcesados int(10);
dcl-s msg         char(80);

nProcesados = CONCILIAR(1);

msg = 'TESTV1 (v1): procesados ' + %char(nProcesados);
dsply msg;

*inlr = *on;
return;
