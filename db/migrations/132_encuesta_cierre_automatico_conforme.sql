-- 132_encuesta_cierre_automatico_conforme.sql
-- Callers: SlaServicio.CierreAutomaticoAsync; TicketRepositorio.GuardarEncuestaAsync; ReporteRepositorio.SatisfaccionComentariosAsync
-- API: sp_ticket_cierre_automatico, sp_ticket_encuesta_guardar, sp_reporte_satisfaccion_comentarios
-- Schema: ticketencuesta.fbAutomatica; parametro DIAS_CIERRE_AUTOMATICO=5
-- User: "Si no responde en 5 dias... encuesta CONFORME (automatica)... Si NO quedo bien, se REABRE el mismo ticket"
-- NO redefine sp_ticket_obtener / sp_ticket_crear / SLA-prioridad.
-- Idempotente.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/132_encuesta_cierre_automatico_conforme.sql

SET NAMES utf8mb4;

UPDATE parametro
SET fcValor = '5',
    fcDescripcion = 'Días sin responder la encuesta en RESUELTO antes de cierre automático (encuesta CONFORME automática)',
    fdModificado = NOW()
WHERE fcClave = 'DIAS_CIERRE_AUTOMATICO';

INSERT IGNORE INTO parametro (fcClave, fcValor, fcDescripcion, fbActivo)
VALUES ('DIAS_CIERRE_AUTOMATICO', '5', 'Días sin responder la encuesta en RESUELTO antes de cierre automático (encuesta CONFORME automática)', 1);

ALTER TABLE ticketencuesta
  ADD COLUMN IF NOT EXISTS fbAutomatica TINYINT(1) NOT NULL DEFAULT 0
  COMMENT '1 = conforme por cierre automático (sin respuesta del solicitante)' AFTER fcComentario;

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
  IF IFNULL(p_fbConforme, 0) = 0 AND TRIM(IFNULL(p_fcComentario,'')) = '' THEN
    SELECT 400 AS fiCodigo, 'Escriba qué sigue fallando para que mantenimiento lo revise' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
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
  IF v_nuevoId IS NULL THEN
    ROLLBACK; SELECT 500 AS fiCodigo, 'No está configurado el estado de destino' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  INSERT INTO ticketencuesta (fiTicketId, fiCiclo, fiCalificacion, fbConforme, fcComentario, fbAutomatica, fdFecha, fiUsuarioId)
  VALUES (p_fiTicketId, v_ciclo, p_fiCalificacion, IF(IFNULL(p_fbConforme,0)=1,1,0), NULLIF(TRIM(p_fcComentario),''), 0, NOW(), p_fiUsuarioId);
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
          IF(v_nuevoCod='VALIDADO',
             CONCAT('Validado por solicitante (', p_fiCalificacion, ' estrellas, ciclo ', v_ciclo, ')'),
             CONCAT('No conforme: se reabre el ticket (ciclo ', v_ciclo, '). ', IFNULL(NULLIF(TRIM(p_fcComentario),''), 'Sin comentario'))),
          p_fiUsuarioId, NOW());
  SET v_histId = LAST_INSERT_ID();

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
         IF(v_nuevoCod='VALIDADO',
            'Gracias por su calificación. El ticket quedó cerrado',
            'Encuesta registrada: el mismo ticket vuelve a Mantenimiento') AS fcMensaje,
         1 AS fbSucces,
         JSON_OBJECT('ticketencuesta', v_encId, 'ticket', p_fiTicketId, 'ciclo', v_ciclo,
                     'reabierto', IF(v_nuevoCod='EN_PROCESO', 1, 0),
                     'cerrado', IF(v_hist2 IS NULL, 0, 1),
                     'ticketestado', IF(v_hist2 IS NULL, JSON_ARRAY(v_histId), JSON_ARRAY(v_histId, v_hist2))) AS fjData;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS sp_ticket_cierre_automatico;
DELIMITER $$
CREATE PROCEDURE sp_ticket_cierre_automatico(IN p_fdAhora DATETIME)
proc: BEGIN
  DECLARE v_ahora DATETIME;
  DECLARE v_dias INT DEFAULT 5;
  DECLARE v_usuarioId INT DEFAULT 1;
  DECLARE v_validadoId INT;
  DECLARE v_cerradoId INT;
  DECLARE v_cerrados INT DEFAULT 0;
  DECLARE v_ids LONGTEXT DEFAULT '[]';
  DECLARE done INT DEFAULT 0;
  DECLARE v_ticketId INT;
  DECLARE v_estadoId INT;
  DECLARE v_fdResuelto DATETIME;
  DECLARE v_ciclo INT DEFAULT 1;

  DECLARE cur CURSOR FOR
    SELECT t.fiId, t.fiEstadoId, t.fdResuelto
    FROM ticket t
    JOIN estado e ON e.fiId = t.fiEstadoId
    WHERE t.fbActivo = 1 AND e.fcCodigo = 'RESUELTO'
      AND t.fdResuelto IS NOT NULL
      AND DATE_ADD(t.fdResuelto, INTERVAL v_dias DAY) <= v_ahora;

  DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = 1;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error en el cierre automático' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SET v_ahora = IFNULL(p_fdAhora, NOW());
  SET v_dias = IFNULL((
    SELECT CAST(NULLIF(TRIM(fcValor),'') AS UNSIGNED)
    FROM parametro WHERE fcClave = 'DIAS_CIERRE_AUTOMATICO' AND fbActivo = 1 LIMIT 1
  ), 5);
  IF v_dias < 1 THEN SET v_dias = 5; END IF;

  SET v_usuarioId = IFNULL((SELECT fiId FROM usuario WHERE fcUsuario = 'admin' AND fbActivo = 1 LIMIT 1), 1);
  SET v_validadoId = (SELECT fiId FROM estado WHERE fcCodigo = 'VALIDADO' AND fbActivo = 1 LIMIT 1);
  SET v_cerradoId = (SELECT fiId FROM estado WHERE fcCodigo = 'CERRADO' AND fbActivo = 1 LIMIT 1);

  IF v_validadoId IS NULL OR v_cerradoId IS NULL THEN
    SELECT 500 AS fiCodigo, 'No están configurados los estados VALIDADO/CERRADO' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  DROP TEMPORARY TABLE IF EXISTS tmp_cierre_auto;
  CREATE TEMPORARY TABLE tmp_cierre_auto (fiTicketId INT NOT NULL PRIMARY KEY) ENGINE=MEMORY;

  START TRANSACTION;
  OPEN cur;
  cierre_loop: LOOP
    FETCH cur INTO v_ticketId, v_estadoId, v_fdResuelto;
    IF done = 1 THEN LEAVE cierre_loop; END IF;

    IF NOT EXISTS (
      SELECT 1 FROM ticketencuesta
      WHERE fiTicketId = v_ticketId AND fdFecha >= v_fdResuelto AND fbConforme = 1
    ) THEN
      SELECT IFNULL(MAX(fiCiclo), 0) + 1 INTO v_ciclo FROM ticketencuesta WHERE fiTicketId = v_ticketId;
      INSERT INTO ticketencuesta (fiTicketId, fiCiclo, fiCalificacion, fbConforme, fcComentario, fbAutomatica, fdFecha, fiUsuarioId)
      VALUES (v_ticketId, v_ciclo, 5, 1,
              CONCAT('Conforme automática: el solicitante no respondió la encuesta en ', v_dias, ' día(s)'),
              1, v_ahora, v_usuarioId);
    END IF;

    UPDATE ticket SET fiEstadoId = v_validadoId, fdValidado = IFNULL(fdValidado, v_ahora),
      fdModificado = v_ahora, fiModificadoPor = v_usuarioId WHERE fiId = v_ticketId;
    INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
    VALUES (v_ticketId, v_estadoId, v_validadoId,
            CONCAT('Validación automática: sin respuesta a la encuesta en ', v_dias, ' día(s)'),
            v_usuarioId, v_ahora);

    UPDATE ticket SET fiEstadoId = v_cerradoId, fdCerrado = v_ahora, fbCierreAutomatico = 1,
      fdModificado = v_ahora, fiModificadoPor = v_usuarioId WHERE fiId = v_ticketId;
    INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId, fdFecha)
    VALUES (v_ticketId, v_validadoId, v_cerradoId, 'Cierre automático por vencimiento del plazo de encuesta', v_usuarioId, v_ahora);

    INSERT INTO tmp_cierre_auto (fiTicketId) VALUES (v_ticketId);
    SET v_cerrados = v_cerrados + 1;
  END LOOP;
  CLOSE cur;
  COMMIT;

  SELECT CONCAT('[', IFNULL(GROUP_CONCAT(fiTicketId ORDER BY fiTicketId), ''), ']') INTO v_ids FROM tmp_cierre_auto;

  SELECT 200 AS fiCodigo,
         IF(v_cerrados = 0, 'No hay tickets para cierre automático',
            CONCAT('Se cerraron automáticamente ', v_cerrados, ' ticket(s) con encuesta conforme automática')) AS fcMensaje,
         1 AS fbSucces,
         JSON_OBJECT('cantidad', v_cerrados, 'tickets', JSON_EXTRACT(v_ids, '$')) AS fjData;

  DROP TEMPORARY TABLE IF EXISTS tmp_cierre_auto;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS sp_reporte_satisfaccion_comentarios;
DELIMITER $$
CREATE PROCEDURE sp_reporte_satisfaccion_comentarios(
  IN p_fdDesde DATETIME, IN p_fdHasta DATETIME, IN p_fiSucursalId INT, IN p_fiRegionId INT,
  IN p_fiTipoMantenimientoId INT, IN p_fiCategoriaId INT, IN p_fiPrioridadId INT, IN p_fiEstadoId INT,
  IN p_fiTecnicoId INT, IN p_fiProveedorId INT, IN p_fiAreaId INT, IN p_fiDepartamentoId INT
)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar las encuestas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;

  SELECT
    CASE WHEN t.fcTipoResponsable = 'PROVEEDOR'
         THEN COALESCE(NULLIF(TRIM(t.fcProveedorSapNombre), ''), pr.fcNombre, 'Proveedor sin nombre')
         ELSE COALESCE(tec.fcNombre, 'Sin responsable') END AS fcResponsable,
    IF(t.fcTipoResponsable = 'PROVEEDOR', 'Proveedor externo', 'Técnico interno') AS fcTipoResponsable,
    COUNT(*) AS fiEncuestas,
    ROUND(AVG(en.fiCalificacion), 2) AS fnCalificacionPromedio,
    ROUND(100.0 * SUM(CASE WHEN en.fbConforme = 1 THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0), 2) AS fnPctConformes
  FROM ticketencuesta en
  INNER JOIN (SELECT fiTicketId, MAX(fiCiclo) AS fiCiclo FROM ticketencuesta GROUP BY fiTicketId) ult
          ON ult.fiTicketId = en.fiTicketId AND ult.fiCiclo = en.fiCiclo
  INNER JOIN ticket t ON t.fiId = en.fiTicketId
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN tecnico tec ON tec.fiId = t.fiTecnicoId
  LEFT JOIN proveedor pr ON pr.fiId = t.fiProveedorId
  WHERE t.fbActivo = 1
    AND (p_fdDesde IS NULL OR t.fdFechaIngreso >= p_fdDesde)
    AND (p_fdHasta IS NULL OR t.fdFechaIngreso < DATE_ADD(DATE(p_fdHasta), INTERVAL 1 DAY))
    AND (p_fiSucursalId IS NULL OR t.fiSucursalId = p_fiSucursalId)
    AND (p_fiRegionId IS NULL OR s.fiRegionId = p_fiRegionId)
    AND (p_fiTipoMantenimientoId IS NULL OR t.fiTipoMantenimientoId = p_fiTipoMantenimientoId)
    AND (p_fiCategoriaId IS NULL OR t.fiCategoriaId = p_fiCategoriaId)
    AND (p_fiPrioridadId IS NULL OR t.fiPrioridadId = p_fiPrioridadId)
    AND (p_fiEstadoId IS NULL OR t.fiEstadoId = p_fiEstadoId)
    AND (p_fiTecnicoId IS NULL OR t.fiTecnicoId = p_fiTecnicoId)
    AND (p_fiProveedorId IS NULL OR t.fiProveedorId = p_fiProveedorId)
    AND (p_fiAreaId IS NULL OR p_fiAreaId <= 0 OR t.fiAreaId = p_fiAreaId)
    AND (p_fiDepartamentoId IS NULL OR p_fiDepartamentoId <= 0 OR t.fiDepartamentoId = p_fiDepartamentoId)
  GROUP BY 1, 2
  ORDER BY fnCalificacionPromedio DESC, fiEncuestas DESC;

  SELECT en.fiTicketId, t.fcNumero, en.fdFecha, en.fiCiclo, en.fiCalificacion, en.fbConforme, en.fbAutomatica,
         en.fcComentario, s.fcNombre AS fcSucursalNombre, t.fcSolicitanteNombre,
         CASE WHEN t.fcTipoResponsable = 'PROVEEDOR'
              THEN COALESCE(NULLIF(TRIM(t.fcProveedorSapNombre), ''), pr.fcNombre)
              ELSE tec.fcNombre END AS fcResponsable
  FROM ticketencuesta en
  INNER JOIN ticket t ON t.fiId = en.fiTicketId
  INNER JOIN sucursal s ON s.fiId = t.fiSucursalId
  LEFT JOIN tecnico tec ON tec.fiId = t.fiTecnicoId
  LEFT JOIN proveedor pr ON pr.fiId = t.fiProveedorId
  WHERE t.fbActivo = 1
    AND (p_fdDesde IS NULL OR t.fdFechaIngreso >= p_fdDesde)
    AND (p_fdHasta IS NULL OR t.fdFechaIngreso < DATE_ADD(DATE(p_fdHasta), INTERVAL 1 DAY))
    AND (p_fiSucursalId IS NULL OR t.fiSucursalId = p_fiSucursalId)
    AND (p_fiRegionId IS NULL OR s.fiRegionId = p_fiRegionId)
    AND (p_fiTipoMantenimientoId IS NULL OR t.fiTipoMantenimientoId = p_fiTipoMantenimientoId)
    AND (p_fiCategoriaId IS NULL OR t.fiCategoriaId = p_fiCategoriaId)
    AND (p_fiPrioridadId IS NULL OR t.fiPrioridadId = p_fiPrioridadId)
    AND (p_fiEstadoId IS NULL OR t.fiEstadoId = p_fiEstadoId)
    AND (p_fiTecnicoId IS NULL OR t.fiTecnicoId = p_fiTecnicoId)
    AND (p_fiProveedorId IS NULL OR t.fiProveedorId = p_fiProveedorId)
    AND (p_fiAreaId IS NULL OR p_fiAreaId <= 0 OR t.fiAreaId = p_fiAreaId)
    AND (p_fiDepartamentoId IS NULL OR p_fiDepartamentoId <= 0 OR t.fiDepartamentoId = p_fiDepartamentoId)
  ORDER BY en.fdFecha DESC, en.fiId DESC
  LIMIT 500;
END$$
DELIMITER ;
