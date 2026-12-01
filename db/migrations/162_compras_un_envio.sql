-- 162: "Enviar a compras" se bloquea después del primer envío. Jefatura, Gerencia o un administrador autoriza un reenvío.
--  * ticket.fbReenvioCompras: 1 = hay un reenvío autorizado (se consume al enviar).
--  * sp_ticket_compras_marcar_envio: reserva el envío (dos clics seguidos = un solo correo).
--  * sp_ticket_compras_revertir_envio: si el correo no se pudo encolar, libera la reserva.
--  * sp_ticket_compras_autorizar_reenvio / sp_ticket_compras_estado (incluye cómo va el último correo).
--  * sp_ticket_ejecucion_guardar (versión de 100): mismos datos, solo cambia el texto a "Trabajo realizado".
-- fdEnvioCompras sigue siendo la fecha del PRIMER envío (mide el tiempo de compras). Idempotente.
SET NAMES utf8mb4;

ALTER TABLE ticket
  ADD COLUMN IF NOT EXISTS fbReenvioCompras TINYINT(1) NOT NULL DEFAULT 0 COMMENT 'Reenvío a Compras autorizado (mig 162)' AFTER fdOrdenCompra;

DROP PROCEDURE IF EXISTS sp_ticket_compras_marcar_envio;
DROP PROCEDURE IF EXISTS sp_ticket_compras_revertir_envio;
DROP PROCEDURE IF EXISTS sp_ticket_compras_autorizar_reenvio;
DROP PROCEDURE IF EXISTS sp_ticket_compras_estado;
DROP PROCEDURE IF EXISTS sp_ticket_ejecucion_guardar;

DELIMITER $$

CREATE PROCEDURE sp_ticket_compras_marcar_envio(
  IN p_fiTicketId INT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_n INT DEFAULT 0;
  DECLARE v_estadoId INT;
  DECLARE v_envio DATETIME;
  DECLARE v_reenvio TINYINT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al registrar el envío a compras' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF p_fiTicketId IS NULL OR p_fiTicketId <= 0 OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT COUNT(*) INTO v_n FROM ticketmaterial WHERE fiTicketId = p_fiTicketId AND fbActivo = 1;
  IF v_n = 0 THEN
    SELECT 400 AS fiCodigo, 'Agregue al menos un material antes de enviar a compras' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  SELECT fdEnvioCompras, fbReenvioCompras, fiEstadoId INTO v_envio, v_reenvio, v_estadoId
    FROM ticket WHERE fiId = p_fiTicketId FOR UPDATE;
  IF v_envio IS NOT NULL AND v_reenvio = 0 THEN
    ROLLBACK;
    SELECT 409 AS fiCodigo, 'La lista ya se envió a Compras. Para enviarla de nuevo, un jefe debe autorizar el reenvío.' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  UPDATE ticket
     SET fdEnvioCompras = IFNULL(fdEnvioCompras, NOW()),
         fbReenvioCompras = 0,
         fdModificado = NOW(),
         fiModificadoPor = p_fiUsuarioId
   WHERE fiId = p_fiTicketId;
  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fiMotivoEsperaId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (p_fiTicketId, v_estadoId, v_estadoId, NULL,
          IF(v_envio IS NULL, 'Materiales enviados a Compras', 'Materiales reenviados a Compras'), p_fiUsuarioId, NOW());
  COMMIT;

  SELECT 200 AS fiCodigo, 'Envío a compras registrado' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId, 'materiales', v_n, 'primero', IF(v_envio IS NULL, 1, 0)) AS fjData;
END$$

CREATE PROCEDURE sp_ticket_compras_revertir_envio(
  IN p_fiTicketId INT,
  IN p_fbPrimero TINYINT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_estadoId INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al revertir el envío a compras' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  START TRANSACTION;
  SELECT fiEstadoId INTO v_estadoId FROM ticket WHERE fiId = p_fiTicketId FOR UPDATE;
  UPDATE ticket
     SET fdEnvioCompras = IF(p_fbPrimero = 1, NULL, fdEnvioCompras),
         fbReenvioCompras = IF(p_fbPrimero = 1, 0, 1),
         fdModificado = NOW(),
         fiModificadoPor = p_fiUsuarioId
   WHERE fiId = p_fiTicketId;
  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fiMotivoEsperaId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (p_fiTicketId, v_estadoId, v_estadoId, NULL, 'El envío a Compras no se pudo completar', p_fiUsuarioId, NOW());
  COMMIT;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('ticket', p_fiTicketId) AS fjData;
END$$

CREATE PROCEDURE sp_ticket_compras_autorizar_reenvio(
  IN p_fiTicketId INT,
  IN p_fcMotivo VARCHAR(250),
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_estadoId INT;
  DECLARE v_envio DATETIME;
  DECLARE v_reenvio TINYINT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al autorizar el reenvío' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF NOT EXISTS (SELECT 1 FROM usuario u JOIN rol r ON r.fiId = u.fiRolId
                 WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1 AND r.fbActivo = 1 AND r.fcCodigo IN ('JEFATURA', 'GERENCIA', 'ADMIN')) THEN
    SELECT 403 AS fiCodigo, 'Solo Jefatura, Gerencia o un administrador puede autorizar el reenvío' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF TRIM(IFNULL(p_fcMotivo, '')) = '' THEN
    SELECT 400 AS fiCodigo, 'Escriba por qué se debe reenviar' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  SELECT fdEnvioCompras, fbReenvioCompras, fiEstadoId INTO v_envio, v_reenvio, v_estadoId
    FROM ticket WHERE fiId = p_fiTicketId FOR UPDATE;
  IF v_envio IS NULL OR v_reenvio = 1 THEN
    ROLLBACK;
    SELECT 409 AS fiCodigo, IF(v_envio IS NULL, 'Todavía no se ha enviado a Compras', 'El reenvío ya está autorizado') AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  UPDATE ticket SET fbReenvioCompras = 1, fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId WHERE fiId = p_fiTicketId;
  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fiMotivoEsperaId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (p_fiTicketId, v_estadoId, v_estadoId, NULL, CONCAT('Reenvío a Compras autorizado: ', TRIM(p_fcMotivo)), p_fiUsuarioId, NOW());
  COMMIT;

  SELECT 200 AS fiCodigo, 'Reenvío autorizado: ya se puede enviar de nuevo a Compras' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId) AS fjData;
END$$

CREATE PROCEDURE sp_ticket_compras_estado(IN p_fiTicketId INT)
proc: BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT t.fbReenvioCompras, c.fcPara, c.fbEnviado, c.fdEnviado, c.fiIntentos, c.fcError
    FROM ticket t
    LEFT JOIN correopendiente c ON c.fiId = (
      SELECT MAX(x.fiId) FROM correopendiente x WHERE x.fiTicketId = t.fiId AND x.fcTipo = 'MATERIALES_COMPRAS')
   WHERE t.fiId = p_fiTicketId;
END$$

CREATE PROCEDURE sp_ticket_ejecucion_guardar(
  IN p_fiTicketId INT,
  IN p_fdFechaInicio DATETIME,
  IN p_fdFechaFin DATETIME,
  IN p_fnHorasTrabajadas DECIMAL(10,2),
  IN p_fnCostoManoObra DECIMAL(14,2),
  IN p_fnCostoProveedor DECIMAL(14,2),
  IN p_fcDiagnostico TEXT,
  IN p_fcCausaRaiz TEXT,
  IN p_fcTrabajoRealizado TEXT,
  IN p_fcAccionesPreventivas TEXT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_teniaDatos TINYINT DEFAULT 0;
  DECLARE v_estadoId INT;
  DECLARE v_texto VARCHAR(60);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el trabajo realizado' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;
  IF p_fiTicketId IS NULL OR NOT EXISTS (SELECT 1 FROM ticket WHERE fiId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El ticket no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM ticket t JOIN estado e ON e.fiId = t.fiEstadoId
    WHERE t.fiId = p_fiTicketId AND e.fcCodigo IN ('ASIGNADO','EN_PROCESO','EN_ESPERA','RESUELTO')
  ) THEN
    SELECT 409 AS fiCodigo, 'No se puede registrar el trabajo realizado en el estado actual' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fnHorasTrabajadas IS NOT NULL AND p_fnHorasTrabajadas < 0 THEN
    SELECT 400 AS fiCodigo, 'Las horas trabajadas no pueden ser negativas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fnCostoManoObra IS NOT NULL AND p_fnCostoManoObra < 0 THEN
    SELECT 400 AS fiCodigo, 'El costo de mano de obra no puede ser negativo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fnCostoProveedor IS NOT NULL AND p_fnCostoProveedor < 0 THEN
    SELECT 400 AS fiCodigo, 'El costo de proveedor no puede ser negativo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fdFechaInicio IS NOT NULL AND p_fdFechaFin IS NOT NULL AND p_fdFechaFin < p_fdFechaInicio THEN
    SELECT 400 AS fiCodigo, 'La fecha fin no puede ser anterior a la fecha inicio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  START TRANSACTION;
  -- ¿Ya había un resumen de ejecución? (para el texto del historial)
  SELECT IF(fdFechaInicio IS NOT NULL OR fdFechaFin IS NOT NULL OR fnHorasTrabajadas IS NOT NULL
            OR IFNULL(fnCostoManoObra, 0) <> 0 OR IFNULL(fnCostoProveedor, 0) <> 0
            OR fcDiagnostico IS NOT NULL OR fcCausaRaiz IS NOT NULL OR fcTrabajoRealizado IS NOT NULL
            OR fcAccionesPreventivas IS NOT NULL, 1, 0), fiEstadoId
    INTO v_teniaDatos, v_estadoId
  FROM ticket WHERE fiId = p_fiTicketId FOR UPDATE;
  SET v_texto = IF(v_teniaDatos = 1, 'Trabajo realizado actualizado', 'Trabajo realizado registrado');
  UPDATE ticket SET
    fdFechaInicio = p_fdFechaInicio,
    fdFechaFin = p_fdFechaFin,
    fnHorasTrabajadas = p_fnHorasTrabajadas,
    fnCostoManoObra = p_fnCostoManoObra,
    fnCostoProveedor = p_fnCostoProveedor,
    fcDiagnostico = NULLIF(TRIM(p_fcDiagnostico),''),
    fcCausaRaiz = NULLIF(TRIM(p_fcCausaRaiz),''),
    fcTrabajoRealizado = NULLIF(TRIM(p_fcTrabajoRealizado),''),
    fcAccionesPreventivas = NULLIF(TRIM(p_fcAccionesPreventivas),''),
    fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
  WHERE fiId = p_fiTicketId;
  -- Constancia en la línea de tiempo sin cambiar el estado (anterior = actual).
  INSERT INTO ticketestado (fiTicketId, fiEstadoAnteriorId, fiEstadoId, fiMotivoEsperaId, fcComentario, fiUsuarioId, fdFecha)
  VALUES (p_fiTicketId, v_estadoId, v_estadoId, NULL, v_texto, p_fiUsuarioId, NOW());
  COMMIT;
  SELECT 200 AS fiCodigo, IF(v_teniaDatos = 1, 'Trabajo realizado actualizado', 'Trabajo realizado registrado') AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('ticket', p_fiTicketId, 'ticketestado', JSON_ARRAY(LAST_INSERT_ID())) AS fjData;
END$$

DELIMITER ;

CALL sp_migracion_registrar(162, '162_compras_un_envio');
