-- 131 (respuestas 2026-11-20): SLA desde la creación del ticket y reincidencia al establecer la categoría.
--  * sp_ticket_cambiar_prioridad (de la 125): los límites se calculan desde ticket.fdCreado (+ minutos en espera),
--    aunque la prioridad se establezca después. Los indicadores se recalculan: si el límite ya pasó, queda vencido (0)
--    de inmediato; si hubo respuesta/resolución se compara contra el límite; si no, queda pendiente (NULL).
--  * sp_ticket_cambiar_estado (de la 66): sin prioridad (límites NULL) ya no marca el SLA como cumplido al responder o
--    resolver; queda NULL hasta establecer la prioridad.
--  * sp_sla_revisar_vencimientos (de la 93) y semáforo de sp_ticket_obtener (de la 125): el aviso del 75 % mide desde fdCreado.
--  * sp_ticket_cambiar_categoria (de la 128): recalcula fbReincidencia / fiTicketReincidenteId (mismo activo y categoría
--    en los últimos DIAS_REINCIDENCIA días antes del ingreso del ticket) y lo deja en el historial.
-- Revisados sin cambios: sp_ticket_crear (límites desde NOW() = creación), sp_preventivo_generar_tickets (idem),
-- sp_ticket_recordatorio_sla_obtener y sp_sla_alertas_listar (solo leen los límites).
-- Idempotente.

SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_ticket_cambiar_prioridad;
DROP PROCEDURE IF EXISTS sp_ticket_cambiar_estado;
DROP PROCEDURE IF EXISTS sp_ticket_cambiar_categoria;
DROP PROCEDURE IF EXISTS sp_sla_revisar_vencimientos;
DROP PROCEDURE IF EXISTS sp_ticket_obtener;
DELIMITER $$

CREATE PROCEDURE sp_ticket_cambiar_prioridad(
  IN p_fiTicketId INT,
  IN p_fiPrioridadId INT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_horasResp INT; DECLARE v_horasSol INT; DECLARE v_ingreso DATETIME; DECLARE v_minEsp INT;
  DECLARE v_estadoId INT; DECLARE v_estadoCod VARCHAR(30); DECLARE v_prioAnt INT; DECLARE v_histId INT;
  DECLARE v_limResp DATETIME; DECLARE v_limSol DATETIME;
  DECLARE v_priResp DATETIME; DECLARE v_resuelto DATETIME;
  DECLARE v_slaResp TINYINT; DECLARE v_slaSol TINYINT;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al cambiar la prioridad' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  IF p_fiTicketId IS NULL OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fiPrioridadId IS NULL OR NOT EXISTS (SELECT 1 FROM prioridad WHERE fiId = p_fiPrioridadId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'La prioridad no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT fiHorasRespuesta, fiHorasSolucion INTO v_horasResp, v_horasSol FROM prioridad WHERE fiId = p_fiPrioridadId;

  START TRANSACTION;

  -- Mig 131: el SLA cuenta desde que se crea el ticket (fdCreado), aunque la prioridad se establezca después.
  SELECT t.fiEstadoId, e.fcCodigo, t.fiPrioridadId, t.fdCreado, IFNULL(t.fiMinutosEnEspera,0),
         t.fdPrimeraRespuesta, t.fdResuelto
  INTO v_estadoId, v_estadoCod, v_prioAnt, v_ingreso, v_minEsp, v_priResp, v_resuelto
  FROM ticket t JOIN estado e ON e.fiId = t.fiEstadoId
  WHERE t.fiId = p_fiTicketId
  FOR UPDATE;

  IF v_estadoCod IN ('RESUELTO','VALIDADO','CERRADO','RECHAZADO') OR EXISTS (
    SELECT 1 FROM estado e2 WHERE e2.fiId = v_estadoId AND e2.fbFinal = 1
  ) THEN
    ROLLBACK; SELECT 409 AS fiCodigo, 'No se puede cambiar la prioridad en el estado actual' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SET v_limResp = DATE_ADD(DATE_ADD(v_ingreso, INTERVAL v_horasResp HOUR), INTERVAL v_minEsp MINUTE);
  SET v_limSol = DATE_ADD(DATE_ADD(v_ingreso, INTERVAL v_horasSol HOUR), INTERVAL v_minEsp MINUTE);

  -- Mig 131: se recalcula todo; si los límites ya pasaron quedan vencidos (0) de inmediato.
  IF v_priResp IS NOT NULL THEN
    SET v_slaResp = IF(v_priResp <= v_limResp, 1, 0);
  ELSE
    SET v_slaResp = IF(NOW() > v_limResp, 0, NULL);
  END IF;
  IF v_resuelto IS NOT NULL THEN
    SET v_slaSol = IF(v_resuelto <= v_limSol, 1, 0);
  ELSE
    SET v_slaSol = IF(NOW() > v_limSol AND v_estadoCod <> 'EN_ESPERA', 0, NULL);
  END IF;

  UPDATE ticket SET
    fiPrioridadId = p_fiPrioridadId,
    fdLimiteRespuesta = v_limResp,
    fdLimiteSolucion = v_limSol,
    fbSlaRespuestaCumplido = v_slaResp,
    fbSlaSolucionCumplido = v_slaSol,
    fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
  WHERE fiId = p_fiTicketId;

  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (p_fiTicketId, v_estadoId, v_estadoId,
          LEFT(IF(v_prioAnt IS NULL,
                 CONCAT('Prioridad establecida: ', (SELECT fcNombre FROM prioridad WHERE fiId = p_fiPrioridadId)),
                 CONCAT('Cambio de prioridad: ', IFNULL((SELECT fcNombre FROM prioridad WHERE fiId = v_prioAnt), '—'), ' → ',
                        (SELECT fcNombre FROM prioridad WHERE fiId = p_fiPrioridadId))), 500),
          p_fiUsuarioId, NOW());
  SET v_histId = LAST_INSERT_ID();
  COMMIT;
  SELECT 200 AS fiCodigo, IF(v_prioAnt IS NULL, 'Prioridad establecida correctamente', 'Prioridad actualizada correctamente') AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId, 'ticketestado', JSON_ARRAY(v_histId)) AS fjData;
END$$

CREATE PROCEDURE sp_ticket_cambiar_estado(
  IN p_fiTicketId INT,
  IN p_fcEstadoCodigo VARCHAR(30),
  IN p_fiMotivoEsperaId INT,
  IN p_fcComentario VARCHAR(500),
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_estadoActId INT;
  DECLARE v_estadoActCod VARCHAR(30);
  DECLARE v_estadoNuevoId INT;
  DECLARE v_estadoNuevoCod VARCHAR(30);
  DECLARE v_fbFinalAct TINYINT;
  DECLARE v_ok TINYINT DEFAULT 0;
  DECLARE v_min INT DEFAULT 0;
  DECLARE v_histId INT;
  DECLARE v_limResp DATETIME;
  DECLARE v_limSol DATETIME;
  DECLARE v_iniEsp DATETIME;
  DECLARE v_minEsp INT;
  DECLARE v_priResp DATETIME;
  DECLARE v_esEspera TINYINT DEFAULT 0;
  DECLARE v_tipoResp VARCHAR(20);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al cambiar el estado del ticket' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF p_fiTicketId IS NULL OR p_fiTicketId <= 0 OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF TRIM(IFNULL(p_fcEstadoCodigo,'')) = '' THEN
    SELECT 400 AS fiCodigo, 'El estado destino es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SET v_estadoNuevoCod = UPPER(TRIM(p_fcEstadoCodigo));
  SELECT fiId INTO v_estadoNuevoId FROM estado WHERE fcCodigo = v_estadoNuevoCod AND fbActivo = 1 LIMIT 1;
  IF v_estadoNuevoId IS NULL THEN
    SELECT 400 AS fiCodigo, 'El estado destino no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;

  SELECT t.fiEstadoId, e.fcCodigo, e.fbFinal, t.fdLimiteRespuesta, t.fdLimiteSolucion, t.fdInicioEspera, t.fiMinutosEnEspera, t.fdPrimeraRespuesta, t.fcTipoResponsable
  INTO v_estadoActId, v_estadoActCod, v_fbFinalAct, v_limResp, v_limSol, v_iniEsp, v_minEsp, v_priResp, v_tipoResp
  FROM ticket t INNER JOIN estado e ON e.fiId = t.fiEstadoId
  WHERE t.fiId = p_fiTicketId
  FOR UPDATE;

  IF v_fbFinalAct = 1 THEN
    ROLLBACK; SELECT 409 AS fiCodigo, 'El ticket ya está en un estado final' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  IF v_estadoActCod = 'RECIBIDO' AND v_estadoNuevoCod = 'EN_EVALUACION' THEN SET v_ok = 1; END IF;
  IF v_estadoActCod = 'EN_EVALUACION' AND v_estadoNuevoCod IN ('APROBADO','RECHAZADO') THEN SET v_ok = 1; END IF;
  IF v_estadoActCod = 'APROBADO' AND v_estadoNuevoCod = 'ASIGNADO' THEN SET v_ok = 1; END IF;
  IF v_estadoActCod = 'ASIGNADO' AND v_estadoNuevoCod = 'EN_PROCESO' THEN SET v_ok = 1; END IF;
  IF v_estadoActCod = 'EN_PROCESO' AND v_estadoNuevoCod IN ('EN_ESPERA','RESUELTO') THEN SET v_ok = 1; END IF;
  IF v_estadoActCod = 'EN_ESPERA' AND v_estadoNuevoCod = 'EN_PROCESO' THEN SET v_ok = 1; END IF;
  IF v_estadoActCod = 'RESUELTO' AND v_estadoNuevoCod IN ('VALIDADO','EN_PROCESO') THEN SET v_ok = 1; END IF;
  IF v_estadoActCod = 'VALIDADO' AND v_estadoNuevoCod = 'CERRADO' THEN SET v_ok = 1; END IF;

  IF v_ok = 0 THEN
    ROLLBACK;
    SELECT 409 AS fiCodigo, CONCAT('No se puede pasar de ', v_estadoActCod, ' a ', v_estadoNuevoCod) AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  IF v_estadoActCod = 'ASIGNADO' AND v_estadoNuevoCod = 'EN_PROCESO' AND (v_tipoResp IS NULL OR TRIM(v_tipoResp) = '') THEN
    ROLLBACK;
    SELECT 409 AS fiCodigo, 'Debe asignar un responsable antes de iniciar el trabajo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  IF v_estadoNuevoCod = 'EN_ESPERA' THEN
    SET v_esEspera = 1;
    IF p_fiMotivoEsperaId IS NULL OR p_fiMotivoEsperaId <= 0 OR NOT EXISTS (SELECT 1 FROM motivoespera WHERE fiId = p_fiMotivoEsperaId AND fbActivo = 1) THEN
      ROLLBACK; SELECT 400 AS fiCodigo, 'Debe indicar el motivo de espera' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
  END IF;

  IF v_estadoActCod = 'EN_ESPERA' AND v_iniEsp IS NOT NULL THEN
    SET v_min = TIMESTAMPDIFF(MINUTE, v_iniEsp, NOW());
    IF v_min < 0 THEN SET v_min = 0; END IF;
    SET v_minEsp = IFNULL(v_minEsp, 0) + v_min;
    IF v_limResp IS NOT NULL THEN SET v_limResp = DATE_ADD(v_limResp, INTERVAL v_min MINUTE); END IF;
    IF v_limSol IS NOT NULL THEN SET v_limSol = DATE_ADD(v_limSol, INTERVAL v_min MINUTE); END IF;
  END IF;

  UPDATE ticket SET
    fiEstadoId = v_estadoNuevoId,
    fiMotivoEsperaId = IF(v_esEspera = 1, p_fiMotivoEsperaId, NULL),
    fdInicioEspera = IF(v_esEspera = 1, NOW(), NULL),
    fiMinutosEnEspera = v_minEsp,
    fdLimiteRespuesta = v_limResp,
    fdLimiteSolucion = v_limSol,
    fdPrimeraRespuesta = IF(v_priResp IS NULL, NOW(), v_priResp),
    fbSlaRespuestaCumplido = IF(v_priResp IS NULL, IF(v_limResp IS NULL, NULL, IF(NOW() <= v_limResp, 1, 0)), fbSlaRespuestaCumplido), -- mig 131: sin prioridad no se marca cumplido
    fdResuelto = IF(v_estadoNuevoCod = 'RESUELTO', NOW(), IF(v_estadoNuevoCod = 'EN_PROCESO' AND v_estadoActCod = 'RESUELTO', NULL, fdResuelto)),
    fbSlaSolucionCumplido = IF(v_estadoNuevoCod = 'RESUELTO', IF(v_limSol IS NULL, NULL, IF(NOW() <= v_limSol, 1, 0)),
                              IF(v_estadoNuevoCod = 'EN_PROCESO' AND v_estadoActCod = 'RESUELTO', NULL, fbSlaSolucionCumplido)),
    fdValidado = IF(v_estadoNuevoCod = 'VALIDADO', NOW(), fdValidado),
    fdCerrado = IF(v_estadoNuevoCod = 'CERRADO', NOW(), fdCerrado),
    fdModificado = NOW(),
    fiModificadoPor = p_fiUsuarioId
  WHERE fiId = p_fiTicketId;

  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fiMotivoEsperaId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (
    p_fiTicketId, v_estadoActId, v_estadoNuevoId,
    IF(v_esEspera = 1, p_fiMotivoEsperaId, NULL),
    NULLIF(TRIM(p_fcComentario),''),
    p_fiUsuarioId, NOW()
  );
  SET v_histId = LAST_INSERT_ID();

  COMMIT;
  SELECT 200 AS fiCodigo, 'Estado actualizado correctamente' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId, 'ticketestado', JSON_ARRAY(v_histId), 'estado', v_estadoNuevoCod) AS fjData;
END$$

CREATE PROCEDURE sp_ticket_cambiar_categoria(
  IN p_fiTicketId INT,
  IN p_fiCategoriaId INT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_estadoId INT; DECLARE v_estadoCod VARCHAR(30); DECLARE v_final TINYINT;
  DECLARE v_catAnt INT; DECLARE v_cat INT; DECLARE v_histId INT; DECLARE v_texto VARCHAR(500);
  DECLARE v_activo INT; DECLARE v_ingreso DATETIME; DECLARE v_diasReinc INT;
  DECLARE v_reincAnt TINYINT; DECLARE v_reincId INT; DECLARE v_reincNum VARCHAR(30);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al cambiar la categoría' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SET v_cat = NULLIF(p_fiCategoriaId, 0);
  IF p_fiTicketId IS NULL OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_cat IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categoria WHERE fiId = v_cat AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'La categoría no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  SELECT t.fiEstadoId, e.fcCodigo, e.fbFinal, t.fiCategoriaId, t.fiActivoId, t.fdFechaIngreso, IFNULL(t.fbReincidencia, 0)
    INTO v_estadoId, v_estadoCod, v_final, v_catAnt, v_activo, v_ingreso, v_reincAnt
    FROM ticket t JOIN estado e ON e.fiId = t.fiEstadoId
   WHERE t.fiId = p_fiTicketId
   FOR UPDATE;
  IF v_estadoCod IN ('RESUELTO','VALIDADO','CERRADO','RECHAZADO') OR v_final = 1 THEN
    ROLLBACK; SELECT 409 AS fiCodigo, 'No se puede cambiar la categoría en el estado actual' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF (v_catAnt <=> v_cat) THEN
    ROLLBACK; SELECT 200 AS fiCodigo, 'La categoría no cambió' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('ticket', p_fiTicketId) AS fjData; LEAVE proc;
  END IF;

  -- Mig 131: reincidencia (mismo activo y categoría en los últimos DIAS_REINCIDENCIA días), igual que sp_ticket_crear
  -- pero tomando como referencia la fecha de ingreso de este ticket.
  SET v_reincId = NULL;
  IF v_activo IS NOT NULL AND v_cat IS NOT NULL THEN
    SELECT CAST(IFNULL(NULLIF(TRIM(fcValor),''),'90') AS UNSIGNED) INTO v_diasReinc FROM parametro WHERE fcClave = 'DIAS_REINCIDENCIA' AND fbActivo = 1 LIMIT 1;
    SELECT t.fiId, t.fcNumero INTO v_reincId, v_reincNum
      FROM ticket t
      INNER JOIN estado e ON e.fiId = t.fiEstadoId
     WHERE t.fiActivoId = v_activo AND t.fiCategoriaId = v_cat AND t.fbActivo = 1 AND e.fcCodigo <> 'RECHAZADO'
       AND t.fiId <> p_fiTicketId
       AND t.fdFechaIngreso <= v_ingreso
       AND t.fdFechaIngreso >= DATE_SUB(v_ingreso, INTERVAL IFNULL(v_diasReinc, 90) DAY)
     ORDER BY t.fdFechaIngreso DESC
     LIMIT 1;
  END IF;

  UPDATE ticket SET fiCategoriaId = v_cat,
         fbReincidencia = IF(v_reincId IS NULL, 0, 1), fiTicketReincidenteId = v_reincId,
         fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
   WHERE fiId = p_fiTicketId;
  SET v_texto = CASE
    WHEN v_cat IS NULL THEN CONCAT('Categoría quitada (era ', IFNULL((SELECT fcNombre FROM categoria WHERE fiId = v_catAnt), '—'), ')')
    WHEN v_catAnt IS NULL THEN CONCAT('Categoría establecida: ', (SELECT fcNombre FROM categoria WHERE fiId = v_cat))
    ELSE CONCAT('Cambio de categoría: ', IFNULL((SELECT fcNombre FROM categoria WHERE fiId = v_catAnt), '—'), ' → ',
                (SELECT fcNombre FROM categoria WHERE fiId = v_cat))
  END;
  SET v_texto = CONCAT(v_texto,
    CASE WHEN v_reincId IS NOT NULL THEN CONCAT('. Reincidencia con ', v_reincNum)
         WHEN v_reincAnt = 1 THEN '. Ya no es reincidencia'
         ELSE '' END);
  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (p_fiTicketId, v_estadoId, v_estadoId, LEFT(v_texto, 500), p_fiUsuarioId, NOW());
  SET v_histId = LAST_INSERT_ID();
  COMMIT;
  SELECT 200 AS fiCodigo, CASE WHEN v_cat IS NULL THEN 'Categoría quitada' WHEN v_catAnt IS NULL THEN 'Categoría establecida correctamente'
                               ELSE 'Categoría actualizada correctamente' END AS fcMensaje,
         1 AS fbSucces, JSON_OBJECT('ticket', p_fiTicketId, 'ticketestado', JSON_ARRAY(v_histId), 'reincidencia', IF(v_reincId IS NULL, 0, 1)) AS fjData;
END$$

CREATE PROCEDURE sp_sla_revisar_vencimientos(IN p_fdAhora DATETIME)
proc: BEGIN
  DECLARE v_ahora DATETIME;
  DECLARE v_resp INT DEFAULT 0;
  DECLARE v_sol INT DEFAULT 0;
  DECLARE v_alertas INT DEFAULT 0;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al revisar vencimientos SLA' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SET v_ahora = IFNULL(p_fdAhora, NOW());
  START TRANSACTION;

  UPDATE ticket t
  JOIN estado e ON e.fiId = t.fiEstadoId
  SET t.fbSlaRespuestaCumplido = 0, t.fdModificado = v_ahora
  WHERE t.fbActivo = 1 AND IFNULL(e.fbFinal, 0) = 0
    AND t.fdPrimeraRespuesta IS NULL AND t.fdLimiteRespuesta IS NOT NULL
    AND v_ahora > t.fdLimiteRespuesta
    AND (t.fbSlaRespuestaCumplido IS NULL OR t.fbSlaRespuestaCumplido = 1);
  SET v_resp = ROW_COUNT();

  INSERT IGNORE INTO slaalerta (fiTicketId, fcTipo, fdFecha, fbNotificado, fcDetalle)
  SELECT t.fiId, 'VENCIDO_RESPUESTA', v_ahora, 0, CONCAT('Límite respuesta: ', t.fdLimiteRespuesta)
  FROM ticket t JOIN estado e ON e.fiId = t.fiEstadoId
  WHERE t.fbActivo = 1 AND IFNULL(e.fbFinal, 0) = 0
    AND t.fdPrimeraRespuesta IS NULL AND t.fdLimiteRespuesta IS NOT NULL AND v_ahora > t.fdLimiteRespuesta
    -- Recordatorio apagado: solo la primera alerta de vencimiento (no una por día).
    AND (IFNULL(t.fbSinRecordatorioSla, 0) = 0
         OR NOT EXISTS (SELECT 1 FROM slaalerta x WHERE x.fiTicketId = t.fiId AND x.fcTipo = 'VENCIDO_RESPUESTA'));
  SET v_alertas = v_alertas + ROW_COUNT();

  UPDATE ticket t
  JOIN estado e ON e.fiId = t.fiEstadoId
  SET t.fbSlaSolucionCumplido = 0, t.fdModificado = v_ahora
  WHERE t.fbActivo = 1 AND IFNULL(e.fbFinal, 0) = 0
    AND e.fcCodigo NOT IN ('RESUELTO', 'VALIDADO', 'CERRADO', 'RECHAZADO', 'EN_ESPERA')
    AND t.fdResuelto IS NULL AND t.fdLimiteSolucion IS NOT NULL AND v_ahora > t.fdLimiteSolucion
    AND (t.fbSlaSolucionCumplido IS NULL OR t.fbSlaSolucionCumplido = 1);
  SET v_sol = ROW_COUNT();

  INSERT IGNORE INTO slaalerta (fiTicketId, fcTipo, fdFecha, fbNotificado, fcDetalle)
  SELECT t.fiId, 'VENCIDO_SOLUCION', v_ahora, 0, CONCAT('Límite solución: ', t.fdLimiteSolucion)
  FROM ticket t JOIN estado e ON e.fiId = t.fiEstadoId
  WHERE t.fbActivo = 1 AND IFNULL(e.fbFinal, 0) = 0
    AND e.fcCodigo NOT IN ('RESUELTO', 'VALIDADO', 'CERRADO', 'RECHAZADO', 'EN_ESPERA')
    AND t.fdResuelto IS NULL AND t.fdLimiteSolucion IS NOT NULL AND v_ahora > t.fdLimiteSolucion
    AND (IFNULL(t.fbSinRecordatorioSla, 0) = 0
         OR NOT EXISTS (SELECT 1 FROM slaalerta x WHERE x.fiTicketId = t.fiId AND x.fcTipo = 'VENCIDO_SOLUCION'));
  SET v_alertas = v_alertas + ROW_COUNT();

  INSERT IGNORE INTO slaalerta (fiTicketId, fcTipo, fdFecha, fbNotificado, fcDetalle)
  SELECT t.fiId, 'POR_VENCER_RESPUESTA', v_ahora, 0, 'Respuesta al 75% del SLA'
  FROM ticket t JOIN estado e ON e.fiId = t.fiEstadoId
  WHERE t.fbActivo = 1 AND IFNULL(e.fbFinal, 0) = 0
    AND t.fdPrimeraRespuesta IS NULL AND t.fdLimiteRespuesta IS NOT NULL
    AND v_ahora <= t.fdLimiteRespuesta
    AND TIMESTAMPDIFF(SECOND, t.fdCreado, t.fdLimiteRespuesta) > 0
    AND GREATEST(0, TIMESTAMPDIFF(SECOND, t.fdCreado, v_ahora) - IFNULL(t.fiMinutosEnEspera,0) * 60)
        >= 0.75 * TIMESTAMPDIFF(SECOND, t.fdCreado, t.fdLimiteRespuesta);
  SET v_alertas = v_alertas + ROW_COUNT();

  INSERT IGNORE INTO slaalerta (fiTicketId, fcTipo, fdFecha, fbNotificado, fcDetalle)
  SELECT t.fiId, 'POR_VENCER_SOLUCION', v_ahora, 0, 'Solución al 75% del SLA'
  FROM ticket t JOIN estado e ON e.fiId = t.fiEstadoId
  WHERE t.fbActivo = 1 AND IFNULL(e.fbFinal, 0) = 0
    AND e.fcCodigo NOT IN ('RESUELTO', 'VALIDADO', 'CERRADO', 'RECHAZADO', 'EN_ESPERA')
    AND t.fdResuelto IS NULL AND t.fdLimiteSolucion IS NOT NULL
    AND v_ahora <= t.fdLimiteSolucion
    AND TIMESTAMPDIFF(SECOND, t.fdCreado, t.fdLimiteSolucion) > 0
    AND GREATEST(0, TIMESTAMPDIFF(SECOND, t.fdCreado, v_ahora) - IFNULL(t.fiMinutosEnEspera,0) * 60)
        >= 0.75 * TIMESTAMPDIFF(SECOND, t.fdCreado, t.fdLimiteSolucion);
  SET v_alertas = v_alertas + ROW_COUNT();

  COMMIT;
  SELECT 200 AS fiCodigo, 'Revisión SLA completada' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('respuestaVencida', v_resp, 'solucionVencida', v_sol, 'alertasNuevas', v_alertas) AS fjData;
END$$

CREATE PROCEDURE sp_ticket_obtener(IN p_fiTicketId INT)
proc: BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar el ticket' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;
  IF p_fiTicketId IS NULL OR p_fiTicketId <= 0 OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('ticket', p_fiTicketId) AS fjData;

  SELECT t.fiId, t.fcNumero, t.fdFechaIngreso, t.fiSolicitanteId, t.fcSolicitanteNombre, t.fcCargo, t.fcCorreo, t.fcTelefono,
         t.fiSucursalId, s.fcNombre AS fcSucursalNombre, s.fcCodigo AS fcSucursalCodigo,
         t.fiAreaId, ar.fcNombre AS fcAreaNombre, t.fiDepartamentoId, dp.fcNombre AS fcDepartamentoNombre,
         t.fiUbicacionId, u.fcNombre AS fcUbicacionNombre, t.fcUbicacionDetalle,
         t.fiActivoId, a.fcNombre AS fcActivoNombre, a.fcCodigo AS fcActivoCodigo,
         t.fiTipoMantenimientoId, tm.fcNombre AS fcTipoNombre, tm.fcCodigo AS fcTipoCodigo,
         tm.fbRequiereAprobacion, tm.fbEsPreventivo, tm.fbEsPostFalla, tm.fbRequiereFechaSugerida,
         t.fiCategoriaId, c.fcNombre AS fcCategoriaNombre, c.fcCodigo AS fcCategoriaCodigo,
         t.fiPrioridadId, p.fcNombre AS fcPrioridadNombre, p.fcCodigo AS fcPrioridadCodigo, p.fcColor AS fcPrioridadColor,
         p.fiHorasRespuesta, p.fiHorasSolucion,
         t.fcDescripcion, t.fdFechaSugerida,
         t.fiEstadoId, e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre, e.fcColor AS fcEstadoColor, e.fbFinal,
         t.fiMotivoEsperaId, me.fcNombre AS fcMotivoEsperaNombre,
         t.fcTipoResponsable, t.fiTecnicoId, tec.fcNombre AS fcTecnicoNombre,
         t.fiProveedorId, t.fcProveedorSapCodigo, t.fcProveedorSapNombre,
         COALESCE(NULLIF(TRIM(t.fcProveedorSapNombre),''), pr.fcNombre) AS fcProveedorNombre,
         t.fdFechaProgramada, t.fdFechaInicio, t.fdFechaFin, t.fnHorasTrabajadas,
         t.fnCostoManoObra, t.fnCostoMateriales, t.fnCostoProveedor,
         t.fcDiagnostico, t.fcCausaRaiz, t.fcTrabajoRealizado, t.fcAccionesPreventivas,
         t.fbReincidencia, t.fiTicketReincidenteId, tr.fcNumero AS fcTicketReincidenteNumero,
         t.fdLimiteRespuesta, t.fdLimiteSolucion, t.fdPrimeraRespuesta, t.fdResuelto, t.fdValidado, t.fdCerrado,
         t.fdInicioEspera, t.fiMinutosEnEspera, t.fbSlaRespuestaCumplido, t.fbSlaSolucionCumplido, t.fbCierreAutomatico,
         CASE
           WHEN e.fbFinal = 1 OR e.fcCodigo IN ('CERRADO','RECHAZADO','VALIDADO') THEN 'GRIS'
           WHEN t.fdLimiteSolucion IS NOT NULL AND NOW() > t.fdLimiteSolucion THEN 'ROJO'
           WHEN t.fdLimiteSolucion IS NOT NULL AND TIMESTAMPDIFF(SECOND, t.fdCreado, NOW()) >=
                0.75 * TIMESTAMPDIFF(SECOND, t.fdCreado, t.fdLimiteSolucion) THEN 'AMARILLO'
           ELSE 'VERDE'
         END AS fcSemaforoSla
  FROM ticket t
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  INNER JOIN tipomantenimiento tm ON tm.fiId = t.fiTipoMantenimientoId
  LEFT JOIN categoria c ON c.fiId = t.fiCategoriaId
  LEFT JOIN prioridad p ON p.fiId = t.fiPrioridadId
  INNER JOIN estado e ON e.fiId = t.fiEstadoId
  LEFT JOIN area ar ON ar.fiId = t.fiAreaId
  LEFT JOIN departamento dp ON dp.fiId = t.fiDepartamentoId
  LEFT JOIN ubicacion u ON u.fiId = t.fiUbicacionId
  LEFT JOIN activo a ON a.fiId = t.fiActivoId
  LEFT JOIN motivoespera me ON me.fiId = t.fiMotivoEsperaId
  LEFT JOIN tecnico tec ON tec.fiId = t.fiTecnicoId
  LEFT JOIN proveedor pr ON pr.fiId = t.fiProveedorId
  LEFT JOIN ticket tr ON tr.fiId = t.fiTicketReincidenteId
  WHERE t.fiId = p_fiTicketId;

  SELECT te.fiId, te.fiTicketId, te.fiEstadoAnteriorId, ea.fcCodigo AS fcEstadoAnteriorCodigo, ea.fcNombre AS fcEstadoAnteriorNombre,
         te.fiEstadoId, e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre, e.fcColor AS fcEstadoColor,
         te.fiMotivoEsperaId, me.fcNombre AS fcMotivoEsperaNombre, te.fcComentario, te.fiUsuarioId,
         us.fcNombre AS fcUsuarioNombre, te.fdFecha
  FROM ticketestado te
  INNER JOIN estado e ON e.fiId = te.fiEstadoId
  LEFT JOIN estado ea ON ea.fiId = te.fiEstadoAnteriorId
  LEFT JOIN motivoespera me ON me.fiId = te.fiMotivoEsperaId
  LEFT JOIN usuario us ON us.fiId = te.fiUsuarioId
  WHERE te.fiTicketId = p_fiTicketId
  ORDER BY te.fdFecha ASC, te.fiId ASC;

  SELECT m.fiId, m.fiTicketId, m.fcCodigoSap, m.fcBodega, m.fcDescripcion, m.fnCantidad, m.fcUnidad, m.fnCostoUnitario, m.fnTotal, m.fdCreado, m.fiCreadoPor
  FROM ticketmaterial m WHERE m.fiTicketId = p_fiTicketId AND m.fbActivo = 1 ORDER BY m.fiId;

  SELECT en.fiId, en.fiTicketId, en.fiCiclo, en.fiCalificacion, en.fbConforme, en.fcComentario, en.fdFecha, en.fiUsuarioId
  FROM ticketencuesta en WHERE en.fiTicketId = p_fiTicketId
  ORDER BY en.fiCiclo DESC, en.fiId DESC
  LIMIT 1;

  SELECT co.fiId, co.fiTicketId, co.fcComentario, co.fbInterno, co.fiUsuarioId, us.fcNombre AS fcUsuarioNombre, co.fdFecha
  FROM ticketcomentario co
  LEFT JOIN usuario us ON us.fiId = co.fiUsuarioId
  WHERE co.fiTicketId = p_fiTicketId AND co.fbActivo = 1
  ORDER BY co.fdFecha ASC, co.fiId ASC;

  -- Presupuestos del proveedor externo (mig 117; nivel actual mig 118).
  SELECT p.fiId, p.fiTicketId, p.fcProveedorCodigo, p.fcProveedorNombre, p.fnMonto, p.fcDescripcion, p.fiAdjuntoId,
         a.fcNombreOriginal AS fcAdjuntoNombre, p.fcEstado, p.fcComentarioDecision, p.fdDecision,
         ud.fcNombre AS fcDecididoPorNombre, p.fdCreado, uc.fcNombre AS fcCreadoPorNombre,
         p.fiNivelActual, pn.fcNombre AS fcNivelActualNombre
  FROM ticketpresupuesto p
  LEFT JOIN adjunto a ON a.fiId = p.fiAdjuntoId
  LEFT JOIN usuario ud ON ud.fiId = p.fiDecididoPor
  LEFT JOIN usuario uc ON uc.fiId = p.fiCreadoPor
  LEFT JOIN presupuestonivel pn ON pn.fiNivel = p.fiNivelActual
  WHERE p.fiTicketId = p_fiTicketId AND p.fbActivo = 1
  ORDER BY p.fiId DESC;

  -- Pasos de la aprobación escalonada (mig 118): quién, cuándo, nivel, monto, acción y comentario.
  SELECT ps.fiId, ps.fiPresupuestoId, ps.fiNivel, ps.fcNivelNombre, ps.fnMonto, ps.fcAccion, ps.fcComentario,
         ps.fiUsuarioId, us.fcNombre AS fcUsuarioNombre, ps.fdFecha
  FROM ticketpresupuestopaso ps
  LEFT JOIN usuario us ON us.fiId = ps.fiUsuarioId
  WHERE ps.fiTicketId = p_fiTicketId
  ORDER BY ps.fdFecha ASC, ps.fiId ASC;

  -- Niveles de aprobación configurados con su límite (NULL = sin límite definido) (mig 118).
  SELECT n.fiNivel, n.fcNombre, n.fiRolId, r.fcCodigo AS fcRolCodigo, n.fiUsuarioId, un.fcNombre AS fcUsuarioNombre,
         fn_presupuesto_nivel_limite(n.fiNivel) AS fnMontoLimite,
         IF(fn_presupuesto_nivel_siguiente(n.fiNivel) IS NULL, 1, 0) AS fbUltimo
  FROM presupuestonivel n
  LEFT JOIN rol r ON r.fiId = n.fiRolId
  LEFT JOIN usuario un ON un.fiId = n.fiUsuarioId
  WHERE n.fbActivo = 1 AND (n.fiRolId IS NOT NULL OR n.fiUsuarioId IS NOT NULL)
  ORDER BY n.fiNivel;
END$$

DELIMITER ;
