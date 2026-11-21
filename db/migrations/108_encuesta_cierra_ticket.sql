-- 108_encuesta_cierra_ticket.sql
-- Reunión 2026-11-16: cuando el solicitante valida "conforme", el ticket se cierra solo
-- (RESUELTO → VALIDADO → CERRADO en la misma transacción). No conforme: vuelve a EN_PROCESO (igual que antes).
-- Callers: TicketRepositorio.GuardarEncuestaAsync. Respuesta estándar; fjData.cerrado = 1 si se cerró.
-- Idempotente: DROP PROCEDURE IF EXISTS + CREATE.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/108_encuesta_cierra_ticket.sql

SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_ticket_encuesta_guardar;

DELIMITER $$
CREATE PROCEDURE sp_ticket_encuesta_guardar(
  IN p_fiTicketId INT,
  IN p_fiCalificacion TINYINT,
  IN p_fbConforme TINYINT,
  IN p_fcComentario VARCHAR(500),
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_estadoId INT; DECLARE v_estadoCod VARCHAR(30); DECLARE v_sol INT;
  DECLARE v_nuevoId INT; DECLARE v_nuevoCod VARCHAR(30); DECLARE v_histId INT; DECLARE v_hist2 INT DEFAULT NULL; DECLARE v_encId INT;
  DECLARE v_cerradoId INT;
  DECLARE v_maxCiclo INT DEFAULT 0; DECLARE v_ultConforme TINYINT; DECLARE v_ciclo INT DEFAULT 1;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar la encuesta' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  IF p_fiTicketId IS NULL OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fiCalificacion IS NULL OR p_fiCalificacion < 1 OR p_fiCalificacion > 5 THEN
    SELECT 400 AS fiCodigo, 'La calificación debe ser entre 1 y 5' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;

  SELECT t.fiEstadoId, e.fcCodigo, t.fiSolicitanteId
  INTO v_estadoId, v_estadoCod, v_sol
  FROM ticket t JOIN estado e ON e.fiId = t.fiEstadoId
  WHERE t.fiId = p_fiTicketId FOR UPDATE;

  IF v_estadoCod <> 'RESUELTO' THEN
    ROLLBACK; SELECT 409 AS fiCodigo, 'Solo se puede encuestar un ticket en estado RESUELTO' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_sol IS NULL OR v_sol <> p_fiUsuarioId THEN
    ROLLBACK; SELECT 403 AS fiCodigo, 'Solo el solicitante puede responder la encuesta' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT IFNULL(MAX(fiCiclo), 0) INTO v_maxCiclo FROM ticketencuesta WHERE fiTicketId = p_fiTicketId;
  IF v_maxCiclo > 0 THEN
    SELECT fbConforme INTO v_ultConforme FROM ticketencuesta WHERE fiTicketId = p_fiTicketId AND fiCiclo = v_maxCiclo LIMIT 1;
    IF IFNULL(v_ultConforme, 1) = 1 THEN
      ROLLBACK; SELECT 409 AS fiCodigo, 'El ticket ya tiene encuesta conforme' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
    SET v_ciclo = v_maxCiclo + 1;
  END IF;

  IF IFNULL(p_fbConforme, 0) = 1 THEN SET v_nuevoCod = 'VALIDADO'; ELSE SET v_nuevoCod = 'EN_PROCESO'; END IF;
  SELECT fiId INTO v_nuevoId FROM estado WHERE fcCodigo = v_nuevoCod AND fbActivo = 1 LIMIT 1;
  SELECT fiId INTO v_cerradoId FROM estado WHERE fcCodigo = 'CERRADO' AND fbActivo = 1 LIMIT 1;

  INSERT INTO ticketencuesta (fiTicketId, fiCiclo, fiCalificacion, fbConforme, fcComentario, fdFecha, fiUsuarioId)
  VALUES (p_fiTicketId, v_ciclo, p_fiCalificacion, IF(IFNULL(p_fbConforme,0)=1,1,0), NULLIF(TRIM(p_fcComentario),''), NOW(), p_fiUsuarioId);
  SET v_encId = LAST_INSERT_ID();

  UPDATE ticket SET
    fiEstadoId = v_nuevoId,
    fdValidado = IF(v_nuevoCod = 'VALIDADO', NOW(), fdValidado),
    fdResuelto = IF(v_nuevoCod = 'EN_PROCESO', NULL, fdResuelto),
    fbSlaSolucionCumplido = IF(v_nuevoCod = 'EN_PROCESO', NULL, fbSlaSolucionCumplido),
    fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
  WHERE fiId = p_fiTicketId;

  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (p_fiTicketId, v_estadoId, v_nuevoId,
          IF(v_nuevoCod='VALIDADO', CONCAT('Validado por solicitante (', p_fiCalificacion, ' estrellas, ciclo ', v_ciclo, ')'),
             CONCAT('No conforme (ciclo ', v_ciclo, '): ', IFNULL(NULLIF(TRIM(p_fcComentario),''), 'Sin comentario'))),
          p_fiUsuarioId, NOW());
  SET v_histId = LAST_INSERT_ID();

  -- Conforme: cierre inmediato (ya no se espera a que mantenimiento/jefatura lo cierre).
  IF v_nuevoCod = 'VALIDADO' AND v_cerradoId IS NOT NULL THEN
    UPDATE ticket SET fiEstadoId = v_cerradoId, fdCerrado = NOW(), fbCierreAutomatico = 0,
      fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
    WHERE fiId = p_fiTicketId;
    INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
    VALUES (p_fiTicketId, v_nuevoId, v_cerradoId, 'Cerrado al validar el solicitante', p_fiUsuarioId, NOW());
    SET v_hist2 = LAST_INSERT_ID();
  END IF;
  COMMIT;

  SELECT 200 AS fiCodigo,
         IF(v_nuevoCod='VALIDADO','Gracias por su calificación. El ticket quedó cerrado','Encuesta registrada; el ticket vuelve a mantenimiento') AS fcMensaje,
         1 AS fbSucces,
         JSON_OBJECT('ticketencuesta', v_encId, 'ticket', p_fiTicketId, 'ciclo', v_ciclo,
                     'cerrado', IF(v_hist2 IS NULL, 0, 1),
                     'ticketestado', IF(v_hist2 IS NULL, JSON_ARRAY(v_histId), JSON_ARRAY(v_histId, v_hist2))) AS fjData;
END$$
DELIMITER ;
